#if os(iOS)
  import RealityKit
  import RoomCore
  import RoomScene
  import SwiftUI

  @MainActor final class Furnishings {
    let root = Entity()
    private var objects: [String: (Piece, Entity)] = [:]
    private var shell: Entity?
    private var lastHouse: House?
    private var lastOpen: Bool?
    private var lastPlan: Plan?
    private var selection: String?
    private let outline = Entity()
    let ar: Bool
    init(ar: Bool) {
      self.ar = ar
      root.addChild(outline)
    }

    func update(_ model: PhoneModel) {
      let h = model.doc.house
      let p = model.plan
      guard lastPlan != p || lastHouse != h || model.selection != selection else { return }
      if h != lastHouse || p.open != lastOpen {
        shell?.removeFromParent()
        let b = Builder()
        if ar {
          // Depth-only walls hide virtual furniture in adjacent rooms without covering the video.
          for wall in h.walls
          where ["wall", "closet", "slider", "kitchen", "fridge"].contains(wall.kind) {
            let w = wall.kind == "slider" && p.open ? wall.w / 3 : wall.w
            let z = wall.kind == "wall" ? 260 : (wall.h ?? 210)
            guard z > 0 else { continue }
            let size = xyz(w, wall.d, z)
            let panel = ModelEntity(
              mesh: .generateBox(size: size), materials: [OcclusionMaterial()])
            panel.position = xyz(wall.x + w / 2, wall.y + wall.d / 2, z / 2)
            b.root.addChild(panel)
          }
        } else {
          b.interior(h, p.open, true)
        }
        shell = b.root
        root.addChild(b.root)
        lastHouse = h
        lastOpen = p.open
      }
      let ids = Set(p.items.map(\.id))
      for id in Array(objects.keys) where !ids.contains(id) {
        objects.removeValue(forKey: id)?.1.removeFromParent()
      }
      for f in p.items {
        let old = objects[f.id]?.0
        if old?.kind != f.kind || old?.color != f.color || old?.w != f.w || old?.d != f.d
          || old?.h != f.h
        {
          objects[f.id]?.1.removeFromParent()
          let b = Builder()
          b.item(f)
          let entity = b.root
          entity.name = f.id
          if ar { entity.components.set(GroundingShadowComponent(castsShadow: true)) }
          let shape = ShapeResource.generateBox(size: xyz(f.w, f.d, f.h)).offsetBy(
            translation: xyz(0, 0, f.h / 2))
          entity.components.set(CollisionComponent(shapes: [shape]))
          objects[f.id] = (f, entity)
          root.addChild(entity)
        }
        if let v = objects[f.id]?.1 {
          v.position = xyz(f.x, f.y, ar ? 0 : 0.6)
          v.orientation = yaw(f.rot)
        }
      }
      outline.isEnabled = model.current != nil
      if let f = model.current {
        if selection != f.id || lastPlan?.id != p.id {
          outline.children.removeAll()
          let b = Builder()
          for sign in [-1.0, 1.0] {
            b.box(0, sign * (f.d / 2 + 3), 1, f.w + 8, 2, 1, "#00BA98")
            b.box(sign * (f.w / 2 + 3), 0, 1, 2, f.d + 8, 1, "#00BA98")
          }
          outline.addChild(b.root)
        }
        outline.position = xyz(f.x, f.y, 0)
        outline.orientation = yaw(f.rot)
      }
      selection = model.selection
      lastPlan = p
    }

    func hit(in view: ARView, at point: CGPoint) -> Piece? {
      guard let ray = view.ray(through: point) else { return nil }
      let hits = view.scene.raycast(
        origin: ray.origin, direction: ray.direction, length: 25, query: .all)
      for hit in hits {
        guard let piece = lastPlan?.items.first(where: { $0.id == hit.entity.name }) else {
          continue
        }
        if ar, let shell {
          let start = root.convert(position: ray.origin, from: nil)
          let target = root.convert(position: hit.position, from: nil)
          if shell.children.contains(where: { wall in
            let bounds = wall.visualBounds(relativeTo: root)
            return Self.intersects(bounds, from: start, to: target)
          }) {
            continue
          }
        }
        return piece
      }
      return nil
    }

    static func intersects(_ box: BoundingBox, from origin: Vec, to target: Vec) -> Bool {
      let d = target - origin
      var low: Float = 0
      var high: Float = 1
      for i in 0..<3 {
        if abs(d[i]) < 0.00001 {
          if origin[i] < box.min[i] || origin[i] > box.max[i] { return false }
        } else {
          let a = (box.min[i] - origin[i]) / d[i]
          let b = (box.max[i] - origin[i]) / d[i]
          low = max(low, min(a, b))
          high = min(high, max(a, b))
          if high < low { return false }
        }
      }
      return true
    }
  }

  struct Preview3D: UIViewRepresentable {
    @ObservedObject var model: PhoneModel
    func makeUIView(context: Context) -> Orbit { Orbit(model) }
    func updateUIView(_ v: Orbit, context: Context) {
      v.contents.update(model)
      v.position()
    }
  }

  final class Orbit: UIView {
    let model: PhoneModel
    let scene = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
    let contents = Furnishings(ar: false)
    let camera = PerspectiveCamera()
    var angle = -0.21, elevation = 0.94, zoom = 1.0
    init(_ model: PhoneModel) {
      self.model = model
      super.init(frame: .zero)
      let anchor = AnchorEntity(world: .zero)
      scene.environment.background = .color(UIColor(Color.sheetPaper))
      scene.scene.addAnchor(anchor)
      anchor.addChild(contents.root)
      camera.camera.fieldOfViewInDegrees = 45
      anchor.addChild(camera)
      let sun = DirectionalLight()
      sun.light.intensity = 1650
      sun.look(at: .zero, from: [-2, 9, 4], relativeTo: nil)
      anchor.addChild(sun)
      addSubview(scene)
      scene.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(turn)))
      scene.addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(pinch)))
      scene.addGestureRecognizer(
        UITapGestureRecognizer(target: self, action: #selector(selectPiece)))
    }
    required init?(coder: NSCoder) { nil }
    override func layoutSubviews() {
      super.layoutSubviews()
      scene.frame = bounds
      position()
    }
    func position() {
      guard bounds.width > 0, bounds.height > 0 else { return }
      let h = model.doc.house
      let target = xyz(h.width / 2, h.depth / 2, 30)
      let dir = Vec(
        Float(sin(angle) * cos(elevation)), Float(sin(elevation)),
        Float(cos(angle) * cos(elevation)))
      let ratio = min(1.0, bounds.width / bounds.height)
      let dist = Float(hypot(h.width, h.depth) * 0.0145 / ratio / zoom)
      camera.look(at: target, from: target + dir * dist, relativeTo: nil)
    }
    @objc func selectPiece(_ g: UITapGestureRecognizer) {
      model.selection = contents.hit(in: scene, at: g.location(in: scene))?.id
    }
    @objc func turn(_ g: UIPanGestureRecognizer) {
      let d = g.translation(in: scene)
      angle -= d.x * 0.008
      elevation = (elevation + d.y * 0.008).limited(0.22, 1.55)
      g.setTranslation(.zero, in: scene)
      position()
    }
    @objc func pinch(_ g: UIPinchGestureRecognizer) {
      zoom = (zoom * g.scale).limited(0.6, 4)
      g.scale = 1
      position()
    }
  }
#endif
