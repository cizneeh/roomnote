import CoreImage
import Metal
import RealityKit
import RoomCore
import RoomScene
import SwiftUI

struct SceneView: NSViewRepresentable {
  @ObservedObject var editor: Editor
  func makeNSView(context: Context) -> Studio {
    Studio(frame: NSRect(x: 0, y: 0, width: 300, height: 200))
  }
  func updateNSView(_ view: Studio, context: Context) { view.update(editor) }
}

@MainActor final class Studio: NSView {
  // A neutral sky keeps the back of the room lit even when the ceiling is visible.
  static let sky: EnvironmentResource? = {
    guard
      let g = CGContext(
        data: nil, width: 256, height: 128, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    for y in 0..<128 {
      let s = 0.54 + 0.41 * Double(y) / 127
      g.setFillColor(red: s, green: s * 0.99, blue: s * 0.965, alpha: 1)
      g.fill(CGRect(x: 0, y: y, width: 256, height: 1))
    }
    guard let image = g.makeImage() else { return nil }
    return try? EnvironmentResource(equirectangular: image)
  }()
  let world = Entity()
  let lens = PerspectiveCamera()
  let renderer = try? RealityRenderer()
  let device = MTLCreateSystemDefaultDevice()
  let ci = CIContext()
  var displayed: NSImage?
  var refreshNeeded = false
  var drawing = false
  var lastRect = CGSize.zero
  var lastPlan: Plan?
  var lastPose: Vec?

  let sun = DirectionalLight()
  var shell: Entity?
  var objects: [String: (Piece, Entity)] = [:]
  weak var editor: Editor?
  var lastOrbit: Bool?, lastOpen: Bool?, lastHouse: House?
  var source: RoomCore.Camera?
  var start = CGPoint.zero
  var startYaw = 0.0, startElevation = 0.0
  var usingOrbit: Bool { editor?.mode == .orbit }
  override init(frame: NSRect) {
    super.init(frame: frame)
    renderer?.cameraSettings.colorBackground = .color(NSColor("#E9EDE9").cgColor)
    renderer?.cameraSettings.antialiasing = .multisample4X
    renderer?.lighting.resource = Self.sky
    renderer?.lighting.intensityExponent = 0.56
    world.addChild(lens)
    world.addChild(sun)
    renderer?.entities.append(world)
    renderer?.activeCamera = lens
    sun.light.color = NSColor("#fff9ef")
    sun.light.intensity = 1150
    sun.look(at: [4, 0, 3], from: [0, 10, 6], relativeTo: nil)
  }
  required init?(coder: NSCoder) { nil }
  override func layout() {
    super.layout()
    if bounds.size != lastRect {
      lastRect = bounds.size
      position()
    }
  }
  override func draw(_ dirtyRect: NSRect) {
    displayed?.draw(in: bounds)
  }
  override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
  func update(_ e: Editor) {
    editor = e
    e.viewport = self
    let h = e.doc.house
    let p = e.plan
    let pose = Vec(Float(e.orbitAngle), Float(e.elevation), Float(e.orbitZoom))
    if usingOrbit == lastOrbit && p == lastPlan && h == lastHouse && pose == lastPose { return }
    lastPlan = p
    lastPose = pose
    if usingOrbit != lastOrbit || p.open != lastOpen || h != lastHouse {
      shell?.removeFromParent()
      let b = Builder()
      b.interior(h, p.open, usingOrbit)
      if !usingOrbit {
        for m in b.root.children {
          m.components.set(DynamicLightShadowComponent(castsShadow: false))
        }
      }
      shell = b.root
      world.addChild(b.root)
      lastOrbit = usingOrbit
      lastOpen = p.open
      lastHouse = h
      var shadow = DirectionalLightComponent.Shadow()
      shadow.shadowProjection = .automatic(maximumDistance: usingOrbit ? 45 : 10)
      sun.shadow = shadow
    }
    for (id, pair) in objects where !p.items.contains(where: { $0.id == id }) {
      pair.1.removeFromParent()
      objects[id] = nil
    }
    for f in p.items {
      let prev = objects[f.id]?.0
      if prev?.kind != f.kind || prev?.w != f.w || prev?.d != f.d || prev?.h != f.h
        || prev?.color != f.color
      {
        objects[f.id]?.1.removeFromParent()
        let b = Builder()
        b.item(f)
        objects[f.id] = (f, b.root)
        world.addChild(b.root)
      }
      if let obj = objects[f.id]?.1 {
        obj.position = xyz(f.x, f.y, 0.6)
        obj.orientation = yaw(f.rot)
      }
    }
    position()
  }
  func position() {
    guard let e = editor, bounds.height > 0, bounds.width > 0 else { return }
    let h = e.doc.house
    let c = e.plan.camera
    if usingOrbit {
      let a = e.orbitAngle.radians
      let b = e.elevation.radians
      let target = xyz(h.width / 2, h.depth / 2, 35)
      let aspect = bounds.width / bounds.height
      let width = h.width * abs(cos(a)) + h.depth * abs(sin(a))
      let height = (h.depth * abs(cos(a)) + h.width * abs(sin(a))) * sin(b) + 95 * cos(b)
      let distance = max(width / aspect, height) * 0.035 / e.orbitZoom
      let dir = Vec(Float(sin(a) * cos(b)), Float(sin(b)), Float(cos(a) * cos(b)))
      lens.camera = PerspectiveCameraComponent(near: 0.01, far: 500, fieldOfViewInDegrees: 19)
      lens.look(at: target, from: target + Float(distance) * dir, relativeTo: nil)
    } else {
      lens.camera = PerspectiveCameraComponent(
        near: 0.015, far: 80, fieldOfViewInDegrees: Float(c.fov),
        fieldOfViewOrientation: .horizontal)
      lens.position = xyz(c.x, c.y, c.eye)
      lens.orientation = yaw(c.angle) * simd_quatf(angle: Float(c.tilt.radians), axis: [1, 0, 0])
    }
    requestFrame()
  }
  override func mouseDown(with event: NSEvent) {
    guard let e = editor else { return }
    window?.makeFirstResponder(self)
    if e.mode == .plan {
      e.switchMode(.camera)
      return
    }
    start = event.locationInWindow
    startYaw = e.orbitAngle
    startElevation = e.elevation
    source = e.plan.camera
    if !usingOrbit { e.begin() }
  }
  override func mouseDragged(with event: NSEvent) {
    guard let e = editor, var c = source else { return }
    let dx = event.locationInWindow.x - start.x
    let dy = event.locationInWindow.y - start.y
    if usingOrbit {
      e.orbitAngle = startYaw - dx * 0.36
      e.elevation = (startElevation - dy * 0.28).limited(12, 89)
    } else {
      c.angle = (c.angle - dx * 0.17).rounded().wrapped
      c.tilt = (c.tilt - dy * 0.17).rounded().limited(-65, 65)
      e.setPoint(c, continuous: true)
    }
  }
  override func mouseUp(with event: NSEvent) {
    source = nil
    editor?.end()
  }
  override func scrollWheel(with event: NSEvent) {
    if usingOrbit { editor?.zoomBy(exp(event.scrollingDeltaY * 0.012)) }
  }
  override func magnify(with event: NSEvent) {
    if usingOrbit { editor?.zoomBy(1 + event.magnification) }
  }
  func requestFrame() {
    refreshNeeded = true
    guard !drawing else { return }
    drawing = true
    Task {
      defer { drawing = false }
      while refreshNeeded && bounds.width > 0 && bounds.height > 0 {
        refreshNeeded = false
        let k = min(max(1.5, window?.backingScaleFactor ?? 2), 1800 / bounds.width)
        do {
          let image = try await frameImage(Int(bounds.width * k), Int(bounds.height * k))
          displayed = NSImage(cgImage: image, size: bounds.size)
          needsDisplay = true
        } catch {
          editor?.message = error.localizedDescription
          break
        }
      }
    }
  }
  func frameImage(_ width: Int, _ height: Int) async throws -> CGImage {
    guard let renderer else { throw RoomError("3Dの初期化に失敗しました") }
    let desc = MTLTextureDescriptor.texture2DDescriptor(
      pixelFormat: .bgra8Unorm_srgb, width: max(2, width), height: max(2, height), mipmapped: false)
    desc.usage = [.renderTarget, .shaderRead, .shaderWrite]
    guard let texture = device?.makeTexture(descriptor: desc) else {
      throw RoomError("Metal の画像作成に失敗しました")
    }
    let output = try RealityRenderer.CameraOutput(.singleProjection(colorTexture: texture))
    try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
      do {
        try renderer.updateAndRender(
          deltaTime: 1 / 60, cameraOutput: output, onComplete: { _ in done.resume() })
      } catch { done.resume(throwing: error) }
    }
    guard
      let raw = CIImage(
        mtlTexture: texture, options: [.colorSpace: CGColorSpace(name: CGColorSpace.linearSRGB)!]),
      let cg = ci.createCGImage(raw.oriented(.downMirrored), from: raw.extent)
    else { throw RoomError("3D画像を取得できません") }
    return cg
  }
  func jpeg() async throws -> Data {
    while drawing { try await Task.sleep(for: .milliseconds(10)) }
    let cg = try await frameImage(1536, 1024)
    guard
      let jpeg = NSBitmapImageRep(cgImage: cg).representation(
        using: .jpeg, properties: [.compressionFactor: 0.95])
    else { throw RoomError("JPEGの変換に失敗しました") }
    return jpeg
  }
}
