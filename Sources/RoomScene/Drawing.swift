import RoomCore

#if os(iOS)
  import UIKit
#else
  import AppKit
#endif

#if os(iOS)
  typealias NSFont = UIFont
  typealias NSColor = UIColor
  extension UIColor {
    convenience init(_ hex: String) {
      let n = Int(hex.dropFirst(), radix: 16) ?? 0
      self.init(
        red: CGFloat(n >> 16) / 255, green: CGFloat(n >> 8 & 255) / 255,
        blue: CGFloat(n & 255) / 255, alpha: 1)
    }
    private var rgb: [CGFloat] {
      var r: CGFloat = 0
      var g: CGFloat = 0
      var b: CGFloat = 0
      getRed(&r, green: &g, blue: &b, alpha: nil)
      return [r, g, b]
    }
    var hex: String {
      "#" + rgb.map { String(format: "%02x", Int(($0 * 255).rounded())) }.joined()
    }
    func blended(withFraction f: CGFloat, of color: UIColor) -> UIColor? {
      let c = zip(rgb, color.rgb).map { $0 * (1 - f) + $1 * f }
      return UIColor(red: c[0], green: c[1], blue: c[2], alpha: 1)
    }
  }
#else
  extension NSColor {
    package convenience init(_ hex: String) {
      let n = Int(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
      self.init(
        srgbRed: Double(n >> 16) / 255, green: Double((n >> 8) & 255) / 255,
        blue: Double(n & 255) / 255, alpha: 1)
    }
    package var hex: String {
      guard let c = usingColorSpace(.sRGB) else { return "#767676" }
      return String(
        format: "#%02x%02x%02x", Int((255 * c.redComponent).rounded()),
        Int((255 * c.greenComponent).rounded()), Int((255 * c.blueComponent).rounded()))
    }
  }

#endif

// The same primitives back thumbnails, the editable canvas and vector export.
package final class Ink {
  package let ctx: CGContext?
  let green = "#087C69", dark = "#333D3E", paper = "#FFFEFA", stone = "#ACA498"
  var svg = ""
  package init(_ ctx: CGContext?) { self.ctx = ctx }
  #if os(macOS)
    package convenience init() { self.init(NSGraphicsContext.current?.cgContext) }
  #endif
  func shape(_ path: CGPath, _ fill: String, _ edge: String, _ width: Double) {
    guard let ctx else { return }
    ctx.addPath(path)
    if fill != "" { ctx.setFillColor(NSColor(fill).cgColor) }
    if edge != "" {
      ctx.setStrokeColor(NSColor(edge).cgColor)
      ctx.setLineWidth(width)
    }
    ctx.drawPath(using: edge.isEmpty ? .fill : fill.isEmpty ? .stroke : .fillStroke)
  }
  func style(_ fill: String, _ edge: String, _ width: Double) -> String {
    " fill=\"\(fill.isEmpty ? "none":fill)\" stroke=\"\(edge.isEmpty ? "none":edge)\" stroke-width=\"\(width)\"/>"
  }
  package func r(
    _ x: Double, _ y: Double, _ w: Double, _ h: Double, _ fill: String, _ t: Double = 0,
    _ edge: String = "", _ width: Double = 1
  ) {
    if ctx == nil {
      svg +=
        "<rect x=\"\(x)\" y=\"\(y)\" width=\"\(w)\" height=\"\(h)\" rx=\"\(t)\""
        + style(fill, edge, width)
      return
    }
    shape(
      CGPath(
        roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: t, cornerHeight: t,
        transform: nil), fill, edge, width)
  }
  func dot(
    _ x: Double, _ y: Double, _ radius: Double, _ fill: String, _ edge: String = "",
    _ width: Double = 1
  ) {
    if ctx == nil {
      svg += "<circle cx=\"\(x)\" cy=\"\(y)\" r=\"\(radius)\"" + style(fill, edge, width)
      return
    }
    shape(
      CGPath(
        ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2),
        transform: nil), fill, edge, width)
  }
  package func line(
    _ x: Double, _ y: Double, _ u: Double, _ v: Double, _ color: String, _ width: Double = 1
  ) {
    if ctx == nil {
      svg += "<line x1=\"\(x)\" y1=\"\(y)\" x2=\"\(u)\" y2=\"\(v)\"" + style("", color, width)
      return
    }
    let path = CGMutablePath()
    path.move(to: CGPoint(x: x, y: y))
    path.addLine(to: CGPoint(x: u, y: v))
    shape(path, "", color, width)
  }
  package func text(_ string: String, _ x: Double, _ y: Double, _ size: Double, _ color: String) {
    if ctx == nil {
      let escaped = string.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(
        of: "<", with: "&lt;"
      ).replacingOccurrences(of: ">", with: "&gt;")
      svg +=
        "<text x=\"\(x)\" y=\"\(y)\" fill=\"\(color)\" text-anchor=\"middle\" dominant-baseline=\"central\" font-family=\"sans-serif\" font-size=\"\(size)\">\(escaped)</text>"
      return
    }
    let s = NSAttributedString(
      string: string,
      attributes: [
        .font: NSFont.systemFont(ofSize: size, weight: .medium), .foregroundColor: NSColor(color),
      ])
    let size = s.size()
    s.draw(at: CGPoint(x: x - size.width / 2, y: y - size.height / 2))
  }
  package func group(
    _ x: Double, _ y: Double, _ angle: Double = 0, _ sx: Double = 1, _ sy: Double = 1,
    body: () -> Void
  ) {
    if let ctx {
      ctx.saveGState()
      ctx.translateBy(x: x, y: y)
      ctx.rotate(by: angle.radians)
      ctx.scaleBy(x: sx, y: sy)
      body()
      ctx.restoreGState()
    } else {
      svg += "<g transform=\"translate(\(x) \(y)) rotate(\(angle)) scale(\(sx) \(sy))\">"
      body()
      svg += "</g>"
    }
  }
  package func art(_ f: Piece) {
    let color = f.color
    let shade = NSColor(color).blended(withFraction: 0.26, of: .black)?.hex ?? dark
    let tint = NSColor(color).blended(withFraction: 0.28, of: .white)?.hex ?? paper
    func fit(_ w: Double, _ d: Double, _ body: () -> Void) {
      group(-f.w / 2, -f.d / 2, 0, f.w / w, f.d / d, body: body)
    }
    switch f.kind {
    case "desk", "music", "plain", "table", "dining":
      fit(140, 76) {
        r(0, 0, 140, 76, color, f.kind == "table" ? 11 : 4, shade, 1.4)
        for i in 1...6 {
          let y = Double(i) * 11
          line(5, y, 135, y - 1, shade, 0.38)
        }
        func screen(_ x: Double, _ a: Double) {
          group(x, 15, a) {
            r(-10, -10, 20, 18, "#535956", 2, dark)
            r(-31, -3, 62, 7, "#222B2D", 2)
            line(-29, 2, 29, 2, "#A5BEC7", 1.2)
          }
        }
        if f.kind == "table" {
          group(41, 35, 10) {
            r(-15, -20, 30, 40, paper, 2, shade)
            r(-11, -16, 22, 13, shade)
          }
          dot(98, 40, 14, paper, shade)
          dot(98, 40, 10, "#764D31")
        }
        if ["desk", "music"].contains(f.kind) {
          if f.kind == "music" {
            screen(70, 0)
            for sign in [-1.0, 1.0] {
              group(70 + sign * 54, 18, sign * 12) {
                r(-11, -13, 22, 26, "#272828", 3)
                r(-9, -10, 18, 17, "#414446", 2)
                line(-8, 10, 8, 10, "#0D1110", 2)
              }
            }
            r(8, 39, 21, 14, "#9A573D", 2, shade)
            dot(14, 45, 4, dark)
          } else {
            screen(37, -5)
            screen(103, 5)
            dot(18, 51, 9, paper)
            dot(18, 51, 6, "#705034")
          }
          r(46, 46, 45, 16, paper, 2, shade)
          r(99, 47, 9, 13, paper, 4, shade)
          for j in 0..<4 {
            for i in 0..<13 { r(48 + Double(i) * 3.2, 48 + Double(j) * 3.2, 2, 2, "#BCBEBA") }
          }
        }
      }
    case "piano":
      fit(130, 35) {
        r(0, 0, 130, 35, color, 2, "#252626")
        r(3, 12, 124, 21, paper)
        for i in 0..<52 {
          let x = 3 + Double(i) * 124 / 52
          line(x, 12, x, 33, "#797B79", 0.44)
          if [0, 2, 3, 5, 6].contains(i % 7) && i < 51 { r(x + 1.6, 12, 1.6, 13, "#191D1C") }
        }
        r(54, 4, 20, 4, dark)
        r(59, 5, 9, 2, "#90CFCB")
        for i in 0...4 { dot(6 + Double(i) * 4, 6, 1.1, paper) }
      }
    case "bed":
      fit(120, 200) {
        r(0, 0, 120, 200, paper, 5, shade)
        r(0, 0, 120, 8, "#AB805B", 2)
        for i in [0.0, 1.0] {
          group(34 + 54 * i, 27, i == 0 ? -3 : 3) { r(-24, -15, 49, 32, "#FFF9EE", 6, "#D2CABA") }
        }
        r(1, 48, 118, 151, tint, 4, shade)
        r(1, 46, 118, 23, color, 3, shade)
        r(1, 145, 118, 33, color, 2, shade)
        for j in 1..<8 {
          let y = 145 + Double(j) * 4
          line(4, y, 116, y, tint)
        }
      }
    case "sofa":
      fit(180, 80) {
        r(0, 0, 180, 80, shade, 8)
        for i in 0..<3 {
          let x = 9 + Double(i) * 54
          r(x, 14, 54, 64, tint, 6, shade)
          r(x, 2, 54, 17, color, 5, shade)
        }
        for n in [-1.0, 1.0] {
          r(85 + 83 * n, 4, 10, 72, color, 4, shade)
          group(90 + 61 * n, 34, -n * 17) {
            r(-15, -15, 30, 30, "#F8EBD1", 5, "#C4AE90")
            line(-11, -11, 11, 11, "#E7D8BC", 1.6)
            line(11, -11, -11, 11, "#E7D8BC", 1.6)
          }
        }
      }
    case "chair":
      fit(56, 54) {
        r(5, 1, 46, 47, tint, 12, shade)
        r(9, 4, 38, 35, color, 10, shade)
        for x in [1.0, 49.0] { r(x, 13, 6, 26, shade, 3, dark) }
        r(6, 43, 44, 10, shade, 5, dark)
      }
    case "guitars":
      fit(70, 45) {
        r(0, 0, 70, 45, "#474743", 4, dark)
        for (i, col) in [color, "#26282B", "#F1D6AD"].enumerated() {
          group(Double(i) * 22 + 13, 21, -10) {
            dot(0, 9, 9, col, "#30291F")
            dot(0, 1, 6.8, col)
            r(-2, -18, 4, 25, "#855B39", 1, dark)
            r(-3, -19, 6, 7, color, 2)
            dot(0, 8, 3, dark, paper)
            line(-4, 14, 4, 14, "#B1A192", 2)
          }
        }
      }
    case "plant":
      fit(42, 42) {
        dot(21, 21, 15, "#EEDBC8", "#AB9378")
        dot(21, 21, 12, "#865935")
        for i in 0..<13 {
          let k: Double = i > 7 ? 0.66 : 1
          group(21, 21, Double(i) * 137.5, k, k) {
            r(-5, -20, 10, 20, [color, shade, tint][i % 3], 5)
            line(0, 0, 0, -16, tint, 0.6)
          }
        }
      }
    case "stool":
      fit(40, 40) {
        dot(20, 20, 20, color, shade)
        dot(20, 20, 16, tint, shade)
      }
    case "tv":
      fit(140, 40) {
        r(0, 0, 140, 40, color, 3, shade)
        r(50, 6, 40, 24, dark, 2)
        r(4, 13, 132, 6, "#232729", 2)
      }
    case "chest", "shelf":
      fit(95, 40) {
        r(0, 0, 95, 40, color, 2, shade)
        for i in 0..<3 {
          let x = 2 + Double(i) * 31
          r(x, 30, 29, 9, tint, 1, shade)
          r(x + 9, 35, 11, 2, shade)
        }
      }
    case "speaker", "amp":
      fit(40, 30) {
        r(0, 0, 40, 30, color, 3, dark)
        r(4, 3, 32, 6, dark)
        for i in 0..<5 { dot(8 + Double(i) * 5, 6, 1.4, paper) }
        r(9, 14, 22, 4, shade, 2)
        r(2, 26, 36, 3, dark)
      }
    default:
      fit(60, 60) {
        r(0, 0, 60, 60, color, 3, shade)
        r(5, 5, 50, 50, tint, 2, shade)
      }
    }
  }
  #if os(macOS)
    package static func thumbnail(_ f: Piece) -> NSImage {
      NSImage(size: NSSize(width: 86, height: 53), flipped: true) { rect in
        let k = min(81 / f.w, 49 / f.d)
        let ink = Ink()
        ink.group(rect.midX, rect.midY, 0, k, k) { ink.art(f) }
        return true
      }
    }
  #endif
}
