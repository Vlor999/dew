import Foundation
import Observation

/// User preferences (the sidebar/shell subset), stored as
/// native plist values in an injected `UserDefaults` (an earlier JSON encoding made values
/// read back as Bool and always default to true).
@MainActor
@Observable
public final class Preferences {
  @ObservationIgnored private let defaults: UserDefaults

  public enum ColorScheme: String, CaseIterable, Sendable { case light, dark, system, magic }

  public var colorScheme: ColorScheme { didSet { defaults.set(colorScheme.rawValue, forKey: Keys.colorScheme) } }
  public var enableAnimations: Bool { didSet { defaults.set(enableAnimations, forKey: Keys.enableAnimations) } }
  /// Locked tabs are kept ahead of unlocked ones within each sibling group (default off).
  public var orderedLockedTabList: Bool { didSet { defaults.set(orderedLockedTabList, forKey: Keys.orderedLockedTabList) } }
  /// Unloaded tabs render desaturated favicons (default on).
  public var onlyColorLoadedTabIcons: Bool { didSet { defaults.set(onlyColorLoadedTabIcons, forKey: Keys.onlyColorLoadedTabIcons) } }
  public var enableAutomaticPageSuspension: Bool { didSet { defaults.set(enableAutomaticPageSuspension, forKey: Keys.enableAutomaticPageSuspension) } }
  /// Title bar shows the URL instead of the page title.
  public var showURLInTitleBar: Bool { didSet { defaults.set(showURLInTitleBar, forKey: Keys.showURLInTitleBar) } }
  /// "Always show top bar" unchecked.
  public var enableAutoHideTopBar: Bool { didSet { defaults.set(enableAutoHideTopBar, forKey: Keys.enableAutoHideTopBar) } }
  public var reduceHints: Bool { didSet { defaults.set(reduceHints, forKey: Keys.reduceHints) } }
  public var showLinksOnHover: Bool { didSet { defaults.set(showLinksOnHover, forKey: Keys.showLinksOnHover) } }
  public var downloadsFolder: URL? { didSet { defaults.set(downloadsFolder?.path, forKey: Keys.downloadsFolder) } }

  public init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    colorScheme = defaults.string(forKey: Keys.colorScheme).flatMap(ColorScheme.init(rawValue:)) ?? .magic
    enableAnimations = defaults.object(forKey: Keys.enableAnimations) as? Bool ?? true
    orderedLockedTabList = defaults.object(forKey: Keys.orderedLockedTabList) as? Bool ?? false
    onlyColorLoadedTabIcons = defaults.object(forKey: Keys.onlyColorLoadedTabIcons) as? Bool ?? true
    enableAutomaticPageSuspension = defaults.object(forKey: Keys.enableAutomaticPageSuspension) as? Bool ?? true
    showURLInTitleBar = defaults.object(forKey: Keys.showURLInTitleBar) as? Bool ?? false
    enableAutoHideTopBar = defaults.object(forKey: Keys.enableAutoHideTopBar) as? Bool ?? false
    reduceHints = defaults.object(forKey: Keys.reduceHints) as? Bool ?? false
    showLinksOnHover = defaults.object(forKey: Keys.showLinksOnHover) as? Bool ?? false
    downloadsFolder = defaults.string(forKey: Keys.downloadsFolder).map { URL(fileURLWithPath: $0) }
  }

  /// Where earlier builds kept each preference: their earlier names.
  static let legacyKeys: [(key: String, legacy: String)] = [
      (Keys.colorScheme, "preferredColorScheme"),
      (Keys.enableAnimations, "enableAnimations"),
      (Keys.orderedLockedTabList, "orderedLockedTabList"),
      (Keys.onlyColorLoadedTabIcons, "onlyColorLoadedTabIcons"),
      (Keys.enableAutomaticPageSuspension, "enableAutomaticPageSuspension"),
      (Keys.showURLInTitleBar, "showUrlInTitleBar"),
      (Keys.enableAutoHideTopBar, "enableAutoHideTopbar"),
      (Keys.reduceHints, "reduceHints"),
      (Keys.showLinksOnHover, "showLinksOnHover"),
      (Keys.downloadsFolder, "downloadsFolderURL"),
  ]

  /// Earlier builds' values move to Dew's keys (once: the old keys go). "prefer60FPS" was stored inverted.
  static func moveLegacyKeys(in defaults: UserDefaults) {
    for (key, legacy) in legacyKeys {
      guard let value = defaults.object(forKey: legacy) else { continue }
      if defaults.object(forKey: key) == nil { defaults.set(value, forKey: key) }
      defaults.removeObject(forKey: legacy)
    }
    if let prefer60 = defaults.object(forKey: "prefer60FPS") as? Bool {
      if defaults.object(forKey: Keys.highRefreshRate) == nil { defaults.set(!prefer60, forKey: Keys.highRefreshRate) }
      defaults.removeObject(forKey: "prefer60FPS")
    }
  }

  public enum Keys {
    public static let colorScheme = "dew.preferences.colorScheme"
    public static let enableAnimations = "dew.preferences.animations"
    public static let orderedLockedTabList = "dew.preferences.lockedPagesFirst"
    public static let onlyColorLoadedTabIcons = "dew.preferences.onlyColorLoadedPageIcons"
    public static let enableAutomaticPageSuspension = "dew.preferences.pageSuspension"
    public static let showURLInTitleBar = "dew.preferences.urlInTitleBar"
    public static let enableAutoHideTopBar = "dew.preferences.autoHideTopBar"
    public static let reduceHints = "dew.preferences.reduceHints"
    public static let showLinksOnHover = "dew.preferences.linkAddressOnHover"
    public static let downloadsFolder = "dew.preferences.downloadsFolder"
    /// True is 120 FPS (earlier builds kept `prefer60FPS`, inverted).
    public static let highRefreshRate = "dew.preferences.highRefreshRate"
  }
}
