import XCTest
@testable import DewCore

/// String matching and URL extensions (+ `SearchTokens` parity).
final class StringMatchesTests: XCTestCase {
  private func terms(_ query: String) -> [Substring] { query.split(separator: " ") }

  private func assertMatches(_ subject: String, _ query: String, _ expected: Bool, line: UInt = #line) {
    XCTAssertEqual(subject.matches(searchTerms: terms(query)), expected, "String.matches", line: line)
    XCTAssertEqual(SearchTokens(subject).matches(terms(query)), expected, "SearchTokens parity", line: line)
  }

  func testEmptySearchTermsAlwaysMatch() {
    assertMatches("anything", "", true)
    assertMatches("", "", true)
  }

  func testSingleTermIsAPrefixMatch() {
    assertMatches("github.com", "github", true)
    assertMatches("github.com", "git", true)
    assertMatches("github.com", "lab", false)
  }

  func testWwwIsDroppedFromTheSubject() {
    assertMatches("www.github.com", "github", true)
    assertMatches("www.github.com", "www", false)
  }

  func testAllButLastTermMustMatchExactly() {
    assertMatches("google.com", "google com", true)
    assertMatches("google.com", "google co", true)
    assertMatches("google.com", "goo com", false)
    assertMatches("github.com", "github issues", false)
  }

  func testSubjectSplitsOnDelimiters() {
    assertMatches("docs.google.com", "docs", true)
    assertMatches("github.com/user/repo", "repo", true)
    assertMatches("https://example.com", "https", true)
    assertMatches("pull-request", "request", true)
  }

  func testStripPrefixTrimsWhitespace() {
    XCTAssertEqual("https:// example.com".strip(prefix: "https://"), "example.com")
    XCTAssertEqual("example.com".strip(prefix: "https://"), "example.com")
  }

  func testPluralize() {
    XCTAssertEqual("– 1 open page".pluralize(count: 1), "– 1 open page")
    XCTAssertEqual("– Zero page".pluralize(count: 0), "– Zero pages")
    XCTAssertEqual("– 3 open page".pluralize(count: 3), "– 3 open pages")
  }
}

final class URLExtensionTests: XCTestCase {
  func testSecondLevelDomain() {
    XCTAssertEqual(URL(string: "https://www.example.com")!.secondLevelDomain, "example.com")
    XCTAssertEqual(URL(string: "https://example.com")!.secondLevelDomain, "example.com")
    XCTAssertEqual(URL(string: "https://a.b.example.com")!.secondLevelDomain, "example.com")
    XCTAssertEqual(URL(string: "https://www.bbc.co.uk")!.secondLevelDomain, "bbc.co.uk")
    XCTAssertEqual(URL(string: "https://www.open.ac.uk")!.secondLevelDomain, "open.ac.uk")
    XCTAssertNil(URL(string: "file:///path/to/file")!.secondLevelDomain)
  }

  func testWebsiteName() {
    XCTAssertEqual(URL(string: "https://www.example.com")!.websiteName, "example")
    XCTAssertEqual(URL(string: "https://www.bbc.co.uk")!.websiteName, "bbc")
    XCTAssertEqual(URL(string: "https://192.168.1.1")!.websiteName, "192.168.1.1")
    XCTAssertEqual(URL(string: "https://localhost")!.websiteName, "localhost")
  }

  func testIsWebsite() {
    XCTAssertTrue(URL.isWebsite("https://example.com"))
    XCTAssertTrue(URL.isWebsite("http://example.com/path"))
    XCTAssertTrue(URL.isWebsite("example.com"))
    XCTAssertTrue(URL.isWebsite("example.com/some/path"))
    XCTAssertTrue(URL.isWebsite("192.168.1.1"))
    XCTAssertTrue(URL.isWebsite("localhost:3000"), "has a scheme-like prefix")
    XCTAssertFalse(URL.isWebsite("hello"))
    XCTAssertFalse(URL.isWebsite("search query"))
    XCTAssertFalse(URL.isWebsite("example.fake"))
  }

  func testFaviconServiceURL() {
    XCTAssertEqual(FaviconURL.forPage(URL(string: "https://docs.google.com/a")!)?.absoluteString, "https://www.google.com/favicon.ico")
    XCTAssertEqual(FaviconURL.forPage(URL(string: "https://www.github.com/x")!)?.absoluteString,
                   "https://www.google.com/s2/favicons?sz=64&domain=github.com")
  }

  func testCountryCodeFromTimeZone() {
    XCTAssertEqual(GoogleCountryCode.forTimeZone("Europe/Paris"), "fr")
    XCTAssertEqual(GoogleCountryCode.forTimeZone("Nowhere/Unknown"), "us")
  }
}

/// URL rules for typed text.
final class SearchNavigationTests: XCTestCase {
  func testWebsitesGetAScheme() {
    XCTAssertEqual(SearchNavigation.url(for: "example.com", engine: .google, forceSearch: false)?.absoluteString, "http://example.com")
    XCTAssertEqual(SearchNavigation.url(for: "https://example.com/a", engine: .google, forceSearch: false)?.absoluteString, "https://example.com/a")
    XCTAssertEqual(SearchNavigation.url(for: "localhost:3000", engine: .google, forceSearch: false)?.absoluteString, "http://localhost:3000")
  }

  func testQueriesUseTheEngineTemplate() {
    XCTAssertEqual(SearchNavigation.url(for: "swift & c++", engine: .google, forceSearch: false)?.absoluteString,
                   "https://www.google.com/search?q=swift%20%26%20c%2B%2B")
    XCTAssertEqual(SearchNavigation.url(for: "example.com", engine: .duckDuckGo, forceSearch: true)?.absoluteString,
                   "https://duckduckgo.com/?q=example.com")
  }

  func testLocalPathsEndingInSlashAreUsedAsIs() {
    XCTAssertEqual(SearchNavigation.url(for: "file:///Users/", engine: .google, forceSearch: false)?.absoluteString, "file:///Users/")
  }
}
