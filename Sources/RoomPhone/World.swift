#if os(iOS)
  import ARKit
  import AVFoundation
  import RealityKit
  import RoomCore
  import RoomScene
  import SwiftUI

  @MainActor final class World: NSObject, ObservableObject, @preconcurrency ARSessionDelegate {
    enum Mode: Equatable { case loading, denied, entrance, locating, survey, viewing, failed }
    @Published var mode = Mode.loading
    @Published var tracking = false
    @Published var mapped = false
    @Published var floorFound = false
    @Published var adjusting = false
    @Published var room: String?
    @Published var visited = [String]()
    @Published var message: String?
    @Published var saving = false
    weak var view: ARView?
    private var model: PhoneModel?
    private let anchor = AnchorEntity(world: .zero)
    private let furnishings = Furnishings(ar: true)
    private let guide = Entity()
    private var pose: simd_float4x4?
    private var cache: URL?
    private var lastTick: TimeInterval = -1
    private var mapAnchor: String?
    private var held: (Piece, CGPoint)?
    private var correction: simd_float4x4?
    private var mappedOnce = false
    private var interrupted = false
    private var generation = UUID()

    func attach(_ view: ARView, _ model: PhoneModel) {
      self.model = model
      self.view = view
      view.session.delegateQueue = .main
      view.session.delegate = self
      view.scene.addAnchor(anchor)
      anchor.addChild(furnishings.root)
      anchor.addChild(guide)
      anchor.isEnabled = false
      let lines = Builder()
      for wall in model.doc.house.walls where wall.kind == "wall" || wall.kind == "window" {
        lines.box(wall.x + wall.w / 2, wall.y + wall.d / 2, 0.2, wall.w, wall.d, 0.7, "#45D9B5")
      }
      guide.addChild(lines.root)
      view.addGestureRecognizer(
        UITapGestureRecognizer(target: self, action: #selector(selectPiece)))
      view.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(dragPiece)))
      if let root = model.store?.root {
        cache = root.appendingPathComponent(model.doc.house.registrationID + ".arworldmap")
      }
      Task { [weak self] in
        let allowed = await AVCaptureDevice.requestAccess(for: .video)
        guard let self, self.view != nil else { return }
        if allowed { self.start() } else { self.mode = .denied }
      }
    }
    func detach() {
      generation = UUID()
      view?.session.pause()
      view?.session.delegate = nil
      view = nil
      model?.end()
      model = nil
    }
    func update(_ model: PhoneModel) {
      furnishings.update(model)
      guide.isEnabled = adjusting || mode == .survey
    }
    func start(fresh: Bool = false) {
      guard let view else { return }
      generation = UUID()
      saving = false
      interrupted = false
      anchor.isEnabled = false
      pose = nil
      room = nil
      visited = []
      tracking = false
      adjusting = false
      mapped = false
      mappedOnce = false
      floorFound = false
      lastTick = -1
      mapAnchor = nil
      let config = ARWorldTrackingConfiguration()
      config.planeDetection = [.horizontal, .vertical]
      config.worldAlignment = .gravity
      if !fresh, let cache, FileManager.default.fileExists(atPath: cache.path) {
        do {
          let data = try Data(contentsOf: cache)
          guard
            let map = try NSKeyedUnarchiver.unarchivedObject(ofClass: ARWorldMap.self, from: data),
            let name = map.anchors.compactMap(\.name).first(where: { $0.hasPrefix("roomnote-") })
          else {
            throw RoomError("登録データを読み込めません")
          }
          config.initialWorldMap = map
          mapAnchor = name
          mode = .locating
        } catch {
          mode = .failed
          message = error.localizedDescription
          return
        }
      } else {
        mode = .entrance
      }
      view.session.run(config, options: [.resetTracking, .removeExistingAnchors])
    }

    private func floor(_ frame: ARFrame) -> Float? {
      let eye = frame.camera.transform.columns.3
      let planes = frame.anchors.compactMap { $0 as? ARPlaneAnchor }.filter {
        let h = eye.y - $0.transform.columns.3.y
        let extent = $0.planeExtent
        return $0.alignment == .horizontal && h > 0.85 && h < 2.25
          && extent.width * extent.height > 0.14
      }
      // Prefer the interior floor ahead of the entrance over the lowered threshold.
      if let view {
        let p = CGPoint(x: view.bounds.midX, y: view.bounds.height * 0.71)
        if let hit = view.raycast(from: p, allowing: .existingPlaneGeometry, alignment: .horizontal)
          .first,
          planes.contains(where: { $0.identifier == hit.anchor?.identifier })
        {
          return hit.worldTransform.columns.3.y
        }
      }
      return planes.max { a, b in
        a.planeExtent.width * a.planeExtent.height < b.planeExtent.width * b.planeExtent.height
      }?.transform.columns.3.y
    }

    func register() {
      guard let frame = view?.session.currentFrame, case .normal = frame.camera.trackingState,
        let model, let level = floor(frame)
      else { return }
      let c = frame.camera.transform.columns
      let walls = frame.anchors.compactMap { a -> Ground? in
        guard let wall = a as? ARPlaneAnchor, wall.alignment == .vertical,
          wall.planeExtent.width > 0.5, wall.planeExtent.height > 0.45
        else { return nil }
        return [wall.transform.columns.1.x, wall.transform.columns.1.z]
      }
      guard
        let matrix = model.doc.house.entrance.pose(
          position: [c.3.x, c.3.z], floor: level,
          facing: [-c.2.x, -c.2.z], walls: walls)
      else {
        message = "廊下の奥にカメラを向けてください。"
        return
      }
      mode = .survey
      place(matrix)
    }

    private func place(_ matrix: simd_float4x4) {
      pose = matrix
      furnishings.root.setTransformMatrix(matrix, relativeTo: nil)
      guide.setTransformMatrix(matrix, relativeTo: nil)
      anchor.isEnabled = tracking && !interrupted
    }

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
      guard frame.timestamp - lastTick > 0.13, !interrupted, mode != .failed else { return }
      lastTick = frame.timestamp
      guard case .normal = frame.camera.trackingState else {
        if tracking { tracking = false }
        anchor.isEnabled = false
        return
      }
      if !tracking { tracking = true }
      if mode == .entrance {
        let found = floor(frame) != nil
        if floorFound != found { floorFound = found }
        return
      }
      if mode == .locating {
        guard let mapAnchor, let origin = frame.anchors.first(where: { $0.name == mapAnchor })
        else { return }
        place(origin.transform)
        mode = .viewing
      }
      guard let pose, let model else { return }
      anchor.isEnabled = true
      let c = frame.camera.transform.columns.3
      let location = Registration.onPlan(Vec(c.x, c.y, c.z), pose: pose)
      let title = model.doc.house.room(at: location)
      if room != title { room = title }
      if frame.worldMappingStatus == .mapped { mappedOnce = true }
      let good =
        frame.worldMappingStatus == .mapped
        || (mappedOnce && frame.worldMappingStatus == .extending)
      if good != mapped { mapped = good }
      if let title, !visited.contains(title),
        frame.worldMappingStatus == .mapped || frame.worldMappingStatus == .extending
      {
        visited.append(title)
      }
    }

    func sessionWasInterrupted(_ session: ARSession) {
      interrupted = true
      tracking = false
      anchor.isEnabled = false
    }
    func sessionInterruptionEnded(_ session: ARSession) { interrupted = false }
    func sessionShouldAttemptRelocalization(_ session: ARSession) -> Bool {
      pose != nil || mode == .locating
    }
    func session(_ session: ARSession, didFailWithError error: Error) {
      anchor.isEnabled = false
      mode = .failed
      message = error.localizedDescription
    }

    func beginAdjustment() {
      correction = pose
      adjusting = true
    }
    func cancelAdjustment() {
      if let correction { place(correction) }
      adjusting = false
    }
    func nudge(right: Float = 0, forward: Float = 0, up: Float = 0, degrees: Float = 0) {
      guard let pose, let c = view?.session.currentFrame?.camera.transform.columns else { return }
      let axis = Vec(-c.2.x, 0, -c.2.z)
      guard length(axis) > 0.1 else { return }
      let f = normalize(axis)
      let offset = ((f * forward) + Vec(-f.z, 0, f.x) * right + Vec(0, up, 0)) / 100
      place(
        Registration.adjusted(
          pose, around: [c.3.x, pose.columns.3.y, c.3.z], offset: offset, degrees: degrees))
    }

    func save() {
      guard tracking, let pose, let cache, let session = view?.session, !saving else { return }
      saving = true
      let current = generation
      let name = "roomnote-" + UUID().uuidString
      session.getCurrentWorldMap { [weak self] map, error in
        var failure = error?.localizedDescription
        if let map {
          map.anchors = [ARAnchor(name: name, transform: pose)]
          do {
            let data = try NSKeyedArchiver.archivedData(
              withRootObject: map, requiringSecureCoding: true)
            var url = cache
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            var attrs = URLResourceValues()
            attrs.isExcludedFromBackup = true
            try url.setResourceValues(attrs)
          } catch { failure = error.localizedDescription }
        } else {
          failure = failure ?? "まだ保存できません。登録する場所をゆっくり見回してください。"
        }
        let result = failure
        DispatchQueue.main.async {
          guard let self, self.generation == current else { return }
          self.saving = false
          if let result {
            self.message = result
            return
          }
          self.adjusting = false
          self.mode = .viewing
        }
      }
    }

    func erase() {
      guard let cache else { return }
      do {
        if FileManager.default.fileExists(atPath: cache.path) {
          try FileManager.default.removeItem(at: cache)
        }
        start(fresh: true)
      } catch { message = error.localizedDescription }
    }

    @objc private func selectPiece(_ g: UITapGestureRecognizer) {
      guard tracking, !adjusting, mode == .viewing, let view else { return }
      model?.selection = furnishings.hit(in: view, at: g.location(in: view))?.id
    }
    private func ground(_ p: CGPoint) -> CGPoint? {
      guard let pose, let ray = view?.ray(through: p), ray.direction.y < -0.07 else { return nil }
      let t = (pose.columns.3.y - ray.origin.y) / ray.direction.y
      guard t > 0, t < 20 else { return nil }
      return Registration.onPlan(ray.origin + ray.direction * t, pose: pose)
    }
    @objc private func dragPiece(_ g: UIPanGestureRecognizer) {
      guard let model, let view else { return }
      if !tracking || adjusting || mode != .viewing || [.cancelled, .failed].contains(g.state) {
        held = nil
        model.end(cancel: true)
        return
      }
      let p = g.location(in: view)
      if g.state == .began {
        let v = g.translation(in: view)
        let start = CGPoint(x: p.x - v.x, y: p.y - v.y)
        guard let f = furnishings.hit(in: view, at: start), let point = ground(start) else {
          return
        }
        model.selection = f.id
        held = (f, point)
      }
      if let (f, start) = held, let pos = ground(p) {
        model.move(f.x + pos.x - start.x, f.y + pos.y - start.y)
      }
      if g.state == .ended {
        model.end()
        held = nil
      }
    }
  }
#endif
