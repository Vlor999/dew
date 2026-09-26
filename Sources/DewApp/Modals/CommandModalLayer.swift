import DewCore
import SwiftUI

/// The command system's modal layer: backdrop, then the current modal
/// centred horizontally at its width / top offset (`ModalLayout`) below the top bar, with `withElevation(.high)`.
/// Put it above the window content (below toasts). Popups are rendered by the shell's own modal layer.
struct CommandModalLayer: View {
  let system: CommandSystem
  let windowSize: CGSize
  var topBarHeight: CGFloat = 0

  var body: some View {
    let modals = system.env.modals
    ZStack(alignment: .top) {
      if let modal = modals.modal, !modal.isPopup, !modals.showingInMiniWindow {
        ModalBackdrop(blur: system.env.settings.settings.allowBlurBehindModals && modals.blurBackground) {
          modals.clickOut(keyboardShortcut: false)
        }
        .transition(.asymmetric(insertion: .opacity.animation(.slowSmooth), removal: .opacity.animation(.fastSnap)))

        let dimensions = ModalLayout.dimensions(for: modal)
        CommandModalContent(system: system, modal: modal, modalID: modals.modalID, windowSize: windowSize)
          .id(modals.modalID)
          .frame(width: dimensions.width.map { min($0, windowSize.width) }, height: dimensions.height)
          .compositingGroup()
          .withElevation(.high)
          .padding(.top, ModalLayout.topOffset(for: modal, windowHeight: windowSize.height))
          .padding(.top, ModalLayout.addsTopBarHeight(modal) ? topBarHeight : 0)
      }
    }
    .frame(width: windowSize.width, height: windowSize.height, alignment: .top)
    .environment(\.commandEnvironment, system.env)
    .environment(\.commandImageCache, system.imageCache)
  }
}

/// Backdrop: luminosity tone + darken, or (Preferences › Advanced "Blur Background behind the Lazy Search") a 60 pt
/// blur that clears while the pointer rests on it (peek), restored on exit. Click → click-out.
struct ModalBackdrop: View {
  var blur: Bool
  let tap: () -> Void
  @State private var peeking = false
  @State private var peekEnabled = false
  @State private var hoverTask: Task<Void, Never>?

  var body: some View {
    ZStack {
      if blur {
        GlassEffect(blendingMode: .withinWindow, toned: false, blurRadius: 60)
          .saturation(1.4)
          .opacity(peeking ? 0 : 1)
          .animationWrapper(peeking ? .slowSmooth : .fastSnap, value: peeking)
      } else {
        Color.dynamic(light: Color(white: 0.6), dark: Color(white: 0.4)).opacity(0.3).blendMode(.luminosity)
        DarkerSurface()
      }
    }
    .contentShape(Rectangle())
    .onTapGesture(perform: tap)
    .onHover { hovering in
      hoverTask?.cancel()
      guard blur, peekEnabled else { return }
      if hovering {
        hoverTask = Task { @MainActor in
          do { try await Task.sleep(nanoseconds: 100_000_000) } catch { return }
          peeking = true
        }
      } else {
        peeking = false
      }
    }
    .task {
      try? await Task.sleep(nanoseconds: 100_000_000)
      peekEnabled = true
    }
  }
}

/// `ModalSwitch`: the view for each modal case.
struct CommandModalContent: View {
  let system: CommandSystem
  let modal: Modal
  let modalID: UUID
  let windowSize: CGSize

  private var env: CommandEnvironment { system.env }

  var body: some View {
    switch modal {
    case .lazySearch(let request):
      LazySearchView(model: system.lazySearchModel(modalID: modalID, request: request))

    case .sensitiveOperation(let operation):
      ModalDialogView(title: operation.title ?? "Are you sure?", icon: operation.icon ?? .symbol("key.fill"), text: operation.message,
                      buttons: Self.sensitiveButtons(operation.buttons, dismiss: { [env] in env.modals.dismiss() }),
                      style: operation.large ? .wide : .skinny)

    case .modalAlert(let content, let large):
      ModalDialogView(title: content.title, icon: content.icon, text: content.text, horizontalFlipIcon: content.horizontalFlipIcon,
                      buttons: content.buttons, style: large ? .wide : .skinny)

    case .quitting:
      ModalDialogView(title: "Quitting Dew?", icon: .symbol("👋"), text: "Hold or double tap ⌘Q to quit the app.",
                      keyboardShortcuts: ["command", "Q"])

    case .setSearchEngine(let engine):
      ModalDialogView(title: "Change default search engine", icon: engine.icon, text: "Set **\(engine.name)** as your default search engine?",
                      buttons: [
                        ModalButton(title: "Use \(engine.name) as default!", style: .mainAction) { [env] in
                          env.settings.settings.preferredSearchEngine = engine
                          env.modals.dismiss()
                        },
                        ModalButton(title: "Cancel", style: .cancelAction) { [env] in env.modals.dismiss() },
                      ])

    case .displayCapturePermissionPrompt(let host, let share, let deny):
      ModalDialogView(title: "Share your screen?", icon: .symbol("rectangle.inset.filled.on.rectangle"),
                      text: "\(host) is requesting to share your screen",
                      buttons: [
                        ModalButton(title: share.title, style: .mainAction, action: share.injecting { [env] in env.modals.dismiss() }.action),
                        ModalButton(title: deny.title, style: .cancelAction, action: deny.injecting { [env] in env.modals.dismiss() }.action),
                      ])

    case .deleteWorkspace(let selection):
      let copy = AlertCatalogue.deleteWorkspace(selection, context: env.context)
      ModalDialogView(title: "Are you sure?", icon: .symbol("trash.fill"), iconColor: .mildDanger, text: copy.text, buttons: [
        ModalButton(title: copy.mainTitle, style: .mildDanger) { [env] in Self.deleteWorkspaces(selection, env: env) },
        ModalButton(title: "Cancel", style: .cancelAction) { [env] in env.modals.present(.archivedWorkspaces) },
      ])

    default:
      ModalStubView(title: modal.screenName)
    }
  }

  /// Old `sensitiveOperation` wrapper: every button dismisses after acting, empty titles become "Yes, continue", and a
  /// "Cancel" button is appended when none exists.
  static func sensitiveButtons(_ buttons: [ModalButton], dismiss: @escaping @MainActor () -> Void) -> [ModalButton] {
    var result = buttons.map { button -> ModalButton in
      var copy = button.injecting(dismiss)
      if copy.title.isEmpty { copy.title = "Yes, continue" }
      return copy
    }
    if !result.contains(where: { $0.style == .cancelAction }) {
      result.append(ModalButton(title: "Cancel", style: .cancelAction, action: dismiss))
    }
    return result
  }

  static func deleteWorkspaces(_ selection: DeleteWorkspaceSelection, env: CommandEnvironment) {
    let ctx = env.context
    switch selection {
    case .single(let id):
      ctx.deleteWorkspace(id, undoable: false)
      if ctx.archivedWorkspaces.isEmpty { env.modals.dismiss() } else { env.modals.present(.archivedWorkspaces) }
    case .multiple:
      for workspace in ctx.archivedWorkspaces { ctx.deleteWorkspace(workspace.id, undoable: false) }
      env.modals.dismiss()
    }
  }
}

/// Placeholder for modals not ported yet (clearly labelled; replaced one by one).
struct ModalStubView: View {
  @Environment(\.commandEnvironment) private var env
  let title: String
  var body: some View {
    ModalDialogView(title: title, icon: .symbol("hammer.fill"), text: "This screen isn't available in this build yet.",
                    buttons: [ModalButton(title: "Got it!", style: .mainAction) { [env] in env?.modals.dismiss() }])
  }
}
