import Combine
import RoomCore
import RoomScene
import SwiftUI
import UniformTypeIdentifiers

@main struct Roomnote: App {
  @StateObject private var editor: Editor
  init() {
    do {
      let value = try Self.load()
      _editor = StateObject(wrappedValue: value)
    } catch {
      NSAlert(error: error).runModal()
      exit(1)
    }
  }
  static func load() throws -> Editor { try Editor(store: Store()) }
  var body: some Scene {
    Window("Roomnote", id: "editor") {
      Workspace(e: editor)
        .frame(minWidth: 990, minHeight: 635)
        .tint(Color(nsColor: NSColor("#147867")))
    }
    .defaultSize(width: 1350, height: 850)
    .windowToolbarStyle(.unified(showsTitle: false))
    .commands {
      CommandGroup(replacing: .undoRedo) {
        Button("元に戻す") { editor.restore() }.keyboardShortcut("z").disabled(editor.history.isEmpty)
        Button("やり直す") { editor.restore(redo: true) }.keyboardShortcut(
          "z", modifiers: [.command, .shift]
        ).disabled(editor.future.isEmpty)
      }
      CommandMenu("レイアウト") {
        Button("複製") { editor.prompt = .copy }.keyboardShortcut("d", modifiers: [.command, .shift])
        Button("比較") { editor.prompt = .compare }.disabled(editor.doc.plans.count < 2)
        Divider()
        Button("保存フォルダ") { NSWorkspace.shared.open(editor.store.root) }
        Button("図面情報") { editor.prompt = .info }
      }
    }
  }
}

struct Workspace: View {
  @ObservedObject var e: Editor
  @State var monitor: Any?
  @State var showingPhone = false
  let timer = Timer.publish(every: 0.65, on: .main, in: .common).autoconnect()
  var body: some View {
    HStack(spacing: 0) {
      if e.library {
        Library(e: e).frame(width: 211)
        Divider()
      }
      Stage(e: e).frame(maxWidth: .infinity, maxHeight: .infinity)
      if e.inspector {
        Divider()
        Inspector(e: e).frame(width: 274)
      }
    }
    .background(Color(nsColor: .windowBackgroundColor))
    .coordinateSpace(name: "space")
    .overlay(alignment: .topLeading) {
      if let f = e.dragKind {
        Image(nsImage: Ink.thumbnail(f)).shadow(radius: 4).opacity(0.93)
          .position(e.ghostPoint).allowsHitTesting(false)
      }
    }
    .toolbar {
      ToolbarItemGroup(placement: .navigation) {
        Button("家具", systemImage: "sidebar.left") { e.library.toggle() }.help("家具")
        Menu {
          ForEach(e.doc.plans) { p in
            Button {
              e.select(p.id)
            } label: {
              if p.id == e.doc.active {
                Label(p.name, systemImage: "checkmark")
              } else {
                Text(p.name)
              }
            }
          }
          Divider()
          Button("名前を変更", systemImage: "pencil") { e.prompt = .rename }
          Button("複製", systemImage: "plus.square.on.square") { e.prompt = .copy }
          Button("比較", systemImage: "rectangle.split.2x1") { e.prompt = .compare }.disabled(
            e.doc.plans.count < 2)
          if e.initial.plans.contains(where: { $0.id == e.doc.active }) {
            Button("初期配置", systemImage: "arrow.counterclockwise") { e.prompt = .reset }
          }
          if e.doc.plans.count > 1 {
            Button("削除", systemImage: "trash", role: .destructive) { e.prompt = .delete }
          }
        } label: {
          Text(e.plan.name).lineLimit(1).fontWeight(.semibold).frame(maxWidth: 185)
        }
        .fixedSize().help("レイアウト")
      }
      ToolbarItem(placement: .principal) {
        Picker("表示", selection: Binding(get: { e.mode }, set: e.switchMode)) {
          ForEach(Mode.allCases, id: \.self) { m in Text(m.rawValue).tag(m) }
        }.labelsHidden().pickerStyle(.segmented).frame(width: 220)
      }
      ToolbarItemGroup(placement: .primaryAction) {
        Button("元に戻す", systemImage: "arrow.uturn.backward") { e.restore() }.disabled(
          e.history.isEmpty
        ).help("元に戻す")
        Button("やり直す", systemImage: "arrow.uturn.forward") { e.restore(redo: true) }.disabled(
          e.future.isEmpty
        ).help("やり直す")
        Button("iPhone", systemImage: "iphone") { showingPhone = true }.help("iPhoneと連携")
        Menu {
          Button("平面図（SVG）") { e.export(.svg, Ink.vector(e.doc, labels: e.labels)) }
          Button("視点（JPEG）") { e.photo(exportOnly: true) }
          Button("全案（JSON）") { if let data = try? Store.json(e.doc) { e.export(.json, data) } }
          Divider()
          Button("保存フォルダ", systemImage: "folder") { NSWorkspace.shared.open(e.store.root) }
          Button("図面情報", systemImage: "info.circle") { e.prompt = .info }
        } label: {
          Image(systemName: "square.and.arrow.up")
        }.help("書き出し")
        Button("詳細", systemImage: "sidebar.right") { e.inspector.toggle() }.help("詳細")
      }
      ToolbarItem(placement: .primaryAction) {
        Button {
          e.photo()
        } label: {
          Label("構図保存", systemImage: "camera").labelStyle(.titleAndIcon).fixedSize()
        }
        .buttonStyle(.borderedProminent).help("写真用の構図を保存").disabled(e.busy)
      }
    }
    .sheet(isPresented: $showingPhone) { PhoneTransfer(e: e) }
    .sheet(item: $e.prompt) { p in Sheet(e: e, kind: p) }
    .alert(
      "Roomnote", isPresented: Binding(get: { e.message != nil }, set: { _ in e.message = nil })
    ) {
      Button("OK") { e.message = nil }
    } message: {
      Text(e.message ?? "")
    }
    .onReceive(timer) { _ in e.refresh() }
    .onAppear {
      NSApp.setActivationPolicy(.regular)
      NSApp.activate(ignoringOtherApps: true)
      #if DEBUG
        if ProcessInfo.processInfo.environment["ROOMNOTE_TEST_RENDER"] == "1" {
          Task { await validateRendering(e) }
        }
      #endif
      if monitor == nil {
        let editor = e
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak editor] event in
          editor?.key(event) == true ? nil : event
        }
      }
    }
    .onDisappear {
      if let monitor {
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
      }
    }
  }
}

struct Library: View {
  @ObservedObject var e: Editor
  var items: [Piece] {
    (e.placed ? e.plan.items : Piece.catalog).filter {
      e.query.isEmpty || $0.name.localizedCaseInsensitiveContains(e.query)
    }
  }
  var body: some View {
    VStack(spacing: 12) {
      Picker("家具", selection: $e.placed) {
        Text("家具").tag(false)
        Text("配置済み \(e.plan.items.count)").tag(true)
      }.pickerStyle(.segmented).labelsHidden().padding(.horizontal, 13).padding(.top, 15)
      HStack(spacing: 6) {
        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
        TextField("検索", text: $e.query).textFieldStyle(.plain)
        if !e.query.isEmpty { IconButton("xmark.circle.fill", "クリア") { e.query = "" } }
      }.padding(7).background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
        .padding(.horizontal, 13)
      ScrollView {
        if e.placed {
          LazyVStack(spacing: 5) {
            ForEach(items) { f in
              Button {
                e.focus(f)
              } label: {
                HStack {
                  Image(nsImage: Ink.thumbnail(f)).resizable().scaledToFit().frame(
                    width: 42, height: 34)
                  VStack(alignment: .leading, spacing: 4) {
                    Text(f.name).lineLimit(1)
                    Text("\(f.w.display) × \(f.d.display)").font(.caption).foregroundStyle(
                      .secondary)
                  }
                  Spacer()
                }.padding(7).background(
                  e.selected == f.id ? Color.accentColor.opacity(0.13) : Color.clear,
                  in: RoundedRectangle(cornerRadius: 9))
              }.buttonStyle(.plain)
            }
          }.padding(.horizontal, 11)
        } else {
          LazyVGrid(
            columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8
          ) {
            ForEach(items) { f in Tile(e: e, item: f) }
          }.padding(.horizontal, 12).padding(.bottom, 12)
        }
      }
    }
  }
}

struct Tile: View {
  @ObservedObject var e: Editor
  let item: Piece
  @State var hover = false
  var body: some View {
    VStack(spacing: 6) {
      Image(nsImage: Ink.thumbnail(item)).resizable().scaledToFit().frame(width: 70, height: 45)
        .shadow(color: .black.opacity(0.1), radius: 1.5, y: 1)
      Text(item.name).font(.system(size: 11, weight: .medium)).lineLimit(1)
    }.frame(maxWidth: .infinity).frame(height: 87)
      .background(
        Color(nsColor: .controlBackgroundColor).opacity(0.8), in: RoundedRectangle(cornerRadius: 11)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 11).stroke(
          hover ? Color.accentColor : Color.primary.opacity(0.06))
      )
      .contentShape(Rectangle())
      .onHover { hover = $0 }
      .gesture(
        DragGesture(minimumDistance: 0, coordinateSpace: .named("space"))
          .onChanged { v in
            if hypot(v.translation.width, v.translation.height) > 4 {
              e.ghostPoint = v.location
              e.dragKind = item
            }
          }.onEnded { _ in
            if e.dragKind == nil { e.add(item) } else { e.map?.drop(item) }
            e.dragKind = nil
          }
      )
      .accessibilityAddTraits(.isButton).accessibilityAction { e.add(item) }
      .help("\(item.w.display) × \(item.d.display) × \(item.h.display) cm")
  }
}

struct IconButton: View {
  let icon, title: String
  var active: Bool
  let action: () -> Void
  init(_ icon: String, _ title: String, active: Bool = false, _ action: @escaping () -> Void) {
    self.icon = icon
    self.title = title
    self.action = action
    self.active = active
  }
  var body: some View {
    Button(action: action) {
      Image(systemName: icon).font(.system(size: 14, weight: .medium)).foregroundStyle(
        active ? Color.accentColor : Color.primary.opacity(0.76)
      )
      .frame(width: 25, height: 25).background(
        active ? Color.accentColor.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 7)
      ).contentShape(Rectangle())
    }
    .buttonStyle(.plain).help(title).accessibilityLabel(title)
  }
}

struct Stage: View {
  @ObservedObject var e: Editor
  var isMap: Bool { e.mode == .plan || (e.mode == .camera && e.bigMap) }
  var body: some View {
    ZStack {
      Color(nsColor: NSColor("#F4F5F2"))
      if isMap {
        FloorView(editor: e)
      } else if e.mode == .orbit {
        SceneView(editor: e)
      } else {
        SceneView(editor: e).aspectRatio(1.5, contentMode: .fit)
      }
      VStack {
        HStack {
          if e.mode == .plan {
            HStack(spacing: 4) {
              IconButton("cursorarrow", "選択", active: e.tool == .select) {
                e.tool = .select
                e.measuring = nil
              }
              IconButton("hand.raised", "移動", active: e.tool == .pan) {
                e.tool = e.tool == .pan ? .select : .pan
                e.measuring = nil
              }
              IconButton("ruler", "定規", active: e.tool == .ruler) {
                e.tool = e.tool == .ruler ? .select : .ruler
                e.measuring = nil
              }
              Menu {
                Toggle("5 cm 刻み", isOn: $e.snap)
                Toggle("部屋名", isOn: $e.labels)
                Toggle("周囲の空き", isOn: $e.gaps)
              } label: {
                Image(systemName: "slider.horizontal.3").frame(width: 25, height: 25)
              }
              .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("表示")
            }.plate()
          }
          Spacer()
          if e.mode == .camera {
            IconButton("arrow.triangle.2.circlepath", "平面図と視点を切替") {
              e.bigMap.toggle()
              e.fit()
            }.plate()
          } else if e.doc.plans.count > 1 {
            Button {
              e.prompt = .compare
            } label: {
              Label("比較", systemImage: "rectangle.split.2x1").padding(.horizontal, 5).frame(
                height: 25)
            }
            .buttonStyle(.plain).plate()
          }
        }
        Spacer()
        HStack(spacing: 10) {
          Spacer()
          if e.mode == .plan && !e.conflicts.isEmpty {
            Menu {
              ForEach(e.conflicts) { f in
                let m = e.plan.measure(f, in: e.doc.house)
                Button(f.name + " · " + (m.issues + m.warnings).joined(separator: "、")) {
                  e.focus(f)
                }
              }
            } label: {
              Label("\(e.conflicts.count)", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            }
            .menuStyle(.borderlessButton).fixedSize().plate().help("重なり・扉")
          }
          if e.doc.house.hasSlider {
            Toggle(
              "3枚扉", isOn: Binding(get: { e.plan.open }, set: { v in e.edit { $0.plan.open = v } })
            )
            .toggleStyle(.switch).controlSize(.small).padding(.horizontal, 6).frame(height: 25)
            .plate().help(e.plan.open ? "開" : "閉")
          }
          if isMap || e.mode == .orbit {
            HStack(spacing: 4) {
              IconButton("minus", "縮小") { e.zoomBy(0.8) }
              Button("\(Int((e.scale*100).rounded()))%") { e.fit() }.monospacedDigit().buttonStyle(
                .plain
              ).frame(width: 44)
              IconButton("plus", "拡大") { e.zoomBy(1.25) }
              Divider().frame(height: 16)
              IconButton("arrow.up.left.and.arrow.down.right", "全体表示") { e.fit() }
            }.plate()
          }
        }
      }.padding(15)
    }.clipped()
  }
}
extension View {
  func plate() -> some View {
    padding(5).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
      .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.09)))
      .shadow(color: .black.opacity(0.05), radius: 5, y: 2)
  }
}
