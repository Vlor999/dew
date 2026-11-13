import AppKit
import DewCore

// Helpers the suites the twin runs share with suites it leaves out (their files import SwiftUI): the same code as
// today's, here so those suites compile in the twin.
extension UISuites {
  /// This process as an identity's process (its pid and start time), so it counts as still running
  /// (UIAgentTests.swift's `thisProcess`; DewAgentHindsightTests uses it).
  nonisolated static func thisProcess() -> AgentSession {
    var info = kinfo_proc()
    var size = MemoryLayout<kinfo_proc>.stride
    var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
    _ = sysctl(&mib, 4, &info, &size, nil, 0)
    return AgentSession(pid: getpid(), started: TimeInterval(info.kp_proc.p_starttime.tv_sec))
  }
}
