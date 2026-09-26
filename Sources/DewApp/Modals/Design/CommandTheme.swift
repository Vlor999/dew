import AppKit
import DewCore
import SwiftUI

/// Palette values the command bar and modals draw with, read from the shell's environment `Palette`
/// (`DewCore/DesignSystem`) — falling back to the static brand colours when no palette is injected (previews,
/// snapshots).
struct CommandTheme {
  var background: Color
  var accent: Color
  var accentAlt: Color
  var accentHereModifier: Color
  var isMagic: Bool

  @MainActor init(_ palette: Palette?) {
    background = palette?.background ?? .staticBackground
    accent = palette?.accent ?? .accentMain
    accentAlt = palette?.accentAlt ?? .accentSide
    accentHereModifier = palette?.accentHereModifier ?? Swatch.pink
    isMagic = palette?.setting == .magic
  }
}
