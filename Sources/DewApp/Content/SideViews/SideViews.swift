import DewCore
import SwiftUI

/// Right-panel side views. STUBS.
struct SplitScreenHomeView: View {
  var body: some View { Text("New Side Page") }
}

struct DownloadsSideView: View {
  var body: some View { Text("Downloads") }
}

struct ExtensionsSideView: View {
  var body: some View { Text("My Extensions") }
}

/// Mini-window header chrome: 35 pt header over glass. STUB.
struct MiniWindowHeaderView: View {
  let tab: BrowserTab
  let onClose: () -> Void
  var body: some View { Text(tab.titleForTabRow) }
}
