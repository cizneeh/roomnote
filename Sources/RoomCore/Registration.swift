import CryptoKit
import Foundation
import simd

package typealias Ground = SIMD2<Float>

extension House {
  package var registrationID: String {
    var shape = self
    shape.notes = []
    shape.labels = []
    let hash = SHA256.hash(data: (try? Store.json(shape)) ?? Data())
    return hash.map { String(format: "%02x", $0) }.joined()
  }

  package func room(at point: CGPoint) -> String? {
    let zones = floors.filter { $0.rect.contains(point) }.sorted { $0.w * $0.d < $1.w * $1.d }
    guard let zone = zones.first else { return nil }
    if floors.count > 1, zone.w == width, zone.d == depth { return "廊下" }
    let matches = labels.filter { zone.rect.contains(CGPoint(x: $0.x, y: $0.y)) }
    let title =
      matches.first { $0.sub != nil }
      ?? matches.min {
        hypot($0.x - point.x, $0.y - point.y) < hypot($1.x - point.x, $1.y - point.y)
      }
    guard let title else { return nil }
    return [title.text, title.sub].compactMap { $0 }.joined(separator: " ")
  }

  // Floor-plan doors use the hinge, leaf width and the closed leaf angle.
  package var entrance: Registration {
    var best: (Double, Registration)?
    for d in doors where d.count >= 5 {
      let x = d[0] + cos(d[3].radians) * d[2] / 2
      let y = d[1] + sin(d[3].radians) * d[2] / 2
      let sides: [(Double, Ground)]
      if abs(cos(d[3].radians)) < 0.5 {
        sides = [(abs(x), Ground(1, 0)), (abs(width - x), Ground(-1, 0))]
      } else {
        sides = [(abs(y), Ground(0, 1)), (abs(depth - y), Ground(0, -1))]
      }
      for (distance, axis) in sides where distance < (best?.0 ?? 30) {
        let doorway = Ground(Float(x / 100), Float(y / 100))
        best = (distance, Registration(point: doorway + 0.30 * axis, inward: axis))
      }
    }
    return best?.1
      ?? Registration(
        point: [Float(width / 200), Float(depth / 200)], inward: [0, -1], isDoor: false)
  }
}

package struct Registration {
  package let point: Ground
  package let inward: Ground
  package var isDoor = true

  // Use nearby wall normals only if consistent with the phone's horizontal direction.
  package func pose(position: Ground, floor: Float, facing: Ground, walls: [Ground] = [])
    -> simd_float4x4?
  {
    guard simd_length(facing) > 0.35 else { return nil }
    let direction = normalize(facing)
    var forward = direction
    var agreement = Float(cos(15.0.radians))
    for wall in walls where length(wall) > 0.8 {
      let n = normalize(wall)
      let tangent = Ground(n.y, -n.x)
      for axis in [n, -n, tangent, -tangent] {
        let score = dot(direction, axis)
        if score > agreement {
          forward = axis
          agreement = score
        }
      }
    }
    let a = atan2(forward.y, forward.x) - atan2(inward.y, inward.x)
    let right = Ground(cos(a), sin(a))
    let down = Ground(-right.y, right.x)
    let origin = position - point.x * right - point.y * down
    return simd_float4x4(
      columns: (
        [right.x, 0, right.y, 0], [0, 1, 0, 0], [down.x, 0, down.y, 0],
        [origin.x, floor, origin.y, 1]
      ))
  }

  package static func onPlan(_ world: SIMD3<Float>, pose: simd_float4x4) -> CGPoint {
    let p = pose.inverse * SIMD4<Float>(world, 1)
    return CGPoint(x: Double(p.x) * 100, y: Double(p.z) * 100)
  }

  package static func adjusted(
    _ pose: simd_float4x4, around pivot: SIMD3<Float>, offset: SIMD3<Float>, degrees: Float
  ) -> simd_float4x4 {
    let rot = simd_float4x4(simd_quatf(angle: -degrees * .pi / 180, axis: [0, 1, 0]))
    var result = rot * pose
    result.columns.3 += SIMD4<Float>(pivot + offset, 0) - rot * SIMD4<Float>(pivot, 0)
    return result
  }
}
