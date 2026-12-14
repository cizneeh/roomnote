import RealityKit
import RoomCore

#if os(iOS)
  import UIKit
#else
  import AppKit
#endif

package typealias Vec = SIMD3<Float>
package func xyz(_ x: Double, _ y: Double, _ z: Double) -> Vec {
  Vec(Float(x / 100), Float(z / 100), Float(y / 100))
}
package func yaw(_ angle: Double) -> simd_quatf {
  simd_quatf(angle: Float(-angle.radians), axis: [0, 1, 0])
}

@MainActor package final class Builder {
  package init() {}
  package let root = Entity()
  let wood = "#C79B70", paper = "#F9F6EE", dark = "#292E31", metal = "#798182"
  let cube = MeshResource.generateBox(size: 1)
  let sphere = MeshResource.generateSphere(radius: 0.5)
  let cylinder = MeshResource.generateCylinder(height: 1, radius: 0.5)
  var materials: [String: SimpleMaterial] = [:]
  func model(
    _ mesh: MeshResource, _ col: String, _ x: Double, _ y: Double, _ z: Double, _ size: Vec,
    _ angle: Double = 0
  ) {
    if materials[col] == nil {
      materials[col] = SimpleMaterial(color: NSColor(col), roughness: 0.84, isMetallic: false)
    }
    let m = ModelEntity(mesh: mesh, materials: [materials[col]!])
    m.position = xyz(x, y, z)
    m.scale = size
    m.orientation = yaw(angle)
    root.addChild(m)
  }
  package func box(
    _ x: Double, _ y: Double, _ z: Double, _ w: Double, _ d: Double, _ h: Double, _ col: String,
    _ round: Double = 0, _ angle: Double = 0
  ) {
    guard min(w, d, h) > 0 else { return }
    let size = xyz(w, d, h)
    if round > 0 {
      let mesh = MeshResource.generateBox(
        size: size, cornerRadius: Float(min(round, min(w, d, h) * 0.45) / 100))
      model(mesh, col, x, y, z + h / 2, [1, 1, 1], angle)
    } else {
      model(cube, col, x, y, z + h / 2, size, angle)
    }
  }
  func ball(
    _ x: Double, _ y: Double, _ z: Double, _ w: Double, _ d: Double, _ h: Double, _ col: String,
    _ angle: Double = 0
  ) {
    model(sphere, col, x, y, z, xyz(w, d, h), angle)
  }
  func pole(_ x: Double, _ y: Double, _ z: Double, _ w: Double, _ h: Double, _ col: String) {
    model(cylinder, col, x, y, z + h / 2, xyz(w, w, h))
  }
  package func interior(_ h: House, _ open: Bool, _ cut: Bool) {
    let height = cut ? 54.0 : 270.0
    box(h.width / 2, h.depth / 2, -6, h.width, h.depth, 6, "#C9AC8D")
    let tones = ["#E4C5A0", "#E8CDAC", "#E5C4A1", "#E8CBA6"]
    for (i, y) in stride(from: 0.0, to: h.depth, by: 19).enumerated() {
      let d = min(19, h.depth - y)
      for (j, x) in stride(from: -Double(i % 4) * 36, to: h.width, by: 144).enumerated() {
        let left = max(0, x)
        let w = min(x + 144, h.width) - left
        box(left + w / 2, y + d / 2, 0, w - 0.38, d - 0.29, 0.24, tones[(i * 3 + j) % 4])
      }
    }
    for floor in h.floors {
      let x = floor.x + floor.w / 2
      let y = floor.y + floor.d / 2
      if floor.kind == "tile" { box(x, y, 0.27, floor.w, floor.d, 0.21, "#DEDCD7") }
      if !cut && floor.kind != "tile" { box(x, y, floor.h ?? 250, floor.w, floor.d, 2, paper) }
    }
    for b in h.walls {
      let w = b.w
      let d = b.d
      let x = b.x + w / 2
      let y = b.y + d / 2
      let z = min(b.h ?? height, height)
      switch b.kind {
      case "clear": continue
      case "wall":
        box(x, y, 0, w, d, height, paper)
        box(x, y, 0, w + 1.3, d + 1.3, 8, "#CEC5B8")
        if cut { box(x, y, height, w, d, 2, "#56605D") }
      case "window":
        box(x, y, 0, w, d, z, paper)
        if !cut {
          box(x, y, 210, w, d, 65, paper)
          let glass = ModelEntity(mesh: cube, materials: [UnlitMaterial(color: NSColor("#E0F3FC"))])
          glass.position = xyz(x, y, (210 + z) / 2)
          glass.scale = xyz(2, d, 210 - z)
          root.addChild(glass)
          for v in [-1.0, 0, 1] { box(x, y + v * (d - 4) / 2, z, 9, 4, 210 - z, "#B4B4AD") }
          box(x, y, z, w + 6, d, 4, paper)
          for v in [-1.0, 1.0] {
            for j in 0..<5 {
              pole(
                x + (x > h.width / 2 ? -1 : 1) * w * 0.68, y + v * (d * 0.47 - Double(j) * 4),
                z + 4, 5.9, 211 - z, j % 2 == 0 ? "#E8E0D4" : "#D9D1C5")
            }
          }
        }
      case "slider":
        for j in 0..<3 {
          let u = Double(j)
          box(
            b.x + w / 6 + (open ? 0 : w / 3 * u), b.y + 3 + u * 5, 0, w / 3 - 1, 4,
            min(206, height), "#D6C5AE")
        }
        if !cut { box(x, y, 206, w, d, 64, paper) }
        box(x, y, 0.5, w, d, 1, "#B7A891")
      case "closet":
        box(x, y, 0, w, d, z - 1, "#BAAB98")
        for j in [-1.0, 0, 1] { box(x, y + j * d / 3, 0, w + 1, d / 3 - 1, z, "#EFE6D7") }
      case "kitchen":
        box(x, y, 0, w, d, b.h ?? 92, wood)
        let top = b.h ?? 92
        box(x, y, top, w + 3, d, 5, paper)
        box(x, y - d * 0.3, top + 5, 45, 54, 1, metal)
        box(x, y + d * 0.3, top + 5, 50, 56, 1, dark)
        box(x + w * 0.47, y, 0, 5, d, top + 20, paper)
        box(x + w * 0.45, y, top + 20, 14, d, 3, wood)
        box(x + 23, y - d * 0.3, top + 5, 4, 4, 28, metal)
        box(x + 17, y - d * 0.3, top + 29, 15, 4, 4, metal)
      case "sink", "bath", "wc":
        box(x, y, 0, w, d, z, paper, 4)
        box(x, y, z, w * 0.78, d * 0.8, 1, "#BFCFD1", 1)
      default: box(x, y, 0, w, d, z, "#C8CCCB", 3)
      }
    }
    if !cut {
      for door in h.doors {
        let a = door[3].radians
        let dx = door[2] * cos(a)
        let dy = door[2] * sin(a)
        box(door[0] + dx / 2, door[1] + dy / 2, 204, max(9, abs(dx)), max(9, abs(dy)), 66, paper)
      }
    }
  }

  package func item(_ f: Piece) {
    let w = f.w
    let d = f.d
    let h = f.h
    let col = f.color
    let light = NSColor(col).blended(withFraction: 0.21, of: .white)?.hex ?? col
    let shade = NSColor(col).blended(withFraction: 0.20, of: .black)?.hex ?? col
    let signs = [-1.0, 1.0]
    func legs(_ height: Double, _ color: String) {
      for u in signs {
        for v in signs { box(u * w * 0.42, v * d * 0.39, 0, 4, 4, height, color, 0.6) }
      }
    }
    func speaker(_ x: Double, _ y: Double, _ z: Double) {
      box(x, y, z, 20, 22, 5, "#575757", 1)
      box(x, y, z + 5, 18, 22, 29, "#252729", 1.5)
      for (e, r) in [(15.0, 13.0), (28.0, 5.0)] {
        ball(x, y + 10, z + e, r, 4, r, "#101415")
        ball(x, y + 12, z + e, r * 0.74, 2, r * 0.74, "#55585A")
        ball(x, y + 12.8, z + e, r * 0.3, 1, r * 0.3, dark)
      }
    }
    switch f.kind {
    case "desk", "music", "plain", "table", "dining":
      legs(h - 4, f.kind == "table" ? shade : dark)
      box(0, 0, h - 4, w, d, 4, col, 1.5)
      if f.kind == "desk" || f.kind == "music" {
        let music = f.kind == "music"
        let s = w * 0.43
        for x in (music ? [0] : [-w * 0.23, w * 0.23]) {
          let y = -d * 0.29
          box(x, y, h, s * 0.37, 15, 1.6, dark, 0.8)
          box(x, y, h + 1, 5, 4, 21, dark)
          box(x, y, h + 11, s, 3, s * 0.59, dark, 1)
          box(x, y + 1.6, h + 12, s - 2, 0.5, s * 0.59 - 2, music ? "#303E50" : "#506D81")
          if music {
            for j in 0..<8 {
              let color = ["#4DACA0", "#88A5E0", "#DE996E"][j % 3]
              let z = h + 15 + Double(j) * 3.4
              box(x - s * 0.36, y + 2, z, s * 0.16, 0.5, 2.6, color)
              box(x + s * 0.04, y + 2, z, s * (0.22 + Double(j % 4) * 0.08), 0.5, 2.6, color)
              box(x + s * 0.34, y + 2, z, s * 0.13, 0.5, 2.6, color)
            }
          }
        }
        if music {
          for side in signs { speaker(w * 0.4 * side, -d * 0.28, h) }
          box(-w * 0.32, d * 0.16, h, 22, 14, 5, "#9D493A", 1)
          box(-w * 0.32, d * 0.16 + 7, h + 0.5, 20, 1, 4, dark)
        }
        box(0, d * 0.26, h, 42, 15, 1.8, paper, 0.8)
        for j in 0..<4 { box(0, d * 0.26 - 5 + Double(j) * 3, h + 1.8, 38, 2, 0.4, "#D1D1CD") }
        ball(32, d * 0.26, h + 1.5, 8, 12, 4, paper)
      }
    case "piano":
      for side in signs { box(side * (w / 2 - 4), 0, 0, 4, d * 0.94, h - 10, col, 1) }
      box(0, -d * 0.33, 10, w - 7, 4, 21, shade)
      box(0, 0, h - 13, w, d, 9, col, 1)
      box(0, -d * 0.32, h - 5, w, d * 0.36, 5, col, 1)
      let key = (w - 6) / 52
      for j in 0..<52 {
        let x = -w / 2 + 3 + (Double(j) + 0.5) * key
        box(x, d * 0.15, h - 5, key * 0.96, d * 0.62, 3, paper)
        if [0, 2, 3, 5, 6].contains(j % 7) && j < 51 {
          box(x + key / 2, d * 0.03, h - 2, key * 0.57, d * 0.34, 1.6, "#161716")
        }
      }
      for j in [-1.0, 0, 1] { box(j * 7, 0, 2, 4, 15, 2, "#B39A61") }
    case "guitars":
      box(0, 0, 1, w, d, 5, dark, 2)
      for j in signs { box((w / 2 - 2) * j, -d * 0.36, 0, 3, 3, h * 0.72, dark) }
      box(0, -d * 0.36, h * 0.68, w, 4, 3, dark)
      for j in 0..<3 {
        let x = Double(j - 1) * w * 0.31
        let color = [col, dark, "#E9D5A2"][j]
        ball(x, 0, h * 0.22, w * 0.305, d * 0.72, h * 0.34, color, 24)
        ball(x, -2, h * 0.36, w * 0.26, d * 0.56, h * 0.25, color, 24)
        box(x, 0, h * 0.29, 5, 6, h * 0.62, "#815434", 0.8)
        box(x, 3, h * 0.35, 4, 0.8, h * 0.54, "#483527")
        for k in 0..<12 { box(x, 3.6, h * (0.45 + Double(k) * 0.03), 4.2, 0.4, 0.36, "#D1C49A") }
        box(x, 0, h * 0.87, 6, 6, h * 0.13, wood, 1)
        for k in 0..<3 { box(x, 0, h * (0.9 + Double(k) * 0.04), 10, 2, 1, metal) }
      }
    case "sofa":
      legs(14, wood)
      box(0, 0, 11, w, d, h * 0.24, shade, 4)
      let n = max(1, Int((w / 60).rounded()))
      let a = (w - 14) / Double(n)
      for j in 0..<n {
        let x = (Double(j) + 0.5) * a - (w - 14) / 2
        box(x, d * 0.09, h * 0.34, a - 1, d * 0.8, h * 0.23, light, 5)
        box(x, -d * 0.37, h * 0.35, a - 0.5, d * 0.27, h * 0.65, col, 6)
      }
      for u in signs {
        box(u * (w / 2 - 4), 0, h * 0.34, 8, d, h * 0.31, col, 3)
        box(u * w * 0.35, -d * 0.12, h * 0.56, 31, 13, 29, "#EFDEBC", 6, 12 * u)
      }
    case "chair":
      pole(0, 0, 4, 6, h * 0.52, metal)
      for j in 0..<5 {
        let a = Double(j) * 72
        box(10 * cos(a.radians), 10 * sin(a.radians), 4, 23, 3, 3, dark, 1, a)
        ball(21 * cos(a.radians), 21 * sin(a.radians), 3, 6, 6, 6, dark)
      }
      box(0, 0, h * 0.43, w * 0.91, d * 0.88, h * 0.12, col, 5)
      box(0, d * 0.38, h * 0.5, w * 0.82, d * 0.21, h * 0.5, shade, 5)
      for side in signs {
        box(side * w * 0.45, 0, h * 0.47, 3, 4, h * 0.26, dark)
        box(side * w * 0.45, 0, h * 0.72, 5, d * 0.46, 3, dark, 1)
      }
    case "bed":
      box(0, 0, 0, w, d, h * 0.52, wood, 3)
      box(0, -d * 0.48, 0, w, 7, h * 1.5, wood, 3)
      box(0, 0, h * 0.49, w, d * 0.97, h * 0.38, paper, 5)
      box(0, d * 0.1, h * 0.78, w, d * 0.77, h * 0.22, light, 6)
      box(0, d * 0.26, h * 0.96, w + 1, d * 0.16, 5, col, 2)
      for x in signs { box(x * w * 0.24, -d * 0.35, h * 0.86, w * 0.45, 38, 11, paper, 5) }
    case "plant":
      pole(0, 0, 0, w * 0.58, h * 0.24, "#E6D8C6")
      pole(0, 0, h * 0.24, w * 0.52, 1, "#705B49")
      pole(0, 0, h * 0.24, 3, h * 0.67, "#786146")
      for j in 0..<18 {
        let a = Double(j) * 137.5
        ball(
          w * 0.21 * cos(a.radians), d * 0.21 * sin(a.radians), h * (0.45 + Double(j) * 0.029),
          w * 0.65, d * 0.33, h * 0.13, [col, light, shade][j % 3], a)
      }
    case "stool":
      legs(h - 5, wood)
      pole(0, 0, h - 5, w, 5, col)
    case "shelf":
      for j in 0...4 { box(0, 0, (h - 4) * Double(j) / 4, w, d, 4, col) }
      for u in signs { box(u * (w / 2 - 2), 0, 0, 4, d, h, col) }
      for j in 0..<3 {
        for k in 0..<6 {
          box(
            5 + Double(k) * 4 - w * 0.32, 0, 4 + Double(j) * (h - 4) / 4, 3.4, d * 0.72,
            h * 0.15 + Double(k % 3) * 2, [paper, "#8D9D98", shade][k % 3])
        }
      }
    default:
      box(0, 0, 0, w, d, h, col, 2)
      if f.kind == "tv" {
        box(0, 0, h, w * 0.42, 20, 6, dark)
        box(0, 0, h + 6, w * 0.9, 6, w * 0.51, dark, 2)
      }
      if f.kind == "chest" {
        for k in 0..<3 { box(0, d / 2, h * (0.18 + Double(k) * 0.32), w * 0.35, 2, 2, dark) }
      }
      if f.kind == "amp" || f.kind == "speaker" {
        box(0, d / 2, h * 0.06, w * 0.9, 1, h * 0.86, dark)
      }
    }
  }
}
