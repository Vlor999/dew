import DewCore
import SwiftUI

/// `.changePreferredColorScheme`: rows ☀️ Light [1], 🌙 Dark [2],
/// 💻 System [3], 🔮 Magic [4] from `ColorSchemeSetting`, setting `context.colorScheme`.
struct ChangePreferredColorSchemeModalView: View {
  @Environment(\.commandEnvironment) private var env

  private var options: [ModalOption] {
    ColorSchemeSetting.allCases.enumerated().map { index, setting in
      ModalOption(title: setting.title, subtitle: setting.subtitle.isEmpty ? nil : setting.subtitle,
                  icon: .symbol(setting.icon), shortcutLabels: ["\(index + 1)"]) {
        env?.context.colorScheme = setting
      }
    }
  }

  var body: some View {
    ModalSearchList(fixedPlaceholder: "Change color scheme to", iconName: "arrow.up.arrow.down", celebratingCompletion: true, options: options)
  }
}
