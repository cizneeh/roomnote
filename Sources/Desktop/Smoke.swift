#if DEBUG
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
    func render(_ name: String) throws {
      guard
        let window = e.map?.window ?? e.viewport?.window
          ?? NSApp.windows.first(where: { $0.isVisible }),
        let v = window.contentView?.superview ?? window.contentView,
        let bitmap = v.bitmapImageRepForCachingDisplay(in: v.bounds)
      else { throw RoomError("no content") }
      v.cacheDisplay(in: v.bounds, to: bitmap)
      try bitmap.representation(using: .png, properties: [:])?.write(
        to: dir.appendingPathComponent(name + ".png"))
    }
    do {
      try fm.createDirectory(at: dir, withIntermediateDirectories: true)
      await wait(1900)
      print(
        "native", NSApp.windows.map { $0.frame }, e.store.root, e.map?.bounds as Any,
        e.viewport?.bounds as Any)
      try render("swift-plan")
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
      e.switchMode(.camera)
      await wait(1300)
      print("camera", e.viewport?.bounds as Any, e.map?.bounds as Any)
      try render("swift-camera")
      try await photo("swift-camera")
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
