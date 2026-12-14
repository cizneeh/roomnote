#if os(iOS)
  import ARKit
  import RoomCore
  import RoomScene
  import SwiftUI
  import UniformTypeIdentifiers

  @MainActor final class PhoneModel: ObservableObject {
    let store: Store?
    @Published var doc: RoomCore.Document
    @Published var selection: String?
    @Published var history: [RoomCore.Document] = []
    @Published var error: String?
    @Published var incoming: RoomCore.Document?
    var plan: Plan { doc.plan }
    var current: Piece? { plan.items.first { $0.id == selection } }
    private var before: RoomCore.Document?

    init() {
      do {
        let storage: Store
        #if DEBUG && targetEnvironment(simulator)
          if ProcessInfo.processInfo.arguments.contains("-RoomnoteUITests") {
            storage = try Store(
              FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
          } else {
            storage = try Store()
          }
        #else
          storage = try Store()
        #endif
        doc = try storage.load()
        store = storage
      } catch {
        doc = Document.sample()
        store = nil
        self.error = error.localizedDescription
      }
    }
    func begin() { if before == nil { before = doc } }
    func move(_ x: Double, _ y: Double) {
      guard let index = plan.items.firstIndex(where: { $0.id == selection }) else { return }
      begin()
      var f = plan.items[index]
      f.move(x: x.rounded(), y: y.rounded(), in: doc.house)
      doc.plan.items[index] = f
    }
    func end(cancel: Bool = false) {
      guard let previous = before else { return }
      before = nil
      guard doc != previous else { return }
      if cancel {
        doc = previous
        return
      }
      if persist(or: previous) {
        history.append(previous)
        if history.count > 40 { history.removeFirst() }
      }
    }
    func persist(or previous: RoomCore.Document) -> Bool {
      do {
        guard let store else { throw RoomError("保存先を開けません") }
        doc = try store.save(doc)
        return true
      } catch {
        doc = previous
        self.error = error.localizedDescription
        return false
      }
    }
    func undo() {
      guard before == nil, var old = history.last else { return }
      let previous = doc
      old.revision = previous.revision
      doc = old
      if persist(or: previous) {
        history.removeLast()
        selection = nil
      }
    }
    func switchTo(_ id: String) {
      guard before == nil, plan.id != id else { return }
      let previous = doc
      doc.active = id
      if persist(or: previous) {
        selection = nil
        history = []
      }
    }
    func rotate() {
      guard let index = plan.items.firstIndex(where: { $0.id == selection }) else { return }
      begin()
      doc.plan.items[index].rotate(by: 90)
      end()
    }
    func offer(_ incoming: RoomCore.Document) {
      self.incoming = incoming
      if doc.plans.count == 1 && doc.active == "sample" && doc.revision == 1 { accept() }
    }
    func accept() {
      guard var copy = incoming else { return }
      let previous = doc
      copy.revision = doc.revision
      doc = copy
      if persist(or: previous) {
        selection = nil
        history = [previous]
      }
      incoming = nil
    }
    func read(_ url: URL) {
      do { offer(try Document.readLayout(url)) } catch { self.error = error.localizedDescription }
    }
  }

  extension Color {
    static let pine = Color(red: 0.035, green: 0.43, blue: 0.37)
    static let sheetPaper = Color(red: 0.953, green: 0.96, blue: 0.946)
  }

  public struct RoomPhoneRoot: View {
    @StateObject private var model = PhoneModel()
    @State private var showAR = false
    @State private var showMac = false
    @State private var received: RoomCore.Document?
    @State private var file = false
    @State private var sharing: URL?
    @State private var orbit = false
    @Environment(\.verticalSizeClass) var height
    public init() {}
    public var body: some View {
      VStack(spacing: 0) {
        HStack(spacing: 12) {
          Image(systemName: "square.3.layers.3d").font(.title2).foregroundStyle(Color.pine)
          Text("Roomnote").font(.title3.weight(.bold)).tracking(-0.6)
          Spacer()
          UndoButton(model: model)
          Button("Macと連携", systemImage: "laptopcomputer.and.iphone") { showMac = true }
            .labelStyle(.iconOnly).frame(width: 44, height: 44)
          Menu {
            Button("ファイルを開く", systemImage: "folder") { file = true }
            Button("全案を共有", systemImage: "square.and.arrow.up") {
              do {
                let url = FileManager.default.temporaryDirectory.appendingPathComponent(
                  "Roomnote.roomnote")
                try Store.json(model.doc).write(
                  to: url, options: [.atomic, .completeFileProtection])
                sharing = url
              } catch { model.error = error.localizedDescription }
            }
            if model.doc.house.hasSlider {
              Button(
                model.plan.open ? "3枚扉を閉める" : "3枚扉を開ける", systemImage: "door.sliding.left.hand.open"
              ) {
                model.begin()
                model.doc.plan.open.toggle()
                model.end()
              }
            }
          } label: {
            Image(systemName: "ellipsis.circle").frame(width: 32, height: 44)
          }
        }.font(.title3).padding(.horizontal, 20).padding(.bottom, 6)
        Divider()
        ZStack {
          Color.sheetPaper
          if orbit {
            Preview3D(model: model)
          } else {
            FlatPlan(model: model).id(model.doc.house.registrationID).accessibilityIdentifier(
              "floor")
          }
        }.overlay(alignment: .top) {
          HStack {
            PlanMenu(model: model).padding(.horizontal, 14).frame(height: 39).background(
              .regularMaterial, in: Capsule())
            Spacer(minLength: 6)
            Picker("表示", selection: $orbit) {
              Text("平面図").tag(false)
              Text("3D").tag(true)
            }.pickerStyle(.segmented).frame(width: 124)
          }.padding(14)
        }.clipped()
        Divider()
        if height != .compact {
          VStack(spacing: 14) {
            HStack {
              Text("家具").font(.headline)
              Text("\(model.plan.items.count)").font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
              Spacer()
              if let f = model.current {
                Text("\(f.w.display) × \(f.d.display) × \(f.h.display) cm").font(
                  .subheadline.monospacedDigit())
                Button("90°回転", systemImage: "rotate.right", action: model.rotate).labelStyle(
                  .iconOnly
                ).frame(width: 36, height: 32)
              }
            }.frame(height: 32).padding(.horizontal, 20)
            FurnitureStrip(model: model)
          }.padding(.top, 14)
        }
        HStack(spacing: 12) {
          if height == .compact, model.current != nil {
            Button("回転", systemImage: "rotate.right", action: model.rotate)
          }
          Button {
            if ARWorldTrackingConfiguration.isSupported {
              model.selection = nil
              showAR = true
            } else {
              model.error = "AR表示には対応するiPhoneの実機が必要です。"
            }
          } label: {
            Label("ARで見る", systemImage: "arkit").font(.headline).foregroundStyle(.white)
              .frame(maxWidth: .infinity).frame(height: height == .compact ? 40 : 54)
              .background(Color.pine, in: RoundedRectangle(cornerRadius: 18))
          }
        }.padding(.horizontal, 20).padding(.top, height == .compact ? 4 : 20).padding(.bottom, 8)
      }
      .background(.white).foregroundStyle(Color(red: 0.12, green: 0.21, blue: 0.19))
      .tint(.pine).preferredColorScheme(.light)
      .fullScreenCover(isPresented: $showAR) { HomeAR(model: model) }
      .sheet(
        isPresented: $showMac,
        onDismiss: {
          if let received {
            model.offer(received)
            self.received = nil
          }
        }
      ) { MacTransfer(model: model, received: $received) }
      .sheet(isPresented: Binding(get: { sharing != nil }, set: { if !$0 { sharing = nil } })) {
        if let sharing { ShareLayout(url: sharing) }
      }
      .fileImporter(
        isPresented: $file,
        allowedContentTypes: [.json, UTType(filenameExtension: "roomnote") ?? .data]
      ) { result in
        do { model.read(try result.get()) } catch { model.error = error.localizedDescription }
      }
      .onOpenURL { url in
        guard url.isFileURL else { return }
        if showAR {
          model.error = "ARを閉じてから間取りを開いてください。"
        } else {
          model.read(url)
        }
      }
      .alert(
        "iPhoneの全案を入れ替えますか？",
        isPresented: Binding(
          get: { model.incoming != nil },
          set: { if !$0 { Task { @MainActor in model.incoming = nil } } })
      ) {
        Button("入れ替える", role: .destructive) { model.accept() }
        Button("キャンセル", role: .cancel) {}
      }
      .alert(
        "Roomnote",
        isPresented: Binding(
          get: { model.error != nil && !showAR },
          set: { if !$0 { Task { @MainActor in model.error = nil } } })
      ) {
        Button("OK", role: .cancel) {}
      } message: {
        Text(model.error ?? "")
      }
    }
  }

  struct UndoButton: View {
    @ObservedObject var model: PhoneModel
    var body: some View {
      Button("元に戻す", systemImage: "arrow.uturn.backward", action: model.undo)
        .labelStyle(.iconOnly).frame(width: 40, height: 44).disabled(model.history.isEmpty).opacity(
          model.history.isEmpty ? 0.3 : 1)
    }
  }
  struct PlanMenu: View {
    @ObservedObject var model: PhoneModel
    var body: some View {
      Menu {
        ForEach(model.doc.plans) { p in
          Button {
            model.switchTo(p.id)
          } label: {
            if p.id == model.doc.active {
              Label(p.name, systemImage: "checkmark")
            } else {
              Text(p.name)
            }
          }
        }
      } label: {
        HStack(spacing: 6) {
          Text(model.plan.name).lineLimit(1).minimumScaleFactor(0.8)
          Image(systemName: "chevron.down").font(.caption2.bold())
        }.font(.subheadline.weight(.semibold))
      }
    }
  }

  struct FurnitureStrip: View {
    @ObservedObject var model: PhoneModel
    var body: some View {
      ScrollViewReader { proxy in
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 10) {
            ForEach(model.plan.items) { f in
              let selected = f.id == model.selection
              Button {
                model.selection = selected ? nil : f.id
              } label: {
                VStack(spacing: 5) {
                  Image(uiImage: Self.thumbnail(f))
                  Text(f.name).font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
                }.frame(width: 88, height: 88)
                  .background(
                    selected ? Color.pine.opacity(0.09) : Color.sheetPaper,
                    in: RoundedRectangle(cornerRadius: 15)
                  )
                  .overlay {
                    RoundedRectangle(cornerRadius: 15).stroke(
                      selected ? Color.pine : .clear, lineWidth: 1.5)
                  }
              }.id(f.id)
            }
          }.padding(.horizontal, 20).padding(.vertical, 1)
        }.onChange(of: model.selection) { _, id in
          if let id { withAnimation { proxy.scrollTo(id, anchor: .center) } }
        }
      }
    }
    static func thumbnail(_ f: Piece) -> UIImage {
      UIGraphicsImageRenderer(size: CGSize(width: 74, height: 48)).image { r in
        let ink = Ink(r.cgContext)
        let scale = min(67 / f.w, 44 / f.d)
        ink.group(37, 24, 0, scale, scale) { ink.art(f) }
      }
    }
  }

  private struct ShareLayout: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
      UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ v: UIActivityViewController, context: Context) {}
    static func dismantleUIViewController(_ v: UIActivityViewController, coordinator: ()) {
      try? FileManager.default.removeItem(
        at: FileManager.default.temporaryDirectory.appendingPathComponent("Roomnote.roomnote"))
    }
  }
#endif
