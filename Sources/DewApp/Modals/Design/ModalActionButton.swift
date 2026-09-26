import DewCore
import SwiftUI

/// Colours of modal action buttons.
enum ModalActionButtonColors {
  static func background(_ style: ModalButton.Style, theme: CommandTheme) -> Color {
    switch style {
    case .mainAction: return theme.accent
    case .secondaryAction: return theme.accent.cmdSaturatedLightened(saturate: 5, lighten: 7)
    case .cancelAction, .surpriseDanger: return theme.background.cmdHighlighted(.low)
    case .touchIdAction: return .primary
    case .slackAction: return Color(nsColor: NSColor(srgbHex: "#441949"))
    case .mildDanger: return CommandColors.mildDanger
    }
  }

  static func hoveredBackground(_ style: ModalButton.Style, theme: CommandTheme) -> Color {
    switch style {
    case .mainAction, .secondaryAction: return background(style, theme: theme).cmdHighlighted(.low)
    case .cancelAction: return theme.background.cmdHighlighted(.mild)
    case .touchIdAction: return Color.primary.opacity(0.8)
    case .slackAction: return Color(nsColor: NSColor(srgbHex: "#441949")).opacity(0.8)
    case .mildDanger, .surpriseDanger: return CommandColors.mildDanger.opacity(0.8)
    }
  }

  static func foreground(_ style: ModalButton.Style, theme: CommandTheme) -> Color {
    switch style {
    case .mainAction, .secondaryAction, .mildDanger: return theme.background
    case .cancelAction, .surpriseDanger: return Color.secondary.opacity(0.7)
    case .touchIdAction: return CommandColors.staticBackground
    case .slackAction: return .white
    }
  }

  static func hoveredForeground(_ style: ModalButton.Style, theme: CommandTheme) -> Color {
    style == .surpriseDanger ? theme.background : foreground(style, theme: theme)
  }
}

/// Old `ButtonStyles.Standard` configured as an action button: radius 8, 13 pt semibold, padding 15×12, press 0.98.
struct ModalActionButtonStyle: ButtonStyle {
  @Environment(\.commandTheme) private var theme
  let style: ModalButton.Style
  @State private var hovered = false

  func makeBody(configuration: Configuration) -> some View {
    let background = ModalActionButtonColors.background(style, theme: theme)
    let hoveredBackground = ModalActionButtonColors.hoveredBackground(style, theme: theme)
    let current = configuration.isPressed ? hoveredBackground.cmdHighlighted(.low) : hovered ? hoveredBackground : background
    configuration.label
      .font(.system(size: 13, weight: .semibold))
      .foregroundColor(hovered ? ModalActionButtonColors.hoveredForeground(style, theme: theme) : ModalActionButtonColors.foreground(style, theme: theme))
      .padding(.horizontal, 15)
      .padding(.vertical, 12)
      .background(current)
      .contentShape(Rectangle())
      .clipShape(RoundedRectangle(cornerRadius: 8, style: .circular))
      .scaleEffect(configuration.isPressed ? 0.98 : 1)
      .cmdHover { hovered = $0 }
      .animation(.interactiveSpring(), value: hovered)
      .animation(configuration.isPressed ? .interactiveSpring() : .spring(response: 0.2, dampingFraction: 0.3), value: configuration.isPressed)
  }
}

/// One modal button with keycap hints ("return" for main, "esc" for cancel; others on hover).
struct ModalActionButtonView: View {
  @Environment(\.commandTheme) private var theme
  let button: ModalButton
  let skinny: Bool
  /// Injected after the button's own action (sensitive operations dismiss after acting).
  var afterAction: (() -> Void)?
  @State private var hovering = false

  private var triggerShortcuts: [String] {
    guard button.shortcutEnabled else { return [] }
    if button.keyboardShortcuts.isEmpty {
      switch button.style {
      case .mainAction: return ["return"]
      case .cancelAction: return ["esc"]
      default: return []
      }
    }
    return button.keyboardShortcuts
  }

  @ViewBuilder private var hints: some View {
    if hovering || [.mainAction, .cancelAction].contains(button.style), !triggerShortcuts.isEmpty {
      HStack(spacing: 0) {
        ForEach(Array(triggerShortcuts.enumerated()), id: \.offset) { _, token in
          KeycapView(token: token, highlighted: hovering, size: 17, style: .actionButton(button.style))
        }
      }
    }
  }

  var body: some View {
    let button = Button {
      self.button.action()
      afterAction?()
    } label: {
      HStack(spacing: 0) {
        if skinny {
          hints.opacity(0).padding(.trailing, 5).frame(minWidth: 0).layoutPriority(-1)
          Spacer(minLength: 0)
        }
        if let icon = self.button.icon {
          IconGlyph(icon: icon, font: .system(size: 12), size: 15).frame(width: 20, height: 15)
        }
        Text(self.button.title).lineLimit(1)
        if skinny { Spacer(minLength: 0) }
        hints.padding(.leading, 5)
      }
      .frame(maxWidth: skinny ? .infinity : nil)
    }
    .frame(minWidth: skinny ? 200 : nil, maxWidth: skinny ? .infinity : nil)
    .buttonStyle(ModalActionButtonStyle(style: self.button.style))
    .cmdHover { hovering = $0 }

    if self.button.shortcutEnabled {
      button.keyboardShortcut(self.button.style == .cancelAction ? .cancelAction : .defaultAction)
    } else {
      button
    }
  }
}
