import RoomCore
import RoomScene
import SwiftUI

struct FloorView: NSViewRepresentable {
  @ObservedObject var editor: Editor
  var mini = false
  var comparison: Plan?
  func makeNSView(context: Context) -> MapView { MapView(frame: .zero) }
  func updateNSView(_ view: MapView, context: Context) {
    view.editor = editor
    view.mini = mini
    view.comparison = comparison
    if comparison == nil { editor.map = view }
    view.needsDisplay = true
  }
}

final class MapView: NSView {
  weak var editor: Editor?
  var mini = false
  var comparison: Plan?
  override var isFlipped: Bool { true }
  override var acceptsFirstResponder: Bool { true }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  var transform: MapTransform {
    guard let e = editor else { preconditionFailure() }
    let fixed = mini || comparison != nil
    return MapTransform(
      bounds.size, e.doc.house, fixed ? 1 : e.zoom, fixed ? .zero : e.pan,
      mini ? 5 : comparison == nil ? 22 : 10)
  }
  override func draw(_ dirtyRect: NSRect) {
    guard let e = editor else { return }
    let t = transform
    let active = comparison == nil && e.mode == .plan
    let ink = Ink()
    if !mini && comparison == nil {
      ink.r(0, 0, bounds.width, bounds.height, "#F4F5F2")
      let grid = 19.0
      ink.ctx?.setFillColor(NSColor("#D8DDD7").cgColor)
      for x in stride(from: 0.0, to: bounds.width, by: grid) {
        for y in stride(from: 0.0, to: bounds.height, by: grid) {
          ink.ctx?.fillEllipse(in: CGRect(x: x, y: y, width: 1.4, height: 1.4))
        }
      }
    }
    var plan = comparison ?? e.plan
    if comparison == nil, e.mode == .camera { plan.camera = e.camera }
    ink.plot(
      e.doc.house, plan, t, focus: active && e.tool == .select ? e.selected : nil,
      labels: !mini && e.labels, gaps: e.gaps, camera: comparison == nil && e.mode == .camera,
      ruler: active ? e.measuring : nil)
    if active && t.scale < 2.3 {
      let x = 22.0
      let y = bounds.height - 24
      let w = t.scale * 100
      ink.line(x, y, x + w, y, "#526761", 1.4)
      ink.line(x, y, x, y - 5, "#526761", 1.4)
      ink.line(x + w, y, x + w, y - 5, "#526761", 1.4)
      ink.text("1 m", x + w / 2, y - 12, 11, "#526761")
    }
  }
  enum Action {
    case move(Piece)
    case resize(Piece, Double, Double)
    case camera(RoomCore.Camera)
    case aim
    case pan(CGSize)
    case measure, none
  }
  var action = Action.none
  var origin = CGPoint.zero
  var down = CGPoint.zero
  var moved = false
  func drop(_ f: Piece) {
    guard let window, let e = editor, !mini, comparison == nil, e.mode == .plan else { return }
    let p = convert(window.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
    let q = transform.map(p)
    guard bounds.contains(p),
      CGRect(x: 0, y: 0, width: e.doc.house.width, height: e.doc.house.depth).contains(q)
    else { return }
    e.add(f, at: q)
  }
  override func mouseDown(with event: NSEvent) {
    guard comparison == nil else { return }
    window?.makeFirstResponder(self)
    startDrag(convert(event.locationInWindow, from: nil))
  }
  func startDrag(_ at: CGPoint) {
    guard let e = editor else { return }
    let t = transform
    down = at
    origin = t.map(down)
    moved = false
    let q = origin
    let h = e.doc.house
    if e.mode == .camera {
      var c = e.camera
      let tip = t.tip(c, h)
      e.begin()
      if hypot(q.x - tip.x, q.y - tip.y) * t.scale < 14 {
        action = .aim
        return
      }
      if hypot(q.x - c.x, q.y - c.y) * t.scale > 14 {
        c.move(x: q.x.rounded(), y: q.y.rounded(), in: h)
        e.setPoint(c, continuous: true)
      }
      action = .camera(c)
    } else if e.tool == .ruler {
      action = .measure
      e.measuring = (q, q)
    } else if e.tool == .pan {
      action = .pan(e.pan)
    } else {
      if let f = e.current {
        let b = f.rect.insetBy(dx: -3 / t.scale, dy: -3 / t.scale)
        for x in [-1.0, 1.0] {
          for y in [-1.0, 1.0] {
            if hypot(q.x - b.midX - x * b.width / 2, q.y - b.midY - y * b.height / 2) * t.scale < 8
            {
              e.begin()
              action = .resize(f, x, y)
              return
            }
          }
        }
      }
      if let f =
        (e.plan.items.reversed().first(where: { $0.rect.contains(q) && $0.id == e.selected })
          ?? e.plan.items.last(where: { $0.rect.contains(q) }))
      {
        e.selected = f.id
        e.begin()
        action = .move(f)
      } else {
        action = .pan(e.pan)
      }
    }
  }
  override func mouseDragged(with event: NSEvent) {
    drag(
      to: convert(event.locationInWindow, from: nil), precise: event.modifierFlags.contains(.option)
    )
  }
  func drag(to loc: CGPoint, precise: Bool = false) {
    guard let e = editor else { return }
    let t = transform
    let h = e.doc.house
    let p = t.map(loc)
    if !moved && hypot(loc.x - down.x, loc.y - down.y) < 2 { return }
    moved = true
    let g = e.snap && !precise ? 5.0 : 1.0
    let dx = ((p.x - origin.x) / g).rounded() * g
    let dy = ((p.y - origin.y) / g).rounded() * g
    switch action {
    case .move(var f):
      f.move(x: f.x + dx, y: f.y + dy, in: h)
      if let i = e.plan.items.firstIndex(where: { $0.id == f.id }) { e.doc.plan.items[i] = f }
    case .resize(var f, let a, let b):
      let original = f.rect
      let width = (original.width + dx * a).limited(5, 600)
      let depth = (original.height + dy * b).limited(5, 600)
      f.w = f.side ? depth : width
      f.d = f.side ? width : depth
      f.move(
        x: f.x + (width - original.width) * a / 2, y: f.y + (depth - original.height) * b / 2, in: h
      )
      if let i = e.plan.items.firstIndex(where: { $0.id == f.id }) { e.doc.plan.items[i] = f }
    case .pan(let initial):
      e.pan = CGSize(width: initial.width + loc.x - down.x, height: initial.height + loc.y - down.y)
    case .measure: e.measuring = (origin, p)
    case .camera(var c):
      c.move(x: (c.x + p.x - origin.x).rounded(), y: (c.y + p.y - origin.y).rounded(), in: h)
      e.setPoint(c, continuous: true)
    case .aim:
      var c = e.camera
      c.angle = (atan2(p.x - c.x, c.y - p.y) * 180 / Double.pi).rounded().wrapped
      e.setPoint(c, continuous: true)
    case .none: break
    }
  }
  override func mouseUp(with event: NSEvent) { finishDrag() }
  func finishDrag() {
    guard let e = editor else { return }
    if !moved, case .pan = action, e.tool == .select { e.selected = nil }
    if !moved, case .measure = action { e.measuring = nil }
    action = .none
    e.end()
  }
  func zoom(_ factor: Double, at point: CGPoint) {
    guard let e = editor, !mini, comparison == nil else { return }
    let q = transform.map(point)
    e.zoomBy(factor)
    let after = transform.screen(q)
    e.pan = CGSize(width: e.pan.width + point.x - after.x, height: e.pan.height + point.y - after.y)
  }
  override func scrollWheel(with event: NSEvent) {
    guard let e = editor, !mini, comparison == nil else { return }
    if event.hasPreciseScrollingDeltas && !event.modifierFlags.contains(.command) {
      e.pan = CGSize(
        width: e.pan.width + event.scrollingDeltaX, height: e.pan.height + event.scrollingDeltaY)
    } else {
      zoom(
        exp(event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 0.008 : 0.08)),
        at: convert(event.locationInWindow, from: nil))
    }
  }
  override func magnify(with event: NSEvent) {
    zoom(1 + event.magnification, at: convert(event.locationInWindow, from: nil))
  }
}
