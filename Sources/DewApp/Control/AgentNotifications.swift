import AppKit
import DewCore
import UserNotifications

/// Clicking a question's notification shows its page (the person's click: Dew comes forward). The notification centre's
/// delegate.
final class AgentNotifications: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
  static let shared = AgentNotifications()
  private var installed = false
  /// Tests: the request identifier of the last response Dew handled itself.
  @MainActor private(set) var lastOwnResponseForTesting: String?

  @MainActor func install() {
    guard !installed else { return }
    installed = true
    if UNUserNotificationCenter.current().delegate !== self { UNUserNotificationCenter.current().delegate = self }
  }

  /// A Dew Agent question's notification: the thread whose chat asks (`AgentThread.id`).
  static let dewAgentChatKey = "dewAgentChat"
  /// An outside agent's prompt's: its thread in the hub (`OutsideThreadLinks.show`).
  static let outsideThreadKey = "outsideThread"
  /// A running job's page's question held for the person (`NeedsYou`).
  nonisolated static let heldAskKey = "dewHeldAsk"

  func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                              withCompletionHandler completionHandler: @escaping () -> Void) {
    let identifier = response.notification.request.identifier
    let userInfo = response.notification.request.content.userInfo
    let outside = (userInfo[Self.outsideThreadKey] as? String).flatMap(UUID.init(uuidString:))
    let thread = (userInfo[Self.dewAgentChatKey] as? String).flatMap(UUID.init(uuidString:))
    let tab = (userInfo["tab"] as? String).flatMap(UUID.init(uuidString:))
    let heldAsk = userInfo[Self.heldAskKey] as? String
    let target = AgentNotificationTarget(heldAsk: heldAsk, outsideThread: outside, dewAgentChat: thread, tab: tab)
    // macOS only needs to know the response was taken; Dew acts on it on the main actor.
    completionHandler()
    Task { @MainActor in
      lastOwnResponseForTesting = identifier
      AppExtras.notifications?.open(target)
    }
  }

  func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                              withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
    completionHandler([.banner, .sound])
  }
}
