import DewCore
import SwiftUI

/// `.editLockedUrl(tabID:)`: a hint pill ("Reset this locked page to the link below" 🔒,
/// shown after 0.5 s, fading in over 0.5 s) above a list modal prefilled with the tab's locked URL. No row while the
/// text equals the current locked URL; otherwise a single "Save locked URL" row commits via `context.editLockedURL`.
struct EditLockedUrlModalView: View {
  @Environment(\.commandEnvironment) private var env
  let tabID: UUID

  private var tab: TabSummary? { env?.context.tab(tabID) }
  private var lockedURLString: String { tab?.lockedURL?.absoluteString ?? "" }

  var body: some View {
    ModalSearchList(
      initialText: tab?.lockedURL?.absoluteString,
      style: .compact,
      iconName: "lock.doc",
      celebratingCompletion: true,
      primary: tab.map { !$0.isInSideView } ?? true,
      options: [],
      searchOptionsOverride: { text in
        guard text != lockedURLString else { return [] }
        return [ModalOption(title: "Save locked URL", icon: .symbol("")) {
          env?.context.editLockedURL(tabID, urlString: text)
        }]
      },
      hint: ModalHintPill(title: "Reset this locked page to the link below", icon: "🔒", showAfter: 0.5, fadeInDuration: 0.5))
  }
}
