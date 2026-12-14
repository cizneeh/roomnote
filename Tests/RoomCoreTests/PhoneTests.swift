import RoomCore
import XCTest
import simd

final class PhoneTests: XCTestCase {
  func testEntranceAndInverse() throws {
    var h = Document.sample().house
    h.doors.append([0, 250, 80, 270, -90])
    let entry = h.entrance
    XCTAssertEqual(entry.inward, [1, 0])
    XCTAssertEqual(entry.point.x, 0.30, accuracy: 0.0001)
    XCTAssertEqual(entry.point.y, 2.1, accuracy: 0.0001)
    let pose = try XCTUnwrap(
      entry.pose(position: [2, 1], floor: -1.4, facing: [0.06, -1], walls: [[1, 0]]))
    let p = Registration.onPlan([2, -1.4, 1], pose: pose)
    XCTAssertEqual(p.x, 30, accuracy: 0.001)
    XCTAssertEqual(p.y, 210, accuracy: 0.001)
    let q = Registration.onPlan([2, 0, 0], pose: pose)
    XCTAssertEqual(q.x, 130, accuracy: 0.001)
    XCTAssertEqual(q.y, 210, accuracy: 0.001)
    XCTAssertEqual(pose.columns.3.y, -1.4, accuracy: 0.001)
    XCTAssertNil(entry.pose(position: .zero, floor: 0, facing: .zero))
    let adjusted = Registration.adjusted(
      pose, around: [2, 0, 1], offset: [0.1, 0.05, 0], degrees: 90)
    let r = Registration.onPlan([2.1, 0, 1], pose: adjusted)
    XCTAssertEqual(r.x, 30, accuracy: 0.001)
    XCTAssertEqual(r.y, 210, accuracy: 0.001)
    XCTAssertEqual(adjusted.columns.3.y, -1.35, accuracy: 0.001)
  }

  func testRoomsAndIdentity() throws {
    var d = Document.sample()
    var zone = d.house.floors[0]
    zone.w = 300
    d.house.floors.append(zone)
    let id = d.house.registrationID
    XCTAssertEqual(d.house.room(at: CGPoint(x: 85, y: 70)), "洋室")
    XCTAssertEqual(d.house.room(at: CGPoint(x: 450, y: 70)), "廊下")
    XCTAssertNil(d.house.room(at: CGPoint(x: -5, y: 70)))
    d.house.notes = []
    d.plan.items[0].x += 50
    XCTAssertEqual(d.house.registrationID, id)
    d.house.walls[0].x += 1
    XCTAssertNotEqual(d.house.registrationID, id)
  }

  func testImportAsCopy() throws {
    var a = Document.sample()
    let before = a.plan
    var b = try Document.readLayout(Store.json(a))
    b.plan.items[0].x += 25
    try a.receivePlan(b)
    XCTAssertEqual(a.plans.count, 2)
    XCTAssertEqual(a.plans.first, before)
    XCTAssertNotEqual(a.plan.id, b.plan.id)
    XCTAssertEqual(a.plan.items, b.plan.items)
    b.house.depth += 1
    XCTAssertThrowsError(try a.receivePlan(b))
    b.house.floors[0].d = 1e30
    XCTAssertThrowsError(try Document.readLayout(Store.json(b)))
  }

  @MainActor func testLocalExchange() async throws {
    try XCTSkipUnless(ProcessInfo.processInfo.environment["ROOMNOTE_TEST_NETWORK"] == "1")
    let ticket = Ticket()
    let client = LayoutLink()
    let host = LayoutLink()
    defer {
      host.stop()
      client.stop()
    }
    let done = expectation(description: "round trip")
    let fail: (String) -> Void = { m in
      XCTFail(m)
      done.fulfill()
    }
    let sample = Document.sample()
    client.onFailure = fail
    host.onFailure = fail
    host.onPacket = { packet in
      switch packet {
      case .request: host.send(.layouts(sample))
      case .copy(let doc):
        XCTAssertEqual(doc, sample)
        host.send(.received, finish: true)
      default: fail("Unexpected request")
      }
    }
    client.onPacket = { packet in
      switch packet {
      case .layouts(let doc):
        XCTAssertEqual(doc, sample)
        client.send(.copy(doc))
      case .received:
        client.stop()
        done.fulfill()
      default: fail("Unexpected reply")
      }
    }
    client.onConnect = { client.send(.request) }
    try host.listen(ticket)
    client.connect(try XCTUnwrap(Ticket(code: ticket.code)))
    await fulfillment(of: [done], timeout: 30)
    client.onPacket = nil
    host.onPacket = nil
    client.onConnect = nil
  }
}
