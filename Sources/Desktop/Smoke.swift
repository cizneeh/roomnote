#if DEBUG
  import ScreenCaptureKit
  import SwiftUI
  import RoomCore
  @MainActor func validateRendering(_ e: Editor) async {
    let dir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(
      "tmp/screenshots")
    let fm = FileManager.default
    guard e.store.root.standardizedFileURL.path.hasSuffix("/tmp/native/data") else {
      fatalError("isolated directory required")
    }
    func wait(_ n: Int = 550) async { try? await Task.sleep(for: .milliseconds(n)) }
    func photo(_ name: String) async throws {
      guard let view = e.viewport else { throw RoomError("no viewport") }
      try await view.jpeg().write(to: dir.appendingPathComponent(name + ".jpg"))
    }
    func render(_ name: String) async throws {
      // Core Graphics view snapshots omit the Metal-backed preview. Grab only our own window.
      let content = try await SCShareableContent.currentProcess
      guard let number = (e.viewport?.window ?? e.map?.window)?.windowNumber,
        let window = content.windows.first(where: { $0.windowID == number })
      else { throw RoomError("no content") }
      let config = SCStreamConfiguration()
      config.showsCursor = false
      config.ignoreShadowsSingleWindow = true
      config.width = Int(window.frame.width)
      config.height = Int(window.frame.height)
      let image = try await SCScreenshotManager.captureImage(
        contentFilter: SCContentFilter(desktopIndependentWindow: window), configuration: config)
      try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(
        to: dir.appendingPathComponent(name + ".png"))
    }
    func checkLookAround() throws {
      guard let view = e.viewport, let window = view.window else { throw RoomError("no scene") }
      func mouse(_ type: NSEvent.EventType, _ dx: Double) -> NSEvent {
        let location = view.convert(CGPoint(x: view.bounds.midX + dx, y: view.bounds.midY), to: nil)
        return NSEvent.mouseEvent(
          with: type, location: location, modifierFlags: [],
          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
          context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
      }
      let initial = e.doc
      let oldPose = e.navigation.pose
      let undoCount = e.history.count
      precondition(view.acceptsFirstMouse(for: mouse(.leftMouseDown, 0)))
      view.mouseDown(with: mouse(.leftMouseDown, 0))
      view.mouseDragged(with: mouse(.leftMouseDragged, 1))
      if e.mode == .orbit {
        precondition(oldPose != e.navigation.pose)
      } else {
        precondition(e.camera.angle != initial.plan.camera.angle)
      }
      view.mouseDragged(with: mouse(.leftMouseDragged, 55))
      precondition(e.doc == initial && e.history.count == undoCount)
      let preview = e.camera
      view.mouseUp(with: mouse(.leftMouseUp, 55))
      if e.mode == .orbit {
        precondition(e.doc == initial)
        e.fit()
      } else {
        precondition(e.plan.camera == preview && e.history.count == undoCount + 1)
        e.restore()
        precondition(e.plan == initial.plan)
        view.mouseDown(with: mouse(.leftMouseDown, 0))
        view.mouseDragged(with: mouse(.leftMouseDragged, 40))
        e.cancel()
        view.mouseUp(with: mouse(.leftMouseUp, 40))
        precondition(e.camera == initial.plan.camera && e.history.count == undoCount)
      }
    }
    do {
      try fm.createDirectory(at: dir, withIntermediateDirectories: true)
      await wait(1900)
      print(
        "native", NSApp.windows.map { $0.frame }, e.store.root, e.map?.bounds as Any,
        e.viewport?.bounds as Any)
      try await render("swift-plan")
      try await photo("swift-mini")
      let first = e.doc
      if let f = e.current, let map = e.map {
        let t = map.transform
        map.startDrag(t.screen(CGPoint(x: f.x, y: f.y)))
        map.drag(to: t.screen(CGPoint(x: f.x + 22, y: f.y + 11)))
        map.finishDrag()
        precondition(e.current?.x == f.x + 20 && e.current?.y == f.y + 10)
        e.restore()
        let corner = t.screen(CGPoint(x: f.rect.maxX, y: f.rect.maxY))
        map.startDrag(corner)
        map.drag(to: CGPoint(x: corner.x + 16 * t.scale, y: corner.y + 4 * t.scale))
        map.finishDrag()
        precondition(e.current?.w == f.w + 15 && e.current?.d == f.d + 5)
        e.restore()
        e.change { $0.rotate(by: 90) }
        precondition(e.current?.rot != f.rot)
        e.restore()
        precondition(e.current?.rot == f.rot)
      }
      if let f = Piece.catalog.last {
        e.add(f, at: CGPoint(x: 95, y: 35))
        precondition(e.current?.kind == f.kind)
        e.restore()
      }
      precondition(e.doc.plans == first.plans)
      e.switchMode(.orbit)
      await wait(1300)
      try await photo("swift-orbit")
      try checkLookAround()
      e.switchMode(.camera)
      await wait(1300)
      print("camera", e.viewport?.bounds as Any, e.map?.bounds as Any)
      try await render("swift-camera")
      try await photo("swift-camera")
      try checkLookAround()
      if let map = e.map {
        let c = e.plan.camera
        let t = map.transform
        map.startDrag(t.screen(CGPoint(x: c.x, y: c.y)))
        map.drag(to: t.screen(CGPoint(x: c.x - 35, y: c.y - 25)))
        map.finishDrag()
        precondition(e.plan.camera.x == c.x - 35 && e.plan.camera.y == c.y - 25)
        e.restore()
      }
      e.photo()
      for _ in 0..<50 where e.busy { await wait(100) }
      guard let shot = e.shot else { throw RoomError(e.message ?? "no capture") }
      print("capture", shot.lastPathComponent)
      e.prompt = nil
      await wait()
      let cli = Process()
      cli.executableURL = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
        .appendingPathComponent("roomnote")
      cli.arguments = ["furniture", "move", first.plan.items[0].id, "--dx", "10"]
      try cli.run()
      cli.waitUntilExit()
      precondition(cli.terminationStatus == 0)
      e.refresh()
      precondition(e.plan.items[0].x == first.plan.items[0].x + 10)
      var outside = try e.store.load()
      outside.plans = first.plans
      try e.store.save(outside)
      e.refresh()
      var cliDoc = try e.store.load()
      let oldCount = cliDoc.plans.count
      e.begin()
      e.doc.plan.items[0].name = "local"
      cliDoc.plan.items[0].name = "external"
      try e.store.save(cliDoc)
      e.end()
      precondition(e.prompt == .conflict)
      e.resolve(copy: true)
      precondition(e.doc.plans.count == oldCount + 1 && e.plan.items[0].name == "local")
      e.edit {
        $0.plans = first.plans
        $0.active = first.active
      }
      print("SMOKE PASSED")
      exit(0)
    } catch {
      print("FAILED", error)
      exit(1)
    }
  }
#endif
