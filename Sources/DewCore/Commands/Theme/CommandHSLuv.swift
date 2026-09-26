import Foundation

/// HSLuv / HPLuv colour math (port of the reference implementation, hsluv.org) and colour operations
/// (`highlighted(_:)`, `saturate`, `lighten`). Pure functions on sRGB components in 0…1, used by the command-bar and
/// modal views for exact design tokens (e.g. `#FFFCFA.highlighted(.low) == #FFF2E8`). They reach the views through
/// `HSLuv` (DesignSystem/HSLuv.swift), the module's one `HSLuv`.
public enum CommandHSLuv {
  public struct RGB: Equatable, Sendable {
    public var r: Double, g: Double, b: Double
    public init(r: Double, g: Double, b: Double) { self.r = r; self.g = g; self.b = b }

    public init?(hex: String) {
      let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
      guard hex.count == 6, let value = UInt32(hex, radix: 16) else { return nil }
      self.init(r: Double((value >> 16) & 0xFF) / 255, g: Double((value >> 8) & 0xFF) / 255, b: Double(value & 0xFF) / 255)
    }

    public var hex: String {
      func c(_ v: Double) -> Int { Int((min(1, max(0, v)) * 255).rounded()) }
      return String(format: "#%02X%02X%02X", c(r), c(g), c(b))
    }
  }

  public enum Highlight: Double, Sendable { case low = 3, mild = 5, medium = 14, strong = 20, extreme = 30 }

  // MARK: Old colour operations

  /// Old `Color.highlighted(_:)`: one step lighter/darker in HSLuv lightness.
  public static func highlighted(_ rgb: RGB, _ amount: Highlight) -> RGB {
    var (h, s, l) = hsluv(from: rgb)
    let change = amount.rawValue
    let threshold = max(10, change)
    let rounded = l.rounded()
    if rounded < threshold {
      l += change * 2.5
    } else if rounded < 50 {
      l -= change
    } else if rounded <= 100 - threshold {
      l += change
    } else {
      l -= change
    }
    return self.rgb(h: h, s: s, l: l)
  }

  public static func saturate(_ rgb: RGB, by amount: Double) -> RGB {
    let (h, s, l) = hsluv(from: rgb)
    return self.rgb(h: h, s: min(100, max(0, s + amount)), l: l)
  }

  /// Old `lighten(by:)` (inverted in dark mode by default).
  public static func lighten(_ rgb: RGB, by amount: Double, darkMode: Bool = false) -> RGB {
    let (h, s, l) = hsluv(from: rgb)
    return self.rgb(h: h, s: s, l: min(100, max(0, l + (darkMode ? -amount : amount))))
  }

  public static func withHue(_ rgb: RGB, _ hue: Double) -> RGB {
    let (_, s, l) = hsluv(from: rgb)
    return self.rgb(h: hue, s: s, l: l)
  }

  /// Old `isBasicallyMonochrome`: HPLuv pastel saturation < 5, or lightness > 98 / < 3.
  public static func isBasicallyMonochrome(_ rgb: RGB) -> Bool {
    let (_, p, l) = hpluv(from: rgb)
    return p < 5 || l > 98 || l < 3
  }

  // MARK: Conversions

  public static func hsluv(from rgb: RGB) -> (h: Double, s: Double, l: Double) {
    let (l, c, h) = luvToLch(xyzToLuv(rgbToXyz(rgb)))
    return lchToHsluv(l: l, c: c, h: h)
  }

  public static func hpluv(from rgb: RGB) -> (h: Double, p: Double, l: Double) {
    let (l, c, h) = luvToLch(xyzToLuv(rgbToXyz(rgb)))
    if l > 99.9999999 { return (h, 0, 100) }
    if l < 0.00000001 { return (h, 0, 0) }
    return (h, c / maxSafeChroma(forL: l) * 100, l)
  }

  public static func rgb(h: Double, s: Double, l: Double) -> RGB {
    let (L, C, H) = hsluvToLch(h: h, s: s, l: l)
    return xyzToRgb(luvToXyz(lchToLuv(l: L, c: C, h: H)))
  }

  // MARK: Reference implementation

  private static let m: [[Double]] = [
    [3.240969941904521, -1.537383177570093, -0.498610760293],
    [-0.96924363628087, 1.87596750150772, 0.041555057407175],
    [0.055630079696993, -0.20397695888897, 1.056971514242878],
  ]
  private static let minv: [[Double]] = [
    [0.41239079926595, 0.35758433938387, 0.18048078840183],
    [0.21263900587151, 0.71516867876775, 0.072192315360733],
    [0.019330818715591, 0.11919477979462, 0.95053215224966],
  ]
  private static let refY = 1.0
  private static let refU = 0.19783000664283
  private static let refV = 0.46831999493879
  private static let kappa = 903.2962962
  private static let epsilon = 0.0088564516

  private static func fromLinear(_ c: Double) -> Double { c <= 0.0031308 ? 12.92 * c : 1.055 * pow(c, 1 / 2.4) - 0.055 }
  private static func toLinear(_ c: Double) -> Double { c > 0.04045 ? pow((c + 0.055) / 1.055, 2.4) : c / 12.92 }

  private static func rgbToXyz(_ rgb: RGB) -> (Double, Double, Double) {
    let l = [toLinear(rgb.r), toLinear(rgb.g), toLinear(rgb.b)]
    func dot(_ row: [Double]) -> Double { row[0] * l[0] + row[1] * l[1] + row[2] * l[2] }
    return (dot(minv[0]), dot(minv[1]), dot(minv[2]))
  }

  private static func xyzToRgb(_ xyz: (Double, Double, Double)) -> RGB {
    let v = [xyz.0, xyz.1, xyz.2]
    func dot(_ row: [Double]) -> Double { row[0] * v[0] + row[1] * v[1] + row[2] * v[2] }
    return RGB(r: fromLinear(dot(m[0])), g: fromLinear(dot(m[1])), b: fromLinear(dot(m[2])))
  }

  private static func yToL(_ y: Double) -> Double { y <= epsilon ? y / refY * kappa : 116 * pow(y / refY, 1.0 / 3.0) - 16 }
  private static func lToY(_ l: Double) -> Double { l <= 8 ? refY * l / kappa : refY * pow((l + 16) / 116, 3) }

  private static func xyzToLuv(_ xyz: (Double, Double, Double)) -> (Double, Double, Double) {
    let (x, y, z) = xyz
    let divider = x + 15 * y + 3 * z
    var varU = 4 * x
    var varV = 9 * y
    if divider != 0 { varU /= divider; varV /= divider } else { varU = .nan; varV = .nan }
    let l = yToL(y)
    if l == 0 { return (0, 0, 0) }
    return (l, 13 * l * (varU - refU), 13 * l * (varV - refV))
  }

  private static func luvToXyz(_ luv: (Double, Double, Double)) -> (Double, Double, Double) {
    let (l, u, v) = luv
    if l == 0 { return (0, 0, 0) }
    let varU = u / (13 * l) + refU
    let varV = v / (13 * l) + refV
    let y = lToY(l)
    let x = 0 - (9 * y * varU) / ((varU - 4) * varV - varU * varV)
    let z = (9 * y - (15 * varV * y) - (varV * x)) / (3 * varV)
    return (x, y, z)
  }

  private static func luvToLch(_ luv: (Double, Double, Double)) -> (Double, Double, Double) {
    let (l, u, v) = luv
    let c = sqrt(u * u + v * v)
    var h: Double = 0
    if c >= 0.00000001 {
      h = atan2(v, u) * 180 / .pi
      if h < 0 { h += 360 }
    }
    return (l, c, h)
  }

  private static func lchToLuv(l: Double, c: Double, h: Double) -> (Double, Double, Double) {
    let hrad = h / 180 * .pi
    return (l, cos(hrad) * c, sin(hrad) * c)
  }

  private static func bounds(forL l: Double) -> [(slope: Double, intercept: Double)] {
    var result: [(Double, Double)] = []
    let sub1 = pow(l + 16, 3) / 1_560_896
    let sub2 = sub1 > epsilon ? sub1 : l / kappa
    for row in m {
      let (m1, m2, m3) = (row[0], row[1], row[2])
      for t in [0.0, 1.0] {
        let top1 = (284_517 * m1 - 94_839 * m3) * sub2
        let top2 = (838_422 * m3 + 769_860 * m2 + 731_718 * m1) * l * sub2 - 769_860 * t * l
        let bottom = (632_260 * m3 - 126_452 * m2) * sub2 + 126_452 * t
        result.append((top1 / bottom, top2 / bottom))
      }
    }
    return result
  }

  private static func maxChroma(forL l: Double, h: Double) -> Double {
    let hrad = h / 360 * .pi * 2
    var minLength = Double.greatestFiniteMagnitude
    for line in bounds(forL: l) {
      let length = line.intercept / (sin(hrad) - line.slope * cos(hrad))
      if length >= 0 { minLength = min(minLength, length) }
    }
    return minLength
  }

  private static func maxSafeChroma(forL l: Double) -> Double {
    var minLength = Double.greatestFiniteMagnitude
    for line in bounds(forL: l) {
      minLength = min(minLength, abs(line.intercept) / sqrt(line.slope * line.slope + 1))
    }
    return minLength
  }

  private static func hsluvToLch(h: Double, s: Double, l: Double) -> (Double, Double, Double) {
    if l > 99.9999999 { return (100, 0, h) }
    if l < 0.00000001 { return (0, 0, h) }
    return (l, maxChroma(forL: l, h: h) / 100 * s, h)
  }

  private static func lchToHsluv(l: Double, c: Double, h: Double) -> (Double, Double, Double) {
    if l > 99.9999999 { return (h, 0, 100) }
    if l < 0.00000001 { return (h, 0, 0) }
    return (h, c / maxChroma(forL: l, h: h) * 100, l)
  }
}

public extension HSLuv {
  typealias RGB = CommandHSLuv.RGB
  typealias Highlight = CommandHSLuv.Highlight

  static func highlighted(_ rgb: RGB, _ amount: Highlight) -> RGB { CommandHSLuv.highlighted(rgb, amount) }
  static func saturate(_ rgb: RGB, by amount: Double) -> RGB { CommandHSLuv.saturate(rgb, by: amount) }
  static func lighten(_ rgb: RGB, by amount: Double, darkMode: Bool = false) -> RGB {
    CommandHSLuv.lighten(rgb, by: amount, darkMode: darkMode)
  }
  static func withHue(_ rgb: RGB, _ hue: Double) -> RGB { CommandHSLuv.withHue(rgb, hue) }
  static func isBasicallyMonochrome(_ rgb: RGB) -> Bool { CommandHSLuv.isBasicallyMonochrome(rgb) }
  static func hsluv(from rgb: RGB) -> (h: Double, s: Double, l: Double) { CommandHSLuv.hsluv(from: rgb) }
  static func hpluv(from rgb: RGB) -> (h: Double, p: Double, l: Double) { CommandHSLuv.hpluv(from: rgb) }
  static func rgb(h: Double, s: Double, l: Double) -> RGB { CommandHSLuv.rgb(h: h, s: s, l: l) }
}
