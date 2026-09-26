import AppKit
import DewCore

/// UI-level E2E of the real Dew shell. Everything a test verifies as user behaviour is driven with posted NSEvents
/// on the real window (row clicks, 120 Hz real-time drags, menu shortcuts); the shell driver (E2EDrivers.shell — the
/// interim E2EShellAdapter over AppState until the UI track registers its own) only provides model snapshots,
/// geometry and fast setup. Runs on the mock engine; web-content assertions switch to fixtures with the real engine.
/// After every drop: conservation (no lost/duplicated tab) + the 11 tab-tree invariants (incl. display
/// order and, where cheap, persistence read-back).
final class UISuites: E2ESuiteProvider {
  override func suites() -> [E2ESuite] {
    [ui(), persistWrite(), persistVerify()]
  }

  private func ui() -> E2ESuite {
    E2ESuite("ui") { s in
      s.summary = "Sidebar create/switch/close/undo, drag reorder/indent/un-indent/family/cross-workspace/new-workspace/split/outside/cancel with invariants after every drop, 500-tab drag+scroll+switch stress, links/popup modal/mini-window, ⌘Q guard, shortcuts & command bar (hooks)."
      let shell: Set<E2ERequirement> = [.shellDriver, .foreground, .fixtures]
      let web: Set<E2ERequirement> = [.shellDriver, .foreground, .fixtures, .realEngine]

      // MARK: Launch & basic tab lifecycle

      s.test("launch: main window key, no ghost windows, invariants hold", requires: shell) { ctx in
        let (d, w) = try await ctx.shell()
        ctx.expect(w.isKeyWindow && NSApp.isActive, "main window key")
        ctx.expect(!d.e2eWorkspaces().isEmpty, "at least one workspace")
        ctx.expect(ctx.env.windowCensus().engineOwnedVisible == 0, "no visible engine-owned (ghost) windows", "\(ctx.env.windowCensus())")
        ctx.capture(w, "main-window")
        ctx.checkTree(d, "at launch")
      }

      s.test("sidebar: created tabs get rows; clicking rows switches the displayed page", requires: shell) { ctx in
        let (d, w) = try await ctx.shell()
        let (_, ids) = try await ctx.workspace(d, "Switch", tree: [("1", []), ("2", []), ("3", [])])
        for id in ids { ctx.expect(d.e2eSidebarRowFrame(tabID: id) != nil, "row rendered for tab \(ctx.name(d, id))") }
        for id in ids + [ids[0]] {
          let (_, ms) = try await ctx.measure("switch.row_click_to_displayed", record: false) {
            try await ctx.clickRow(d, w, id)
            try await ctx.waitUntil("row click shows \(ctx.name(d, id))", timeout: 3) { ctx.isDisplayed(d, w, id) }
          }
          ctx.log("switch to \(ctx.name(d, id)) displayed after \(Int(ms)) ms")
          for other in ids where other != id {
            if let b = d.e2eBrowser(tabID: other) { ctx.expect(b.view.window == nil || b.view.isHiddenOrHasHiddenAncestor, "inactive \(ctx.name(d, other)) hidden") }
          }
        }
        ctx.checkTree(d, "after switching")
      }

      s.test("sidebar: ⌘W marks the active page done (next selected), ⌘Z restores it in place", requires: shell) { ctx in
        let (d, w) = try await ctx.shell()
        let (ws, ids) = try await ctx.workspace(d, "Close", tree: [("1", []), ("2", []), ("3", [])])
        try await ctx.clickRow(d, w, ids[1])
        try await ctx.waitUntil("tab 2 displayed", timeout: 3) { ctx.isDisplayed(d, w, ids[1]) }
        let before = d.e2eWorkspaces()
        let orderBefore = ctx.order(d, ws)
        await E2EInput.press("w", modifiers: .command, in: w)
        try await ctx.waitUntil("tab 2 removed", timeout: 3) { ctx.tab(d, ids[1]) == nil }
        ctx.expectEqual(d.e2eActiveTabID(), ids[2], "next tab selected after closing")
        ctx.expect(E2ETabInvariants.conservation(before: before, after: d.e2eWorkspaces(), expectRemoved: [ids[1]]).isEmpty, "only the closed tab left the tree")
        ctx.checkTree(d, "after ⌘W")
        await E2EInput.press("w", modifiers: .command, in: w)   // close the last one → previous becomes active
        try await ctx.waitUntil("tab 3 removed", timeout: 3) { ctx.tab(d, ids[2]) == nil }
        ctx.expectEqual(d.e2eActiveTabID(), ids[0], "closing the last tab selects the previous one")
        await E2EInput.press("z", modifiers: .command, in: w)
        await E2EInput.press("z", modifiers: .command, in: w)
        try await ctx.waitUntil("both restored", timeout: 3) { ctx.tab(d, ids[1]) != nil && ctx.tab(d, ids[2]) != nil }
        ctx.expectEqual(ctx.order(d, ws), orderBefore, "⌘Z restores the original positions")
        ctx.checkTree(d, "after ⌘Z", persisted: true)
      }

      // MARK: Drag & drop (real posted mouse events)

      s.test("drag: reorder a tab above the first tab", requires: shell) { ctx in
        let (d, w) = try await ctx.shell()
        let (ws, ids) = try await ctx.workspace(d, "Reorder", tree: [("1", []), ("2", []), ("3", []), ("4", []), ("5", [])])
        let r = try await ctx.drag(d, w, ids[3], onto: ids[0], above: true, indent: false)
        ctx.expectEqual(ctx.order(d, ws), [ids[3], ids[0], ids[1], ids[2], ids[4]], "tab 4 dropped above tab 1")
        try ctx.afterDrop(d, r, "reorder up", persisted: true)
        let r2 = try await ctx.drag(d, w, ids[0], onto: ids[4], above: false, indent: false)
        ctx.expectEqual(ctx.order(d, ws), [ids[3], ids[1], ids[2], ids[4], ids[0]], "tab 1 dropped below tab 5")
        try ctx.afterDrop(d, r2, "reorder down", persisted: true)
      }

      s.test("drag: indent into a sub-page, un-indent, no indent at the top slot (45/55 % rule)", requires: shell) { ctx in
        let (d, w) = try await ctx.shell()
        let (ws, ids) = try await ctx.workspace(d, "Indent", tree: [("1", []), ("2", []), ("3", []), ("4", [])])
        let r1 = try await ctx.drag(d, w, ids[2], onto: ids[1], above: false, indent: true)
        ctx.expectEqual(ctx.tab(d, ids[2])?.parentID, ids[1], "tab 3 became a sub-page of tab 2")
        try ctx.afterDrop(d, r1, "indent")
        let r2 = try await ctx.drag(d, w, ids[2], onto: ids[1], above: false, indent: false)
        ctx.expect(ctx.tab(d, ids[2])?.parentID == nil, "tab 3 back to top level", ctx.describe(d, ws))
        try ctx.afterDrop(d, r2, "un-indent")
        let r3 = try await ctx.drag(d, w, ids[3], onto: ids[0], above: true, indent: nil, indentX: 0.8)
        ctx.expect(ctx.tab(d, ids[3])?.parentID == nil, "no sub-page at the top slot of a section", ctx.describe(d, ws))
        ctx.expectEqual(ctx.order(d, ws).first, ids[3], "tab 4 moved to the top")
        try ctx.afterDrop(d, r3, "top-slot indent attempt", persisted: true)
      }

      s.test("drag: a parent carries its children; a child dragged out becomes top level", requires: shell) { ctx in
        let (d, w) = try await ctx.shell()
        let (ws, ids) = try await ctx.workspace(d, "Family", tree: [("P", ["c1", "c2"]), ("X", []), ("Y", [])])
        let (p, c1, c2, x, y) = (ids[0], ids[1], ids[2], ids[3], ids[4])
        let r1 = try await ctx.drag(d, w, p, onto: y, above: false, indent: false)
        ctx.expectEqual(ctx.order(d, ws), [x, y, p, c1, c2], "family moved below Y")
        ctx.expect(ctx.tab(d, c1)?.parentID == p && ctx.tab(d, c2)?.parentID == p, "children still under P")
        try ctx.afterDrop(d, r1, "family move")
        let r2 = try await ctx.drag(d, w, c2, onto: x, above: true, indent: false)
        ctx.expect(ctx.tab(d, c2)?.parentID == nil, "c2 dragged out is top level", ctx.describe(d, ws))
        ctx.expectEqual(ctx.order(d, ws).first, c2, "c2 at the top")
        try ctx.afterDrop(d, r2, "child out", persisted: true)
      }

      s.test("drag: tab onto another workspace's tile moves it (children follow)", requires: shell) { ctx in
        let (d, w) = try await ctx.shell()
        let (target, _) = try await ctx.workspace(d, "Target", tree: [("t1", [])])
        let (source, ids) = try await ctx.workspace(d, "Source", tree: [("A", ["a1"]), ("B", [])])
        let tile = try ctx.unwrap(d.e2eWorkspaceTileFrame(workspaceID: target), "target workspace tile frame")
        let r = try await ctx.drag(d, w, ids[0], toPoint: NSPoint(x: tile.midX, y: tile.midY), expectTarget: "workspace")
        try await ctx.waitUntil("A moved to Target", timeout: 3) { ctx.order(d, target).contains(ids[0]) }
        ctx.expect(ctx.order(d, target).contains(ids[1]), "child a1 moved with its parent")
        ctx.expectEqual(ctx.order(d, source), [ids[2]], "source keeps only B")
        try ctx.afterDrop(d, r, "cross-workspace", persisted: true)
      }

      s.test("drag: tab onto the \"+\" button creates a new workspace containing it", requires: shell) { ctx in
        let (d, w) = try await ctx.shell()
        let (source, ids) = try await ctx.workspace(d, "Plus", tree: [("A", []), ("B", [])])
        let before = Set(d.e2eWorkspaces().map(\.id))
        let plus = try ctx.unwrap(d.e2eNewWorkspaceButtonFrame(), "+ button frame")
        let r = try await ctx.drag(d, w, ids[0], toPoint: NSPoint(x: plus.midX, y: plus.midY), expectTarget: "newWorkspaceButton")
        try await ctx.waitUntil("new workspace created", timeout: 3) { d.e2eWorkspaces().count > before.count }
        let created = d.e2eWorkspaces().first { !before.contains($0.id) }
        ctx.expectEqual(created?.tabs.map(\.id), [ids[0]], "new workspace holds the dropped tab")
        ctx.expectEqual(ctx.order(d, source), [ids[1]], "source keeps B")
        try ctx.afterDrop(d, r, "new-workspace drop", persisted: true)
      }

      s.test("drag: tab onto the split-screen target becomes the side page", requires: shell) { ctx in
        let (d, w) = try await ctx.shell()
        let (ws, ids) = try await ctx.workspace(d, "Split", tree: [("A", []), ("B", []), ("C", [])])
        try await ctx.clickRow(d, w, ids[0])
        let before = d.e2eWorkspaces()
        let src = try ctx.unwrap(await ctx.rowFrame(d, ids[1]), "row B")
        let g = await E2EDragGesture.begin(at: NSPoint(x: src.minX + src.width * 0.3, y: src.midY), in: w)
        await g.move(to: NSPoint(x: g.position.x + 14, y: g.position.y - 14), duration: 0.08)
        try await ctx.waitUntil("drag started", timeout: 1.5) { d.e2eDragProjection() != nil }
        try await ctx.waitUntil("split-screen drop target shown", timeout: 2) { d.e2eSplitDropTargetFrame() != nil }
        let split = d.e2eSplitDropTargetFrame()!
        await g.move(to: NSPoint(x: split.midX, y: split.midY), duration: 0.4)
        await g.hover(0.15)
        ctx.expectEqual((d as? E2EShellAdapter)?.dragHoveredTarget(), "splitScreen", "hovering the split-screen target")
        await g.release()
        try await ctx.waitUntil("B is a side page", timeout: 3) { ctx.tab(d, ids[1])?.area == .side }
        let snap = d.e2eWorkspaces().first { $0.id == ws }
        ctx.expectEqual(snap?.secondaryTabID, ids[1], "B shown in the side pane")
        ctx.expect(E2ETabInvariants.conservation(before: before, after: d.e2eWorkspaces()).isEmpty, "no tab lost/duplicated")
        ctx.checkTree(d, "after split drop", persisted: true)
        ctx.capture(w, "split-drop")
      }

      s.test("drag: releasing over no target or pressing Esc cancels without changes", requires: shell) { ctx in
        let (d, w) = try await ctx.shell()
        let (ws, ids) = try await ctx.workspace(d, "Cancel", tree: [("1", []), ("2", []), ("3", [])])
        let before = ctx.order(d, ws)
        let src = try ctx.unwrap(await ctx.rowFrame(d, ids[0]), "row 1")
        // Esc during the drag.
        var g = await E2EDragGesture.begin(at: NSPoint(x: src.minX + src.width * 0.3, y: src.midY), in: w)
        await g.move(to: NSPoint(x: g.position.x + 10, y: g.position.y - 60), duration: 0.2)
        try await ctx.waitUntil("drag started", timeout: 1.5) { d.e2eDragProjection() != nil }
        await E2EInput.press(.escape, in: w)
        try await ctx.waitUntil("Esc ended the drag", timeout: 2) { d.e2eDragProjection() == nil }
        await g.release()
        ctx.expectEqual(ctx.order(d, ws), before, "Esc: order unchanged")
        // Release over the page content (not a drop target; split target avoided by using the top bar area).
        let src2 = try ctx.unwrap(await ctx.rowFrame(d, ids[0]), "row 1 again")
        g = await E2EDragGesture.begin(at: NSPoint(x: src2.minX + src2.width * 0.3, y: src2.midY), in: w)
        await g.move(to: NSPoint(x: g.position.x + 12, y: g.position.y - 40), duration: 0.15)
        try await ctx.waitUntil("drag started", timeout: 1.5) { d.e2eDragProjection() != nil }
        let content = w.contentView!.bounds
        await g.move(to: NSPoint(x: content.midX, y: content.maxY - 12), duration: 0.35)
        await g.hover(0.1)
        let hovered = (d as? E2EShellAdapter)?.dragHoveredTarget()
        let anchored = d.e2eDragProjection()?.anchorTabID != nil
        await g.release()
        try await ctx.waitUntil("drag ended", timeout: 2) { d.e2eDragProjection() == nil }
        if hovered == nil && !anchored { ctx.expectEqual(ctx.order(d, ws), before, "release over no target: order unchanged") }
        else { ctx.log("release point hovered \(hovered ?? "a row slot") — cancel-by-release not asserted") }
        ctx.checkTree(d, "after cancels")
      }

      s.test("drag: dropping outside the window opens a mini-window with the same live page; closing brings it back", requires: shell) { ctx in
        let (d, w) = try await ctx.shell()
        let (_, ids) = try await ctx.workspace(d, "Outside", tree: [("A", []), ("B", [])])
        try await ctx.clickRow(d, w, ids[1])
        try await ctx.waitUntil("B displayed", timeout: 3) { ctx.isDisplayed(d, w, ids[1]) }
        let browserID = d.e2eBrowser(tabID: ids[1])?.id
        let src = try ctx.unwrap(await ctx.rowFrame(d, ids[1]), "row B")
        let g = await E2EDragGesture.begin(at: NSPoint(x: src.minX + src.width * 0.3, y: src.midY), in: w)
        await g.move(to: NSPoint(x: g.position.x + 14, y: g.position.y - 14), duration: 0.08)
        try await ctx.waitUntil("drag started", timeout: 1.5) { d.e2eDragProjection() != nil }
        await g.move(to: NSPoint(x: -120, y: w.contentView!.bounds.midY), duration: 0.35)
        await g.hover(0.1)
        ctx.expect(d.e2eDragProjection()?.outsideWindow == true, "drag knows it left the window")
        await g.release()
        try await ctx.waitUntil("mini-window opened for B", timeout: 3) { d.e2eMiniWindow(tabID: ids[1]) != nil }
        let mini = d.e2eMiniWindow(tabID: ids[1])!
        ctx.env.registerOwnWindow(mini)
        let b = try ctx.unwrap(d.e2eBrowser(tabID: ids[1]), "browser for B")
        ctx.expectEqual(b.id, browserID, "same live browser (no recreation/reload)")
        try await ctx.waitUntil("page view moved into the mini-window", timeout: 3) { b.view.window === mini }
        ctx.capture(mini, "mini-window")
        ctx.expect(ctx.tab(d, ids[1]) != nil, "tab still in the sidebar")
        mini.performClose(nil)
        try await ctx.waitUntil("mini-window closed", timeout: 3) { d.e2eMiniWindow(tabID: ids[1]) == nil }
        try await ctx.env.ensureForeground(w)
        try await ctx.clickRow(d, w, ids[1])
        try await ctx.waitUntil("page back in the main window", timeout: 3) { b.view.window === w || d.e2eBrowser(tabID: ids[1])?.view.window === w }
        ctx.expectEqual(d.e2eBrowser(tabID: ids[1])?.id, browserID, "still the same browser after bringing it back")
        ctx.checkTree(d, "after mini-window round trip")
      }

      // MARK: Stress

      s.test("stress: 500 tabs (100 parents × 4) — create, scroll, 60 row switches, 40 random drags with invariants", timeout: 900, requires: shell) { ctx in
        let (d, w) = try await ctx.shell()
        let wsID = await d.e2eCreateWorkspace(title: "E2E 500 \(Int.random(in: 100...999))")
        await d.e2eSelectWorkspace(id: wsID)
        var urls: [URL] = [], parents: [Int?] = []
        for p in 0..<100 {
          urls.append(try ctx.fixture("/tab", ["n": "\(p * 5)"])); parents.append(nil)
          let pi = urls.count - 1
          for c in 1...4 { urls.append(try ctx.fixture("/tab", ["n": "\(p * 5 + c)"])); parents.append(pi) }
        }
        let (ids, createMs) = await ctx.measure("stress.create_500_tabs_ms") { await d.e2eCreateTabs(urls: urls, parents: parents, workspaceID: wsID) }
        ctx.log("created \(ids.count) tabs in \(Int(createMs)) ms")
        ctx.expectEqual(ctx.order(d, wsID).count, 500, "500 tabs in the workspace")
        ctx.checkTree(d, "after creating 500", persisted: true)
        let scroll = try ctx.unwrap(d.e2eSidebarScrollView(), "sidebar scroll view")
        let timer = E2EFrameTimer()

        try await ctx.step("scroll the 500-row sidebar down and up (frame pacing)") {
          scroll.contentView.scroll(to: .zero); scroll.reflectScrolledClipView(scroll.contentView)
          await E2EInput.settle(0.2)
          let at = scroll.convert(NSPoint(x: scroll.bounds.midX, y: scroll.bounds.midY), to: nil)
          timer.start(on: w.contentView!)
          let y0 = scroll.contentView.bounds.origin.y
          await E2EInput.smoothScroll(dy: -12000, at: at, in: w, duration: 2.0)
          await E2EInput.settle(0.2)
          let y1 = scroll.contentView.bounds.origin.y
          await E2EInput.smoothScroll(dy: 12000, at: at, in: w, duration: 2.0)
          await E2EInput.settle(0.2)
          timer.stop()
          ctx.expect(abs(y1 - y0) > 2000, "sidebar scrolled far down", "\(y0) → \(y1)")
          ctx.expect(scroll.contentView.bounds.origin.y < y1 - 2000, "and back up", "\(scroll.contentView.bounds.origin.y)")
          timer.record(into: ctx, prefix: "stress.scroll500")
        }

        var rng = SeededRandom(seed: 0x5157_4D41)
        try await ctx.step("60 random row-click switches") {
          var selectMs: [Double] = [], displayMs: [Double] = []
          for _ in 0..<60 {
            let id = ids[Int(rng.next() % UInt64(ids.count))]
            await d.e2eRevealTab(id: id)
            guard let f = d.e2eSidebarRowFrame(tabID: id) else { continue }
            let t0 = e2eNowNs()
            await E2EInput.click(at: NSPoint(x: f.minX + min(70, f.width / 3), y: f.midY), in: w, holdFor: 0.02)
            var selected: Double?
            let ok = await ctx.poll(timeout: 2, interval: 0.002) {
              if selected == nil, d.e2eActiveTabID() == id { selected = Double(e2eNowNs() - t0) / 1e6 }
              return ctx.isDisplayed(d, w, id)
            }
            if let selected { selectMs.append(selected) }
            if ok { displayMs.append(Double(e2eNowNs() - t0) / 1e6) }
          }
          ctx.expect(displayMs.count >= 55, "≥55/60 switches displayed", "\(displayMs.count)")
          ctx.metric("stress.switch_click_to_selected_ms", samples: selectMs, keepSamples: false)
          ctx.metric("stress.switch_click_to_displayed_ms", samples: displayMs, keepSamples: false)
        }

        try await ctx.step("40 random real drags, invariants after each") {
          let dragTimer = E2EFrameTimer()
          dragTimer.start(on: w.contentView!)
          var commitMs: [Double] = []
          var failures = 0
          for i in 0..<40 {
            let tabs = ctx.order(d, wsID)
            guard tabs.count == 500 else { try ctx.fail("tab count changed to \(tabs.count) before drag \(i)") }
            let src = tabs[Int(rng.next() % 500)]
            await d.e2eRevealTab(id: src)
            let visible = tabs.filter { $0 != src && d.e2eSidebarRowFrame(tabID: $0) != nil && !ctx.isDescendant(d, $0, of: src) }
            guard !visible.isEmpty else { continue }
            let dst = visible[Int(rng.next() % UInt64(visible.count))]
            let above = rng.next() % 2 == 0, indent = rng.next() % 3 == 0
            let t0 = e2eNowNs()
            do {
              let r = try await ctx.drag(d, w, src, onto: dst, above: above, indent: indent, duration: 0.3, quiet: true)
              commitMs.append(Double(e2eNowNs() - t0) / 1e6)
              try ctx.afterDrop(d, r, "drag \(i)", persisted: i % 10 == 9, requireProjectionMatch: false)
            } catch {
              failures += 1
              ctx.expect(false, "drag \(i) completed", "\(error)")
            }
          }
          dragTimer.stop()
          dragTimer.record(into: ctx, prefix: "stress.drag500")
          ctx.metric("stress.drag_total_ms", samples: commitMs, keepSamples: false)
          ctx.metric("stress.drag_failures", Double(failures), unit: "count")
        }
      }

      // MARK: Links, popup modal (mock engine draws links; real engine uses fixtures)

      s.test("links: target=_blank opens a child sub-page and switches; ⌘-click opens a background sub-page", requires: shell) { ctx in
        let (d, w) = try await ctx.shell()
        let (ws, ids) = try await ctx.workspace(d, "Links", tree: [("opener", [])])
        let opener = ids[0]
        try await ctx.clickRow(d, w, opener)
        try await ctx.waitUntil("opener displayed", timeout: 3) { ctx.isDisplayed(d, w, opener) }
        if ctx.runner.engineIsMock {
          try await ctx.clickMockLink(d, w, tabID: opener, index: 1)
        } else {
          let b = try ctx.unwrap(d.e2eBrowser(tabID: opener), "opener browser")
          b.load(try ctx.fixture("/popup/links.html"))
          try await ctx.waitForJS(b, "window.__ready === true", timeout: 10)
          await E2EInput.click(at: try await ctx.windowPoint(for: "#blank-opener", handle: b), in: w)
        }
        try await ctx.waitUntil("child sub-page created under the opener", timeout: 4) { ctx.children(d, ws, of: opener).count == 1 }
        let child = ctx.children(d, ws, of: opener)[0]
        try await ctx.waitUntil("switched to the child", timeout: 3) { d.e2eActiveTabID() == child }
        ctx.checkTree(d, "after target=_blank")
        try await ctx.clickRow(d, w, opener)
        try await ctx.waitUntil("opener displayed again", timeout: 3) { ctx.isDisplayed(d, w, opener) }
        if ctx.runner.engineIsMock {
          try await ctx.clickMockLink(d, w, tabID: opener, index: 0, modifiers: .command)
        } else {
          let b = d.e2eBrowser(tabID: opener)!
          await E2EInput.click(at: try await ctx.windowPoint(for: "#plain", handle: b), in: w, modifiers: .command)
        }
        try await ctx.waitUntil("background sub-page created", timeout: 4) { ctx.children(d, ws, of: opener).count == 2 }
        ctx.expectEqual(d.e2eActiveTabID(), opener, "⌘-click keeps the opener active")
        ctx.checkTree(d, "after ⌘-click", persisted: true)
      }

      s.test("popup: window.open with features shows the tab-scoped popup modal; window.close dismisses it", requires: shell) { ctx in
        let (d, w) = try await ctx.shell()
        let (ws, ids) = try await ctx.workspace(d, "Popup", tree: [("site", [])])
        try await ctx.clickRow(d, w, ids[0])
        try await ctx.waitUntil("site displayed", timeout: 3) { ctx.isDisplayed(d, w, ids[0]) }
        let tabsBefore = ctx.order(d, ws)
        if ctx.runner.engineIsMock {
          try await ctx.clickMockLink(d, w, tabID: ids[0], index: 2)
        } else {
          let b = try ctx.unwrap(d.e2eBrowser(tabID: ids[0]), "browser")
          b.load(try ctx.fixture("/popup/opener.html"))
          try await ctx.waitForJS(b, "window.__ready === true", timeout: 10)
          await E2EInput.click(at: try await ctx.windowPoint(for: "#open-manual", handle: b), in: w)
        }
        try await ctx.waitUntil("popup modal presented", timeout: 4) { d.e2ePresentedPopupTabID() != nil }
        let popupID = d.e2ePresentedPopupTabID()!
        let popup = try ctx.unwrap(d.e2eBrowser(tabID: popupID), "popup browser")
        try await ctx.waitUntil("popup hosted in the main window", timeout: 3) { popup.view.window === w }
        ctx.expectEqual(ctx.order(d, ws), tabsBefore, "popup did not create a sidebar tab")
        ctx.capture(w, "popup-modal")
        if let mock = popup as? MockBrowserHandle {
          mock.simulateWindowClose()
        } else {
          try await ctx.waitForJS(popup, "window.__ready === true", timeout: 10)
          await E2EInput.click(at: try await ctx.windowPoint(for: "#authorize", handle: popup), in: w)
          let b = d.e2eBrowser(tabID: ids[0])!
          try await ctx.waitForJS(b, "window.__result.pass === true", timeout: 15)
        }
        try await ctx.waitUntil("popup dismissed after window.close()", timeout: 4) { d.e2ePresentedPopupTabID() == nil }
        ctx.checkTree(d, "after popup")
      }

      s.test("tabs: title / favicon / loading state flow into the sidebar model", requires: shell) { ctx in
        let (d, w) = try await ctx.shell()
        let url = try ctx.fixture(ctx.runner.engineIsMock ? "/tab" : "/nav/title-change.html", ["n": "77"])
        let (_, ids) = try await ctx.workspace(d, "State", tree: [("t", [])], urls: [url])
        try await ctx.clickRow(d, w, ids[0])
        let expected = ctx.runner.engineIsMock ? MockPage.title(for: url) : "Title 5"
        try await ctx.waitUntil("sidebar title \(expected)", timeout: 10) { ctx.tab(d, ids[0])?.title == expected }
        try await ctx.waitUntil("not loading", timeout: 5) { ctx.tab(d, ids[0])?.isLoading == false }
      }

      // MARK: Quit guard

      s.test("quit guard: a single ⌘Q shows \"Quitting Dew?\" and keeps running", requires: shell) { ctx in
        let (d, w) = try await ctx.shell()
        await E2EInput.press("q", modifiers: .command, in: w)
        try await ctx.waitUntil("quit confirmation shown", timeout: 2) { d.e2ePresentedModalIDs().contains { $0.contains("Quitting") } }
        await ctx.sleep(1.3)
        ctx.expect(!d.e2ePresentedModalIDs().contains { $0.contains("Quitting") }, "confirmation auto-dismissed after 1 s")
        ctx.expect(w.isVisible, "app still running")
      }

      // MARK: Shortcuts / command bar (need the command-bar track's hook)

      s.test("shortcuts: single-key shortcuts vs typing (editable focus) and insert mode", requires: web.union([.commandDriver])) { ctx in
        let (d, w) = try await ctx.shell()
        let c = E2EDrivers.commands!
        let (_, ids) = try await ctx.workspace(d, "Keys", tree: [("a", []), ("b", [])], urls: [try ctx.fixture("/focus/editable.html"), try ctx.fixture("/tab", ["n": "60"])])
        try await ctx.clickRow(d, w, ids[0])
        let br = try ctx.unwrap(d.e2eBrowser(tabID: ids[0]), "browser")
        try await ctx.waitForJS(br, "window.__ready === true", timeout: 10)
        await E2EInput.click(at: try await ctx.windowPoint(for: "#text", handle: br), in: w)
        try await ctx.waitUntil("page input focused (isEditableFocused)", timeout: 4) { br.state.isEditableFocused }
        await E2EInput.type("jk", in: w)
        try await ctx.waitForJS(br, "document.getElementById('text').value === 'jk'", timeout: 4)
        ctx.expectEqual(d.e2eActiveTabID(), ids[0], "typing 'j'/'k' in an input did not switch tabs")
        await E2EInput.press(.escape, in: w)
        try await ctx.waitUntil("blurred", timeout: 4) { !br.state.isEditableFocused }
        await E2EInput.press("j", in: w)
        try await ctx.waitUntil("'j' switched to the next tab", timeout: 4) { d.e2eActiveTabID() == ids[1] }
        try await ctx.clickRow(d, w, ids[0])
        await E2EInput.press("i", in: w)
        try await ctx.waitUntil("insert mode on", timeout: 3) { c.e2eIsInsertMode }
        await E2EInput.press("j", in: w)
        await E2EInput.settle(0.3)
        ctx.expectEqual(d.e2eActiveTabID(), ids[0], "'j' ignored by Dew in insert mode")
        await E2EInput.press(.escape, modifiers: .command, in: w)
        try await ctx.waitUntil("insert mode off", timeout: 3) { !c.e2eIsInsertMode }
      }

      s.test("command bar: open with Space, type a URL, Enter navigates", requires: shell.union([.commandDriver])) { ctx in
        let (d, w) = try await ctx.shell()
        let c = E2EDrivers.commands!
        let (ws, ids) = try await ctx.workspace(d, "Cmd", tree: [("a", [])])
        try await ctx.clickRow(d, w, ids[0])
        await E2EInput.click(at: NSPoint(x: w.contentView!.bounds.midX, y: w.contentView!.bounds.midY), in: w)
        await E2EInput.press(.space, in: w)
        try await ctx.waitUntil("command bar open", timeout: 3) { c.e2eIsCommandBarOpen }
        let target = try ctx.fixture("/nav/c.html")
        let v0 = c.e2eCommandBarResultsVersion
        await E2EInput.type(target.absoluteString, in: w, interval: 0.005)
        try await ctx.waitUntil("results updated", timeout: 3) { c.e2eCommandBarResultsVersion > v0 && !c.e2eCommandBarResults().isEmpty }
        await E2EInput.press(.returnKey, in: w)
        try await ctx.waitUntil("navigated to /nav/c.html", timeout: 10) {
          d.e2eWorkspaces().first { $0.id == ws }?.tabs.contains { $0.url?.path == "/nav/c.html" } ?? false
        }
        ctx.expect(!c.e2eIsCommandBarOpen, "command bar closed after execute")
      }
    }
  }

  // MARK: Relaunch persistence (two launches on one profile: scripts/run-e2e.sh relaunch)

  private func persistWrite() -> E2ESuite {
    E2ESuite("persist-write", explicitOnly: true) { s in
      s.summary = "Relaunch phase 1: build a tree (workspaces, sub-pages, side page, drag, close), record it, quit."
      s.test("shell: build and record the tree, then quit through applicationWillTerminate", requires: [.shellDriver, .foreground, .fixtures]) { ctx in
        let (d, w) = try await ctx.shell()
        let (wsB, idsB) = try await ctx.workspace(d, "Persist B", tree: [("b1", []), ("b2", ["b2a"])])
        let (wsA, idsA) = try await ctx.workspace(d, "Persist A", tree: [("a1", ["a1x", "a1y"]), ("a2", []), ("a3", []), ("a4", [])])
        let r = try await ctx.drag(d, w, idsA[4], onto: idsA[0], above: true, indent: false)   // a3 to the top
        try ctx.afterDrop(d, r, "persist drag")
        try await ctx.clickRow(d, w, idsA[5])
        await E2EInput.press("w", modifiers: .command, in: w)                                  // close a4
        try await ctx.waitUntil("a4 closed", timeout: 3) { ctx.tab(d, idsA[5]) == nil }
        if let app = (d as? E2EShellAdapter)?.app, let side = (d as? E2EShellAdapter)?.tab(idsA[3]) {
          app.actions.toggleTabInSideView(side)                                               // a2 → side page
        }
        try await ctx.clickRow(d, w, idsA[1])                                                  // a1x active
        try await ctx.waitUntil("a1x active", timeout: 3) { d.e2eActiveTabID() == idsA[1] }
        _ = wsB; _ = idsB
        let live = d.e2eWorkspaces()
        ctx.checkTree(d, "before quit", persisted: true)
        try ctx.persistExpected(["workspaces": String(decoding: try JSONEncoder().encode(live), as: UTF8.self),
                                 "currentWorkspace": d.e2eCurrentWorkspaceID() ?? "", "workspaceA": wsA])
        ctx.log("recorded \(live.count) workspaces, \(live.reduce(0) { $0 + $1.tabs.count }) tabs; the runner quits via applicationWillTerminate")
      }
      s.test("engine: cookie + localStorage written", requires: [.realEngine, .fixtures, .foreground]) { ctx in
        let token = UUID().uuidString.prefix(8).lowercased()
        let br = try await ctx.openBrowser(try ctx.fixture("/nav/persist.html", ["mode": "write", "key": "e2e", "value": String(token)]))
        try await ctx.waitForJS(br.handle, "window.__result.localStorage === '\(token)' && window.__result.cookie === '\(token)'", timeout: 5)
        try ctx.persistExpected(["engineToken": String(token)])
      }
    }
  }

  private func persistVerify() -> E2ESuite {
    E2ESuite("persist-verify", explicitOnly: true) { s in
      s.summary = "Relaunch phase 2: the restored tree is identical."
      s.test("shell: identical tree after relaunch (ids, order, hierarchy, areas, active pages, current workspace)", requires: [.shellDriver, .foreground]) { ctx in
        let (d, w) = try await ctx.shell()
        let exp = ctx.persistedExpected()
        let json = try ctx.unwrap(exp["workspaces"], "phase-1 record (did persist-write run on this profile?)")
        let expected = try JSONDecoder().decode([E2EWorkspaceSnapshot].self, from: Data(json.utf8))
        let live = d.e2eWorkspaces()
        let problems = E2ETabInvariants.persisted(live: expected, disk: live)
        ctx.expect(problems.isEmpty, "restored tree equals the recorded tree", problems.prefix(6).map(\.description).joined(separator: "; "))
        ctx.expectEqual(d.e2eCurrentWorkspaceID(), exp["currentWorkspace"], "current workspace restored")
        ctx.expectEqual(live.count, expected.count, "workspace count")
        ctx.expectEqual(live.reduce(0) { $0 + $1.tabs.count }, expected.reduce(0) { $0 + $1.tabs.count }, "tab count")
        ctx.checkTree(d, "after relaunch")
        ctx.capture(w, "after-relaunch")
      }
      s.test("engine: cookie + localStorage survived relaunch", requires: [.realEngine, .fixtures, .foreground]) { ctx in
        let token = try ctx.unwrap(ctx.persistedExpected()["engineToken"], "phase-1 token (did persist-write run?)")
        let br = try await ctx.openBrowser(try ctx.fixture("/nav/persist.html", ["key": "e2e"]))
        let r = try await ctx.pageResult(br.handle)
        ctx.expectEqual(r["localStorage"].string, token, "localStorage persisted")
        ctx.expectEqual(r["cookie"].string, token, "cookie persisted")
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

struct E2EDragResult {
  var before: [E2EWorkspaceSnapshot]
  var started: Bool
  var projectionMatched: Bool
  var projection: E2EDragProjection?
}

extension E2EContext {
  /// Shell driver + main window, brought to the foreground (ENV-BLOCKED if activation is refused).
  func shell() async throws -> (any E2EShellDriving, NSWindow) {
    guard let d = E2EDrivers.shell else { try skip("E2EShellDriving not registered") }
    await d.e2eWaitUntilReady()
    let w = try unwrap(d.e2eMainWindow, "main window")
    try await env.ensureForeground(w)
    guardWindow = w
    return (d, w)
  }

  func tab(_ d: any E2EShellDriving, _ id: String) -> E2ETabSnapshot? { d.e2eWorkspaces().flatMap(\.tabs).first { $0.id == id } }
  func order(_ d: any E2EShellDriving, _ ws: String) -> [String] { d.e2eWorkspaces().first { $0.id == ws }?.tabs.map(\.id) ?? [] }
  func children(_ d: any E2EShellDriving, _ ws: String, of parent: String) -> [String] {
    d.e2eWorkspaces().first { $0.id == ws }?.tabs.filter { $0.parentID == parent }.map(\.id) ?? []
  }
  func isDescendant(_ d: any E2EShellDriving, _ id: String, of parent: String) -> Bool { tab(d, id)?.parentID == parent }

  /// Short label for a tab (the `n=` of its fixture URL) for logs.
  func name(_ d: any E2EShellDriving, _ id: String) -> String {
    guard let t = tab(d, id) else { return String(id.prefix(6)) }
    return t.url?.query?.replacingOccurrences(of: "n=", with: "") ?? t.title
  }

  func describe(_ d: any E2EShellDriving, _ ws: String) -> String {
    (d.e2eWorkspaces().first { $0.id == ws }?.tabs ?? []).map { t in
      (t.parentID == nil ? "" : "↳") + (t.url?.query?.replacingOccurrences(of: "n=", with: "") ?? t.title) + (t.area == .main ? "" : "[\(t.area.rawValue)]")
    }.joined(separator: " ")
  }

  /// The tab's page view is on screen in `w` (displayed pane).
  func isDisplayed(_ d: any E2EShellDriving, _ w: NSWindow, _ id: String) -> Bool {
    guard d.e2eActiveTabID() == id, let b = d.e2eBrowser(tabID: id) else { return false }
    return b.view.window === w && !b.view.isHiddenOrHasHiddenAncestor
  }

  /// Fresh workspace with a tree given as [(name, [child names])]; returns ids in creation order (parents then children).
  /// Tab URLs are fixture pages (`/tab?n=<name>`) unless `urls` is given.
  func workspace(_ d: any E2EShellDriving, _ title: String, tree: [(String, [String])], urls: [URL]? = nil) async throws -> (String, [String]) {
    let ws = await d.e2eCreateWorkspace(title: "E2E \(title) \(Int.random(in: 100...999))")
    await d.e2eSelectWorkspace(id: ws)
    try await waitUntil("workspace \(title) current", timeout: 3) { d.e2eCurrentWorkspaceID() == ws }
    var list: [URL] = [], parents: [Int?] = []
    for (name, kids) in tree {
      list.append(try urls?[safeIndex: list.count] ?? fixture("/tab", ["n": name])); parents.append(nil)
      let pi = list.count - 1
      for k in kids { list.append(try urls?[safeIndex: list.count] ?? fixture("/tab", ["n": k])); parents.append(pi) }
    }
    let ids = await d.e2eCreateTabs(urls: list, parents: parents, workspaceID: ws)
    try require(ids.count == list.count, "created \(list.count) tabs", "\(ids.count)")
    // Fresh workspaces may carry a seed page; only our tabs matter for order assertions: drop others.
    let ours = Set(ids)
    for extra in order(d, ws) where !ours.contains(extra) { await d.e2eCloseTab(id: extra) }
    try await waitUntil("rows laid out", timeout: 3) { ids.allSatisfy { id in d.e2eSidebarRowFrame(tabID: id) != nil } || ids.count > 12 }
    log("workspace \(title): \(describe(d, ws))")
    return (ws, ids)
  }

  func rowFrame(_ d: any E2EShellDriving, _ id: String) async -> NSRect? {
    if let f = d.e2eSidebarRowFrame(tabID: id) { return f }
    await d.e2eRevealTab(id: id)
    return d.e2eSidebarRowFrame(tabID: id)
  }

  func clickRow(_ d: any E2EShellDriving, _ w: NSWindow, _ id: String) async throws {
    let f = try unwrap(await rowFrame(d, id), "row frame for \(name(d, id))")
    await E2EInput.click(at: NSPoint(x: f.minX + min(70, f.width / 3), y: f.midY), in: w)
  }

  /// Clicks one of the links the MockBrowserEngine draws (0 same tab, 1 target=_blank, 2 popup with features).
  func clickMockLink(_ d: any E2EShellDriving, _ w: NSWindow, tabID: String, index: Int, modifiers: NSEvent.ModifierFlags = []) async throws {
    let page = try unwrap(d.e2ePageView(tabID: tabID), "page view")
    let rect = NSRect(x: 40 + CGFloat(index) * 200, y: 190, width: 180, height: 24)   // MockPageView.linkRect (flipped)
    let yInView = page.isFlipped ? rect.midY : page.bounds.height - rect.midY
    let p = page.convert(NSPoint(x: rect.minX + 30, y: yInView), to: nil)
    await E2EInput.click(at: p, in: w, modifiers: modifiers)
  }

  /// Real posted-event drag of row `id` onto row `target`: upper/lower quarter → above/below; x at 25 % / 75 % of the
  /// row → top level / sub-page (`indent: nil` leaves x at `indentX`). Adjusts like a user until
  /// the projection shows the intended slot (rows move as the placeholder moves), then releases.
  @discardableResult
  func drag(_ d: any E2EShellDriving, _ w: NSWindow, _ id: String, onto target: String, above: Bool, indent: Bool?,
            indentX: CGFloat? = nil, duration: TimeInterval = 0.5, quiet: Bool = false) async throws -> E2EDragResult {
    let before = d.e2eWorkspaces()
    let src = try unwrap(await rowFrame(d, id), "source row frame")
    let g = await E2EDragGesture.begin(at: NSPoint(x: src.minX + src.width * 0.3, y: src.midY), in: w)
    let dstGuess = d.e2eSidebarRowFrame(tabID: target) ?? src
    await g.move(to: NSPoint(x: g.position.x + 12, y: g.position.y + (dstGuess.midY > src.midY ? 14 : -14)), duration: 0.06)
    let started = await poll(timeout: 1.0, interval: 0.01) { d.e2eDragProjection() != nil }
    if !started {
      await g.release()
      try fail("posted mouse drag of row \(name(d, id)) did not start a sidebar drag")
    }
    var matched = false
    for attempt in 0..<5 {
      guard let dst = d.e2eSidebarRowFrame(tabID: target) else {
        if !quiet { log("target row not visible (attempt \(attempt))") }
        break
      }
      let y = above ? dst.maxY - dst.height * 0.25 : dst.minY + dst.height * 0.25
      let fx = indentX ?? ((indent ?? false) ? 0.75 : 0.25)
      await g.move(to: NSPoint(x: dst.minX + dst.width * fx, y: y), duration: attempt == 0 ? duration : 0.08)
      await g.hover(0.05)
      if let p = d.e2eDragProjection(), p.anchorTabID == target, p.above == above, indent == nil || p.indent == indent {
        matched = true
        break
      }
    }
    let projection = d.e2eDragProjection()
    await g.release()
    _ = await poll(timeout: 1.5, interval: 0.01) { d.e2eDragProjection() == nil }
    await E2EInput.settle(0.05)
    if !quiet { log("drag \(name(d, id)) → \(above ? "above" : "below") \(name(d, target)) indent=\(indent.map { "\($0)" } ?? "x") matched=\(matched)") }
    return E2EDragResult(before: before, started: started, projectionMatched: matched, projection: projection)
  }

  /// Drag of row `id` to an arbitrary window point (workspace tile, "+", …), asserting the hovered target kind.
  @discardableResult
  func drag(_ d: any E2EShellDriving, _ w: NSWindow, _ id: String, toPoint p: NSPoint, expectTarget: String?) async throws -> E2EDragResult {
    let before = d.e2eWorkspaces()
    let src = try unwrap(await rowFrame(d, id), "source row frame")
    let g = await E2EDragGesture.begin(at: NSPoint(x: src.minX + src.width * 0.3, y: src.midY), in: w)
    await g.move(to: NSPoint(x: g.position.x + 12, y: g.position.y + 14), duration: 0.06)
    let started = await poll(timeout: 1.0, interval: 0.01) { d.e2eDragProjection() != nil }
    if !started { await g.release(); try fail("posted mouse drag of row \(name(d, id)) did not start a sidebar drag") }
    await g.move(to: p, duration: 0.45)
    await g.hover(0.1)
    let hovered = (d as? E2EShellAdapter)?.dragHoveredTarget()
    if let expectTarget, d is E2EShellAdapter { expectEqual(hovered, expectTarget, "hovering the \(expectTarget) drop target") }
    let projection = d.e2eDragProjection()
    await g.release()
    _ = await poll(timeout: 1.5, interval: 0.01) { d.e2eDragProjection() == nil }
    return E2EDragResult(before: before, started: started, projectionMatched: hovered == expectTarget, projection: projection)
  }

  /// After every drop: projection reached the intended slot, drag ended, no tab lost/duplicated, all invariants.
  func afterDrop(_ d: any E2EShellDriving, _ r: E2EDragResult, _ what: String, persisted: Bool = false, requireProjectionMatch: Bool = true) throws {
    if requireProjectionMatch { expect(r.projectionMatched, "\(what): projection reached the intended slot", "\(String(describing: r.projection))") }
    expect(d.e2eDragProjection() == nil, "\(what): drag ended")
    let problems = E2ETabInvariants.conservation(before: r.before, after: d.e2eWorkspaces())
    expect(problems.isEmpty, "\(what): no tab lost or duplicated", problems.joined(separator: "; "))
    checkTree(d, "after \(what)", persisted: persisted)
  }

  /// Invariants 1–10 on the live tree (+ 11 persistence read-back when `persisted`).
  @discardableResult
  func checkTree(_ d: any E2EShellDriving, _ when: String, persisted: Bool = false) -> Bool {
    let live = d.e2eWorkspaces()
    let v = E2ETabInvariants.check(live, context: d.e2eTreeContext())
    var ok = expect(v.isEmpty, "invariants hold \(when)", v.prefix(5).map(\.description).joined(separator: "; "))
    if persisted {
      // Read back synchronously on the main actor (flush + GRDB read; a few ms for normal trees).
      if let adapter = d as? E2EShellAdapter, let app = adapter.app {
        app.session.flushSynchronously()
        if let disk = try? SessionStore.loadLibrary(from: app.database) {
          let p = E2ETabInvariants.persisted(live: live, disk: E2EShellAdapter.snapshots(disk))
          ok = expect(p.isEmpty, "invariant 11: persisted tree equals live tree \(when)", p.prefix(5).map(\.description).joined(separator: "; ")) && ok
        }
      }
    }
    return ok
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

extension Array {
  subscript(safeIndex i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
