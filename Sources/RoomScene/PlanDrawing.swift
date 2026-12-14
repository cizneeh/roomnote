import RoomCore

#if os(iOS)
  import UIKit
#else
  import AppKit
#endif

package struct MapTransform {
  package let scale, ox, oy: Double
  package init(
    _ size: CGSize, _ h: House, _ zoom: Double = 1, _ delta: CGSize = .zero, _ margin: Double = 24
  ) {
    let extra = h.doors.contains { $0[0] <= 1 } ? 87.0 : 0
    scale = max(
      0.01,
      min((size.width - 2 * margin) / (h.width + extra), (size.height - 2 * margin) / h.depth)
        * zoom)
    ox = (size.width - (h.width - extra) * scale) / 2 + delta.width
    oy = (size.height - h.depth * scale) / 2 + delta.height
  }
  package func map(_ p: CGPoint) -> CGPoint {
    CGPoint(x: (p.x - ox) / scale, y: (p.y - oy) / scale)
  }
  package func screen(_ p: CGPoint) -> CGPoint { CGPoint(x: ox + p.x * scale, y: oy + p.y * scale) }
  package func tip(_ c: RoomCore.Camera, _ h: House) -> CGPoint {
    let x = sin(c.angle.radians)
    let y = -cos(c.angle.radians)
    let edge = min(
      x == 0 ? .infinity : (x < 0 ? -c.x : h.width - c.x) / x,
      y == 0 ? .infinity : (y < 0 ? -c.y : h.depth - c.y) / y)
    let len = max(30 / scale, min(125 / scale, max(44 / scale, 168), edge - 8 / scale))
    return CGPoint(x: c.x + len * x, y: c.y + len * y)
  }
}

extension Ink {
  func fixture(_ b: Block, open: Bool) {
    let w = b.w
    let d = b.d
    group(b.x, b.y) {
      switch b.kind {
      case "wall": r(0, 0, w, d, "#3D474A")
      case "window":
        r(0, 0, w, d, "#DDEEF1", 0, dark)
        for x in [5.0, w - 5] { line(x, 0, x, d, "#64939D", 1.5) }
        line(5, d / 2, w - 5, d / 2, "#64939D", 2)
      case "closet":
        r(0, 0, w, d, "#DEDCD4", 0, "#92948D")
        let n = max(1, Int((d / 60).rounded()))
        for i in 1..<n {
          let y = Double(i) * d / Double(n)
          line(0, y, w, y, "#BFBBB4")
        }
        line(3, 3, w - 3, d - 3, "#BCB9B0")
        line(3, d - 3, w - 3, 3, "#BCB9B0")
      case "slider":
        r(0, 0, w, d, "#EFEAE1", 0, stone)
        for j in 0...2 {
          let i = Double(j)
          r(open ? i : i * w / 3, 1 + i * d / 3, w / 3 - 1, d / 3 - 2, "#746553", 0, "#5E574D")
        }
      case "clear": break
      case "kitchen":
        r(0, 0, w, d, "#E3DFD6", 0, stone)
        r(4, 3, w - 8, d - 6, paper, 1, stone)
        r(9, 14, 49, 58, "#C5D3D2", 7, stone)
        r(13, 18, 41, 50, "#DFE9E9", 6, stone)
        dot(30, 46, 4, stone)
        line(59, 41, 39, 41, "#828D8D", 4)
        r(9, d - 72, 51, 60, "#747978", 2, dark)
        dot(23, d - 55, 11, dark, paper)
        dot(23, d - 28, 11, dark, paper)
        dot(47, d - 41, 9, dark, paper)
      case "bath", "sink":
        r(0, 0, w, d, "#EAE8DF", 2, stone)
        r(5, 5, w - 10, d - 10, paper, 9, stone)
        r(9, 10, w - 18, d - 22, "#DEEBED", 10, stone)
        dot(w / 2, d * 0.65, 3, "#A5B8B9")
      case "wc":
        r(0, 0, 14, d, paper, 2, stone)
        r(13, 3, w - 14, d - 6, paper, 15, stone)
        r(18, 8, w - 26, d - 16, "#DFEAE9", 11, stone)
      default:
        r(0, 0, w, d, "#D4D7D2", 2, stone)
        r(0, 0, w, 6, paper, 1, stone)
      }
    }
  }
  func floor(_ h: House, _ plan: Plan) {
    for b in h.floors {
      let tile = b.kind == "tile"
      let row = tile ? 30.0 : 17.0
      let step = tile ? 30.0 : 153.0
      var i = 0
      for y in stride(from: b.y, to: b.y + b.d, by: row) {
        let dh = min(row, b.y + b.d - y)
        let color = tile ? "#EDEEEB" : ["#F6EDDF", "#F5EBDB", "#F8F0E4", "#F5ECDD"][i % 4]
        r(b.x, y, b.w, dh + 0.1, color)
        let edge = tile ? "#DADDD9" : "#E8D9C6"
        line(b.x, y, b.x + b.w, y, edge, 0.8)
        let start = b.x + (tile ? 0 : Double(i % 4) * 39)
        for x in stride(from: start, to: b.x + b.w, by: step) { line(x, y, x, y + dh, edge, 0.8) }
        i += 1
      }
    }
    for b in h.walls { fixture(b, open: plan.open) }
    for door in h.doors {
      let x = door[0]
      let y = door[1]
      let l = door[2]
      let start = door[3]
      let total = door[4]
      var u = x + l * cos(start.radians)
      var v = y + l * sin(start.radians)
      for i in 1...32 {
        let a = (start + Double(i) * total / 32).radians
        let px = x + l * cos(a)
        let py = y + l * sin(a)
        line(u, v, px, py, "#958979", 1.3)
        u = px
        v = py
      }
      line(x, y, u, v, "#8A7E71", 2.8)
    }
  }
  func dimension(_ a: CGPoint, _ b: CGPoint, _ k: Double, _ s: String) {
    ctx?.setLineDash(phase: 0, lengths: [3 * k, 2 * k])
    line(a.x, a.y, b.x, b.y, green, 1.25 * k)
    ctx?.setLineDash(phase: 0, lengths: [])
    for v in [a, b] { dot(v.x, v.y, 2.4 * k, green) }
    let mx = (a.x + b.x) / 2
    let my = (a.y + b.y) / 2
    let w = (Double(s.count) * 7 + 13) * k
    r(mx - w / 2, my - k * 9.5, w, 19 * k, green, 4 * k)
    text(s, mx, my, 12 * k, paper)
  }
  package func plot(
    _ h: House, _ p: Plan, _ t: MapTransform, focus: String? = nil, labels: Bool = true,
    gaps: Bool = true, camera: Bool = false, ruler: (CGPoint, CGPoint)? = nil
  ) {
    let k = 1 / t.scale
    group(t.ox, t.oy, 0, t.scale, t.scale) {
      floor(h, p)
      if labels {
        for l in h.labels {
          if t.scale < 0.48 && l.sub == nil { continue }
          let title =
            (t.scale < 0.6 ? l.sub : nil)
            ?? [l.text, l.sub].compactMap { $0 }.joined(separator: " ")
          let size = min(20, 12 * k)
          let area = CGRect(
            x: l.x - size * Double(title.count) * 0.39, y: l.y - size / 2,
            width: size * Double(title.count) * 0.78, height: size)
          if !p.items.contains(where: { $0.rect.intersects(area) }) {
            text(title, l.x, l.y, size, l.sub == nil ? "#787A77" : "#645745")
          }
        }
      }
      let order = p.items.filter { $0.id != focus } + p.items.filter { $0.id == focus }
      for f in order {
        let a = f.rect
        let selected = f.id == focus
        let m = p.measure(f, in: h)
        let edge = m.issues.isEmpty ? (m.warnings.isEmpty ? green : "#BA7330") : "#D54D39"
        group(f.x, f.y, f.rot) {
          ctx?.saveGState()
          ctx?.setShadow(
            offset: CGSize(width: 0.4, height: -1.7), blur: 2.7,
            color: NSColor.black.withAlphaComponent(0.14).cgColor)
          if !["plant", "stool", "chair"].contains(f.kind) {
            r(-f.w / 2 + 1, -f.d / 2 + 1, f.w - 2, f.d - 2, f.color, 4)
          }
          ctx?.restoreGState()
          art(f)
        }
        if selected || !m.clear {
          let b = a.insetBy(dx: -3 * k, dy: -3 * k)
          r(b.minX, b.minY, b.width, b.height, "", 3 * k, edge, 1.9 * k)
          if selected {
            for x in [b.minX, b.maxX] {
              for y in [b.minY, b.maxY] { dot(x, y, 3.55 * k, paper, edge, 1.1 * k) }
            }
            if gaps && m.issues.isEmpty {
              for (i, v) in m.gaps.enumerated() where v > 49 * k {
                let dx = [-1.0, 0, 1, 0][i]
                let dy = [0.0, -1, 0, 1][i]
                let x = f.x + dx * a.width / 2
                let y = f.y + dy * a.height / 2
                dimension(CGPoint(x: x, y: y), CGPoint(x: x + dx * v, y: y + dy * v), k, v.display)
              }
            }
          }
        }
      }
      if let (a, b) = ruler { dimension(a, b, k, hypot(a.x - b.x, a.y - b.y).display + " cm") }
      if camera, let ctx {
        let c = p.camera
        let tip = t.tip(c, h)
        let len = hypot(tip.x - c.x, tip.y - c.y)
        group(c.x, c.y, c.angle) {
          let arc = CGMutablePath()
          arc.move(to: .zero)
          arc.addArc(
            center: .zero, radius: len, startAngle: (-90 - c.fov / 2).radians,
            endAngle: (-90 + c.fov / 2).radians, clockwise: false)
          arc.closeSubpath()
          ctx.saveGState()
          ctx.setAlpha(0.22)
          shape(arc, green, "", 0)
          ctx.restoreGState()
          line(0, 0, 0, -len, green, 1.6 * k)
          dot(0, -len, 8 * k, green, paper, 3 * k)
          dot(0, 0, 13 * k, green, paper, 1.5 * k)
          let tri = CGMutablePath()
          tri.addLines(between: [
            CGPoint(x: 0, y: -8 * k), CGPoint(x: 6 * k, y: 6 * k), CGPoint(x: 0, y: 3 * k),
            CGPoint(x: -6 * k, y: 6 * k),
          ])
          shape(tri, paper, "", 0)
        }
      }
    }
  }
  package static func vector(_ doc: Document, labels: Bool) -> Data {
    let ink = Ink(nil)
    let size = CGSize(width: doc.house.width + 165, height: doc.house.depth + 78)
    ink.plot(doc.house, doc.plan, MapTransform(size, doc.house, 1, .zero, 35), labels: labels)
    return Data(
      "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 \(size.width) \(size.height)\">\(ink.svg)</svg>"
        .utf8)
  }
}
