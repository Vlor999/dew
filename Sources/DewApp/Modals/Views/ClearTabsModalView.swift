import DewCore
import SwiftUI

/// `.clearTabs` ("Free pages"): unload the web content of every loaded tab in a set of
/// workspaces to free RAM (`context.freeTabs(inWorkspaces:)`), keeping the tab models.
struct ClearTabsModalView: View {
  @Environment(\.commandEnvironment) private var env

  private var visibleWorkspaceIDs: [UUID] { env?.context.visibleWorkspaces.map(\.id) ?? [] }
  private var currentWorkspaceID: UUID? { env?.context.currentWorkspaceID }

  private var options: [ModalOption] {
    let all = visibleWorkspaceIDs
    let current = currentWorkspaceID.map { [$0] } ?? []
    let others = all.filter { $0 != currentWorkspaceID }
    return [
      ModalOption(title: "this workspace", icon: .symbol("arrow.triangle.2.circlepath"), shortcutLabels: ["1"]) {
        env?.context.freeTabs(inWorkspaces: current)
      },
      ModalOption(title: "all other workspaces", icon: .symbol("arrow.triangle.2.circlepath"), shortcutLabels: ["2"]) {
        env?.context.freeTabs(inWorkspaces: others)
      },
      ModalOption(title: "all workspaces", icon: .symbol("arrow.triangle.2.circlepath"), shortcutLabels: ["3"]) {
        env?.context.freeTabs(inWorkspaces: all)
      },
    ]
  }

  var body: some View {
    ModalSearchList(fixedPlaceholder: "Free pages in", iconName: "bolt.fill", celebratingCompletion: true, options: options)
  }
}
