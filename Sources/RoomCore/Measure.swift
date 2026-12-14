import CoreGraphics
import Foundation

package struct Measurement: Codable {
  package var gaps: [Double]
  package var nearest: String?
  package var distance: Double?
  package var issues: [String] = []
  package var warnings: [String] = []
  package var clear: Bool { issues.isEmpty && warnings.isEmpty }
}

extension Plan {
  package func measure(_ f: Piece, in h: House) -> Measurement {
    let a = f.rect
    var m = Measurement(gaps: [a.minX, a.minY, h.width - a.maxX, h.depth - a.maxY])
    if m.gaps.contains(where: { $0 < 0 }) { m.issues.append("外周") }
    func distance(_ r: CGRect) -> Double {
      hypot(max(0, a.minX - r.maxX, r.minX - a.maxX), max(0, a.minY - r.maxY, r.minY - a.maxY))
    }
    func check(_ r: CGRect, _ name: String) {
      let y = a.minY < r.maxY && a.maxY > r.minY
      let x = a.minX < r.maxX && a.maxX > r.minX
      if x && y {
        if !m.issues.contains(name) { m.issues.append(name) }
        return
      }
      if y {
        if r.maxX <= a.minX { m.gaps[0] = min(m.gaps[0], a.minX - r.maxX) }
        if r.minX >= a.maxX { m.gaps[2] = min(m.gaps[2], r.minX - a.maxX) }
      }
      if x {
        if r.maxY <= a.minY { m.gaps[1] = min(m.gaps[1], a.minY - r.maxY) }
        if r.minY >= a.maxY { m.gaps[3] = min(m.gaps[3], r.minY - a.maxY) }
      }
    }
    for b in h.walls {
      var r = b.rect
      if b.kind == "clear" {
        if !a.intersection(r).isEmpty { m.warnings.append("梁") }
        continue
      }
      if b.kind == "slider" && open { r.size.width = (b.w / 3).rounded() }
      check(r, ["wall": "壁・柱", "window": "窓", "slider": "3枚扉", "closet": "収納"][b.kind] ?? "設備")
    }
    for door in h.doors {
      let x = door[0]
      let y = door[1]
      let r = door[2]
      let theta = (door[3] + door[4] / 2).radians
      let quadrant = CGRect(
        x: cos(theta) < 0 ? x - r : x, y: sin(theta) < 0 ? y - r : y, width: r, height: r)
      if !a.intersection(quadrant).isEmpty && distance(CGRect(x: x, y: y, width: 0, height: 0)) < r
      {
        m.warnings.append("扉の可動域")
      }
    }
    for other in items where other.id != f.id {
      let d = distance(other.rect)
      check(other.rect, other.name)
      if d < (m.distance ?? .infinity) {
        m.distance = d
        m.nearest = other.name
      }
    }
    return m
  }
  package func suggested(_ f: Piece, in h: House) -> Piece {
    var test = f
    for radius in stride(from: 0.0, through: min(1600, max(h.width, h.depth)), by: 10) {
      for n in stride(from: -radius, through: radius, by: 10) {
        for (dx, dy) in [(n, -radius), (n, radius), (-radius, n), (radius, n)] {
          test.x = f.x + dx
          test.y = f.y + dy
          if CGRect(x: 0, y: 0, width: h.width, height: h.depth).contains(test.rect),
            measure(test, in: h).clear
          {
            return test
          }
        }
      }
    }
    return f
  }
}
