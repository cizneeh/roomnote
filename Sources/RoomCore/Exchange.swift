import CryptoKit
import Foundation
import Network

extension Document {
  package static func readLayout(_ url: URL) throws -> Document {
    let scoped = url.startAccessingSecurityScopedResource()
    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
    guard let bytes = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
      bytes <= LayoutLink.limit
    else { throw RoomError("ファイルが大きすぎます") }
    return try readLayout(Data(contentsOf: url))
  }

  package static func readLayout(_ data: Data) throws -> Document {
    guard data.count <= LayoutLink.limit else { throw RoomError("ファイルが大きすぎます") }
    let doc = try JSONDecoder().decode(Self.self, from: data)
    try doc.validate()
    return doc
  }

  package mutating func receivePlan(_ incoming: Document) throws {
    try incoming.validate()
    guard incoming.house.registrationID == house.registrationID else {
      throw RoomError("間取りが一致しません")
    }
    var p = incoming.plan
    p.id = UUID().uuidString
    p.name = String(p.name.prefix(80)) + "（iPhone）"
    plans.append(p)
    active = p.id
    try validate()
  }
}

// A fresh random key is displayed only on the Mac, never in Bonjour records.
package struct Ticket {
  private let key: Data
  package static let type = "_roomnote._tcp"
  package init() { key = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) } }
  package init?(code: String) {
    let prefix = "roomnote-1:"
    guard code.hasPrefix(prefix),
      let data = Data(base64Encoded: String(code.dropFirst(prefix.count))), data.count == 32
    else { return nil }
    key = data
  }
  package var code: String { "roomnote-1:" + key.base64EncodedString() }
  package var service: String {
    "Roomnote-" + SHA256.hash(data: key).prefix(8).map { String(format: "%02x", $0) }.joined()
  }
  package var parameters: NWParameters {
    let tls = NWProtocolTLS.Options()
    let options = tls.securityProtocolOptions
    let secret = key.withUnsafeBytes { DispatchData(bytes: $0) }
    let name = Data(service.utf8).withUnsafeBytes { DispatchData(bytes: $0) }
    sec_protocol_options_add_pre_shared_key(
      options, secret as __DispatchData, name as __DispatchData)
    sec_protocol_options_append_tls_ciphersuite(options, tls_ciphersuite_t(rawValue: 0x00A8)!)
    let params = NWParameters(tls: tls, tcp: NWProtocolTCP.Options())
    params.includePeerToPeer = true
    return params
  }
}

package enum Packet: Codable {
  case request
  case layouts(Document)
  case copy(Document)
  case received
  case failure(String)
}

@MainActor package final class LayoutLink {
  nonisolated package static let limit = 8 * 1024 * 1024
  private var listener: NWListener?
  private var channel: NWConnection?
  private var timer: DispatchWorkItem?
  package var onPacket: ((Packet) -> Void)?
  package var onFailure: ((String) -> Void)?
  package var onConnect: (() -> Void)?
  package init() {}

  package func listen(_ ticket: Ticket) throws {
    stop()
    let server = try NWListener(using: ticket.parameters)
    listener = server
    server.service = .init(name: ticket.service, type: Ticket.type)
    server.newConnectionHandler = { [weak self, weak server] connection in
      MainActor.assumeIsolated {
        guard let self, let server, self.listener === server, self.channel == nil else {
          connection.cancel()
          return
        }
        self.start(connection)
      }
    }
    server.stateUpdateHandler = { [weak self, weak server] state in
      MainActor.assumeIsolated {
        guard let self, let server, self.listener === server else { return }
        if case .failed(let err) = state { self.fail(err.localizedDescription) }
      }
    }
    server.start(queue: .main)
  }

  package func connect(_ ticket: Ticket) {
    stop()
    let endpoint = NWEndpoint.service(
      name: ticket.service, type: Ticket.type, domain: "local.", interface: nil)
    start(NWConnection(to: endpoint, using: ticket.parameters))
  }

  private func start(_ c: NWConnection) {
    channel = c
    timeout()
    c.stateUpdateHandler = { [weak self, weak c] state in
      MainActor.assumeIsolated {
        guard let self, let c, self.channel === c else { return }
        switch state {
        case .ready:
          self.timer?.cancel()
          self.listener?.cancel()
          self.listener = nil
          self.header(c)
          self.onConnect?()
        case .failed(let err): self.fail(err.localizedDescription)
        default: break
        }
      }
    }
    c.start(queue: .main)
  }

  private func timeout() {
    timer?.cancel()
    let item = DispatchWorkItem { [weak self] in
      self?.fail("接続できません。同じWi-Fiとローカルネットワークの許可を確認してください。")
    }
    timer = item
    DispatchQueue.main.asyncAfter(deadline: .now() + 25, execute: item)
  }

  package func send(_ packet: Packet, finish: Bool = false, delivered: (() -> Void)? = nil) {
    guard let c = channel else { return }
    do {
      let body = try JSONEncoder().encode(packet)
      guard body.count <= Self.limit else { throw RoomError("データが大きすぎます") }
      var size = UInt32(body.count).bigEndian
      let data = withUnsafeBytes(of: &size) { Data($0) } + body
      timeout()
      c.send(
        content: data,
        completion: .contentProcessed { [weak self, weak c] err in
          MainActor.assumeIsolated {
            guard let self, let c, self.channel === c else { return }
            if let err {
              self.fail(err.localizedDescription)
              return
            }
            if finish { self.stop() }
            delivered?()
          }
        })
    } catch { fail(error.localizedDescription) }
  }

  private func header(_ c: NWConnection) {
    read(c, 4) { [weak self, weak c] bytes in
      guard let self, let c else { return }
      let size = bytes.reduce(0) { ($0 << 8) | Int($1) }
      guard (1...Self.limit).contains(size) else {
        self.fail("不正なデータです")
        return
      }
      self.timeout()
      self.read(c, size) { [weak self, weak c] data in
        guard let self, let c else { return }
        self.timer?.cancel()
        do {
          let packet = try JSONDecoder().decode(Packet.self, from: data)
          switch packet {
          case .layouts(let d), .copy(let d): try d.validate()
          default: break
          }
          self.onPacket?(packet)
          if self.channel === c { self.header(c) }
        } catch { self.fail(error.localizedDescription) }
      }
    }
  }

  private func read(_ c: NWConnection, _ n: Int, then: @escaping (Data) -> Void) {
    c.receive(minimumIncompleteLength: n, maximumLength: n) {
      [weak self, weak c] data, _, _, error in
      MainActor.assumeIsolated {
        guard let self, let c, self.channel === c else { return }
        guard let data, data.count == n, error == nil else {
          self.fail("接続が終了しました")
          return
        }
        then(data)
      }
    }
  }

  private func fail(_ message: String) {
    stop()
    onFailure?(message)
  }

  package func stop() {
    timer?.cancel()
    timer = nil
    listener?.cancel()
    listener = nil
    channel?.cancel()
    channel = nil
  }
}
