import DewCore
import SwiftUI

/// Workspace tile (`WorkspaceRow`): 38×38 r10 continuous, icon 24, badges. STUB.
struct WorkspaceTileView: View {
  let workspace: Workspace
  let isSelected: Bool
  let isDropTarget: Bool
  let isDragPlaceholder: Bool
  /// ⌘-hold number hint (1…9) or nil.
  let number: Int?
  var body: some View {
    RoundedRectangle(cornerRadius: 10, style: .continuous)
      .fill(isSelected || isDropTarget ? Color.accentComplement.opacity(0.25) : .clear)
      .overlay(Text(workspace.icon ?? "•").font(.system(size: 18, weight: .medium)))
      .frame(width: 38, height: 38)
  }
}

/// "+" create-workspace button. STUB.
struct WorkspaceCreateButtonView: View {
  let isHighlighted: Bool
  let hasWorkspaces: Bool
  var body: some View {
    Image(systemName: "plus").font(.title.weight(.medium)).imageScale(.small).foregroundStyle(.secondary)
      .frame(width: 38, height: 38)
  }
}

/// Workspace title header: title button / inline rename, icon button, gear, pinned extensions. STUB.
struct WorkspaceTitleView: View {
  let workspace: Workspace
  var body: some View {
    Text(workspace.displayTitle).font(.title2.weight(.medium)).lineLimit(1).padding(.leading, 4).frame(height: 35, alignment: .leading)
  }
}

/// Sidebar footer: last-save (stub), gift / help / cheat-sheet buttons. STUB.
struct SidebarFooterView: View {
  var body: some View { EmptyView() }
}

/// Tile preview while dragging a workspace. STUB.
struct WorkspaceDragPreviewView: View {
  let workspace: Workspace
  var body: some View { WorkspaceTileView(workspace: workspace, isSelected: true, isDropTarget: false, isDragPlaceholder: false, number: nil) }
}
