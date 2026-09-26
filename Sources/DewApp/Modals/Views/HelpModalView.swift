import DewCore
import SwiftUI

/// `.help`: Report a problem, Suggest an idea and Your reports come first and open
/// Dew's own report sheets; "Shortcuts cheat sheet" toggles the cheat sheet side view;
/// "Restart walkthrough" restarts the walkthrough; "Search all Dew functions" presents Lazy Search filtered to commands.
struct HelpModalView: View {
  @Environment(\.commandEnvironment) private var env

  private var reportsSubtitle: String { "See what you've sent and the Dew team's answers." }

  private var options: [ModalOption] {
    [
      ModalOption(title: "Report a problem", subtitle: "Tell the Dew team what went wrong.",
                  icon: .symbol("exclamationmark.bubble.fill"), shortcutLabels: ["1"]) {
        env?.run(.openFeedbackForm)
      },
      ModalOption(title: "Suggest an idea", subtitle: "Tell the Dew team what you'd like Dew to do.", icon: .symbol("lightbulb.fill"),
                  shortcutLabels: ["2"]) {
        env?.run(.suggestIdea)
      },
      ModalOption(title: "Your reports", subtitle: reportsSubtitle, icon: .symbol("tray.full.fill"), shortcutLabels: ["3"]) {
        env?.run(.showReports)
      },
      ModalOption(title: "Shortcuts cheat sheet", icon: .symbol("keyboard"), shortcutLabels: ["4"]) {
        env?.run(.toggleCheatSheet)
      },
      ModalOption(title: "Restart walkthrough", icon: .symbol("checklist"), shortcutLabels: ["5"]) {
        env?.run(.restartWalkthrough)
      },
      ModalOption(title: "Search all Dew functions", icon: .symbol("square.2.stack.3d"),
                  shortcutLabels: env?.shortcuts.displayShortcut(for: .lazySearchCommands)?.strings ?? []) {
        env?.run(.lazySearchCommands)
      },
    ]
  }

  var body: some View {
    ModalSearchList(placeholder: "What are you looking for?", iconName: "questionmark.circle.fill",
                    celebratingCompletion: true, maxContentHeight: 390, options: options)
  }
}
