import DewCore
import SwiftUI

/// Top bar: custom traffic lights, sidebar toggle, clean-up, Lazy Search, back/forward, title pill,
/// focus/DewAgent/downloads/split buttons. STUB.
struct TopBarView: View {
  let geometry: ShellGeometry
  @Environment(AppState.self) private var app
  @Environment(Palette.self) private var palette

  var body: some View {
    HStack(spacing: 10) {
      TrafficLightsView().padding(.leading, 15)
      Spacer()
      Text(app.focusedTab?.titleForTabRow ?? "").font(.body.weight(.medium))
      Spacer()
    }
    .frame(height: 30)
    .padding(.top, 10)
    .padding(.bottom, 8)
  }
}

