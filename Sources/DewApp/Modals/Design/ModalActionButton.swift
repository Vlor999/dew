import DewCore
import SwiftUI

/// One modal button: design-system `ActionButtonStyle` plus keycap hints ("return" for
/// the main action, "esc" for cancel; other buttons show theirs on hover). Skinny modals reserve an invisible copy of
/// the hints on the leading side to keep the title centred.
struct ModalActionButtonView: View {
  @Environment(Palette.self) private var palette: Palette?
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
    .buttonStyle(ActionButtonStyle(self.button.style))
    .cmdHover { hovering = $0 }

    if self.button.shortcutEnabled {
      button.keyboardShortcut(self.button.style == .cancelAction ? .cancelAction : .defaultAction)
    } else {
      button
    }
  }
}
