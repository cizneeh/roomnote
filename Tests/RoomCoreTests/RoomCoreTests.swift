import RoomCore
import XCTest

final class RoomCoreTests: XCTestCase {
  func tempStore() throws -> Store {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    addTeardownBlock { try FileManager.default.removeItem(at: root) }
    return try Store(root)
  }
  func testRoundTrip() throws {
    let s = try tempStore()
    let doc = try s.load()
    XCTAssertEqual(doc, try s.initial())
    XCTAssertEqual(doc, try JSONDecoder().decode(Document.self, from: Store.json(doc)))
    for f in doc.plan.items { XCTAssertTrue(doc.plan.measure(f, in: doc.house).clear) }
  }
  func testClearancesRotationAndDoors() {
    var d = Document.sample()
    var f = Piece.catalog[1].placed(40, 100, 270)
    XCTAssertEqual(f.rect, CGRect(x: 22.5, y: 35, width: 35, height: 130))
    f.rotate(by: 90)
    XCTAssertEqual(f.rot, 0)
    let table = d.plan.items[0]
    XCTAssertEqual(d.plan.measure(table, in: d.house).gaps[1], 8)
    let seat = Piece.catalog[3].placed(table.x, table.y)
    XCTAssertTrue(d.plan.measure(seat, in: d.house).issues.contains(table.name))
    let fit = d.plan.suggested(seat, in: d.house)
    XCTAssertTrue(d.plan.measure(fit, in: d.house).clear)
    var stool = Piece.catalog.first { $0.kind == "stool" }!.placed(120, 388)
    XCTAssertEqual(d.plan.measure(stool, in: d.house).warnings, ["扉の可動域"])
    var wall = d.house.walls[0]
    wall.kind = "slider"
    wall.x = 30
    wall.y = 215
    wall.w = 210
    wall.d = 10
    d.house.walls.append(wall)
    stool.move(x: 180, y: 224, in: d.house)
    XCTAssertTrue(d.plan.measure(stool, in: d.house).clear)
    d.plan.open = false
    XCTAssertEqual(d.plan.measure(stool, in: d.house).issues, ["3枚扉"])
    stool.move(x: 180, y: 244, in: d.house)
    XCTAssertTrue(d.plan.measure(stool, in: d.house).clear)
  }
  func testCopyAndNameResolution() throws {
    var d = Document.sample()
    let original = d.plan
    d.duplicate("試作")
    XCTAssertNotEqual(d.active, original.id)
    d.plan.items[0].x += 25
    XCTAssertEqual(d.plans[0], original)
    let first = d.plan.items[0]
    d.plan.items.append(first.placed(20, 50))
    XCTAssertThrowsError(try d.plan.index(of: first.name))
    XCTAssertEqual(try d.plan.index(of: first.id), 0)
    try d.select(original.name)
    XCTAssertEqual(d.plan, original)
  }
  func testStaleWritesAndRecovery() throws {
    let a = try tempStore()
    let b = try Store(a.root)
    let old = try a.load()
    var d = try b.load()
    d.plan.items[0].x += 5
    let next = try b.save(d)
    XCTAssertThrowsError(try a.save(old)) { XCTAssertTrue($0 is Stale) }
    XCTAssertEqual(try a.load(), next)
    var invalid = next
    invalid.plan.items[0].rot = 25
    XCTAssertThrowsError(try a.save(invalid))
    XCTAssertEqual(try a.load(), next)
    let previous = try Data(contentsOf: a.root.appendingPathComponent("backup/1.json"))
    XCTAssertEqual(try JSONDecoder().decode(Document.self, from: previous), old)
  }
  func testSnapshots() throws {
    let s = try tempStore()
    var doc = try s.load()
    let before = doc.plan
    XCTAssertThrowsError(try s.capture(doc, jpeg: Data()))
    let path = try s.capture(doc, jpeg: Data([255, 216]) + Data(count: 520) + Data([255, 217]))
    doc.plan.items.removeFirst()
    try s.save(doc)
    let meta = path.deletingPathExtension().appendingPathExtension("json")
    let shot = try JSONDecoder().decode(Capture.self, from: Data(contentsOf: meta))
    XCTAssertEqual(shot.plan, before)
    XCTAssertEqual(shot.id, path.deletingPathExtension().lastPathComponent)
  }
}
