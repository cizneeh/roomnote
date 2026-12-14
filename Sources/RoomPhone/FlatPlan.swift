#if os(iOS)
  import RoomCore
  import RoomScene
  import SwiftUI

  struct FlatPlan: UIViewRepresentable {
    @ObservedObject var model: PhoneModel
    func makeUIView(context: Context) -> TouchMap { TouchMap(model) }
    func updateUIView(_ v: TouchMap, context: Context) { v.setNeedsDisplay() }
    static func dismantleUIView(_ v: TouchMap, coordinator: ()) { v.model.end() }
  }

  final class TouchMap: UIView {
    let model: PhoneModel
    var zoom = 1.0
    var delta = CGSize.zero
    var origin = CGSize.zero
    var scale = 1.0
    var held: Piece?
    var projection: MapTransform {
      MapTransform(bounds.size, model.doc.house, zoom, delta, 14)
    }
    init(_ model: PhoneModel) {
      self.model = model
      super.init(frame: .zero)
      isOpaque = false
      contentMode = .redraw
      let tap = UITapGestureRecognizer(target: self, action: #selector(selectPiece))
      let double = UITapGestureRecognizer(target: self, action: #selector(fit))
      double.numberOfTapsRequired = 2
      tap.require(toFail: double)
      let pan = UIPanGestureRecognizer(target: self, action: #selector(dragPiece))
      pan.maximumNumberOfTouches = 1
      let pinch = UIPinchGestureRecognizer(target: self, action: #selector(magnify))
      for g in [tap, double, pan, pinch] { addGestureRecognizer(g) }
      isAccessibilityElement = true
      accessibilityLabel = "平面図"
    }
    required init?(coder: NSCoder) { nil }
    override func draw(_ rect: CGRect) {
      guard let ctx = UIGraphicsGetCurrentContext() else { return }
      let ink = Ink(ctx)
      ctx.setFillColor(UIColor(white: 0.8, alpha: 0.65).cgColor)
      for x in stride(from: 10.0, to: bounds.width, by: 19) {
        for y in stride(from: 10.0, to: bounds.height, by: 19) {
          ctx.fillEllipse(in: CGRect(x: x, y: y, width: 1.3, height: 1.3))
        }
      }
      let t = projection
      ink.plot(model.doc.house, model.plan, t, focus: model.selection, gaps: zoom > 1.5)
      let w = t.scale * (zoom > 2 ? 50 : 100)
      let y = bounds.height - 18
      ink.line(20, y, 20 + w, y, "#526761", 1.4)
      for x in [20, 20 + w] { ink.line(x, y - 5, x, y, "#526761", 1.4) }
      ink.text(zoom > 2 ? "50 cm" : "1 m", 20 + w / 2, y - 12, 11, "#526761")
    }
    func hit(_ point: CGPoint) -> Piece? {
      let t = projection
      let p = t.map(point)
      let items = model.plan.items
      if let current = model.current, current.rect.contains(p) { return current }
      if let exact = items.last(where: { $0.rect.contains(p) }) { return exact }
      let pad = 9 / t.scale
      return items.filter { $0.rect.insetBy(dx: -pad, dy: -pad).contains(p) }.min {
        hypot($0.x - p.x, $0.y - p.y) < hypot($1.x - p.x, $1.y - p.y)
      }
    }
    @objc func selectPiece(_ g: UITapGestureRecognizer) {
      model.selection = hit(g.location(in: self))?.id
    }
    @objc func fit(_ g: UITapGestureRecognizer) {
      if zoom > 1 {
        zoom = 1
        delta = .zero
      } else {
        origin = .zero
        let p = g.location(in: self)
        zoom = 2.1
        center(p, ratio: zoom)
      }
      setNeedsDisplay()
    }
    func center(_ p: CGPoint, ratio: Double) {
      delta = CGSize(
        width: (p.x - bounds.midX) * (1 - ratio) + origin.width * ratio,
        height: (p.y - bounds.midY) * (1 - ratio) + origin.height * ratio)
      clamp()
    }
    func clamp() {
      let dx = bounds.width * zoom / 2
      let dy = bounds.height * zoom / 2
      delta.width = min(dx, max(-dx, delta.width))
      delta.height = min(dy, max(-dy, delta.height))
    }
    @objc func magnify(_ g: UIPinchGestureRecognizer) {
      if g.state == .began {
        origin = delta
        scale = zoom
      }
      zoom = (scale * g.scale).limited(1, 5)
      center(g.location(in: self), ratio: zoom / scale)
      if zoom == 1 { delta = .zero }
      setNeedsDisplay()
    }
    @objc func dragPiece(_ g: UIPanGestureRecognizer) {
      let v = g.translation(in: self)
      if g.state == .began {
        let p = g.location(in: self)
        held = hit(CGPoint(x: p.x - v.x, y: p.y - v.y))
        model.selection = held?.id
        origin = delta
      }
      if let f = held {
        model.move(f.x + v.x / projection.scale, f.y + v.y / projection.scale)
      } else {
        delta = CGSize(width: origin.width + v.x, height: origin.height + v.y)
        clamp()
      }
      setNeedsDisplay()
      if [.cancelled, .ended, .failed].contains(g.state) {
        model.end(cancel: g.state != .ended)
        held = nil
      }
    }
  }
#endif
