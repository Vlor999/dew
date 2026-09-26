import DewCore
import SwiftUI

/// Renders the modals (confirmations, page prompts). STUB.
struct PromptModalView: View {
  let modal: ModalPresenter.Modal
  @Environment(AppState.self) private var app
  var body: some View {
    VStack { Text("Modal") }.frame(width: 350, height: 150).background(Color.staticBackground)
  }
}

/// Floating action bar above the popup modal (✓ done · pop-out · send to side). STUB.
struct PopupActionBar: View {
  let onDone: () -> Void
  let onPopOut: () -> Void
  let onSendToSide: () -> Void
  var body: some View { EmptyView() }
}
