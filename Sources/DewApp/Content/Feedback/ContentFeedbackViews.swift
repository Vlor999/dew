import DewCore
import SwiftUI

/// Native error page. STUB.
struct ErrorPageView: View {
  let tab: BrowserTab
  let error: LoadError
  var body: some View {
    VStack(spacing: 25) {
      Text("🙃").font(.system(size: 50, weight: .bold))
      Text("Something is going on…").font(.system(size: 28, weight: .bold))
    }
  }
}

/// New page / empty workspace background: daily wallpaper (bundled fallback). STUB.
struct NewPageBackgroundView: View {
  var body: some View { Color.black }
}

/// Toast stack, bottom-centre, 350 wide. STUB.
struct ToastStackView: View {
  var body: some View { EmptyView() }
}

/// Find-in-page bar. STUB.
struct FindBarView: View {
  let tab: BrowserTab
  var body: some View { EmptyView() }
}

/// Placeholder shown in the pane while the page lives in a mini-window. STUB.
struct PoppedOutPlaceholderView: View {
  let tab: BrowserTab
  var body: some View { Text("Page open in mini-window") }
}
