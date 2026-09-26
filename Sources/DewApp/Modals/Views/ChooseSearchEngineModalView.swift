import DewCore
import SwiftUI

/// `.changeSearchEngine`: engines `SearchEngine.allCases.filter(\.usableAsDefault)`
/// (Google, ChatGPT, Perplexity, DuckDuckGo, Ecosia, Bing, Custom), labelled [1]…[7]. When the current engine is
/// already custom, the Custom row becomes "Edit custom search engine" and opens `.editCustomSearchEngine`; picking
/// the Custom row while not already custom also opens `.editCustomSearchEngine`; any other row sets
/// `env.settings.settings.preferredSearchEngine` directly.
struct ChooseSearchEngineModalView: View {
  @Environment(\.commandEnvironment) private var env

  private var engines: [SearchEngine] { SearchEngine.allCases.filter(\.usableAsDefault) }

  private var options: [ModalOption] {
    let current = env?.settings.settings.preferredSearchEngine
    return engines.enumerated().map { index, engine in
      if case .custom = engine, let current, case .custom = current {
        return ModalOption(title: "Edit custom search engine", icon: .symbol("magnifyingglass")) {
          env?.modals.present(.editCustomSearchEngine)
        }
      }
      return ModalOption(title: engine.displayTitle, subtitle: engine.displaySubtitle.isEmpty ? nil : engine.displaySubtitle,
                          icon: engine.icon, shortcutLabels: ["\(index + 1)"]) {
        if case .custom = engine {
          env?.modals.present(.editCustomSearchEngine)
        } else {
          env?.settings.settings.preferredSearchEngine = engine
        }
      }
    }
  }

  var body: some View {
    ModalSearchList(placeholder: "Choose a search engine", iconName: "magnifyingglass", celebratingCompletion: true, options: options)
  }
}

/// `.editCustomSearchEngine`. Empty query → "Go back" to the chooser; otherwise a
/// single row previewing the entered URL (favicon, capitalised site name or "Custom Engine", the template as
/// subtitle; `[searchTerms]` is appended automatically when the URL has a query without it) that saves the template.
struct EditCustomSearchEngineModalView: View {
  @Environment(\.commandEnvironment) private var env

  private var initialText: String {
    guard let engine = env?.settings.settings.preferredSearchEngine, case .custom(let template) = engine else { return "" }
    return template
  }

  var body: some View {
    ModalSearchList(
      placeholder: SearchEngine.google.searchURLTemplate,
      initialText: initialText,
      iconName: "magnifyingglass",
      celebratingCompletion: true,
      options: [],
      searchOptionsOverride: { query in
        guard !query.isEmpty else {
          return [ModalOption(title: "Go back", icon: .symbol("arrowshape.turn.up.backward.fill")) {
            env?.modals.present(.changeSearchEngine)
          }]
        }
        var query = query
        guard let url = URL(string: query) else { return [] }
        if let urlQuery = url.query, !urlQuery.isEmpty, !query.contains("[searchTerms]") {
          query += "[searchTerms]"
        }
        return [ModalOption(title: url.websiteName?.capitalizingFirstLetter() ?? "Custom Engine", subtitle: query,
                             icon: .favicon(page: url, fallback: "globe")) {
          env?.settings.settings.preferredSearchEngine = .custom(query)
        }]
      })
  }
}
