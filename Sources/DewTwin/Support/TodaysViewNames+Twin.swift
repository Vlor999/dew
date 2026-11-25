import AppKit
import DewCore

// Names of today's SwiftUI views that shared code the twin compiles calls (main from 22338ebc1): the twin
// leaves those views' files out, so it gives the names here, doing what the twin needs of them.

/// Today's `FindBarView` (Content/Feedback/FindBarView.swift) in AppKit: the commands open and close a page's find bar
/// through `setShown` (main 025b75468). Today's wraps the change in its 0.2 s slide; the twin's bar (`TwinFindBar`)
/// follows `isFinding` itself, so here it is only the write.
enum FindBarView {
  @MainActor static func setShown(_ shown: Bool, for find: any FindInPageState) {
    find.isFinding = shown
  }
}

/// Today's `SyncBrowserModalView` (Import/Views/SyncBrowserViews.swift): the import sheet's fixed height (main 3d58ca6ba),
/// which the command-bar track's import test reads.
enum SyncBrowserModalView {
  static let preferredHeight: CGFloat = 568
}
