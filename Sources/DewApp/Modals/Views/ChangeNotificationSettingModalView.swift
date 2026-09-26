import DewCore
import SwiftUI

/// `.changeNotificationSetting`: rows from `WebNotificationSetting`
/// (icon/title/text already on the enum in `CommandContextTypes.swift`), setting `context.notificationSetting`.
struct ChangeNotificationSettingModalView: View {
  @Environment(\.commandEnvironment) private var env

  private var options: [ModalOption] {
    WebNotificationSetting.allCases.enumerated().map { index, setting in
      ModalOption(title: setting.title, subtitle: setting.text, icon: .symbol(setting.icon), shortcutLabels: ["\(index + 1)"]) {
        env?.context.notificationSetting = setting
      }
    }
  }

  var body: some View {
    ModalSearchList(placeholder: "Choose your notification settings", iconName: "bell.circle.fill", celebratingCompletion: true, options: options)
  }
}
