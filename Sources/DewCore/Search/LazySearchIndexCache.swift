import Foundation

/// Tokenised history titles/hosts kept across Lazy Search presentations. Opening the bar then only re-tokenises
/// entries whose title changed.
@MainActor
public final class LazySearchIndexCache {
  public struct Cached: Sendable {
    public let title: String
    public let tokens: LazySearchRanking.CandidateTokens
  }

  public private(set) var table: [UUID: Cached] = [:]

  public init() {}

  private var domainCache: (fingerprint: Int, domains: [String])?

  /// Ranked autocomplete domains, recomputed when the history's size/scores change or at most hourly (time decay).
  public func rankedDomains(_ entries: [HistoryEntry], now: Date) -> [String] {
    var fingerprint = entries.count &* 31 &+ Int(now.timeIntervalSince1970 / 3600)
    for entry in entries { fingerprint = fingerprint &* 31 &+ Int(entry.visitScore) }
    if let domainCache, domainCache.fingerprint == fingerprint { return domainCache.domains }
    let domains = LazySearchRanking.rankDomains(history: LazySearchRanking.domainInputs(from: entries), defaults: LazySearchRanking.defaultDomains,
                                                now: now)
    domainCache = (fingerprint, domains)
    return domains
  }

  /// Tokenises missing / retitled entries synchronously.
  public func update(_ entries: [HistoryEntry]) {
    for entry in entries {
      let title = entry.displayTitle
      if table[entry.id]?.title != title {
        table[entry.id] = Cached(title: title, tokens: LazySearchRanking.CandidateTokens(title: title, url: entry.url))
      }
    }
  }

  /// Tokenises missing entries off the main actor (call after launch / when history grows), then merges.
  public func prewarm(_ entries: [HistoryEntry]) async {
    let pending = entries.filter { table[$0.id]?.title != $0.displayTitle }.map { ($0.id, $0.displayTitle, $0.url) }
    guard !pending.isEmpty else { return }
    let computed = await Task.detached(priority: .utility) {
      pending.map { ($0.0, Cached(title: $0.1, tokens: LazySearchRanking.CandidateTokens(title: $0.1, url: $0.2))) }
    }.value
    for (id, cached) in computed where table[id]?.title != cached.title { table[id] = cached }
  }
}
