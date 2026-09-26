import Foundation

/// Fractional ordering keys: inserting between two neighbours takes the midpoint, so a move rewrites only
/// the moved row(s). When the gap is exhausted (after ~50 bisections at the same spot) the caller
/// renumbers the whole list (`spaced`), which is rare and O(n).
public enum SortKey {
  public static let step: Double = 1024

  /// A key strictly between `lower` and `upper` (either may be nil = open end), or nil when there is no
  /// representable room left.
  public static func between(_ lower: Double?, _ upper: Double?) -> Double? {
    switch (lower, upper) {
    case (nil, nil): return 0
    case (let l?, nil): return l + step
    case (nil, let u?): return u - step
    case (let l?, let u?):
      guard u > l else { return nil }
      let mid = l + (u - l) / 2
      guard mid > l, mid < u, (u - l) > max(abs(l), abs(u), 1) * 1e-12 else { return nil }
      return mid
    }
  }

  /// Evenly spaced keys for `count` items.
  public static func spaced(count: Int) -> [Double] {
    (0..<count).map { Double($0) * step }
  }
}
