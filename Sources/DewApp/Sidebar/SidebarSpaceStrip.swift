import AppKit
import DewCore
import QuartzCore

/// The bottom bar's line of workspaces (`Preferences.spaceStrip`), in the recent workspace's place: one
/// `SidebarBottomWorkspaceButton` per regular workspace, a corner cell apart, in the swipe's order. When they don't all
/// fit, the line scrolls sideways under two fingers (a wheel's tick: one workspace) and fades only at an edge with more
/// workspaces past it; a switch brings the current one to the middle. Where it is scrolled is `SpaceStripScroll`'s.
/// A gesture that begins over it is its own: the sidebar's workspace swipe leaves it be
/// (`WorkspaceRowController.scrolled`, `SidebarUIState.spaceStrip`).
@MainActor
final class SidebarSpaceStrip: NSView {
  /// From one workspace's cell to the next: the corner buttons' cell, their 28 pt tiles 7 pt apart.
  static let pitch: CGFloat = SidebarCornerButton.cell
  /// How far an edge with more past it fades out.
  static let fade: CGFloat = 14
  /// After the fingers lift, how long to wait for momentum before settling on a whole workspace.
  static let momentumWait: TimeInterval = 0.08

  private let app: AppState
  /// The line's ground: carved in like a folder's card in the page list (`AgentInsetCardWell`, `CardSlice`), the
  /// current workspace's chip raised in it as the selected page's pill is in a folder. Under the fade, so its edges stay.
  private let well: AgentInsetCardWell
  /// Clips the line and carries the edges' fade.
  private let clip = NSView()
  /// The buttons, left to right; moved as one by the scroll.
  private let content = Flipped()
  private let fadeMask = CAGradientLayer()
  private(set) var buttons: [SidebarBottomWorkspaceButton] = []
  private var scroll = SpaceStripScroll(pitch: SidebarSpaceStrip.pitch)
  private var observation: StateObservation?
  /// While a sidebar swipe moves: the cell it began on, which the line follows from.
  private var followBase: Int?
  /// The width the current workspace was last centred for (a new one centres it again).
  private var centredWidth: CGFloat?
  private var pendingSettle: DispatchWorkItem?

  init(app: AppState) {
    self.app = app
    well = AgentInsetCardWell(app: app)
    super.init(frame: .zero)
    wantsLayer = true
    addSubview(well)
    clip.wantsLayer = true
    clip.layer?.masksToBounds = true
    addSubview(clip)
    content.wantsLayer = true
    clip.addSubview(content)
    fadeMask.startPoint = CGPoint(x: 0, y: 0.5)
    fadeMask.endPoint = CGPoint(x: 1, y: 0.5)
    fadeMask.colors = [NSColor.clear.cgColor, NSColor.black.cgColor, NSColor.black.cgColor, NSColor.clear.cgColor]
    clip.layer?.mask = fadeMask
    setAccessibilityElement(true)
    setAccessibilityRole(.group)
    setAccessibilityLabel("Workspaces")
    ViewAnchors.tag(self, "sidebar.spaceStrip")
    // A switch (a swipe, a click, ⌘2…) brings the new current workspace into view.
    observation = StateObservation(value: { [weak app] in app?.currentWorkspace?.id }, changed: { [weak self] _ in
      self?.revealCurrent(animated: true)
    })
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }

  override var isFlipped: Bool { true }

  // The sidebar hides the line, or moves it without a new size (no `layout()`): its buttons' drop frames follow.
  override var isHidden: Bool {
    didSet { if isHidden != oldValue { for button in buttons { button.lineMoved() } } }
  }

  override func setFrameOrigin(_ newOrigin: NSPoint) {
    let moved = newOrigin != frame.origin
    super.setFrameOrigin(newOrigin)
    if moved { for button in buttons { button.lineMoved() } }
  }

  func stop() {
    observation?.cancel()
    observation = nil
    pendingSettle?.cancel()
    for button in buttons { button.stop(); button.removeFromSuperview() }
    buttons = []
  }

  /// The buttons it shows, in order (made and kept by the sidebar). Only a new list centres the current one again: a
  /// badge or a name changing elsewhere leaves a line scrolled by hand where it is.
  func show(_ next: [SidebarBottomWorkspaceButton]) {
    let changed = next.map(\.workspace.id) != buttons.map(\.workspace.id)
    for button in next where button.superview !== content {
      content.addSubview(button)
      button.lineClip = clip
    }
    buttons = next
    guard changed else { return }
    scroll.resize(count: buttons.count, width: bounds.width)
    needsLayout = true
    centredWidth = nil
  }

  /// Its width with every workspace in view.
  var contentWidth: CGFloat { CGFloat(buttons.count) * Self.pitch }

  override func layout() {
    super.layout()
    well.frame = bounds
    clip.frame = bounds
    scroll.resize(count: buttons.count, width: bounds.width)
    content.setFrameSize(CGSize(width: contentWidth, height: bounds.height))
    for (i, button) in buttons.enumerated() {
      button.frame = CGRect(x: CGFloat(i) * Self.pitch, y: 0, width: Self.pitch, height: bounds.height)
    }
    // Its first real width, or a new one (the sidebar resized): the current workspace to the middle.
    if bounds.width > 0, centredWidth != bounds.width, followBase == nil, let index = currentIndex {
      centredWidth = bounds.width
      scroll.centre(on: index)
    }
    place(animated: false)
  }

  private var currentIndex: Int? {
    guard let id = app.currentWorkspace?.id else { return nil }
    return buttons.firstIndex { $0.workspace.id == id }
  }

  /// Moves the line to where `scroll` says, then what follows from it: the edges' fade, which buttons are in view
  /// (accessibility, drop frames) and the hover under a still pointer, which gets no exit as the line moves.
  private func place(animated: Bool) {
    let origin = CGPoint(x: scroll.contentX, y: 0)
    if animated, app.preferences.enableAnimations, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      NSAnimationContext.runAnimationGroup { context in
        context.duration = Motion.duration(0.15)
        context.allowsImplicitAnimation = true
        content.animator().setFrameOrigin(origin)
      }
    } else {
      // A move under the fingers takes over from a settle still animating.
      content.layer?.removeAllAnimations()
      content.setFrameOrigin(origin)
    }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    fadeMask.frame = clip.bounds
    let f = Double(Self.fade / max(1, bounds.width))
    fadeMask.locations = [0, NSNumber(value: scroll.fadesLeading ? f : 0), NSNumber(value: scroll.fadesTrailing ? 1 - f : 1), 1]
    CATransaction.commit()
    for (i, button) in buttons.enumerated() {
      button.setAccessibilityElement(scroll.shows(i))
      button.lineMoved()
    }
  }

  /// A sidebar swipe `fraction` of a workspace on from where it began (toward `next` when positive, `previous` when
  /// negative): the line moves with the fingers toward that workspace's cell, so it is already where the swipe lands.
  /// Back at 0 (the swipe over), it settles on the current one.
  func follow(_ fraction: CGFloat, previous: Workspace?, next: Workspace?) {
    guard scroll.overflows else { followBase = nil; return }
    if abs(fraction) < 0.001 {
      guard followBase != nil else { return }
      followBase = nil
      revealCurrent(animated: true)
      return
    }
    if followBase == nil { followBase = currentIndex }
    guard let base = followBase, let toward = fraction > 0 ? next : previous,
          let target = buttons.firstIndex(where: { $0.workspace.id == toward.id }) else { return }
    pendingSettle?.cancel()
    scroll.follow(from: base, toward: target, progress: abs(fraction))
    place(animated: false)
  }

  /// The current workspace to the middle, as far as the line's ends allow. Not while a swipe moves it.
  private func revealCurrent(animated: Bool) {
    guard followBase == nil, let index = currentIndex else { return }
    let before = scroll.offset
    scroll.centre(on: index)
    if scroll.offset != before { place(animated: animated) }
  }

  // Pointer action: none — two fingers scroll the line sideways while it doesn't fit; a wheel's tick moves it one workspace
  override func scrollWheel(with event: NSEvent) {
    guard scroll.overflows else { return }
    let dx = event.scrollingDeltaX, dy = event.scrollingDeltaY
    let delta = abs(dx) >= abs(dy) ? dx : dy
    guard event.hasPreciseScrollingDeltas else {
      // Toward the end as the wheel goes down or right (its delta negative).
      scroll.step(delta < 0 ? 1 : delta > 0 ? -1 : 0)
      place(animated: true)
      return
    }
    if event.momentumPhase.contains(.began) { pendingSettle?.cancel() }
    scroll.drag(by: delta)
    place(animated: false)
    // At rest on a whole workspace: when the momentum ends, or the fingers lift (or the gesture is cancelled) with none
    // following, which only shows by none beginning soon after.
    if event.momentumPhase.contains(.ended) || event.momentumPhase.contains(.cancelled) {
      settleNow()
    } else if event.phase.contains(.ended) || event.phase.contains(.cancelled) {
      pendingSettle?.cancel()
      let work = DispatchWorkItem { [weak self] in self?.settleNow() }
      pendingSettle = work
      DispatchQueue.main.asyncAfter(deadline: .now() + Self.momentumWait, execute: work)
    }
  }

  private func settleNow() {
    pendingSettle?.cancel()
    pendingSettle = nil
    scroll.settle(at: scroll.offset)
    place(animated: true)
  }

  /// No exit comes when the sidebar slides away from under a still pointer.
  func resetHover() { for button in buttons { button.resetHover() } }

  // The hover of the line's buttons: one area for the whole line, which stays put as the line scrolls; each move lights
  // only the button under the pointer (`lineMoved`).
  private var tracking: NSTrackingArea?

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let tracking { removeTrackingArea(tracking) }
    // Pointer action: none — the hover look
    let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self)
    addTrackingArea(area)
    tracking = area
  }

  // Pointer action: none — the hover look
  override func mouseEntered(with event: NSEvent) { for button in buttons { button.lineMoved() } }
  // Pointer action: none — the hover look
  override func mouseMoved(with event: NSEvent) { for button in buttons { button.lineMoved() } }
  // Pointer action: none — the hover look
  override func mouseExited(with event: NSEvent) { resetHover() }

  private final class Flipped: NSView {
    override var isFlipped: Bool { true }
  }
}
