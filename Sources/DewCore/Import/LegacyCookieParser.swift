import Foundation

/// One cookie from an Apple `binarycookies` file, with the attributes the old WebKit dump path lost
/// (HttpOnly, SameSite).
public struct LegacyCookie: Sendable, Codable, Equatable {
  public enum SameSite: String, Sendable, Codable {
    /// No SameSite attribute. Chromium applies Lax-by-default; WebKit treated it like `none`.
    case unspecified
    /// `SameSite=None`. Chromium rejects it on cookies that are not `Secure`.
    case none
    case lax
    case strict
  }

  /// As stored: a leading dot for domain cookies, the bare host for host-only cookies.
  public var domain: String
  public var name: String
  public var path: String
  public var value: String
  public var isSecure: Bool
  public var isHTTPOnly: Bool
  public var sameSite: SameSite
  /// nil for session cookies (not normally persisted).
  public var expiresDate: Date?
  public var creationDate: Date?
  /// The raw flag word, for diagnostics.
  public var rawFlags: UInt32

  /// Host-only cookie (set without a `Domain` attribute).
  public var isHostOnly: Bool { !domain.hasPrefix(".") }

  public init(
    domain: String,
    name: String,
    path: String,
    value: String,
    isSecure: Bool = false,
    isHTTPOnly: Bool = false,
    sameSite: SameSite = .unspecified,
    expiresDate: Date? = nil,
    creationDate: Date? = nil,
    rawFlags: UInt32 = 0
  ) {
    self.domain = domain
    self.name = name
    self.path = path
    self.value = value
    self.isSecure = isSecure
    self.isHTTPOnly = isHTTPOnly
    self.sameSite = sameSite
    self.expiresDate = expiresDate
    self.creationDate = creationDate
    self.rawFlags = rawFlags
  }

  /// A Foundation cookie with the same attributes (`HTTPCookie` keeps HttpOnly and SameSite).
  /// Note: CFNetwork caps the lifetime of the resulting cookie (currently 400 days); use
  /// `expiresDate` directly when feeding the engine.
  public var httpCookie: HTTPCookie? {
    var properties: [HTTPCookiePropertyKey: Any] = [
      .domain: domain,
      .path: path.isEmpty ? "/" : path,
      .name: name,
      .value: value,
    ]
    if let expiresDate { properties[.expires] = expiresDate }
    if isSecure { properties[.secure] = "TRUE" }
    if isHTTPOnly { properties[HTTPCookiePropertyKey("HttpOnly")] = "TRUE" }
    switch sameSite {
    case .lax: properties[.sameSitePolicy] = HTTPCookieStringPolicy.sameSiteLax.rawValue
    case .strict: properties[.sameSitePolicy] = HTTPCookieStringPolicy.sameSiteStrict.rawValue
    case .none: properties[.sameSitePolicy] = "none"
    case .unspecified: break
    }
    return HTTPCookie(properties: properties)
  }
}

public enum LegacyCookieParserError: Error, Equatable, Sendable {
  /// Not a binarycookies file (bad magic) or truncated before the page table.
  case invalidFormat
}

/// Parser for Apple `binarycookies` files, as written by CFNetwork/WebKit (SigmaOS's
/// `Documents/DataStores/<userId>/WebsiteData/cookies.cookies`), with bounds
/// checks, keeping every attribute.
///
/// Layout (big-endian file header, little-endian pages and records):
/// - `"cook"`, page count (UInt32 BE), page sizes (UInt32 BE each), pages, then checksum, footer and
///   an accept-policy plist (ignored).
/// - Page: `00 00 01 00`, cookie count (UInt32 LE), cookie offsets from the page start (UInt32 LE
///   each), `00 00 00 00`, records.
/// - Record: size, unknown, flags, unknown, domain/name/path/value offsets from the record start
///   (all UInt32 LE), 8 bytes end marker, expiry and creation (Float64 LE, seconds since
///   2001-01-01), NUL-terminated strings.
/// - Flags (verified against files written by `HTTPCookieStorage` on macOS 15+): bit 0 Secure,
///   bit 2 HttpOnly, bits 3–4 SameSite (0 none, 1 lax, 2 unspecified, 3 strict), bit 5 host-only.
///   Files written by old systems carry no SameSite bits, which reads as `none`; consumers should
///   downgrade `none` on non-Secure cookies to `unspecified` (Chromium would reject them).
public struct LegacyCookieParser: Sendable {
  public init() {}

  public func parse(contentsOf url: URL) throws -> [LegacyCookie] {
    try parse(Data(contentsOf: url))
  }

  /// Parses every readable cookie; malformed pages or records are skipped.
  public func parse(_ data: Data) throws -> [LegacyCookie] {
    let bytes = [UInt8](data)
    guard bytes.count >= 8, bytes[0..<4].elementsEqual("cook".utf8) else { throw LegacyCookieParserError.invalidFormat }
    let pageCount = Int(Self.uint32BE(bytes, 4))
    guard bytes.count >= 8 + pageCount * 4 else { throw LegacyCookieParserError.invalidFormat }
    var pageStart = 8 + pageCount * 4
    var cookies: [LegacyCookie] = []
    for index in 0..<pageCount {
      let pageSize = Int(Self.uint32BE(bytes, 8 + index * 4))
      guard pageSize > 0, pageStart + pageSize <= bytes.count else { break }
      cookies += parsePage(bytes, start: pageStart, end: pageStart + pageSize)
      pageStart += pageSize
    }
    return cookies
  }

  /// Page at `bytes[start..<end]`.
  private func parsePage(_ bytes: [UInt8], start: Int, end: Int) -> [LegacyCookie] {
    guard end - start >= 12, Self.uint32BE(bytes, start) == 0x0000_0100 else { return [] }
    let count = Int(Self.uint32LE(bytes, start + 4))
    guard end - start >= 8 + count * 4 else { return [] }
    var cookies: [LegacyCookie] = []
    for index in 0..<count {
      let recordStart = start + Int(Self.uint32LE(bytes, start + 8 + index * 4))
      guard recordStart + 4 <= end else { continue }
      let size = Int(Self.uint32LE(bytes, recordStart))
      guard size >= 56, recordStart + size <= end else { continue }
      if let cookie = parseRecord(bytes, start: recordStart, end: recordStart + size) { cookies.append(cookie) }
    }
    return cookies
  }

  /// Cookie record at `bytes[start..<end]` (at least 56 bytes, checked by the caller).
  private func parseRecord(_ bytes: [UInt8], start: Int, end: Int) -> LegacyCookie? {
    let flags = Self.uint32LE(bytes, start + 8)
    func string(atOffsetField field: Int) -> String? {
      let offset = Int(Self.uint32LE(bytes, start + field))
      guard offset >= 56, start + offset < end else { return nil }
      guard let terminator = bytes[(start + offset)..<end].firstIndex(of: 0) else { return nil }
      return String(decoding: bytes[(start + offset)..<terminator], as: UTF8.self)
    }
    guard let domain = string(atOffsetField: 16), let name = string(atOffsetField: 20) else { return nil }
    let path = string(atOffsetField: 24) ?? "/"
    let value = string(atOffsetField: 28) ?? ""
    let expiry = Self.float64LE(bytes, start + 40)
    let creation = Self.float64LE(bytes, start + 48)
    let sameSite: LegacyCookie.SameSite
    switch (flags >> 3) & 0b11 {
    case 0: sameSite = .none
    case 1: sameSite = .lax
    case 3: sameSite = .strict
    default: sameSite = .unspecified
    }
    return LegacyCookie(
      domain: domain,
      name: name,
      path: path,
      value: value,
      isSecure: flags & 0x1 != 0,
      isHTTPOnly: flags & 0x4 != 0,
      sameSite: sameSite,
      expiresDate: expiry.isFinite && expiry != 0 ? Date(timeIntervalSinceReferenceDate: expiry) : nil,
      creationDate: creation.isFinite && creation != 0 ? Date(timeIntervalSinceReferenceDate: creation) : nil,
      rawFlags: flags
    )
  }

  // Callers guarantee `offset + width <= bytes.count`.
  private static func uint32BE(_ bytes: [UInt8], _ offset: Int) -> UInt32 {
    bytes[offset..<(offset + 4)].reduce(0) { $0 << 8 | UInt32($1) }
  }

  private static func uint32LE(_ bytes: [UInt8], _ offset: Int) -> UInt32 {
    bytes[offset..<(offset + 4)].reversed().reduce(0) { $0 << 8 | UInt32($1) }
  }

  private static func float64LE(_ bytes: [UInt8], _ offset: Int) -> Double {
    Double(bitPattern: bytes[offset..<(offset + 8)].reversed().reduce(UInt64(0)) { $0 << 8 | UInt64($1) })
  }
}
