import AppKit
import DewCore

/// The Dew Agent view's web view under today's name (DewAgentHTMLView.swift's `LockedWebView`), for the suites that look it up in
/// `DewAgentHTMLWebView.live` (DewAgentTests).
typealias LockedWebView = TwinLockedWebView

/// The file question's card (Content/Modals/AgentFileModalView.swift) under today's name, for UIDewCDPTests, which reads
/// its text: the twin's card is a `TwinPromptCard` (TwinG3ContentModals.swift's `.agentFiles`), its words `TwinAgentText`.
@MainActor
enum AgentFileModalView {
  /// The most files named; the rest are counted.
  static var shown: Int { TwinAgentText.filesShown }

  /// "report.pdf in ~/Documents" a line, then "and 3 more", then what Allow covers.
  static func text(_ question: AgentFileQuestion) -> String { TwinAgentText.filesText(question) }
}
