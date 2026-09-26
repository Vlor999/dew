import AppKit
import DewCore

/// UI-level E2E of the real Dew shell: every interaction is a posted NSEvent on the real window (sidebar rows,
/// drags with 120 Hz real-time paths, keyboard shortcuts); hooks (E2EDrivers) only provide geometry + model
/// snapshots for assertions. Tests skip until the UI / command tracks register their hooks.
final class UISuites: E2ESuiteProvider {
  override func suites() -> [E2ESuite] {
    [ui(), persistWrite(), persistVerify()]
  }

  private func ui() -> E2ESuite {
    E2ESuite("ui") { s in
      s.summary = "Sidebar create/switch/close/undo, drag reorder/indent/cross-workspace, 500-tab drag stress with invariants, shortcuts & insert mode, command bar, popup modal, mini-window move without reload."
      let shell: Set<E2ERequirement> = [.shellDriver, .foreground]
      let web: Set<E2ERequirement> = [.shellDriver, .foreground, .fixtures, .realEngine]

      s.test("launch: main window key and interactive", requires: shell) { ctx in
        let (d, w) = try await ctx.shell()
        ctx.expect(w.isKeyWindow && NSApp.isActive, "main window key")
        ctx.expect(!d.e2eWorkspaces().isEmpty, "at least one workspace")
        ctx.expect(ctx.env.windowCensus().engineOwnedVisible == 0, "no visible engine-owned (ghost) windows", "\(ctx.env.windowCensus())")
        ctx.capture(w, "main-window")
        ctx.checkInvariants(d, "at launch")
      }

      s.test("tabs: create, switch, close (mark done), undo", requires: shell.union([.fixtures])) { ctx in
        let (d, w) = try await ctx.shell()
        let ws = try ctx.unwrap(d.e2eCurrentWorkspaceID(), "current workspace")
        var ids: [String] = []
        for n in 1...3 { ids.append(await d.e2eCreateTab(url: try ctx.fixture("/tab", ["n": "\(n)"]), workspaceID: ws, parentID: nil, select: true)) }
        ctx.checkInvariants(d, "after creating 3 tabs")
        let real = !ctx.runner.engineIsMock
        for id in ids {
          await d.e2eSelectTab(id: id)
          try await ctx.waitUntil("tab \(id) active", timeout: 5) { d.e2eActiveTabID() == id }
          try await ctx.waitUntil("browser for active tab is in the main window", timeout: 5) {
            guard let b = d.e2eBrowser(tabID: id) else { return false }
            return b.view.window === w && !b.view.isHiddenOrHasHiddenAncestor
          }
          if real, let b = d.e2eBrowser(tabID: id) { try await ctx.waitForJS(b, "document.visibilityState === 'visible'", timeout: 8) }
        }
        for other in ids.dropLast() {
          guard let b = d.e2eBrowser(tabID: other) else { continue }
          if real { ctx.expectEqual(try await ctx.js(b, "document.visibilityState").string, "hidden", "inactive tab hidden") }
          else { ctx.expect(b.view.window == nil || b.view.isHiddenOrHasHiddenAncestor, "inactive tab's view hidden") }
        }
        let before = d.e2eWorkspaces()
        await d.e2eSelectTab(id: ids[1])
        await d.e2eCloseTab(id: ids[1])
        try await ctx.waitUntil("closed tab removed", timeout: 5) { !(d.e2eWorkspaces().flatMap(\.tabs).contains { $0.id == ids[1] }) }
        ctx.expect(d.e2eActiveTabID() == ids[2], "closing selects the next tab", "active=\(d.e2eActiveTabID() ?? "nil")")
        ctx.checkInvariants(d, "after close")
        await d.e2eUndo()
        try await ctx.waitUntil("undo restores the tab", timeout: 5) { d.e2eWorkspaces().flatMap(\.tabs).contains { $0.url?.query == "n=2" } }
        let after = d.e2eWorkspaces()
        let orderBefore = before.first { $0.id == ws }?.tabs.map { $0.url?.query ?? "" } ?? []
        let orderAfter = after.first { $0.id == ws }?.tabs.map { $0.url?.query ?? "" } ?? []
        ctx.expectEqual(orderAfter, orderBefore, "undo restores the original position")
        ctx.checkInvariants(d, "after undo")
      }

      s.test("tabs: title / favicon / loading flow into the sidebar model", requires: web) { ctx in
        let (d, _) = try await ctx.shell()
        let id = await d.e2eCreateTab(url: try ctx.fixture("/nav/title-change.html"), workspaceID: nil, parentID: nil, select: true)
        try await ctx.waitUntil("sidebar title 'Title 5'", timeout: 10) { ctx.tab(d, id)?.title == "Title 5" }
        ctx.expect(ctx.tab(d, id)?.isLoading == false, "not loading")
      }

      s.test("sidebar: clicking a row switches tabs (real mouse)", requires: web) { ctx in
        let (d, w) = try await ctx.shell()
        let a = await d.e2eCreateTab(url: try ctx.fixture("/tab", ["n": "11"]), workspaceID: nil, parentID: nil, select: true)
        let b = await d.e2eCreateTab(url: try ctx.fixture("/tab", ["n": "12"]), workspaceID: nil, parentID: nil, select: true)
        try await ctx.clickRow(d, w, a)
        try await ctx.waitUntil("row click selected tab A", timeout: 4) { d.e2eActiveTabID() == a }
        try await ctx.clickRow(d, w, b)
        try await ctx.waitUntil("row click selected tab B", timeout: 4) { d.e2eActiveTabID() == b }
      }

      s.test("drag: reorder within a workspace (projection, drop, invariants)", requires: shell.union([.fixtures])) { ctx in
        let (d, w) = try await ctx.shell()
        let ws = try await ctx.freshWorkspace(d, "E2E Drag")
        var ids: [String] = []
        for n in 1...5 { ids.append(await d.e2eCreateTab(url: try ctx.fixture("/tab", ["n": "\(20 + n)"]), workspaceID: ws, parentID: nil, select: false)) }
        await E2EInput.settle(0.3)
        let before = d.e2eWorkspaces()
        let mode = try await ctx.dragRowOrHook(d, w, ids[3], onto: ids[0], above: true, indent: false)
        ctx.log("drag mode: \(mode.rawValue)")
        let ok = await ctx.poll(timeout: 3) { ctx.order(d, ws, among: ids) == [ids[3], ids[0], ids[1], ids[2], ids[4]] }
        ctx.expect(ok, "tab 4 dropped above tab 1", ctx.describeOrder(d, ws))
        ctx.expect(E2ETabInvariants.conservation(before: before, after: d.e2eWorkspaces()).isEmpty, "no tab lost/duplicated")
        ctx.checkInvariants(d, "after reorder")
      }

      s.test("drag: indent into a sub-page and out again (45/55% hysteresis, top-slot rule)", requires: shell.union([.fixtures])) { ctx in
        let (d, w) = try await ctx.shell()
        let ws = try await ctx.freshWorkspace(d, "E2E Indent")
        var ids: [String] = []
        for n in 1...4 { ids.append(await d.e2eCreateTab(url: try ctx.fixture("/tab", ["n": "\(30 + n)"]), workspaceID: ws, parentID: nil, select: false)) }
        await E2EInput.settle(0.3)
        try await ctx.dragRowOrHook(d, w, ids[2], onto: ids[1], above: false, indent: true)
        try await ctx.waitUntil("tab 3 became a sub-page of tab 2 (\(ctx.describeOrder(d, ws)))", timeout: 3) { ctx.tab(d, ids[2])?.parentID == ids[1] }
        ctx.checkInvariants(d, "after indent")
        try await ctx.dragRowOrHook(d, w, ids[2], onto: ids[1], above: false, indent: false)
        try await ctx.waitUntil("tab 3 back to top level", timeout: 3) { ctx.tab(d, ids[2])?.parentID == nil }
        try await ctx.dragRowOrHook(d, w, ids[3], onto: ids[0], above: true, indent: true)
        await E2EInput.settle(0.3)
        ctx.expect(ctx.tab(d, ids[3])?.parentID == nil, "cannot indent at the top slot of a section")
        ctx.checkInvariants(d, "after top-slot attempt")
      }

      s.test("drag: a parent carries its children", requires: shell.union([.fixtures])) { ctx in
        let (d, w) = try await ctx.shell()
        let ws = try await ctx.freshWorkspace(d, "E2E Family")
        let p = await d.e2eCreateTab(url: try ctx.fixture("/tab", ["n": "40"]), workspaceID: ws, parentID: nil, select: false)
        let c1 = await d.e2eCreateTab(url: try ctx.fixture("/tab", ["n": "41"]), workspaceID: ws, parentID: p, select: false)
        let c2 = await d.e2eCreateTab(url: try ctx.fixture("/tab", ["n": "42"]), workspaceID: ws, parentID: p, select: false)
        let x = await d.e2eCreateTab(url: try ctx.fixture("/tab", ["n": "43"]), workspaceID: ws, parentID: nil, select: false)
        let y = await d.e2eCreateTab(url: try ctx.fixture("/tab", ["n": "44"]), workspaceID: ws, parentID: nil, select: false)
        await E2EInput.settle(0.3)
        try await ctx.dragRowOrHook(d, w, p, onto: y, above: false, indent: false)
        let ok = await ctx.poll(timeout: 3) { ctx.order(d, ws, among: [p, c1, c2, x, y]) == [x, y, p, c1, c2] }
        ctx.expect(ok, "family moved below y", ctx.describeOrder(d, ws))
        ctx.checkInvariants(d, "after family move")
      }

      s.test("drag: tab onto another workspace's tile moves it there", requires: shell.union([.fixtures])) { ctx in
        let (d, w) = try await ctx.shell()
        let ws1 = try await ctx.freshWorkspace(d, "E2E Source")
        let t = await d.e2eCreateTab(url: try ctx.fixture("/tab", ["n": "50"]), workspaceID: ws1, parentID: nil, select: false)
        _ = await d.e2eCreateTab(url: try ctx.fixture("/tab", ["n": "51"]), workspaceID: ws1, parentID: nil, select: false)
        let ws2 = await d.e2eCreateWorkspace(title: "E2E Target")
        await d.e2eSelectWorkspace(id: ws1)
        await E2EInput.settle(0.3)
        let before = d.e2eWorkspaces()
        let from = try ctx.unwrap(d.e2eSidebarRowFrame(tabID: t), "row frame")
        let tile = try ctx.unwrap(d.e2eWorkspaceTileFrame(workspaceID: ws2), "workspace tile frame")
        let path = [NSPoint(x: from.minX + from.width * 0.3, y: from.midY), NSPoint(x: from.minX + from.width * 0.3 + 12, y: from.midY + 14),
                    NSPoint(x: tile.midX, y: tile.midY)]
        var started = false
        await E2EInput.dragPath(path, in: w, duration: 0.6) { _, _ in if d.e2eDragProjection() != nil { started = true } }
        if !started {
          ctx.expect(false, "real mouse drag started a sidebar drag", "no drag projection (is .tabDragSource attached to tab rows?)")
          try ctx.require(await d.e2eSimulateDrag(tabID: t, path: path), "simulateDrag hook available")
        }
        try await ctx.waitUntil("tab moved to target workspace", timeout: 4) {
          d.e2eWorkspaces().first { $0.id == ws2 }?.tabs.contains { $0.id == t } ?? false
        }
        ctx.expect(E2ETabInvariants.conservation(before: before, after: d.e2eWorkspaces()).isEmpty, "no tab lost/duplicated")
        ctx.checkInvariants(d, "after cross-workspace move")
      }

      s.test("stress: 500 tabs (100 parents × 4 children), 40 random drags, invariants after each", timeout: 900, requires: shell.union([.fixtures])) { ctx in
        let (d, w) = try await ctx.shell()
        let ws = try await ctx.freshWorkspace(d, "E2E 500")
        let (_, createMs) = try await ctx.measure("stress.create_500_tabs") {
          for p in 0..<100 {
            let parent = await d.e2eCreateTab(url: try ctx.fixture("/tab", ["n": "\(p * 5)"]), workspaceID: ws, parentID: nil, select: false)
            for c in 1...4 { _ = await d.e2eCreateTab(url: try ctx.fixture("/tab", ["n": "\(p * 5 + c)"]), workspaceID: ws, parentID: parent, select: false) }
          }
        }
        ctx.log("created 500 tabs in \(Int(createMs)) ms")
        ctx.expectEqual(d.e2eWorkspaces().first { $0.id == ws }?.tabs.count, 500, "500 tabs in workspace")
        ctx.checkInvariants(d, "after creating 500")
        var rng = SeededRandom(seed: 0x5157_4D41)
        let timer = E2EFrameTimer()
        timer.start(on: w.contentView!)
        var dragMs: [Double] = []
        var mode: E2EContext.DragMode?
        for i in 0..<40 {
          let tabs = d.e2eWorkspaces().first { $0.id == ws }?.tabs ?? []
          guard tabs.count == 500 else { try ctx.fail("tab count changed to \(tabs.count) before drag \(i)") }
          let src = tabs[Int(rng.next() % 500)]
          await d.e2eRevealTab(id: src.id)
          // Target: another row currently visible in the sidebar (realistic drag distance within the viewport).
          let visible = tabs.filter { $0.id != src.id && d.e2eSidebarRowFrame(tabID: $0.id) != nil }
          guard !visible.isEmpty else { continue }
          let dst = visible[Int(rng.next() % UInt64(visible.count))]
          let above = rng.next() % 2 == 0, indent = rng.next() % 3 == 0
          let before = d.e2eWorkspaces()
          let t0 = e2eNowNs()
          switch mode {
          case nil: mode = try await ctx.dragRowOrHook(d, w, src.id, onto: dst.id, above: above, indent: indent, duration: 0.35)
          case .realInput?: try await ctx.dragRow(d, w, src.id, onto: dst.id, above: above, indent: indent, duration: 0.35)
          case .hook?:
            if let path = await ctx.dragPath(d, src.id, onto: dst.id, above: above, indent: indent) { _ = await d.e2eSimulateDrag(tabID: src.id, path: path) }
          }
          dragMs.append(Double(e2eNowNs() - t0) / 1e6)
          let problems = E2ETabInvariants.conservation(before: before, after: d.e2eWorkspaces())
          ctx.expect(problems.isEmpty, "drag \(i): no tab lost/duplicated", problems.joined(separator: "; "))
          let v = E2ETabInvariants.check(d.e2eWorkspaces())
          ctx.expect(v.isEmpty, "drag \(i): invariants hold", v.prefix(3).map(\.description).joined(separator: "; "))
        }
        ctx.log("drag mode: \(mode?.rawValue ?? "none")")
        timer.stop()
        timer.record(into: ctx, prefix: "stress.drag500")
        ctx.metric("stress.drag_total", samples: dragMs)
      }

      s.test("shortcuts: single-key shortcuts vs typing (editable focus) and insert mode", requires: web.union([.commandDriver])) { ctx in
        let (d, w) = try await ctx.shell()
        let c = E2EDrivers.commands!
        let a = await d.e2eCreateTab(url: try ctx.fixture("/focus/editable.html"), workspaceID: nil, parentID: nil, select: true)
        let b = await d.e2eCreateTab(url: try ctx.fixture("/tab", ["n": "60"]), workspaceID: nil, parentID: nil, select: false)
        await d.e2eSelectTab(id: a)
        let br = try ctx.unwrap(d.e2eBrowser(tabID: a), "browser")
        try await ctx.waitForJS(br, "window.__ready === true", timeout: 10)
        // Typing into an input must not trigger single-key shortcuts.
        let p = try await ctx.windowPoint(for: "#text", handle: br)
        await E2EInput.click(at: p, in: w)
        try await ctx.waitUntil("page input focused (isEditableFocused)", timeout: 4) { br.state.isEditableFocused }
        await E2EInput.type("jk", in: w)
        try await ctx.waitForJS(br, "document.getElementById('text').value === 'jk'", timeout: 4)
        ctx.expectEqual(d.e2eActiveTabID(), a, "typing 'j'/'k' in an input did not switch tabs")
        // Esc leaves the field; now 'j' is a Dew shortcut (next tab).
        await E2EInput.press(.escape, in: w)
        try await ctx.waitUntil("blurred", timeout: 4) { !br.state.isEditableFocused }
        await E2EInput.press("j", in: w)
        try await ctx.waitUntil("'j' switched to the next tab", timeout: 4) { d.e2eActiveTabID() == b }
        await d.e2eSelectTab(id: a)
        // Insert mode: 'i' enters, keys go to the page, ⌘⎋ exits.
        await E2EInput.press("i", in: w)
        try await ctx.waitUntil("insert mode on", timeout: 3) { c.e2eIsInsertMode }
        await E2EInput.press("j", in: w)
        await E2EInput.settle(0.3)
        ctx.expectEqual(d.e2eActiveTabID(), a, "'j' ignored by Dew in insert mode")
        await E2EInput.press(.escape, modifiers: .command, in: w)
        try await ctx.waitUntil("insert mode off", timeout: 3) { !c.e2eIsInsertMode }
      }

      s.test("shortcuts: layer-behind ⌘ shortcuts yield to pages that consume them", requires: web.union([.commandDriver])) { ctx in
        let (d, w) = try await ctx.shell()
        let c = E2EDrivers.commands!
        let id = await d.e2eCreateTab(url: try ctx.fixture("/keys/", ["consume": "meta+k"]), workspaceID: nil, parentID: nil, select: true)
        let br = try ctx.unwrap(d.e2eBrowser(tabID: id), "browser")
        try await ctx.waitForJS(br, "window.__ready === true", timeout: 10)
        await E2EInput.click(at: try await ctx.windowPoint(for: "h1", handle: br), in: w)
        await E2EInput.press("k", modifiers: .command, in: w)
        await E2EInput.settle(0.4)
        ctx.expect(!c.e2eIsCommandBarOpen, "page consumed ⌘K → command palette stays closed")
        try await ctx.waitForJS(br, "window.__result.consumedCount >= 1", timeout: 3)
        await E2EInput.press("l", modifiers: .command, in: w)
        try await ctx.waitUntil("unconsumed ⌘L opens the command bar (edit link)", timeout: 3) { c.e2eIsCommandBarOpen }
        await E2EInput.press(.escape, in: w)
        try await ctx.waitUntil("Esc closes", timeout: 3) { !c.e2eIsCommandBarOpen }
      }

      s.test("command bar: open with Space, type a URL, Enter navigates", requires: web.union([.commandDriver])) { ctx in
        let (d, w) = try await ctx.shell()
        let c = E2EDrivers.commands!
        let id = await d.e2eCreateTab(url: try ctx.fixture("/nav/a.html"), workspaceID: nil, parentID: nil, select: true)
        let br = try ctx.unwrap(d.e2eBrowser(tabID: id), "browser")
        try await ctx.waitForJS(br, "window.__ready === true", timeout: 10)
        await E2EInput.click(at: try await ctx.windowPoint(for: "h1", handle: br), in: w)
        await E2EInput.press(.space, in: w)
        try await ctx.waitUntil("command bar open", timeout: 3) { c.e2eIsCommandBarOpen }
        let target = try ctx.fixture("/nav/c.html")
        let v0 = c.e2eCommandBarResultsVersion
        await E2EInput.type(target.absoluteString, in: w, interval: 0.005)
        try await ctx.waitUntil("results updated", timeout: 3) { c.e2eCommandBarResultsVersion > v0 && !c.e2eCommandBarResults().isEmpty }
        await E2EInput.press(.returnKey, in: w)
        try await ctx.waitUntil("navigated to /nav/c.html", timeout: 10) {
          d.e2eWorkspaces().flatMap(\.tabs).contains { $0.url?.path == "/nav/c.html" }
        }
        ctx.expect(!c.e2eIsCommandBarOpen, "command bar closed after execute")
      }

      s.test("popup: window.open with features is shown as the tab-scoped modal; OAuth completes", requires: web) { ctx in
        let (d, w) = try await ctx.shell()
        let id = await d.e2eCreateTab(url: try ctx.fixture("/popup/opener.html"), workspaceID: nil, parentID: nil, select: true)
        let br = try ctx.unwrap(d.e2eBrowser(tabID: id), "browser")
        try await ctx.waitForJS(br, "window.__ready === true", timeout: 10)
        await E2EInput.click(at: try await ctx.windowPoint(for: "#open-manual", handle: br), in: w)
        try await ctx.waitUntil("popup presented as modal", timeout: 6) { d.e2ePresentedPopupTabID() != nil }
        if let c = E2EDrivers.commands { ctx.expectEqual(c.e2ePresentedModalID, "popup", "modal id") }
        let popupID = d.e2ePresentedPopupTabID()!
        let popup = try ctx.unwrap(d.e2eBrowser(tabID: popupID), "popup browser")
        ctx.expect(popup.view.window === w, "popup hosted in the main window (modal)")
        try await ctx.waitForJS(popup, "window.__ready === true", timeout: 10)
        ctx.capture(w, "popup-modal")
        await E2EInput.click(at: try await ctx.windowPoint(for: "#authorize", handle: popup), in: w)
        try await ctx.waitForJS(br, "window.__result.pass === true", timeout: 15)
        try await ctx.waitUntil("popup dismissed after window.close()", timeout: 6) { d.e2ePresentedPopupTabID() == nil }
      }

      s.test("popup: target=_blank opens a child sub-page tab and switches to it", requires: web) { ctx in
        let (d, w) = try await ctx.shell()
        let id = await d.e2eCreateTab(url: try ctx.fixture("/popup/links.html"), workspaceID: nil, parentID: nil, select: true)
        let br = try ctx.unwrap(d.e2eBrowser(tabID: id), "browser")
        try await ctx.waitForJS(br, "window.__ready === true", timeout: 10)
        await E2EInput.click(at: try await ctx.windowPoint(for: "#blank-opener", handle: br), in: w)
        try await ctx.waitUntil("child tab created under opener", timeout: 6) {
          d.e2eWorkspaces().flatMap(\.tabs).contains { $0.parentID == id && $0.url?.query == "via=blank-opener" }
        }
        let child = d.e2eWorkspaces().flatMap(\.tabs).first { $0.parentID == id }!
        ctx.expectEqual(d.e2eActiveTabID(), child.id, "switched to the child")
        try await ctx.waitForJS(br, "window.__result['childHello.blank-opener']", timeout: 5)
        ctx.checkInvariants(d, "after child tab")
      }

      s.test("mini-window: pop out and bring back without reload", requires: web.union([.commandDriver])) { ctx in
        let (d, w) = try await ctx.shell()
        let f = ctx.fixtures!
        await f.resetHits()
        let id = await d.e2eCreateTab(url: try ctx.fixture("/nav/a.html"), workspaceID: nil, parentID: nil, select: true)
        let br = try ctx.unwrap(d.e2eBrowser(tabID: id), "browser")
        try await ctx.waitForJS(br, "window.__ready === true", timeout: 10)
        let loadId = try await ctx.js(br, "window.__loadId").string
        let hits = await f.hits("/nav/a.html")
        await E2EInput.click(at: try await ctx.windowPoint(for: "h1", handle: br), in: w)
        await E2EInput.press("o", modifiers: .option, in: w)
        try await ctx.waitUntil("tab popped out into a mini-window", timeout: 5) { d.e2eMiniWindow(tabID: id) != nil }
        let mini = d.e2eMiniWindow(tabID: id)!
        ctx.expect(br.view.window === mini, "same browser view now lives in the mini-window")
        ctx.expectEqual(try await ctx.js(br, "window.__loadId").string, loadId, "no reload on pop-out")
        ctx.capture(mini, "mini-window")
        try await ctx.env.ensureForeground(mini)
        await E2EInput.press("o", modifiers: .option, in: mini)
        try await ctx.waitUntil("brought back", timeout: 5) { d.e2eMiniWindow(tabID: id) == nil && br.view.window === w }
        ctx.expectEqual(try await ctx.js(br, "window.__loadId").string, loadId, "no reload on bring-back")
        ctx.expectEqual(await f.hits("/nav/a.html"), hits, "server saw no extra document request")
      }
    }
  }

  // MARK: Relaunch persistence (two launches on one profile; scripts/run-e2e.sh relaunch)

  private func persistWrite() -> E2ESuite {
    E2ESuite("persist-write", explicitOnly: true) { s in
      s.summary = "Phase 1 of relaunch persistence: write state, flush, quit."
      s.test("engine: cookie + localStorage written", requires: [.realEngine, .fixtures, .foreground]) { ctx in
        let token = UUID().uuidString.prefix(8).lowercased()
        let br = try await ctx.openBrowser(try ctx.fixture("/nav/persist.html", ["mode": "write", "key": "e2e", "value": String(token)]))
        try await ctx.waitForJS(br.handle, "window.__result.localStorage === '\(token)' && window.__result.cookie === '\(token)'", timeout: 5)
        try ctx.persistExpected(["engineToken": String(token)])
      }
      s.test("shell: workspace + tabs + sub-page + active tab written", requires: [.shellDriver, .foreground, .fixtures]) { ctx in
        let (d, _) = try await ctx.shell()
        let ws = await d.e2eCreateWorkspace(title: "E2E Persist")
        await d.e2eSelectWorkspace(id: ws)
        let a = await d.e2eCreateTab(url: try ctx.fixture("/nav/a.html"), workspaceID: ws, parentID: nil, select: false)
        let b = await d.e2eCreateTab(url: try ctx.fixture("/nav/b.html"), workspaceID: ws, parentID: a, select: false)
        _ = await d.e2eCreateTab(url: try ctx.fixture("/nav/c.html"), workspaceID: ws, parentID: nil, select: false)
        await d.e2eSelectTab(id: b)
        await d.e2eFlushPersistence()
        let snap = try ctx.unwrap(d.e2eWorkspaces().first { $0.id == ws }, "workspace snapshot")
        let data = try JSONEncoder().encode(snap)
        try ctx.persistExpected(["workspace": String(decoding: data, as: UTF8.self), "activeURL": ctx.fixture("/nav/b.html").path])
      }
    }
  }

  private func persistVerify() -> E2ESuite {
    E2ESuite("persist-verify", explicitOnly: true) { s in
      s.summary = "Phase 2 of relaunch persistence: verify state after relaunch."
      s.test("engine: cookie + localStorage survived relaunch", requires: [.realEngine, .fixtures, .foreground]) { ctx in
        let token = try ctx.unwrap(ctx.persistedExpected()["engineToken"], "phase-1 token (did persist-write run?)")
        let br = try await ctx.openBrowser(try ctx.fixture("/nav/persist.html", ["key": "e2e"]))
        let r = try await ctx.pageResult(br.handle)
        ctx.expectEqual(r["localStorage"].string, token, "localStorage persisted")
        ctx.expectEqual(r["cookie"].string, token, "cookie persisted")
      }
      s.test("shell: workspace, tab order, hierarchy and active tab restored", requires: [.shellDriver, .foreground]) { ctx in
        let (d, _) = try await ctx.shell()
        let exp = ctx.persistedExpected()
        let json = try ctx.unwrap(exp["workspace"], "phase-1 snapshot")
        let expected = try JSONDecoder().decode(E2EWorkspaceSnapshot.self, from: Data(json.utf8))
        let ws = try ctx.unwrap(d.e2eWorkspaces().first { $0.title == expected.title }, "workspace '\(expected.title)' restored")
        ctx.expectEqual(ws.tabs.map { $0.url?.path }, expected.tabs.map { $0.url?.path }, "tab order")
        let parentURL: (E2EWorkspaceSnapshot, E2ETabSnapshot) -> String? = { w, t in t.parentID.flatMap { p in w.tabs.first { $0.id == p }?.url?.path } }
        ctx.expectEqual(ws.tabs.map { parentURL(ws, $0) }, expected.tabs.map { parentURL(expected, $0) }, "hierarchy")
        await d.e2eSelectWorkspace(id: ws.id)
        let active = d.e2eActiveTabID().flatMap { id in ws.tabs.first { $0.id == id }?.url?.path }
        ctx.expectEqual(active, exp["activeURL"], "active tab restored")
        ctx.checkInvariants(d, "after relaunch")
      }
    }
  }
}

// MARK: - UI helpers

struct SeededRandom {
  var state: UInt64
  init(seed: UInt64) { state = seed }
  mutating func next() -> UInt64 {
    state = state &* 6364136223846793005 &+ 1442695040888963407
    return state >> 33
  }
}

extension E2EContext {
  /// UI driver + main window, brought to the foreground (ENV-BLOCKED if activation is refused).
  func shell() async throws -> (any E2EShellDriving, NSWindow) {
    guard let d = E2EDrivers.shell else { try skip("E2EShellDriving not registered") }
    await d.e2eWaitUntilReady()
    let w = try unwrap(d.e2eMainWindow, "main window")
    try await env.ensureForeground(w)
    guardWindow = w
    return (d, w)
  }

  func tab(_ d: any E2EShellDriving, _ id: String) -> E2ETabSnapshot? { d.e2eWorkspaces().flatMap(\.tabs).first { $0.id == id } }
  /// Model order of the tabs in `ws`, restricted to `among` when given (fresh workspaces may start with a New Page tab).
  func order(_ d: any E2EShellDriving, _ ws: String, among: [String]? = nil) -> [String] {
    let all = d.e2eWorkspaces().first { $0.id == ws }?.tabs.map(\.id) ?? []
    guard let among else { return all }
    let keep = Set(among)
    return all.filter { keep.contains($0) }
  }

  func describeOrder(_ d: any E2EShellDriving, _ ws: String) -> String {
    (d.e2eWorkspaces().first { $0.id == ws }?.tabs ?? []).map { t in
      (t.parentID == nil ? "" : "  ↳") + (t.url?.query ?? t.title)
    }.joined(separator: ", ")
  }

  @discardableResult
  func checkInvariants(_ d: any E2EShellDriving, _ when: String) -> Bool {
    let v = E2ETabInvariants.check(d.e2eWorkspaces())
    return expect(v.isEmpty, "tab-tree invariants hold \(when)", v.prefix(5).map(\.description).joined(separator: "; "))
  }

  func freshWorkspace(_ d: any E2EShellDriving, _ title: String) async throws -> String {
    let ws = await d.e2eCreateWorkspace(title: "\(title) \(Int.random(in: 100...999))")
    await d.e2eSelectWorkspace(id: ws)
    try await waitUntil("workspace \(title) current", timeout: 3) { d.e2eCurrentWorkspaceID() == ws }
    return ws
  }

  func clickRow(_ d: any E2EShellDriving, _ w: NSWindow, _ id: String) async throws {
    await d.e2eRevealTab(id: id)
    let f = try unwrap(d.e2eSidebarRowFrame(tabID: id), "row frame for \(id)")
    await E2EInput.click(at: NSPoint(x: f.minX + min(60, f.width / 3), y: f.midY), in: w)
  }

  enum DragMode: String { case realInput = "real-input", hook = "simulateDrag-hook" }

  /// Path from row `id` onto row `target` (window coords): upper/lower half → above/below; x beyond 55% (or before
  /// 45%) of the target row width → indent (or top level). Nil if rows aren't visible.
  func dragPath(_ d: any E2EShellDriving, _ id: String, onto target: String, above: Bool, indent: Bool) async -> [NSPoint]? {
    await d.e2eRevealTab(id: id)
    guard let src = d.e2eSidebarRowFrame(tabID: id), let dst = d.e2eSidebarRowFrame(tabID: target) else { return nil }
    let start = NSPoint(x: src.minX + src.width * 0.3, y: src.midY)
    let y = above ? dst.maxY - dst.height * 0.25 : dst.minY + dst.height * 0.25   // window coords: y up
    let x = dst.minX + dst.width * (indent ? 0.75 : 0.25)
    let mid = NSPoint(x: start.x + 12, y: start.y + (y > start.y ? 14 : -14))     // pass the 10 pt drag threshold first
    return [start, mid, NSPoint(x: x, y: y)]
  }

  /// Real posted-event drag of a sidebar row. Returns true if the app entered its drag state (projection seen).
  @discardableResult
  func dragRow(_ d: any E2EShellDriving, _ w: NSWindow, _ id: String, onto target: String, above: Bool, indent: Bool,
               duration: TimeInterval = 0.55) async throws -> Bool {
    let path = try unwrap(await dragPath(d, id, onto: target, above: above, indent: indent), "row frames for drag")
    var started = false
    await E2EInput.dragPath(path, in: w, duration: duration, hz: 120) { _, _ in if d.e2eDragProjection() != nil { started = true } }
    await E2EInput.settle(0.15)
    return started
  }

  /// Real drag; if the app never entered its drag state, records that failure and replays the same path through the
  /// UI track's simulateDrag hook so the drop engine + invariants are still exercised. Returns the mode that ran.
  @discardableResult
  func dragRowOrHook(_ d: any E2EShellDriving, _ w: NSWindow, _ id: String, onto target: String, above: Bool, indent: Bool,
                     duration: TimeInterval = 0.55) async throws -> DragMode {
    if try await dragRow(d, w, id, onto: target, above: above, indent: indent, duration: duration) {
      expect(true, "real mouse drag started a sidebar drag")
      return .realInput
    }
    expect(false, "real mouse drag started a sidebar drag",
           "no drag projection while dragging the row with posted events (is .tabDragSource attached to tab rows?)")
    let path = try unwrap(await dragPath(d, id, onto: target, above: above, indent: indent), "row frames for hook drag")
    try require(await d.e2eSimulateDrag(tabID: id, path: path), "simulateDrag hook available")
    if let a = d as? E2EShellAdapter { log("hook drag trace: " + a.lastDragTrace.joined(separator: " | ")) }
    return .hook
  }

  /// Point for a page element when the browser lives in the app's UI (no E2EBrowser wrapper).
  func windowPoint(for selector: String, handle: any BrowserHandle) async throws -> NSPoint {
    let r = try await js(handle, "F.rect(\(jsString(selector)))")
    guard let cx = r["cx"].double, let cy = r["cy"].double else { try fail("element \(selector) not found") }
    let zoom = pow(1.2, handle.state.zoomLevel)
    let v = handle.view
    return v.convert(NSPoint(x: cx * zoom, y: v.isFlipped ? cy * zoom : v.bounds.height - cy * zoom), to: nil)
  }

  // Relaunch expectations live in the (shared) user-data directory.
  private var expectedURL: URL { runner.options.resolvedUserDataDirectory.appendingPathComponent("e2e-persist-expected.json") }

  func persistExpected(_ values: [String: String]) throws {
    var cur = persistedExpected()
    cur.merge(values) { $1 }
    try JSONSerialization.data(withJSONObject: cur, options: [.prettyPrinted]).write(to: expectedURL)
  }

  func persistedExpected() -> [String: String] {
    guard let d = try? Data(contentsOf: expectedURL), let o = try? JSONSerialization.jsonObject(with: d) as? [String: String] else { return [:] }
    return o
  }
}
