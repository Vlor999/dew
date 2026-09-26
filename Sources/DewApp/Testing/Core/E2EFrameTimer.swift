import AppKit
import QuartzCore

/// Measures main-thread frame pacing with a CADisplayLink bound to a window's view: every vsync callback records the
/// interval since the previous one. Gaps > 1.5 × the refresh interval are hitches (the main thread was busy — layout,
/// drawing, drag/scroll handling). Used for sidebar scroll/drag and animation metrics.
@MainActor
final class E2EFrameTimer: NSObject {
  private var link: CADisplayLink?
  private var last: CFTimeInterval = 0
  private(set) var intervalsMs: [Double] = []
  private(set) var refreshMs: Double = 1000.0 / 60.0

  func start(on view: NSView) {
    stop()
    intervalsMs.removeAll()
    last = 0
    let link = view.displayLink(target: self, selector: #selector(tick(_:)))
    link.add(to: .main, forMode: .common)
    self.link = link
    if let screen = view.window?.screen ?? NSScreen.main {
      refreshMs = 1000.0 / Double(max(30, screen.maximumFramesPerSecond))
    }
  }

  @objc private func tick(_ link: CADisplayLink) {
    let now = CACurrentMediaTime()
    if last > 0 { intervalsMs.append((now - last) * 1000) }
    last = now
  }

  @discardableResult
  func stop() -> [Double] {
    link?.invalidate()
    link = nil
    return intervalsMs
  }

  struct Summary: Sendable {
    var frames: Int
    var p50: Double
    var p95: Double
    var p99: Double
    var max: Double
    var hitches: Int
    var hitchRatio: Double
    var refreshMs: Double
  }

  func summary() -> Summary {
    let v = intervalsMs
    let hitchThreshold = refreshMs * 1.5
    let hitches = v.filter { $0 > hitchThreshold }.count
    return Summary(frames: v.count, p50: v.percentile(0.5), p95: v.percentile(0.95), p99: v.percentile(0.99), max: v.max() ?? .nan,
                   hitches: hitches, hitchRatio: v.isEmpty ? 0 : Double(hitches) / Double(v.count), refreshMs: refreshMs)
  }

  /// Records the summary as metrics named `<prefix>.frame_p50` etc.
  func record(into ctx: E2EContext, prefix: String) {
    let s = summary()
    ctx.metric("\(prefix).frame_ms", samples: intervalsMs, keepSamples: false)
    ctx.metric("\(prefix).frames", Double(s.frames), unit: "count")
    ctx.metric("\(prefix).hitches", Double(s.hitches), unit: "count")
    ctx.metric("\(prefix).hitch_ratio", s.hitchRatio, unit: "ratio")
    ctx.metric("\(prefix).refresh_ms", s.refreshMs)
  }
}
