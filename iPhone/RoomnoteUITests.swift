import XCTest

final class RoomnoteUITests: XCTestCase {
  @MainActor func testEditingAndViews() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-RoomnoteUITests"]
    app.launch()
    XCTAssertTrue(app.buttons["音楽机"].waitForExistence(timeout: 12))
    let floor = app.otherElements["floor"]
    XCTAssertTrue(floor.exists)
    let handle = floor.coordinate(withNormalizedOffset: CGVector(dx: 0.23, dy: 0.29))
    handle.press(forDuration: 0.3, thenDragTo: handle.withOffset(CGVector(dx: 40, dy: 35)))
    let undo = app.buttons["元に戻す"]
    XCTAssertTrue(undo.isEnabled)
    undo.tap()
    XCTAssertFalse(undo.isEnabled)
    app.buttons["電子ピアノ"].tap()
    app.buttons["90°回転"].tap()
    XCTAssertTrue(undo.isEnabled)
    undo.tap()
    app.buttons["3D"].tap()
    XCTAssertFalse(floor.exists)
    app.swipeLeft()
    app.buttons["平面図"].tap()
    XCTAssertTrue(floor.waitForExistence(timeout: 3))
    app.buttons["Macと連携"].tap()
    XCTAssertTrue(app.buttons["Macから全案を受け取る"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Macに別案として送る"].exists)
    app.buttons["閉じる"].tap()
    app.buttons["ARで見る"].tap()
    XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 4))
    app.alerts.buttons["OK"].tap()
  }
}
