import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
func draw(_ n: Int) throws {
  guard
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
    let graphics = NSGraphicsContext(bitmapImageRep: rep)
  else { return }
  rep.size = NSSize(width: n, height: n)
  NSGraphicsContext.current = graphics
  let c = graphics.cgContext
  let scale = CGFloat(n) / 1024.0
  c.scaleBy(x: scale, y: scale)
  let teal = NSColor(srgbRed: 0.025, green: 0.34, blue: 0.31, alpha: 1)
  let outline = NSBezierPath(
    roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 189, yRadius: 189)
  c.saveGState()
  c.setShadow(
    offset: CGSize(width: 0, height: -9), blur: 16,
    color: NSColor.black.withAlphaComponent(0.22).cgColor)
  teal.setFill()
  outline.fill()
  c.restoreGState()
  NSGradient(starting: NSColor(srgbRed: 0.12, green: 0.64, blue: 0.55, alpha: 1), ending: teal)?
    .draw(in: outline, angle: -65)
  func polygon(_ points: [CGPoint], _ color: NSColor) {
    c.beginPath()
    c.addLines(between: points)
    c.closePath()
    c.setFillColor(color.cgColor)
    c.fillPath()
  }
  let milk = NSColor(srgbRed: 0.99, green: 0.99, blue: 0.96, alpha: 1)
  let lime = NSColor(srgbRed: 0.82, green: 0.92, blue: 0.69, alpha: 1)
  polygon(
    [
      CGPoint(x: 260, y: 647), CGPoint(x: 512, y: 793), CGPoint(x: 764, y: 647),
      CGPoint(x: 512, y: 501),
    ], milk)
  polygon(
    [
      CGPoint(x: 260, y: 606), CGPoint(x: 491, y: 472), CGPoint(x: 491, y: 215),
      CGPoint(x: 260, y: 349),
    ], lime)
  polygon(
    [
      CGPoint(x: 533, y: 472), CGPoint(x: 764, y: 606), CGPoint(x: 764, y: 349),
      CGPoint(x: 533, y: 215),
    ], milk)
  polygon(
    [
      CGPoint(x: 352, y: 648), CGPoint(x: 512, y: 739), CGPoint(x: 672, y: 648),
      CGPoint(x: 512, y: 556),
    ], teal)
  polygon(
    [
      CGPoint(x: 404, y: 617), CGPoint(x: 512, y: 681), CGPoint(x: 620, y: 617),
      CGPoint(x: 512, y: 556),
    ], lime)
  NSGraphicsContext.current = nil
  let data = rep.representation(using: .png, properties: [:])!
  for size in [16, 32, 128, 256, 512] where n == size || n == size * 2 {
    try data.write(
      to: folder.appendingPathComponent("icon_\(size)x\(size)\(n>size ? "@2x":"").png"))
  }
}
for n in [16, 32, 64, 128, 256, 512, 1024] { try draw(n) }
