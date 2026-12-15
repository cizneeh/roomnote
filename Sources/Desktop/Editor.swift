import RoomCore
import SwiftUI
import UniformTypeIdentifiers

enum Mode: String, CaseIterable {
  case plan = "平面図"
  case orbit = "3D"
  case camera = "視点"
}
enum Tool { case select, pan, ruler }
enum Prompt: String, Identifiable {
  case rename = "案の名前"
  case copy = "案を複製"
  case bookmark = "視点を登録"
  case compare = "比較"
  case shot = "写真用の視点"
  case delete = "この案を削除しますか？"
  case reset = "初期配置に戻しますか？"
  case conflict = "別の編集があります"
  case info = "図面情報"
  var id: Self { self }
}

// Keep transient navigation out of the document and its app-wide change notifications.
@MainActor @Observable final class Navigation {
  @ObservationIgnored var orbitAngle = -14.0
  @ObservationIgnored var elevation = 52.0
  var orbitZoom = 1.0
  var inspectorCamera: RoomCore.Camera?
  @ObservationIgnored var camera: RoomCore.Camera?
  var pose: SIMD3<Float> { [Float(orbitAngle), Float(elevation), Float(orbitZoom)] }

  func endPreview() {
    camera = nil
    inspectorCamera = nil
  }
}

@MainActor final class Editor: ObservableObject {
  let store: Store
  let initial: RoomCore.Document
  @Published var doc: RoomCore.Document
  @Published var selected: String?
  @Published var mode: Mode = .plan
  @Published var tool: Tool = .select
  @Published var zoom = 1.0
  @Published var pan = CGSize.zero
  @Published var snap = true
  @Published var labels = true
  @Published var gaps = true
  @Published var measuring: (CGPoint, CGPoint)?
  @Published var bigMap = false
  let navigation = Navigation()
  private var inspectorUpdatePending = false
  var camera: RoomCore.Camera { navigation.camera ?? plan.camera }
  var inspectorCamera: RoomCore.Camera { navigation.inspectorCamera ?? plan.camera }
  @Published var prompt: Prompt?
  @Published var message: String?
  @Published var shot: URL?
  @Published var busy = false
  @Published var history = [RoomCore.Document]()
  @Published var future = [RoomCore.Document]()
  @Published var library = true
  @Published var inspector = true
  @Published var query = ""
  @Published var placed = false
  @Published var dragKind: Piece?
  @Published var ghostPoint = CGPoint.zero
  weak var viewport: Studio?
  weak var map: MapView?
  var gesture: RoomCore.Document?
  var stamp: Date?
  var plan: Plan { doc.plan }
  var current: Piece? { plan.items.first { $0.id == selected } }
  var conflicts: [Piece] { plan.items.filter { !plan.measure($0, in: doc.house).clear } }
  var points: [String] { ["左", "上", "右", "下"] }
  var scale: Double { mode == .orbit ? navigation.orbitZoom : zoom }
  var request: String {
    let id = shot?.deletingPathExtension().lastPathComponent ?? ""
    return "Roomnote の視点 \(id) を使って、家具配置とカメラを保った写真風の室内画像を作って。"
  }
  init(store: Store) throws {
    self.store = store
    let doc = try store.load()
    initial = try store.initial()
    self.doc = doc
    selected = doc.plan.items.first?.id
    stamp = modified()
  }
  func modified() -> Date? {
    try? store.db.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
  }
  func refresh() {
    guard gesture == nil, prompt == nil, !busy, dragKind == nil, modified() != stamp,
      !(NSApp.keyWindow?.firstResponder is NSTextView)
    else { return }
    do {
      let fresh = try store.load()
      if fresh != doc { adopt(fresh) }
      stamp = modified()
    } catch {
      message = error.localizedDescription
      stamp = modified()
    }
  }
  func adopt(_ new: RoomCore.Document) {
    history = []
    future = []
    let change = new.active != doc.active
    doc = new
    if change || current == nil { selected = plan.items.first?.id }
    if change { fit() }
  }
  func resolve(copy: Bool) {
    do {
      var fresh = try store.load()
      if copy {
        var extra = plan
        extra.id = UUID().uuidString
        extra.name = String(extra.name.prefix(90)) + " のコピー"
        fresh.plans.append(extra)
        fresh.active = extra.id
        fresh = try store.save(fresh)
      }
      adopt(fresh)
      stamp = modified()
      prompt = nil
    } catch { message = error.localizedDescription }
  }
  func begin() { if gesture == nil { gesture = doc } }
  func cancel() {
    if let old = gesture {
      navigation.endPreview()
      doc = old
      gesture = nil
      viewport?.position()
    }
  }
  func end() {
    guard let old = gesture else { return }
    gesture = nil
    if let camera = navigation.camera {
      navigation.endPreview()
      doc.plan.camera = camera
    }
    guard old != doc else { return }
    if persist(previous: old) {
      history.append(old)
      if history.count > 80 { history.removeFirst() }
      future = []
    }
  }
  private func persist(previous: RoomCore.Document) -> Bool {
    do {
      doc = try store.save(doc)
      stamp = modified()
      return true
    } catch is Stale { prompt = .conflict } catch {
      doc = previous
      message = error.localizedDescription
    }
    return false
  }
  func edit(_ fn: (inout RoomCore.Document) -> Void) {
    begin()
    var next = doc
    fn(&next)
    doc = next
    end()
  }
  func restore(redo: Bool = false) {
    guard gesture == nil, var next = (redo ? future : history).last else { return }
    let old = doc
    next.revision = old.revision
    doc = next
    if persist(previous: old) {
      if redo {
        future.removeLast()
        history.append(old)
      } else {
        history.removeLast()
        future.append(old)
      }
      if current == nil { selected = plan.items.first?.id }
    }
  }
  func change(_ fn: (inout Piece) -> Void) {
    guard let i = plan.items.firstIndex(where: { $0.id == selected }) else { return }
    edit { fn(&$0.plan.items[i]) }
  }
  func setPoint(_ c: RoomCore.Camera, continuous: Bool = false) {
    if continuous {
      guard c != camera else { return }
      begin()
      navigation.camera = c
      viewport?.position()
      if viewport?.source == nil {
        navigation.inspectorCamera = c
        map?.needsDisplay = true
      } else if !inspectorUpdatePending {
        // Sample the latest pose for the inspector without delaying the next frame.
        inspectorUpdatePending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0 / 30) { [weak self] in
          guard let self else { return }
          self.inspectorUpdatePending = false
          guard let preview = self.navigation.camera else { return }
          self.navigation.inspectorCamera = preview
          self.map?.needsDisplay = true
        }
      }
    } else {
      edit { $0.plan.camera = c }
    }
  }
  func focus(_ f: Piece) {
    if mode != .plan { switchMode(.plan) }
    selected = f.id
    tool = .select
    measuring = nil
    if zoom > 1.1 { fit() }
  }
  func add(_ f: Piece, at point: CGPoint? = nil, copy: Bool = false) {
    let h = doc.house
    let center = map?.transform.map(CGPoint(x: map?.bounds.midX ?? 0, y: map?.bounds.midY ?? 0))
    let fallback =
      copy ? CGPoint(x: f.x, y: f.y) : (center ?? CGPoint(x: h.width / 2, y: h.depth / 2))
    let x = Double((point ?? fallback).x)
    let y = Double((point ?? fallback).y)
    let grid = snap ? 5.0 : 1
    var p = f.placed((x / grid).rounded() * grid, (y / grid).rounded() * grid, f.rot)
    p.move(x: p.x, y: p.y, in: h)
    if point == nil { p = plan.suggested(p, in: h) }
    if mode != .plan { switchMode(.plan) }
    edit { $0.plan.items.append(p) }
    selected = p.id
    tool = .select
  }
  func remove() {
    guard let id = selected else { return }
    edit { $0.plan.items.removeAll { $0.id == id } }
    selected = nil
  }
  func select(_ id: String) {
    guard id != doc.active else { return }
    edit { $0.active = id }
    fit()
    selected = plan.items.first?.id
  }
  func fit() {
    zoom = 1
    pan = .zero
    navigation.orbitAngle = -14
    navigation.elevation = 52
    navigation.orbitZoom = 1
    measuring = nil
  }
  func zoomBy(_ n: Double) {
    if mode == .orbit {
      navigation.orbitZoom = (navigation.orbitZoom * n).limited(0.45, 4)
      viewport?.position()
    } else {
      zoom = (zoom * n).limited(0.5, 6)
    }
  }
  func switchMode(_ m: Mode) {
    mode = m
    tool = .select
    bigMap = false
    measuring = nil
    if m == .camera { inspector = true }
  }
  func accept(_ p: Prompt, _ name: String = "") {
    prompt = nil
    switch p {
    case .rename: edit { $0.plan.name = name }
    case .copy: edit { $0.duplicate(name) }
    case .bookmark:
      edit { d in
        var c = d.plan.camera
        c.name = name
        d.plan.views.append(c)
      }
    case .delete:
      guard doc.plans.count > 1 else { return }
      edit { d in
        d.plans.remove(at: d.index)
        d.active = d.plans[0].id
      }
      selected = plan.items.first?.id
    case .reset:
      if let first = initial.plans.first(where: { $0.id == doc.active }) {
        edit { $0.plan = first }
        selected = plan.items.first?.id
        fit()
      }
    default: break
    }
  }
  func export(_ type: UTType, _ data: Data) {
    let panel = NSSavePanel()
    panel.allowedContentTypes = [type]
    panel.nameFieldStringValue = plan.name + "." + (type.preferredFilenameExtension ?? "")
    if panel.runModal() == .OK, let url = panel.url {
      do { try data.write(to: url, options: .atomic) } catch {
        message = error.localizedDescription
      }
    }
  }
  func photo(exportOnly: Bool = false) {
    guard !busy else { return }
    if mode != .camera || bigMap { switchMode(.camera) }
    busy = true
    Task {
      defer { busy = false }
      do {
        try await Task.sleep(for: .milliseconds(420))
        guard let viewport, viewport.bounds.width > 1 else { throw RoomError("視点を表示できません") }
        let original = doc
        let data = try await viewport.jpeg()
        guard original == doc, mode == .camera, !bigMap else { throw RoomError("構図が変更されました") }
        if exportOnly {
          export(.jpeg, data)
        } else {
          shot = try store.capture(original, jpeg: data)
          prompt = .shot
        }
      } catch { message = error.localizedDescription }
    }
  }
  func key(_ event: NSEvent) -> Bool {
    guard event.type == .keyDown, prompt == nil, message == nil, NSApp.keyWindow?.isSheet == false,
      !(NSApp.keyWindow?.firstResponder is NSTextView)
    else { return false }
    let mod = event.modifierFlags
    let cmd = mod.contains(.command)
    let shift = mod.contains(.shift)
    let ch = event.charactersIgnoringModifiers?.lowercased()
    if event.keyCode == 53 {
      map?.action = .none
      viewport?.source = nil
      cancel()
      tool = .select
      measuring = nil
      selected = nil
      return true
    }
    guard gesture == nil else { return false }
    if cmd && ch == "z" {
      restore(redo: shift)
      return true
    }
    if cmd && ch == "d", let f = current, mode != .camera {
      add(f, copy: true)
      return true
    }
    guard !cmd, !mod.contains(.control) else { return false }
    if mode != .camera, current != nil {
      if event.keyCode == 51 || event.keyCode == 117 {
        remove()
        return true
      }
      if ch == "r" {
        change { $0.rotate(by: shift ? -90 : 90) }
        return true
      }
    }
    guard [123, 124, 125, 126].contains(event.keyCode) else { return false }
    let x: Double = event.keyCode == 123 ? -1 : event.keyCode == 124 ? 1 : 0
    let y: Double = event.keyCode == 126 ? -1 : event.keyCode == 125 ? 1 : 0
    let h = doc.house
    if mode == .camera {
      var c = plan.camera
      let a = c.angle.radians
      let step = shift ? 25.0 : 6.0
      c.move(
        x: c.x + step * (x * cos(a) - y * sin(a)), y: c.y + step * (x * sin(a) + y * cos(a)), in: h)
      setPoint(c)
    } else if current != nil {
      let step = shift ? 10.0 : 1.0
      change { $0.move(x: $0.x + x * step, y: $0.y + y * step, in: h) }
    } else {
      return false
    }
    return true
  }
}
