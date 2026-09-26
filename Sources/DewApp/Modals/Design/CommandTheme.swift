import AppKit
import DewCore
import SwiftUI

/// Palette the command bar and modals draw with. Defaults to the static (non-magic) Dew palette; the shell injects
/// its live palette (`.environment(\.commandTheme, …)`) so Magic theme colours flow in.
struct CommandTheme: Equatable {
  /// Window frame colour (`palette.background`).
  var background: Color
  var accent: Color
  var accentAlt: Color
  /// ⌥ Replace chip colour (`palette.accentHereModifier`).
  var accentHereModifier: Color
  /// Magic theme: highlighted rows use the favicon colour.
  var isMagic: Bool

  static let standard = CommandTheme(
    background: CommandColors.staticBackground,
    accent: CommandColors.mandarin,
    accentAlt: CommandColors.fig,
    accentHereModifier: CommandColors.pink,
    isMagic: false
  )
}

private struct CommandThemeKey: EnvironmentKey {
  static let defaultValue = CommandTheme.standard
}

extension EnvironmentValues {
  var commandTheme: CommandTheme {
    get { self[CommandThemeKey.self] }
    set { self[CommandThemeKey.self] = newValue }
  }
}

/// Brand colours (asset catalog values; P3 where the assets are P3).
enum CommandColors {
  static let staticBackground = dynamic(light: .init(srgbHex: "#FFFCFA"), dark: .init(srgbHex: "#15171E"))
  static let mandarin = dynamic(light: NSColor(displayP3Red: 1.0, green: 0x96 / 255, blue: 0x38 / 255, alpha: 1),
                                dark: NSColor(displayP3Red: 1.0, green: 0xB4 / 255, blue: 0x72 / 255, alpha: 1))
  static let raspberry = dynamic(light: NSColor(displayP3Red: 1.0, green: 0.300, blue: 0.439, alpha: 1),
                                 dark: NSColor(displayP3Red: 1.0, green: 0.470, blue: 0.575, alpha: 1))
  static let fig = dynamic(light: NSColor(displayP3Red: 0x92 / 255, green: 0x72 / 255, blue: 1.0, alpha: 1),
                           dark: NSColor(displayP3Red: 0.758, green: 0.704, blue: 1.0, alpha: 1))
  static let alertRed = dynamic(light: NSColor(srgbRed: 0.918, green: 0.098, blue: 0.259, alpha: 1),
                                dark: NSColor(srgbRed: 1.0, green: 0.114, blue: 0.290, alpha: 1))
  static let pink = Color(nsColor: NSColor(srgbHex: "#F695BF"))
  static let yellow = Color(nsColor: NSColor(srgbHex: "#DDAB41"))
  static let blue = Color(nsColor: NSColor(srgbHex: "#82B6F5"))
  static let green = Color(nsColor: NSColor(srgbHex: "#8BC341"))
  static let teal = Color(nsColor: NSColor(srgbHex: "#42CA7C"))

  /// `accentSide` (split screen) — always fig.
  static let accentSide = fig
  static let mildDanger = raspberry
  static let alert = alertRed

  static func dynamic(light: NSColor, dark: NSColor) -> Color {
    Color(nsColor: NSColor(name: nil) { appearance in
      appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
    })
  }
}

extension NSColor {
  convenience init(srgbHex hex: String) {
    let rgb = HSLuv.RGB(hex: hex) ?? HSLuv.RGB(r: 0, g: 0, b: 0)
    self.init(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: 1)
  }
}

extension Color {
  /// Old `Color.highlighted(_:)` evaluated per appearance (HSLuv lightness step).
  func cmdHighlighted(_ amount: HSLuv.Highlight?) -> Color {
    guard let amount else { return self }
    return cmdTransformed { rgb, _ in HSLuv.highlighted(rgb, amount) }
  }

  /// Old `saturate(by:).lighten(by:)` (secondary action buttons).
  func cmdSaturatedLightened(saturate: Double, lighten: Double) -> Color {
    cmdTransformed { rgb, dark in HSLuv.lighten(HSLuv.saturate(rgb, by: saturate), by: lighten, darkMode: dark) }
  }

  /// Old `monoChromeSafe`: near-grey tints become a mid-lightness grey that reads in both modes.
  var cmdMonochromeSafe: Color {
    cmdTransformed { rgb, dark in
      guard HSLuv.isBasicallyMonochrome(rgb) else { return rgb }
      let (h, s, l) = HSLuv.hsluv(from: rgb)
      let darkLightness = 0.5 * (max(l, 100 - l) + 50)
      return HSLuv.rgb(h: h, s: s, l: dark ? darkLightness : 100 - darkLightness)
    }
  }

  func cmdIsMonochrome(in appearance: NSAppearance? = nil) -> Bool {
    guard let rgb = cmdResolvedRGB(appearance: appearance ?? NSApp.effectiveAppearance) else { return false }
    return HSLuv.isBasicallyMonochrome(rgb)
  }

  func cmdResolvedRGB(appearance: NSAppearance) -> HSLuv.RGB? {
    var result: HSLuv.RGB?
    appearance.performAsCurrentDrawingAppearance {
      if let c = NSColor(self).usingColorSpace(.sRGB) {
        result = HSLuv.RGB(r: Double(c.redComponent), g: Double(c.greenComponent), b: Double(c.blueComponent))
      }
    }
    return result
  }

  private func cmdTransformed(_ transform: @escaping @Sendable (HSLuv.RGB, Bool) -> HSLuv.RGB) -> Color {
    let base = NSColor(self)
    return Color(nsColor: NSColor(name: nil) { appearance in
      var output = base
      appearance.performAsCurrentDrawingAppearance {
        guard let c = base.usingColorSpace(.sRGB) else { return }
        let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let rgb = transform(HSLuv.RGB(r: Double(c.redComponent), g: Double(c.greenComponent), b: Double(c.blueComponent)), dark)
        output = NSColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: c.alphaComponent)
      }
      return output
    })
  }
}

/// Springs used across the old UI.
extension Animation {
  /// `interpolatingSpring(duration: 0.12, bounce: 0)`.
  static let cmdFastSnap = Animation.interpolatingSpring(duration: 0.12, bounce: 0)
  /// `interpolatingSpring(duration: 0.4, bounce: 0)`.
  static let cmdSlowSmooth = Animation.interpolatingSpring(duration: 0.4, bounce: 0)
}
