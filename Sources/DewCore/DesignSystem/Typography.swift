import CoreText
import SwiftUI

/// Bundled fonts: the brand font (variable `wght` 100–900), for onboarding /
/// "welcome home" / Recap headings; everything else is the system font (SF Pro, 13pt body).
public enum DewFont {
  public static let brandFamily = "BrandDisplay"

  private static let registration: Bool = {
    guard let url = Bundle.dewCore.url(forResource: "BrandDisplay", withExtension: "ttf") else { return false }
    var error: Unmanaged<CFError>?
    if CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) { return true }
    // Already registered in this process counts as success.
    let code = error.map { CFErrorGetCode($0.takeRetainedValue()) }
    return code == CTFontManagerError.alreadyRegistered.rawValue
  }()

  /// Registers the bundled fonts for this process (idempotent, thread-safe). Returns success.
  @discardableResult
  public static func registerBundledFonts() -> Bool {
    registration
  }

  /// PostScript name of the brand font named instance used for `weight` (the font has Light 228,
  /// Regular 336, Medium 470, Semibold 617, Bold 767 and Heavy 900 instances).
  public static func brandPostScriptName(for weight: Font.Weight) -> String {
    switch weight {
    case .ultraLight, .thin, .light: return "BrandDisplay-Light"
    case .medium: return "BrandDisplay-Medium"
    case .semibold: return "BrandDisplay-Semibold"
    case .bold: return "BrandDisplay-Bold"
    case .heavy, .black: return "BrandDisplay-Heavy"
    default: return "BrandDisplay-Regular"
    }
  }

  /// The brand font at `size` (old uses: 55 bold "welcome home", 28 bold onboarding titles, Recap
  /// 26 semibold / 17 medium / 14 medium). Registers the font on first use.
  public static func display(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
    registerBundledFonts()
    return .custom(brandPostScriptName(for: weight), size: size)
  }
}
