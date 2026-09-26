import Foundation

/// Shelves' commands come with their sheet and saving; until then there are none.
extension Commands {
  static var shelves: [CommandDefinition] { [] }
}

extension ShortcutStore {
  /// The keys Shelves names for saving: a ⌘ one when the command has one (⌘S works with single keys off, and on any
  /// page that doesn't keep ⌘S).
  public func commandKeyShortcut(for command: CommandID) -> Shortcut? {
    shortcuts(for: command).first { $0.modifiers.contains(.command) && !isDisabled($0) }
  }
}

extension ShelfItem {
  /// Pages Shelves keeps: web pages (not Dew's own, not a blank page).
  public static func canSave(_ url: URL) -> Bool {
    guard let scheme = url.scheme?.lowercased() else { return false }
    return (scheme == "https" || scheme == "http") && url.host?.isEmpty == false
  }
}
