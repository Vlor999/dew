import AppKit
import DewCore

extension AppExtras {
  static var hints: (any HintsExtras)? { object as? any HintsExtras }
}

/// What tips and the walkthrough read of Dew Agent and the agents working in Dew: their questions and marks on pages,
/// Tidy, Ask Dew's panel and field, and Set Up with Dew's setup running out of sight. Without them (nil) no agent is ever
/// on a page, Tidy never asks Dew, and the walkthrough leaves its Ask Dew and Set Up with Dew steps out.
@MainActor
protocol HintsExtras: AnyObject {
  /// An agent's question came (`asked`), or was answered from Lazy Search (`answeredFromSearch`); nil stops both.
  func watchAgents(asked: (@MainActor () -> Void)?, answeredFromSearch: (@MainActor () -> Void)?)
  /// Whether an agent's mark or question is on one of `tabIDs`.
  func agentShows(on tabIDs: [UUID]) -> Bool
  /// An agent's question waits for the person somewhere.
  var agentQuestionWaiting: Bool { get }
  /// An agent has its mark on a page somewhere.
  var agentMarksShown: Bool { get }
  /// The thread Dew Agent's panel in `app` shows, if it shows one.
  func panelThread(in app: AppState) -> UUID?
  /// The thread Dew Agent's panel in `app` shows has something in it (asked, or on its way).
  func panelThreadHasWords(in app: AppState) -> Bool
  /// Dew Agent's panel opens in `app` (`showPanel`), or in it on its list (`openPanel`, `list`).
  func showAskDew(in app: AppState, list: Bool)
  /// Set Up with Dew starts in `app`; `answered` runs once it's settled. False with no chat.
  func startSetup(in app: AppState, answered: @escaping @MainActor () -> Void) -> Bool
  /// Ask Dew's field has the keyboard in `app`.
  func askFieldFocused(in app: AppState) -> Bool
  /// Ask Dew's field stops wanting the keyboard in `app`.
  func letGoOfAskField(in app: AppState)
}

/// Onboarding's setup as the walkthrough reads it (`HintsExtras.backgroundSetup`).
struct TourBackgroundSetup {
  var chatID: UUID?
}
