import CoreGraphics

/// Where the sidebar's bottom-bar line of workspaces is scrolled (`SidebarSpaceStrip`, `Preferences.spaceStrip`): pure,
/// so its rules are tested without AppKit. `count` cells of `pitch` across a line `width` wide. While they fit the line
/// is centred and never scrolls; past that `offset` is how far it is scrolled from the first, between 0 and `maxOffset`,
/// and at rest it lies on a whole cell, so no workspace shows cut at an edge.
public struct SpaceStripScroll: Equatable, Sendable {
  public var pitch: CGFloat
  public private(set) var count: Int
  public private(set) var width: CGFloat
  public private(set) var offset: CGFloat = 0

  public init(pitch: CGFloat, count: Int = 0, width: CGFloat = 0) {
    self.pitch = pitch
    self.count = count
    self.width = width
  }

  /// How many whole cells fit in `room` (none when not one does).
  public static func cells(fitting room: CGFloat, pitch: CGFloat) -> Int {
    guard pitch > 0, room >= pitch else { return 0 }
    return Int((room / pitch).rounded(.down))
  }

  public var contentWidth: CGFloat { CGFloat(count) * pitch }
  public var overflows: Bool { contentWidth > width + 0.5 }
  public var maxOffset: CGFloat { max(0, contentWidth - width) }
  /// Where the first cell starts in the line: centred while they fit, else scrolled by `offset`.
  public var contentX: CGFloat { overflows ? -offset : ((width - contentWidth) / 2).rounded() }
  /// An edge fades only while more workspaces lie past it.
  public var fadesLeading: Bool { overflows && offset > 0.5 }
  public var fadesTrailing: Bool { overflows && offset < maxOffset - 0.5 }

  /// A new number of cells or width: the offset stays within the ends.
  public mutating func resize(count: Int, width: CGFloat) {
    self.count = max(0, count)
    self.width = max(0, width)
    offset = clamped(offset)
  }

  /// Fingers moved the line by `delta` (positive: toward the start, as the content follows them). Not snapped.
  public mutating func drag(by delta: CGFloat) {
    offset = clamped(offset - delta)
  }

  /// A wheel's tick: one whole cell toward the end (`direction` > 0) or the start (< 0).
  public mutating func step(_ direction: Int) {
    guard direction != 0 else { return }
    settle(at: offset + (direction > 0 ? pitch : -pitch))
  }

  /// At rest on the whole cell nearest `target`, within the ends.
  public mutating func settle(at target: CGFloat) {
    guard pitch > 0 else { return }
    offset = clamped((target / pitch).rounded() * pitch)
  }

  /// At rest with cell `index` in the middle, as far as the ends allow.
  public mutating func centre(on index: Int) {
    settle(at: centredOffset(CGFloat(index)))
  }

  /// During a swipe from cell `base` toward cell `target`, `progress` (0…1) of the way: the line moves with the
  /// fingers, between the two cells' centred places. Not snapped.
  public mutating func follow(from base: Int, toward target: Int, progress: CGFloat) {
    let p = min(max(0, progress), 1)
    offset = clamped(centredOffset(CGFloat(base) + CGFloat(target - base) * p))
  }

  /// Whether cell `index` lies wholly in view.
  public func shows(_ index: Int) -> Bool {
    let start = contentX + CGFloat(index) * pitch
    return start >= -0.5 && start + pitch <= width + 0.5
  }

  private func centredOffset(_ index: CGFloat) -> CGFloat { (index + 0.5) * pitch - width / 2 }

  private func clamped(_ value: CGFloat) -> CGFloat { min(max(0, value), maxOffset) }
}
