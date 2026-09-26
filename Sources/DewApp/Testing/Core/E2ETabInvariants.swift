import Foundation

/// Checks the sidebar tab-tree invariants on model snapshots.
/// Used after every simulated drag/close/undo in the UI suites and in the 500-tab stress test.
enum E2ETabInvariants {
  struct Violation: Sendable, CustomStringConvertible {
    var workspace: String
    var rule: String
    var detail: String
    var description: String { "[\(workspace)] \(rule): \(detail)" }
  }

  static func check(_ workspaces: [E2EWorkspaceSnapshot]) -> [Violation] {
    var out: [Violation] = []
    var owner: [String: String] = [:]
    for ws in workspaces {
      func v(_ rule: String, _ detail: String) { out.append(Violation(workspace: ws.title.isEmpty ? ws.id : ws.title, rule: rule, detail: detail)) }
      let tabs = ws.tabs
      var index: [String: Int] = [:]
      for (i, t) in tabs.enumerated() {
        if let other = owner[t.id] { v("unique", "tab \(t.id) also in workspace \(other)") }
        owner[t.id] = ws.id
        if index[t.id] != nil { v("unique", "tab \(t.id) appears twice") }
        index[t.id] = i
      }
      for (i, t) in tabs.enumerated() {
        guard let pid = t.parentID else { continue }
        guard let pi = index[pid] else { v("parent-exists", "tab \(t.id) parent \(pid) not in workspace"); continue }
        let parent = tabs[pi]
        // 2. Depth ≤ 1.
        if parent.parentID != nil { v("depth", "tab \(t.id) → parent \(pid) → \(parent.parentID!)") }
        // 3. Contiguity: every tab between the parent and this child is a child of the same parent.
        if pi >= i { v("contiguity", "child \(t.id) at \(i) precedes parent \(pid) at \(pi)") }
        else if tabs[(pi + 1)..<i].contains(where: { $0.parentID != pid }) {
          v("contiguity", "child \(t.id) at \(i) separated from parent \(pid) at \(pi)")
        }
        // 4. Same area.
        if parent.area != t.area { v("same-area", "child \(t.id) \(t.area) vs parent \(pid) \(parent.area)") }
      }
      // 6. First tab of each visible section can't be a sub-page.
      for area in [E2ETabSnapshot.Area.main, .side] {
        if let first = tabs.first(where: { $0.area == area }), first.parentID != nil {
          v("first-not-subpage", "first \(area) tab \(first.id) has parent \(first.parentID!)")
        }
      }
      // 7. Active pointers.
      if let p = ws.primaryTabID {
        if let i = index[p] {
          if tabs[i].area == .side { v("primary", "primary \(p) is \(tabs[i].area)") }
        } else { v("primary", "primary \(p) not in workspace") }
      }
      if let s = ws.secondaryTabID {
        if let i = index[s] {
          if tabs[i].area != .side { v("secondary", "secondary \(s) is \(tabs[i].area)") }
        } else { v("secondary", "secondary \(s) not in workspace") }
      }
    }
    return out
  }

  /// Conservation across an operation: no tab lost or duplicated (ids compared as multisets).
  static func conservation(before: [E2EWorkspaceSnapshot], after: [E2EWorkspaceSnapshot], expectRemoved: Set<String> = [],
                           expectAdded: Set<String> = []) -> [String] {
    var problems: [String] = []
    let a = before.flatMap { $0.tabs.map(\.id) }
    let b = after.flatMap { $0.tabs.map(\.id) }
    let setA = Set(a), setB = Set(b)
    if b.count != setB.count { problems.append("duplicated ids after: \(b.count - setB.count)") }
    let lost = setA.subtracting(setB).subtracting(expectRemoved)
    let gained = setB.subtracting(setA).subtracting(expectAdded)
    if !lost.isEmpty { problems.append("lost \(lost.count): \(lost.prefix(5).joined(separator: ","))") }
    if !gained.isEmpty { problems.append("unexpected new \(gained.count): \(gained.prefix(5).joined(separator: ","))") }
    return problems
  }
}
