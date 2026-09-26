import XCTest
@testable import DewCore

final class CommandHSLuvTests: XCTestCase {
  private func assertClose(_ rgb: HSLuv.RGB, _ hex: String, tolerance: Double = 2.5 / 255, file: StaticString = #filePath, line: UInt = #line) {
    let expected = HSLuv.RGB(hex: hex)!
    XCTAssertEqual(rgb.r, expected.r, accuracy: tolerance, "\(rgb.hex) vs \(hex)", file: file, line: line)
    XCTAssertEqual(rgb.g, expected.g, accuracy: tolerance, "\(rgb.hex) vs \(hex)", file: file, line: line)
    XCTAssertEqual(rgb.b, expected.b, accuracy: tolerance, "\(rgb.hex) vs \(hex)", file: file, line: line)
  }

  func testRoundTrip() {
    for hex in ["#FFFCFA", "#15171E", "#FF9638", "#9272FF", "#82B6F5", "#000000", "#FFFFFF"] {
      let rgb = HSLuv.RGB(hex: hex)!
      let (h, s, l) = HSLuv.hsluv(from: rgb)
      assertClose(HSLuv.rgb(h: h, s: s, l: l), hex, tolerance: 0.6 / 255)
    }
  }

  func testReferenceValues() {
    // hsluv.org reference: #FFFCFA ≈ (46.5, 100, 99.1); #15171E ≈ (256.6, 19.5, 7.8).
    let light = HSLuv.hsluv(from: HSLuv.RGB(hex: "#FFFCFA")!)
    XCTAssertEqual(light.l, 99.1, accuracy: 0.2)
    let dark = HSLuv.hsluv(from: HSLuv.RGB(hex: "#15171E")!)
    XCTAssertEqual(dark.h, 256.6, accuracy: 0.5)
    XCTAssertEqual(dark.l, 7.8, accuracy: 0.2)
  }

  func testHighlightedGoldenTokens() {
    // Pre-computed values (±1-2 levels).
    let light = HSLuv.RGB(hex: "#FFFCFA")!
    assertClose(HSLuv.highlighted(light, .low), "#FFF2E8")
    assertClose(HSLuv.highlighted(light, .mild), "#FFEBDC")
    assertClose(HSLuv.highlighted(light, .medium), "#FFCB9C")
    let dark = HSLuv.RGB(hex: "#15171E")!
    assertClose(HSLuv.highlighted(dark, .low), "#232630")
    assertClose(HSLuv.highlighted(dark, .mild), "#2D313D")
  }

  func testMonochromeDetection() {
    XCTAssertTrue(HSLuv.isBasicallyMonochrome(HSLuv.RGB(hex: "#FFFFFF")!))
    XCTAssertTrue(HSLuv.isBasicallyMonochrome(HSLuv.RGB(hex: "#808080")!))
    XCTAssertFalse(HSLuv.isBasicallyMonochrome(HSLuv.RGB(hex: "#FF9638")!))
  }
}
