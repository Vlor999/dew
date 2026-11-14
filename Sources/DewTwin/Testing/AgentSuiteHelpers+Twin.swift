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

  /// A `dew` run's result (UIDewCommandLineTests.swift's `DewResult`).
  typealias DewResult = (status: Int32, json: Any?, stderr: String, stdout: String)

  /// The `dew` tool as an agent runs it, with environment variables of its own (`DEW_SESSION`) (UIAgentTests.swift's
  /// `agentDew`; DewAgentTests uses it).
  func agentDew(_ ctx: E2EContext, _ delegate: AppDelegate) async throws -> @MainActor ([String], [String: String]) async -> DewResult {
    let tool = DewInstaller.tool(inApp: Bundle.main.bundleURL)
    try ctx.require(FileManager.default.isExecutableFile(atPath: tool.path), "the dew tool is in the app", tool.path)
    try await ctx.waitUntil("the dew socket listens", timeout: 5) { delegate.services?.commandLine?.isListening == true }
    let profile = delegate.options.resolvedUserDataDirectory.path
    return { args, env in
      await withCheckedContinuation { continuation in
        let process = Process()
        process.executableURL = tool
        process.arguments = ["--profile", profile, "--no-launch", "--json"] + args
        var environment = ProcessInfo.processInfo.environment
        environment["DEW_SESSION"] = nil
        environment.merge(env) { $1 }
        process.environment = environment
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err
        process.terminationHandler = { p in
          let output = out.fileHandleForReading.readDataToEndOfFile()
          let error = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
          continuation.resume(returning: (p.terminationStatus, try? JSONSerialization.jsonObject(with: output, options: [.fragmentsAllowed]), error,
                                          String(decoding: output, as: UTF8.self)))
        }
        do { try process.run() } catch { continuation.resume(returning: (-1, nil, "\(error)", "")) }
      }
    }
  }
}

/// The Dew Agent view's web view under today's name (DewAgentHTMLView.swift's `LockedWebView`), for the suites that look it up in
/// `DewAgentHTMLWebView.live` (DewAgentTests).
typealias LockedWebView = TwinLockedWebView
