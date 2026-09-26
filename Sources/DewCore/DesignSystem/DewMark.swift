import CoreGraphics

/// The Dew mark: the app icon picked in Settings › App icon without its rounded-square tile, just its art (the sun and
/// the glass wave), in the icon's own colours, its Light look on a light surface and its Dark look on a dark one
/// (`Dew mark/dew_mark*.imageset`, made from the icons' own layers and tiles).
/// It stands for any page with no icon of its own, Dew's own pages and websites alike, in full colour for both: in
/// the sidebar's rows, the workspace overview, the sign-in window's preview; and above
/// "Sign in to Dew".
public enum DewMark {
  /// Up to this size (points) the small picture, made for a 15-18 pt row, is drawn; above it the big one.
  static let smallUpTo: CGFloat = 24
}
