import DewCore
import SwiftUI

/// One page row: 40 pt pitch, 36 pt pill (r10), icon slot 25, title .body, trailing actions,
/// hover tint, ⋯/lock after 0.3 s, active pill doubling as load progress. STUB.
///
/// Inputs are computed by the list (cheap, equatable); everything else is read from observable models.
struct TabRowView: View {
  let tab: BrowserTab
  let section: TabListSection
  /// Rendered as a sub-page (override while dragging).
  let isSubTab: Bool
  /// This row is the drag placeholder (dragged tab at its projected slot).
  let isDragPlaceholder: Bool
  @Environment(AppState.self) private var app

  var body: some View {
    HStack(spacing: 5) {
      Text(tab.titleForTabRow).font(.body).lineLimit(1)
      Spacer()
    }
    .padding(.horizontal, 5)
    .frame(height: 36)
    .padding(.vertical, 2)
    .padding(.leading, isSubTab ? 30 : 0)
    .opacity(isDragPlaceholder ? 0.3 : 1)
  }
}
