import DewCore
import SwiftUI

/// A keycap. Input is a shortcut token: modifiers `shift command control option function`,
/// key names (`arrow.up`, `space`, `escape`, `return`, `tab`…) or a character.
struct KeycapView: View {
  enum Style: Equatable {
    case primary, secondary, plain, text
    case actionButton(ModalButton.Style)
  }

  @Environment(Palette.self) private var palette: Palette?
  private var theme: CommandTheme { CommandTheme(palette) }

  let token: String
  var highlighted = false
  var poppedOut = false
  var size: CGFloat = 24
  var style: Style = .primary
  var filled = true

  /// Keycaps for a shortcut token list: ⇧/→ combos use the secondary (split-screen) style.
  static func style(for tokens: [String]) -> Style {
    tokens.contains("shift") || tokens.contains("arrow.right") ? .secondary : .primary
  }

  private var symbol: String {
    switch token {
    case " ": return "space"
    case "\t": return "tab"
    case "\r": return "return"
    case "\u{7F}": return "delete.left"
    case "function": return "globe"
    case ">": return "chevron.right"
    case "<": return "chevron.left"
    case "→", "\u{F703}": return "arrow.right"
    case "←", "\u{F702}": return "arrow.left"
    case "↑", "\u{F700}": return "arrow.up"
    case "↓", "\u{F701}": return "arrow.down"
    case "+": return "plus"
    case "-": return "minus"
    case "?": return "questionmark"
    case "!": return "exclamationmark"
    case "$": return "dollarsign"
    case "@": return "at"
    case "click": return "cursorarrow.rays"
    default: return token.lowercased()
    }
  }

  private enum Kind { case singleCharacter, slash, symbol, special }

  private var kind: Kind {
    let s = symbol
    if [";", "[", "]", ",", "space", "tab", "esc", "shift"].contains(s) { return .special }
    if s == "/" { return .slash }
    if s.count == 1 || s.allSatisfy(\.isNumber) { return .singleCharacter }
    return .symbol
  }

  private var isActionButton: Bool { if case .actionButton = style { return true }; return false }

  private var fontSize: CGFloat {
    if isActionButton { return 13 }
    switch kind {
    case .special, .symbol: return size * 0.7
    case .singleCharacter, .slash: return size * 0.75
    }
  }

  private var backgroundColor: Color {
    if poppedOut { return theme.background }
    switch style {
    case .primary: return theme.accent.highlighted(highlighted ? .mild : nil)
    case .secondary: return theme.accentAlt.highlighted(highlighted ? .mild : nil)
    case .plain: return Color.secondary.opacity(0.7)
    case .text, .actionButton: return .clear
    }
  }

  private var foregroundColor: Color {
    switch style {
    case .primary, .secondary:
      if poppedOut {
        switch style {
        case .primary: return theme.accent.highlighted(highlighted ? .mild : nil)
        default: return theme.accentAlt.highlighted(highlighted ? .mild : nil)
        }
      }
      return theme.background.highlighted(highlighted ? .low : nil)
    case .text, .plain:
      return highlighted ? .primary : .secondary
    case .actionButton(let buttonStyle):
      return ActionButtonStyle.colors(for: buttonStyle, background: theme.background, accent: theme.accent).foreground.opacity(highlighted ? 1 : 0.5)
    }
  }

  var body: some View {
    ZStack {
      if !isActionButton {
        Image(systemName: "square.fill")
          .foregroundColor(.clear)
          .font(.system(size: size, weight: .regular, design: .monospaced))
      }

      Group {
        if filled {
          RoundedRectangle(cornerRadius: 3, style: .continuous)
        } else {
          RoundedRectangle(cornerRadius: 3, style: .continuous).stroke(style: StrokeStyle(lineWidth: 1.5))
        }
      }
      .padding(.vertical, 1)
      .foregroundColor(backgroundColor)
      .frame(height: size)
      .frame(maxWidth: .infinity)
      .layoutPriority(-1)

      Group {
        switch kind {
        case .singleCharacter:
          Text(symbol.uppercased())
            .font(.system(size: fontSize, weight: .medium, design: .rounded))
            .kerning(-0.75)
        case .slash:
          Image(systemName: "minus")
            .font(.system(size: fontSize, weight: .medium, design: .rounded))
            .rotationEffect(.degrees(120))
        case .symbol:
          Image(systemName: symbol)
            .font(.system(size: fontSize, weight: .bold, design: .rounded))
        case .special:
          Text(symbol)
            .font(.system(size: fontSize, weight: .medium, design: .rounded))
            .padding(.bottom, isActionButton ? 0 : 2)
            .padding(.horizontal, isActionButton ? 0 : 5)
        }
      }
      .foregroundColor(filled ? foregroundColor : backgroundColor)
      .lineLimit(1)
      .padding(isActionButton ? 0 : 1)
    }
    .modifier(PoppedOutShadow(active: poppedOut))
    .padding(.horizontal, style == .text ? 0 : 2)
  }
}

private struct PoppedOutShadow: ViewModifier {
  let active: Bool
  func body(content: Content) -> some View {
    if active {
      content.compositingGroup()
        .shadow(color: .black.opacity(0.02), radius: 2)
        .shadow(color: .primary.opacity(0.5), radius: 1, x: 0, y: 1)
        .shadow(color: .black.opacity(0.02), radius: 2)
    } else {
      content
    }
  }
}

/// A row of keycaps.
struct KeycapRow: View {
  let tokens: [String]
  var size: CGFloat = 24
  var style: KeycapView.Style?
  var highlighted = false
  var filled = true

  var body: some View {
    HStack(spacing: 0) {
      ForEach(Array(tokens.enumerated()), id: \.offset) { _, token in
        KeycapView(token: token, highlighted: highlighted, size: size, style: style ?? KeycapView.style(for: tokens), filled: filled)
      }
    }
  }
}
