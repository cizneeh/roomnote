#if os(iOS)
  import AVFoundation
  import RoomCore
  import SwiftUI
  import VisionKit

  struct MacTransfer: View {
    @ObservedObject var model: PhoneModel
    @Binding var received: RoomCore.Document?
    @Environment(\.dismiss) var dismiss
    @State private var link = LayoutLink()
    @State private var send: Bool?
    @State private var status: String?
    @State private var scanning = false
    @State private var ready = false
    @State private var connected = false
    @State private var done = false

    var body: some View {
      NavigationStack {
        VStack(spacing: 18) {
          if scanning, ready {
            Scanner { code in
              guard scanning, let ticket = Ticket(code: code) else { return }
              scanning = false
              connected = true
              status = "接続中"
              link.connect(ticket)
            } failure: { message in
              scanning = false
              status = message
            }.frame(maxWidth: 360, maxHeight: 360).clipShape(RoundedRectangle(cornerRadius: 22))
            Text("MacのRoomnoteで「iPhone」を開き、QRコードを読み取ります。").font(.subheadline)
          } else {
            if connected {
              ProgressView()
            } else {
              Image(systemName: done ? "checkmark.circle.fill" : "laptopcomputer.and.iphone").font(
                .system(size: 50)
              ).foregroundStyle(Color.pine)
            }
            if let status { Text(status).multilineTextAlignment(.center) }
            if !done && !connected {
              Button {
                scan(false)
              } label: {
                Label("Macから全案を受け取る", systemImage: "arrow.down.to.line").frame(maxWidth: .infinity)
                  .padding(.vertical, 8)
              }.buttonStyle(.borderedProminent)
              Button {
                scan(true)
              } label: {
                Label("Macに別案として送る", systemImage: "arrow.up.to.line").frame(maxWidth: .infinity)
                  .padding(.vertical, 8)
              }.buttonStyle(.bordered)
              Text(model.plan.name).font(.subheadline).foregroundStyle(.secondary)
            }
          }
        }.padding(24)
          .navigationTitle("Macと連携").navigationBarTitleDisplayMode(.inline)
          .toolbar { ToolbarItem(placement: .confirmationAction) { Button("閉じる") { dismiss() } } }
      }
      .presentationDetents([.fraction(0.72), .large])
      .onAppear {
        link.onFailure = { finish($0) }
        link.onConnect = {
          if send == true {
            var current = model.doc
            current.plans = [model.plan]
            link.send(.copy(current))
          } else {
            link.send(.request)
          }
        }
        link.onPacket = { packet in
          switch packet {
          case .layouts(let doc) where send == false:
            link.send(.received, finish: true) {
              received = doc
              dismiss()
            }
          case .received where send == true:
            done = true
            finish("別案を追加しました")
          case .failure(let message): finish(message)
          default: finish("転送を中止しました")
          }
        }
      }
      .onDisappear {
        link.stop()
        link.onFailure = nil
        link.onPacket = nil
        link.onConnect = nil
      }
    }
    func scan(_ sending: Bool) {
      send = sending
      guard DataScannerViewController.isSupported else {
        status = "QRコードの読み取りにはiPhoneの実機が必要です。"
        return
      }
      Task {
        guard await AVCaptureDevice.requestAccess(for: .video),
          DataScannerViewController.isAvailable
        else {
          status = "設定でカメラを許可してください。"
          return
        }
        ready = true
        scanning = true
      }
    }
    func finish(_ message: String) {
      link.stop()
      connected = false
      status = message
    }
  }

  struct Scanner: UIViewControllerRepresentable {
    let scan: (String) -> Void
    let failure: (String) -> Void
    class Delegate: NSObject, DataScannerViewControllerDelegate {
      let action: (String) -> Void
      init(_ action: @escaping (String) -> Void) { self.action = action }
      func dataScanner(
        _ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem],
        allItems: [RecognizedItem]
      ) {
        for item in addedItems {
          if case .barcode(let barcode) = item, let code = barcode.payloadStringValue {
            action(code)
          }
        }
      }
    }
    func makeCoordinator() -> Delegate { Delegate(scan) }
    func makeUIViewController(context: Context) -> DataScannerViewController {
      let controller = DataScannerViewController(
        recognizedDataTypes: [.barcode(symbologies: [.qr])], isGuidanceEnabled: false,
        isHighlightingEnabled: true)
      controller.delegate = context.coordinator
      Task { @MainActor [weak controller] in
        do { try controller?.startScanning() } catch { failure(error.localizedDescription) }
      }
      return controller
    }
    func updateUIViewController(_ v: DataScannerViewController, context: Context) {}
    static func dismantleUIViewController(_ v: DataScannerViewController, coordinator: Delegate) {
      v.stopScanning()
    }
  }
#endif
