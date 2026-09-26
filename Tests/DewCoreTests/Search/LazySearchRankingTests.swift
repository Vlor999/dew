import XCTest
@testable import DewCore

/// Lazy Search's value types: filters, modifiers, rankDomains, groupHistoryVisits.
final class LazySearchValueTypeTests: XCTestCase {
  func testFilterNamesAndDescriptions() {
    XCTAssertEqual(LazySearchFilter.history.name, "History")
    XCTAssertEqual(LazySearchFilter.command.name, "Commands")
    XCTAssertEqual(LazySearchFilter.newDocs.name, "New")
    XCTAssertEqual(LazySearchFilter.ai.name, "Reword")
    XCTAssertEqual(LazySearchFilter.commandCategory(.workspaces).name, "workspaces")
    XCTAssertEqual(LazySearchFilter.history.description, "history")
    XCTAssertEqual(LazySearchFilter.newDocs.description, "newDocs")
    XCTAssertEqual(LazySearchFilter.commandCategory(.pages).description, "pages")
    for filter: LazySearchFilter in [.history, .command, .newDocs, .ai, .commandCategory(.help)] {
      XCTAssertTrue(filter.hasSeparateStructure)
    }
    XCTAssertFalse(LazySearchFilter.omnibox(extensionID: "x", name: "X").hasSeparateStructure)
    XCTAssertEqual(LazySearchFilter.ai.placeholder, "Start typing…")
    XCTAssertEqual(LazySearchFilter.history.placeholder, "")
    XCTAssertEqual(LazySearchFilter.commandCategory(.webAppActions).chipName, "New")
    XCTAssertEqual(LazySearchFilter.commandCategory(.pages).chipName, "Commands")
  }

  func testModifiers() {
    XCTAssertEqual(LazySearchModifiers.here.correspondingFlag, .option)
    XCTAssertEqual(LazySearchModifiers.side.correspondingFlag, .shift)
    XCTAssertEqual(LazySearchModifiers.here.text, "Replace current page")
    XCTAssertEqual(LazySearchModifiers.side.text, "in Split Screen")
    XCTAssertEqual(LazySearchModifiers.here.shortText, "Replace")
    XCTAssertEqual(LazySearchModifiers.side.shortText, "Split Screen")
    XCTAssertEqual(LazySearchModifiers.pressed([.shift, .option, .command]), [.here, .side], "⌘ is the secondary action, not a modifier")
  }

  func testActionDescription() {
    XCTAssertEqual(LazySearchModifiers().actionDescription(), "Go")
    XCTAssertEqual(LazySearchModifiers().actionDescription(actionVerb: "Jump"), "Jump")
    XCTAssertEqual(LazySearchModifiers.side.actionDescription(actionVerb: "Search"), "Search")
    XCTAssertEqual(LazySearchModifiers.here.actionDescription(), "Replace current page")
    XCTAssertEqual(LazySearchModifiers([.here, .side]).actionDescription(actionVerb: "Go"), "Replace current page in Split Screen")
  }

  func testVerbs() {
    XCTAssertEqual(LazySearchAction.historyItem(url: URL(string: "https://a.com")!, openTabID: nil, pendingDeletion: false).verb, "Go")
    XCTAssertEqual(LazySearchAction.historyItem(url: URL(string: "https://a.com")!, openTabID: UUID(), pendingDeletion: false).verb, "Jump")
    XCTAssertEqual(LazySearchAction.historyItem(url: URL(string: "https://a.com")!, openTabID: UUID(), pendingDeletion: true).verb, "Open")
    XCTAssertEqual(LazySearchAction.search(query: "x").verb, "Search")
    XCTAssertEqual(LazySearchAction.command(.newPage).verb, "Run")
    XCTAssertEqual(LazySearchAction.optionFilter(.command).verb, "Filter")
    XCTAssertEqual(LazySearchAction.omnibox(extensionID: "e", name: "Bookface", text: "x").verb, "Bookface")
  }

  func testAllowedModifiers() {
    func option(_ action: LazySearchAction) -> LazySearchOption { LazySearchOption(id: "x", action: action, title: "x", icon: .symbol("x")) }
    let url = URL(string: "https://a.com")!
    XCTAssertEqual(option(.historyVisit(url: url)).allowedModifiers(hasTargetTab: false), .side)
    XCTAssertEqual(option(.historyVisit(url: url)).allowedModifiers(hasTargetTab: true), [.side, .here])
    XCTAssertEqual(option(.search(query: "x")).allowedModifiers(hasTargetTab: false), .all)
    XCTAssertEqual(option(.workspace(UUID())).allowedModifiers(hasTargetTab: true), [])
    XCTAssertEqual(option(.command(.newPage)).allowedModifiers(hasTargetTab: true), .side)
    XCTAssertEqual(option(.optionFilter(.ai)).allowedModifiers(hasTargetTab: true), [])
    XCTAssertEqual(option(.optionFilter(.history)).allowedModifiers(hasTargetTab: true), .side)
  }
}

final class RankDomainsTests: XCTestCase {
  private let now = Date(timeIntervalSince1970: 1_800_000_000)

  func testHighVisitCountDominatesDefaults() {
    let input = LazySearchRanking.HistoryDomainInput(domain: "myhightraffic.com", visitCountScore: 1000, lastVisitDate: now)
    XCTAssertEqual(LazySearchRanking.rankDomains(history: [input], defaults: ["google.com", "youtube.com"], now: now).first, "myhightraffic.com")
  }

  func testNoDecayAtExactlyTenDays() {
    let input = LazySearchRanking.HistoryDomainInput(domain: "recent.com", visitCountScore: 10, lastVisitDate: now.addingTimeInterval(-10 * 86400))
    XCTAssertEqual(LazySearchRanking.rankDomains(history: [input], defaults: ["default.com"], now: now).first, "recent.com")
  }

  func testDecayAfterTenDaysFloorsAtOne() {
    let input = LazySearchRanking.HistoryDomainInput(domain: "old.com", visitCountScore: 1, lastVisitDate: now.addingTimeInterval(-11 * 86400))
    XCTAssertEqual(LazySearchRanking.rankDomains(history: [input], defaults: ["default.com"], now: now).first, "default.com")
  }

  func testDefaultBaselinePreservesOrdering() {
    XCTAssertEqual(LazySearchRanking.rankDomains(history: [], defaults: ["first.com", "second.com", "third.com"], now: now),
                   ["first.com", "second.com", "third.com"])
  }

  func testScoresSumPerDomainAndSubPagesCountTenPercent() {
    let entries = [
      HistoryEntry(url: URL(string: "https://www.a.com/")!, visitScore: 100, lastVisit: now),
      HistoryEntry(url: URL(string: "https://b.com/deep/page")!, visitScore: 500, lastVisit: now),
    ]
    let inputs = LazySearchRanking.domainInputs(from: entries)
    XCTAssertEqual(inputs.map(\.domain), ["a.com", "b.com"])
    XCTAssertEqual(inputs.map(\.visitCountScore), [100, 50])
    XCTAssertEqual(LazySearchRanking.rankDomains(history: inputs, defaults: ["b.com"], now: now), ["a.com", "b.com"])
    XCTAssertEqual(LazySearchRanking.defaultDomains.count, 145, "the default list")
    XCTAssertEqual(LazySearchRanking.defaultDomains.last, "opodo.com")
  }
}

final class TopHitTermsTests: XCTestCase {
  func testTopHitTerms() {
    XCTAssertEqual(LazySearchRanking.topHitTerms("https://www.GitHub.com/apple"), ["github", "com", "apple"])
    XCTAssertEqual(LazySearchRanking.topHitTerms("  swift-ui docs "), ["swift", "ui", "docs"])
  }
}

final class GroupHistoryVisitsTests: XCTestCase {
  private static let base: Date = {
    var components = DateComponents()
    components.year = 2024; components.month = 1; components.day = 15; components.hour = 12
    return Calendar.current.date(from: components)!
  }()

  private func visit(_ title: String, _ url: String, days: Int = 0) -> LazySearchRanking.HistoryVisitInput {
    LazySearchRanking.HistoryVisitInput(url: URL(string: url)!, title: title, visitDate: Self.base.addingTimeInterval(Double(days) * 86400))
  }

  func testEmptySearchReturnsAllVisits() {
    let (groups, allFound) = LazySearchRanking.groupHistoryVisits([visit("Page A", "https://a.com"), visit("Page B", "https://b.com")], matching: "", max: 100)
    XCTAssertEqual(groups.flatMap(\.1).count, 2)
    XCTAssertTrue(allFound)
  }

  func testFiltersByTitle() {
    XCTAssertTrue(LazySearchRanking.groupHistoryVisits([visit("Page A", "https://a.com")], matching: "zzz", max: 100).groups.isEmpty)
    let (groups, _) = LazySearchRanking.groupHistoryVisits(
      [visit("GitHub Repo", "https://github.com/repo"), visit("YouTube Video", "https://youtube.com/watch")], matching: "github", max: 100)
    XCTAssertEqual(groups.flatMap(\.1).map(\.title), ["GitHub Repo"])
  }

  func testDeduplicatesWithinADay() {
    let (groups, _) = LazySearchRanking.groupHistoryVisits([visit("Same Page", "https://same.com"), visit("Same Page again", "https://same.com")],
                                                          matching: "", max: 100)
    XCTAssertEqual(groups.flatMap(\.1).count, 1)
  }

  func testTruncationAndDayGroups() {
    let visits = (1...5).map { visit("Page \($0)", "https://page\($0).com") }
    XCTAssertFalse(LazySearchRanking.groupHistoryVisits(visits, matching: "", max: 3).allFound)
    let (groups, _) = LazySearchRanking.groupHistoryVisits([visit("Day 1", "https://d1.com"), visit("Day 2", "https://d2.com", days: -1),
                                                           visit("Day 2 again", "https://d1.com", days: -1)], matching: "", max: 100)
    XCTAssertEqual(groups.count, 2)
    XCTAssertEqual(groups[1].1.count, 2, "same URL on another day is listed again")
  }
}
