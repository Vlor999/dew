import DewCore
import SwiftUI

/// Section header (`TabListDivider`): 14 pt medium, padding h10 t8 b2, height 34. STUB.
struct TabListDividerView: View {
  let section: TabListSection
  var body: some View {
    Text(section.rawValue.capitalized).font(.system(size: 14, weight: .medium)).foregroundStyle(.secondary)
      .padding(.horizontal, 10).padding(.top, 8).padding(.bottom, 2).frame(height: 34, alignment: .bottomLeading)
  }
}

/// "Drop a page here …" (`EmptyTabsDropArea`). STUB.
struct EmptyTabsDropAreaView: View {
  let section: TabListSection
  let isTargeted: Bool
  var body: some View {
    Text("Drop a page here").font(.body.weight(.medium)).padding(18).frame(maxWidth: .infinity)
      .background(RoundedRectangle(cornerRadius: 5).fill(Color.accentMain.opacity(0.1))).padding(.top, 5)
  }
}

/// "New Page" / "New Side Page" button (`CreatePageButton`); section nil = empty-workspace button. STUB.
struct CreatePageButtonView: View {
  let section: TabListSection?
  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: "plus").font(.title3.weight(.medium)).frame(width: 15)
      Text(section == .side ? "New Side Page" : "New Page").foregroundStyle(.secondary)
    }
    .padding(.leading, 10).frame(height: 36).padding(.vertical, 2).opacity(0.4)
  }
}

/// Floating drag preview: row card ≤ 250 wide, count badge; morphs into a mini-window mock
/// outside the window. STUB.
struct TabDragPreviewView: View {
  let session: TabDragSession
  let width: CGFloat
  var body: some View {
    Text(session.draggingTab.titleForTabRow).padding(.horizontal, 10).frame(width: width, height: 36, alignment: .leading)
      .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.staticBackground))
  }
}
