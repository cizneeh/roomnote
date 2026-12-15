import RoomCore
import RoomScene
import SwiftUI

struct NumberBox: View {
  let title: String
  let value: Double
  let range: ClosedRange<Double>
  var commit: (Double) -> Void
  @State var text = ""
  @FocusState var focused: Bool
  var body: some View {
    VStack(alignment: .leading, spacing: 5) {
      Text(title).font(.caption).foregroundStyle(.secondary)
      TextField(title, text: $text).textFieldStyle(.roundedBorder).monospacedDigit().focused(
        $focused
      ).onSubmit { focused = false }
        .onChange(of: focused) { _, on in
          if !on {
            if let v = Double(text), v.isFinite {
              let n = v.limited(range.lowerBound, range.upperBound)
              text = n.display
              if value != n { commit(n) }
            } else {
              text = value.display
            }
          }
        }
        .onChange(of: value, initial: true) { _, new in text = new.display }
    }
  }
}

struct Inspector: View {
  @ObservedObject var e: Editor
  @State var draft = ""
  @FocusState var naming: Bool
  func editName() {
    let value = draft.trimmingCharacters(in: .whitespacesAndNewlines)
    if !value.isEmpty, value != e.current?.name { e.change { $0.name = String(value.prefix(80)) } }
    draft = e.current?.name ?? ""
  }
  func field(_ label: String, _ key: WritableKeyPath<Piece, Double>, _ upper: Double = 600)
    -> some View
  {
    NumberBox(title: label, value: e.current?[keyPath: key] ?? 0, range: 5...upper) { value in
      e.change { $0[keyPath: key] = value }
    }
  }
  func slider(
    _ title: String, _ key: WritableKeyPath<RoomCore.Camera, Double>, _ limits: ClosedRange<Double>,
    _ unit: String
  ) -> some View {
    VStack(spacing: 4) {
      HStack {
        Text(title)
        Spacer()
        Text(e.inspectorCamera[keyPath: key].display + unit).monospacedDigit().foregroundStyle(
          .secondary)
      }
      Slider(
        value: Binding(
          get: { e.inspectorCamera[keyPath: key] },
          set: { v in
            var c = e.camera
            c[keyPath: key] = v.rounded()
            e.setPoint(c, continuous: e.gesture != nil)
          }), in: limits, onEditingChanged: { on in if on { e.begin() } else { e.end() } }
      ).controlSize(.small)
    }
  }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        if e.mode == .camera {
          camera
        } else if let f = e.current {
          piece(f)
        } else {
          HStack {
            Text(e.plan.name).font(.headline)
            Spacer()
            IconButton("pencil", "名前を変更") { e.prompt = .rename }
          }
          Button("複製", systemImage: "plus.square.on.square") { e.prompt = .copy }
        }
        if e.mode != .orbit {
          Divider()
          HStack {
            Text(
              e.mode == .camera && !e.bigMap
                ? "カメラ" : e.plan.views.first(where: { $0.matches(e.inspectorCamera) })?.name ?? "視点"
            ).font(.headline)
            Spacer()
            IconButton("arrow.up.left.and.arrow.down.right", "拡大") {
              if e.mode == .camera {
                e.bigMap.toggle()
                e.fit()
              } else {
                e.switchMode(.camera)
              }
            }
          }
          Group {
            if e.mode == .camera && !e.bigMap {
              FloorView(editor: e, mini: true)
            } else {
              SceneView(editor: e)
            }
          }.aspectRatio(1.5, contentMode: .fit).background(Color(nsColor: NSColor("#EFF1EB")))
            .clipShape(RoundedRectangle(cornerRadius: 11))
          if e.mode == .camera { bookmarks }
        }
      }.padding(17)
    }
  }
  @ViewBuilder func piece(_ f: Piece) -> some View {
    HStack {
      TextField("名前", text: $draft).font(.system(size: 17, weight: .semibold)).textFieldStyle(
        .plain
      ).focused($naming)
        .onChange(of: f, initial: true) { _, v in if !naming { draft = v.name } }
        .onChange(of: naming) { _, on in if !on { editName() } }
        .onSubmit { naming = false }
      IconButton("xmark", "選択解除") { e.selected = nil }
    }
    VStack(alignment: .leading, spacing: 9) {
      HStack {
        Text("サイズ").font(.headline)
        Spacer()
        Text("cm").font(.caption).foregroundStyle(.secondary)
      }
      HStack(spacing: 7) {
        field("幅", \.w)
        field("奥行", \.d)
        field("高さ", \.h, 300)
      }
    }
    HStack {
      Text("回転")
      Spacer()
      IconButton("rotate.left", "左回転") { e.change { $0.rotate(by: -90) } }
      Text(f.rot.display + "°").monospacedDigit().frame(width: 38)
      IconButton("rotate.right", "右回転") { e.change { $0.rotate(by: 90) } }
    }
    HStack(spacing: 7) {
      ForEach(Piece.palette, id: \.self) { color in
        Button {
          e.change { $0.color = color }
        } label: {
          Circle().fill(Color(nsColor: NSColor(color))).frame(width: 19, height: 19)
            .overlay(Circle().stroke(.black.opacity(0.08)))
            .overlay(
              Circle().stroke(color == f.color ? Color.accentColor : .clear, lineWidth: 1.5)
                .padding(-2))
        }.buttonStyle(.plain).accessibilityLabel(color)
      }
      ColorPicker(
        "色",
        selection: Binding(
          get: { Color(nsColor: NSColor(f.color)) },
          set: { color in e.change { $0.color = NSColor(color).hex } }), supportsOpacity: false
      ).labelsHidden().controlSize(.small)
    }
    HStack(spacing: 9) {
      Button {
        e.add(f, copy: true)
      } label: {
        Label("複製", systemImage: "square.on.square").frame(maxWidth: .infinity)
      }
      Button(role: .destructive) {
        e.remove()
      } label: {
        Label("削除", systemImage: "trash").frame(maxWidth: .infinity)
      }
    }.controlSize(.large)
    Divider()
    let m = e.plan.measure(f, in: e.doc.house)
    HStack {
      Text("周囲の空き").font(.headline)
      Spacer()
      Text("cm").font(.caption).foregroundStyle(.secondary)
    }
    if !m.clear {
      Label(
        (m.issues + m.warnings).joined(separator: "、"), systemImage: "exclamationmark.triangle.fill"
      ).foregroundStyle(.orange)
    }
    HStack(spacing: 0) {
      ForEach(m.gaps.indices, id: \.self) { i in
        VStack(spacing: 5) {
          Text(e.points[i]).foregroundStyle(.secondary).font(.caption)
          Text(m.issues.isEmpty ? m.gaps[i].display : "—").monospacedDigit()
        }.frame(maxWidth: .infinity)
      }
    }.padding(.vertical, 8).background(
      .quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
    if let name = m.nearest, let value = m.distance {
      HStack {
        Text("最寄り").foregroundStyle(.secondary)
        Spacer()
        Text(name).lineLimit(1)
        Text(value.display).monospacedDigit()
      }.font(.callout)
    }
  }
  @ViewBuilder var camera: some View {
    Text("視点").font(.system(size: 17, weight: .semibold))
    slider("向き", \.angle, 0...360, "°")
    slider("目線", \.eye, 30...220, " cm")
    slider("傾き", \.tilt, -65...65, "°")
    slider("水平画角", \.fov, 35...110, "°")
    HStack {
      NumberBox(title: "X (cm)", value: e.inspectorCamera.x, range: 0...e.doc.house.width) { x in
        e.edit { $0.plan.camera.x = x }
      }
      NumberBox(title: "Y (cm)", value: e.inspectorCamera.y, range: 0...e.doc.house.depth) { y in
        e.edit { $0.plan.camera.y = y }
      }
    }
  }
  @ViewBuilder var bookmarks: some View {
    HStack {
      Text("登録した視点").font(.headline)
      Spacer()
      IconButton("plus", "視点を登録") { e.prompt = .bookmark }
    }
    VStack(spacing: 7) {
      ForEach(Array(e.plan.views.enumerated()), id: \.offset) { i, c in
        HStack {
          Button {
            e.setPoint(c)
          } label: {
            Label(c.name ?? "視点", systemImage: "video").lineLimit(1).frame(
              maxWidth: .infinity, alignment: .leading
            )
            .foregroundStyle(e.inspectorCamera.matches(c) ? Color.accentColor : Color.primary)
          }.buttonStyle(.plain)
          IconButton("minus.circle", "視点を削除") { e.edit { $0.plan.views.remove(at: i) } }
        }
      }
    }
  }
}

struct Sheet: View {
  @ObservedObject var e: Editor
  let kind: Prompt
  @State var name = ""
  @State var left = ""
  @State var right = ""
  @State var copied = false
  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      HStack {
        Text(kind.rawValue).font(.headline)
        Spacer()
        if kind != .conflict {
          IconButton("xmark", "閉じる") { e.prompt = nil }.keyboardShortcut(.cancelAction)
        }
      }
      switch kind {
      case .compare:
        HStack(spacing: 18) {
          column($left)
          Divider()
          column($right)
        }.frame(height: 407)
      case .info:
        ForEach(e.doc.house.notes, id: \.self) { s in
          Text(s).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
      case .shot:
        if let url = e.shot, let image = NSImage(contentsOf: url) {
          Image(nsImage: image).resizable().scaledToFit().frame(maxHeight: 340).clipShape(
            RoundedRectangle(cornerRadius: 10))
          HStack {
            Button("Finder", systemImage: "folder") {
              NSWorkspace.shared.activateFileViewerSelecting([url])
            }
            Spacer()
            Button(copied ? "コピー済み" : "依頼文をコピー", systemImage: copied ? "checkmark" : "doc.on.doc") {
              NSPasteboard.general.clearContents()
              NSPasteboard.general.setString(e.request, forType: .string)
              copied = true
            }.buttonStyle(.borderedProminent)
          }
        }
      case .reset, .delete:
        HStack {
          Text(e.plan.name)
          Spacer()
          Button("キャンセル") { e.prompt = nil }
          Button(kind == .delete ? "削除" : "戻す", role: .destructive) { e.accept(kind) }
        }
      case .conflict:
        HStack {
          Button("最新を開く") { e.resolve(copy: false) }
          Spacer()
          Button("別案に保存") { e.resolve(copy: true) }.buttonStyle(.borderedProminent)
        }
      default:
        TextField("名前", text: $name).textFieldStyle(.roundedBorder)
        HStack {
          Spacer()
          Button("保存") { e.accept(kind, name.trimmingCharacters(in: .whitespacesAndNewlines)) }
            .keyboardShortcut(.defaultAction).disabled(
              name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
      }
    }.padding(22).frame(width: kind == .compare ? 947 : kind == .shot ? 550 : 391)
      .interactiveDismissDisabled(kind == .conflict)
      .onAppear {
        name =
          kind == .rename
          ? e.plan.name : kind == .bookmark ? "視点 \(e.plan.views.count+1)" : e.plan.name + " のコピー"
        left = e.plan.id
        right = e.doc.plans.first { $0.id != left }?.id ?? left
      }
  }
  func column(_ id: Binding<String>) -> some View {
    VStack(spacing: 14) {
      Picker("案", selection: id) { ForEach(e.doc.plans) { p in Text(p.name).tag(p.id) } }
        .labelsHidden()
      if let p = e.doc.plans.first(where: { $0.id == id.wrappedValue }) {
        FloorView(editor: e, comparison: p).background(Color(nsColor: NSColor("#F6F6F3")))
          .clipShape(RoundedRectangle(cornerRadius: 9))
        HStack {
          Text("家具 \(p.items.count)").foregroundStyle(.secondary)
          Spacer()
          Button("開く") {
            e.select(p.id)
            e.prompt = nil
          }
        }
      }
    }.frame(maxWidth: .infinity)
  }
}
