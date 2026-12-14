import CoreGraphics
import Foundation

package struct RoomError: LocalizedError {
  package let errorDescription: String?
  package init(_ message: String) { errorDescription = message }
}

extension Double {
  package func limited(_ lo: Double, _ hi: Double) -> Double { min(hi, max(lo, self)) }
  package var radians: Double { self * .pi / 180 }
  package var wrapped: Double {
    (truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
  }
  package var display: String { String(format: self.rounded() == self ? "%.0f" : "%.1f", self) }
}

package struct Piece: Codable, Equatable, Identifiable {
  package var id = UUID().uuidString
  package var kind, name: String
  package var w, d, h: Double
  package var color: String
  package var x = 0.0, y = 0.0, rot = 0.0
  package var side: Bool { rot == 90 || rot == 270 }
  package var rect: CGRect {
    let a = side ? d : w
    let b = side ? w : d
    return CGRect(x: x - a / 2, y: y - b / 2, width: a, height: b)
  }
  package func placed(_ x: Double, _ y: Double, _ rot: Double = 0) -> Self {
    var p = self
    p.id = UUID().uuidString
    p.x = x
    p.y = y
    p.rot = rot
    return p
  }
  package mutating func move(x: Double, y: Double, in house: House) {
    self.x = x.limited(0, house.width)
    self.y = y.limited(0, house.depth)
  }
  package mutating func rotate(by degrees: Double) { rot = (rot + degrees).wrapped }
  package static let palette = [
    "#dfb57f", "#ab7854", "#829d86", "#809fb7", "#cc8970", "#e7d9c5", "#656c75", "#383e41",
  ]
  package static let catalog: [Piece] = {
    func piece(
      _ kind: String, _ name: String, _ w: Double, _ d: Double, _ h: Double, _ color: String
    ) -> Piece {
      Piece(id: kind, kind: kind, name: name, w: w, d: d, h: h, color: color)
    }
    return [
      piece("music", "音楽机", 140, 70, 72, "#deb17e"),
      piece("piano", "電子ピアノ", 130, 35, 76, "#45484c"),
      piece("desk", "仕事机", 140, 80, 72, "#cca477"), piece("chair", "チェア", 55, 54, 85, "#708391"),
      piece("sofa", "ソファ", 180, 80, 74, "#94ae99"), piece("bed", "ベッド", 120, 200, 50, "#b0c5ce"),
      piece("guitars", "ギターラック", 70, 45, 105, "#b77646"),
      piece("speaker", "スピーカー", 26, 30, 87, "#494c50"),
      piece("plant", "観葉植物", 40, 40, 130, "#659163"),
      piece("table", "テーブル", 105, 55, 40, "#dcb688"),
      piece("shelf", "シェルフ", 90, 35, 155, "#c69f78"), piece("amp", "アンプ", 36, 20, 23, "#ccae82"),
      piece("dining", "ダイニング", 130, 75, 72, "#e1c39e"), piece("tv", "テレビ台", 140, 40, 42, "#a37d5b"),
      piece("stool", "スツール", 38, 38, 44, "#d4996a"), piece("plain", "デスク", 120, 60, 72, "#deb17e"),
      piece("chest", "チェスト", 85, 42, 75, "#d7bc97"), piece("box", "その他", 60, 60, 65, "#cecac2"),
    ]
  }()
}

package struct Block: Codable, Equatable {
  package var kind: String
  package var x, y, w, d: Double
  package var h: Double?
  package var rect: CGRect { CGRect(x: x, y: y, width: w, height: d) }
}
package struct RoomLabel: Codable, Equatable {
  package var x, y: Double
  package var text: String
  package var sub: String?
  init(_ x: Double, _ y: Double, _ text: String) {
    self.x = x
    self.y = y
    self.text = text
  }
  package init(from decoder: Decoder) throws {
    var a = try decoder.unkeyedContainer()
    x = try a.decode(Double.self)
    y = try a.decode(Double.self)
    text = try a.decode(String.self)
    if !a.isAtEnd { sub = try a.decodeIfPresent(String.self) }
  }
  package func encode(to encoder: Encoder) throws {
    var a = encoder.unkeyedContainer()
    try a.encode(x)
    try a.encode(y)
    try a.encode(text)
    if let sub { try a.encode(sub) }
  }
}
package struct House: Codable, Equatable {
  package var width, depth: Double
  package var notes: [String]
  package var labels: [RoomLabel]
  package var doors: [[Double]]
  package var floors, walls: [Block]
  package var hasSlider: Bool { walls.contains { $0.kind == "slider" } }
}
package struct Camera: Codable, Equatable {
  package var x, y, angle, eye, tilt, fov: Double
  package var name: String?
  package mutating func move(x: Double, y: Double, in house: House) {
    self.x = x.limited(0, house.width)
    self.y = y.limited(0, house.depth)
  }
  package func matches(_ other: Self) -> Bool {
    x == other.x && y == other.y && angle == other.angle && eye == other.eye && tilt == other.tilt
      && fov == other.fov
  }
}
package struct Plan: Codable, Equatable, Identifiable {
  package var id, name: String
  package var items: [Piece]
  package var camera: Camera
  package var views: [Camera]
  package var open: Bool
  package func index(of key: String) throws -> Int {
    if let i = items.firstIndex(where: { $0.id == key }) { return i }
    let matches = items.indices.filter { items[$0].name == key }
    guard matches.count == 1 else {
      throw RoomError(matches.isEmpty ? "家具が見つかりません" : "同名の家具があります。IDを指定してください")
    }
    return matches[0]
  }
}
package struct Document: Codable, Equatable {
  package var revision: Int
  package var active: String
  package var house: House
  package var plans: [Plan]
  package var index: Int { plans.firstIndex { $0.id == active } ?? 0 }
  package var plan: Plan {
    get { plans[index] }
    set { plans[index] = newValue }
  }
  package mutating func select(_ key: String) throws {
    if plans.contains(where: { $0.id == key }) {
      active = key
      return
    }
    let matches = plans.filter { $0.name == key }
    guard matches.count == 1, let p = matches.first else { throw RoomError("案の名前またはIDを確認してください") }
    active = p.id
  }
  package mutating func duplicate(_ name: String) {
    var new = plan
    new.id = UUID().uuidString
    new.name = name
    plans.append(new)
    active = new.id
  }
  package func validate() throws {
    let h = house
    guard (50...10000).contains(h.width), (50...10000).contains(h.depth),
      h.doors.count <= 200, h.labels.count <= 300, h.floors.count <= 128, h.walls.count <= 1500,
      h.doors.allSatisfy({ $0.count >= 5 && $0.allSatisfy { abs($0) <= 20000 } && $0[2] > 0 }),
      (h.floors + h.walls).allSatisfy({
        abs($0.x) <= 20000 && abs($0.y) <= 20000 && (0.01...10000).contains($0.w)
          && (0.01...10000).contains($0.d) && abs($0.h ?? 0) <= 10000
      }),
      h.floors.reduce(0, { $0 + $1.w * $1.d }) <= 200_000_000,
      h.labels.allSatisfy({
        abs($0.x) <= 20000 && abs($0.y) <= 20000 && $0.text.count <= 100
          && ($0.sub?.count ?? 0) <= 100
      }),
      (1...100).contains(plans.count),
      Set(plans.map(\.id)).count == plans.count, plans.contains(where: { $0.id == active })
    else { throw RoomError("間取りデータが不正です") }
    func name(_ s: String) -> Bool {
      !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && s.count <= 100
    }
    for p in plans {
      guard name(p.name), p.items.count <= 160, Set(p.items.map(\.id)).count == p.items.count,
        p.views.count <= 80
      else { throw RoomError("案の名前または件数が不正です") }
      for c in [p.camera] + p.views {
        guard (0...h.width).contains(c.x), (0...h.depth).contains(c.y), (30...220).contains(c.eye),
          (35...110).contains(c.fov), (-65...65).contains(c.tilt), (0...360).contains(c.angle)
        else { throw RoomError("カメラが範囲外です") }
      }
      for f in p.items {
        guard name(f.name), Piece.catalog.contains(where: { $0.kind == f.kind }),
          (0...h.width).contains(f.x), (0...h.depth).contains(f.y),
          (5...600).contains(f.w), (5...600).contains(f.d), (5...300).contains(f.h),
          [0, 90, 180, 270].contains(f.rot),
          f.color.count == 7, f.color.first == "#", f.color.dropFirst().allSatisfy(\.isHexDigit)
        else { throw RoomError("家具の寸法・位置・色を確認してください") }
      }
    }
  }
  package static func sample() -> Self {
    let h = House(
      width: 600, depth: 440, notes: ["サンプル"], labels: [RoomLabel(265, 165, "洋室")],
      doors: [[100, 425, 78, 0, -90]], floors: [Block(kind: "wood", x: 0, y: 0, w: 600, d: 440)],
      walls: [
        Block(kind: "wall", x: 0, y: 0, w: 600, d: 15),
        Block(kind: "wall", x: 0, y: 0, w: 15, d: 440),
        Block(kind: "wall", x: 0, y: 425, w: 100, d: 15),
        Block(kind: "wall", x: 178, y: 425, w: 422, d: 15),
        Block(kind: "wall", x: 585, y: 0, w: 15, d: 120),
        Block(kind: "wall", x: 585, y: 320, w: 15, d: 120),
        Block(kind: "window", x: 585, y: 120, w: 15, d: 200, h: 10),
      ])
    let c = Camera(x: 490, y: 365, angle: 310, eye: 145, tilt: -12, fov: 80, name: "入口")
    let a = Piece.catalog
    let items = [
      a[0].placed(125, 58), a[3].placed(125, 135), a[1].placed(40, 175, 270),
      a[4].placed(340, 370, 180), a[9].placed(335, 265), a[8].placed(557, 185),
      a[5].placed(441, 85, 270),
    ]
    return Document(
      revision: 1, active: "sample", house: h,
      plans: [Plan(id: "sample", name: "ワンルーム", items: items, camera: c, views: [c], open: true)])
  }
}
