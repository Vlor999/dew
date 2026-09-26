import XCTest
@testable import DewCore

final class LegacyStoreLocatorTests: XCTestCase {
  func testCandidateAndCookiePaths() {
    let locator = LegacyStoreLocator(homeDirectory: URL(fileURLWithPath: "/Users/someone", isDirectory: true))
    XCTAssertEqual(locator.candidateStoreURLs().map(\.path), [
      "/Users/someone/Library/Containers/com.sigmaos.sigmaos.macos/Data/Library/Application Support/SigmaOS/Model.sqlite",
      "/Users/someone/Library/Containers/com.SigmaOS.SigmaOS/Data/Library/Application Support/SigmaOS/Model.sqlite",
    ])
    let data = LegacyStoreLocator.containerDataDirectory(forStoreURL: locator.candidateStoreURLs()[0])
    XCTAssertEqual(data.path, "/Users/someone/Library/Containers/com.sigmaos.sigmaos.macos/Data")

    let user = legacyTestUUID(1)
    let workspace = legacyTestUUID(2)
    XCTAssertEqual(
      LegacyStoreLocator.defaultCookieFileURL(containerDataDirectory: data, userID: user).path,
      "\(data.path)/Documents/DataStores/\(user.uuidString)/WebsiteData/cookies.cookies"
    )
    XCTAssertEqual(
      LegacyStoreLocator.workspaceCookieFileURL(containerDataDirectory: data, userID: user, workspaceID: workspace).path,
      "\(data.path)/Documents/DataStores/\(user.uuidString)/\(workspace.uuidString)/WebsiteData/cookies.cookies"
    )
  }

  /// The copy must include the WAL: in WAL mode recent changes live only there until a checkpoint.
  func testCopyIncludesWALAndIsReadable() throws {
    let fixture = try LegacyStoreFixture(walMode: true)
    try fixture.addUser(pk: 1, userID: legacyTestUUID(1))
    try fixture.addWorkspace(pk: 10, id: legacyTestUUID(10), title: "Only in WAL", user: 1, order: 1)
    let walPath = fixture.storeURL.path + "-wal"
    XCTAssertTrue(FileManager.default.fileExists(atPath: walPath))
    let originalSize = try FileManager.default.attributesOfItem(atPath: fixture.storeURL.path)[.size] as? Int

    let locator = LegacyStoreLocator()
    let copy = try locator.copyToTemporaryDirectory(fixture.storeURL)
    XCTAssertNotEqual(copy.deletingLastPathComponent(), fixture.storeURL.deletingLastPathComponent())
    XCTAssertEqual(copy.lastPathComponent, "Model.sqlite")
    for suffix in ["", "-wal", "-shm"] {
      XCTAssertTrue(FileManager.default.fileExists(atPath: copy.path + suffix), "missing \(suffix)")
    }

    let snapshot = try LegacyStoreReader(storeURL: copy).read()
    XCTAssertEqual(snapshot.workspaces.map(\.title), ["Only in WAL"])
    XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: fixture.storeURL.path)[.size] as? Int, originalSize)

    try locator.removeTemporaryCopy(copy)
    XCTAssertFalse(FileManager.default.fileExists(atPath: copy.deletingLastPathComponent().path))
  }

  func testCopyWithoutSidecarsAndMissingSource() throws {
    let fixture = try LegacyStoreFixture()
    try fixture.addUser(pk: 1, userID: legacyTestUUID(1))
    fixture.close()
    let locator = LegacyStoreLocator()
    let copy = try locator.copyToTemporaryDirectory(fixture.storeURL)
    defer { try? locator.removeTemporaryCopy(copy) }
    XCTAssertFalse(FileManager.default.fileExists(atPath: copy.path + "-wal"))
    XCTAssertEqual(try LegacyStoreReader(storeURL: copy).read().userID, legacyTestUUID(1))

    let missing = fixture.directory.appendingPathComponent("nope.sqlite")
    XCTAssertThrowsError(try locator.copyToTemporaryDirectory(missing))
  }
}
