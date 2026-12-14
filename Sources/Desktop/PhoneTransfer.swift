import CoreImage.CIFilterBuiltins
import RoomCore
import SwiftUI
import UniformTypeIdentifiers

struct PhoneTransfer: View {
  @Environment(\.dismiss) var dismiss
  @ObservedObject var e: Editor
  @State private var link = LayoutLink()
  @State private var qr: CGImage?
  @State private var result: String?
  @State private var failed = false
  @State private var connected = false

  var body: some View {
    VStack(spacing: 16) {
      HStack {
        Label("iPhoneと連携", systemImage: "iphone").font(.headline)
        Spacer()
        Button("完了") { dismiss() }.keyboardShortcut(.cancelAction)
      }
      if let result {
        VStack(spacing: 14) {
          Image(systemName: failed ? "exclamationmark.circle" : "checkmark.circle.fill")
            .font(.system(size: 36)).foregroundStyle(failed ? .orange : Color.accentColor)
          Text(result)
          Button("新しいコード", action: start)
        }.frame(height: 256)
      } else if let qr, !connected {
        Image(decorative: qr, scale: 1).interpolation(.none).resizable().frame(
          width: 220, height: 220
        )
        .padding(18).background(.white, in: RoundedRectangle(cornerRadius: 15))
      } else {
        ProgressView().frame(height: 256)
      }
      Divider()
      HStack {
        Button("全案を書き出す", systemImage: "square.and.arrow.up") {
          do { e.export(.json, try Store.json(e.doc)) } catch {
            end(error.localizedDescription, true)
          }
        }
        Button("別案として読み込む", systemImage: "square.and.arrow.down") {
          let panel = NSOpenPanel()
          panel.allowedContentTypes = [.json, UTType(filenameExtension: "roomnote") ?? .data]
          if panel.runModal() == .OK, let url = panel.url {
            do {
              try receive(Document.readLayout(url))
              end("別案を追加しました", false)
            } catch { end(error.localizedDescription, true) }
          }
        }
      }
    }
    .padding(22).frame(width: 397)
    .onAppear(perform: start)
    .onDisappear {
      link.stop()
      link.onPacket = nil
      link.onFailure = nil
      link.onConnect = nil
    }
  }
  func receive(_ d: RoomCore.Document) throws {
    var copy = e.doc
    try copy.receivePlan(d)
    e.edit { $0 = copy }
    guard e.doc.active == copy.active, e.doc.revision > copy.revision else {
      throw RoomError("保存できませんでした")
    }
    e.fit()
    e.selected = nil
  }
  func end(_ text: String, _ failure: Bool) {
    link.stop()
    result = text
    failed = failure
  }
  func start() {
    result = nil
    connected = false
    let ticket = Ticket()
    let generator = CIFilter.qrCodeGenerator()
    generator.message = Data(ticket.code.utf8)
    generator.correctionLevel = "M"
    guard let image = generator.outputImage else {
      end("コードを作成できません", true)
      return
    }
    qr = CIContext().createCGImage(image, from: image.extent)
    link.onConnect = { connected = true }
    link.onFailure = { end($0, true) }
    link.onPacket = { packet in
      switch packet {
      case .request: link.send(.layouts(e.doc))
      case .received: end("全案を送信しました", false)
      case .copy(let doc):
        do {
          try receive(doc)
          result = "別案を追加しました"
          failed = false
          link.send(.received, finish: true)
        } catch {
          result = error.localizedDescription
          failed = true
          link.send(.failure(error.localizedDescription), finish: true)
        }
      default: end("転送を中止しました", true)
      }
    }
    do { try link.listen(ticket) } catch { end(error.localizedDescription, true) }
  }
}
