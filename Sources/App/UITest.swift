#if DEBUG
import AppKit
import Core
import SwiftUI

// --uitest [launch|window|wall|open|cards|mail|letters|fit|chat|skin|english]：在屏幕外的窗口里用模拟鼠标操作示例日程，不激活 app，也不接触真实日历。

private final class TestWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var isKeyWindow: Bool { true }
}

/// 系统会吞掉未激活 app 的第一次点击；测试普通窗口时让每个视图都接受它，这样不必激活 app。
@MainActor private func acceptFirstClicks(_ v: NSView) {
    let f: @convention(block) (AnyObject, NSEvent?) -> Bool = { _, _ in true }
    class_replaceMethod(type(of: v), #selector(NSView.acceptsFirstMouse(for:)), imp_implementationWithBlock(f), "B@:@")
    v.subviews.forEach(acceptFirstClicks)
}
@MainActor private var bad: Int32 = 0
@MainActor private func check(_ ok: Bool, _ n: String, _ d: Any = "") { print(ok ? "ok  " : "FAIL", n, ok ? "" : d); if !ok { bad += 1 } }
@MainActor private func pump(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)) }
/// 等到成立为止，最多 2 秒：电脑忙的时候动画会慢一点
@MainActor private func soon(_ ok: () -> Bool) async -> Bool {
    for _ in 0..<40 { if ok() { return true }; await pump(0.05) }
    return ok()
}
@MainActor private func mouse(_ w: NSWindow, _ t: NSEvent.EventType, _ p: CGPoint, _ clicks: Int = 1, after: Double = 0) -> NSEvent {
    NSEvent.mouseEvent(with: t, location: NSPoint(x: p.x, y: w.contentView!.bounds.height - p.y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime + after,
                       windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: clicks, pressure: t == .leftMouseUp ? 0 : 1)!
}
/// 走 app 正常的事件队列，和真实鼠标的路径一致。p 从窗口左上角算起。
@MainActor private func send(_ w: NSWindow, _ t: NSEvent.EventType, _ p: CGPoint, clicks: Int = 1, wait: Double = 0.03) async { NSApp.postEvent(mouse(w, t, p, clicks), atStart: false); await pump(wait) }
@MainActor private func click(_ w: NSWindow, _ x: CGFloat, _ y: CGFloat, wait: Double = 0.06) async {
    await send(w, .leftMouseDown, CGPoint(x: x, y: y), wait: wait); await send(w, .leftMouseUp, CGPoint(x: x, y: y), wait: wait)
}
/// 双击。四个事件带着各自的时间一起进队列：电脑再忙，手点的快慢也不变
@MainActor private func twice(_ w: NSWindow, _ x: CGFloat, _ y: CGFloat, rest: Double = 0.12) async {
    let p = CGPoint(x: x, y: y), t0 = ProcessInfo.processInfo.systemUptime
    for (t, n, at) in [(NSEvent.EventType.leftMouseDown, 1, 0.0), (.leftMouseUp, 1, 0.06), (.leftMouseDown, 2, 0.18), (.leftMouseUp, 2, 0.24)] {
        NSApp.postEvent(mouse(w, t, p, n, after: t0 + at - ProcessInfo.processInfo.systemUptime), atStart: false)
    }
    await pump(rest)
}
/// 窗口里留意“点了别处”的那个视图
@MainActor private func watcher(_ v: NSView?) -> ClickWatcher? { v as? ClickWatcher ?? v?.subviews.lazy.compactMap(watcher).first }
@MainActor private func height(_ v: some View) -> CGFloat { NSHostingView(rootView: v).fittingSize.height }
/// 从上往下、从左往右第几个能点的地方不好数，按显示的字找：读界面的无障碍信息，返回窗口里的位置（从左上角算起）
@MainActor private func spotted(_ w: NSWindow, _ label: String, _ nth: Int = 0) -> CGPoint? {
    var found: [CGPoint] = [], seen = 0
    func get(_ e: NSObject, _ k: String) -> Any? { e.responds(to: NSSelectorFromString(k)) ? e.value(forKey: k) : nil }
    func look(_ e: NSObject) {
        seen += 1; guard seen < 4000 else { return }
        if get(e, "accessibilityRole") as? String == "AXButton", ["accessibilityLabel", "accessibilityHelp"].contains(where: { get(e, $0) as? String == label }), let f = (get(e, "accessibilityFrame") as? NSValue)?.rectValue {
            found.append(CGPoint(x: f.midX - w.frame.minX, y: w.frame.maxY - f.midY))
        }
        (get(e, "accessibilityChildren") as? [NSObject] ?? []).forEach(look)
    }
    w.contentView.map(look)
    return found.indices.contains(nth) ? found[nth] : nil
}
/// 界面上有没有写着这句话。按钮用 spotted 找
@MainActor private func written(_ w: NSWindow, _ words: String) -> Bool {
    var seen = 0
    func get(_ e: NSObject, _ k: String) -> Any? { e.responds(to: NSSelectorFromString(k)) ? e.value(forKey: k) : nil }
    func look(_ e: NSObject) -> Bool {
        seen += 1; guard seen < 4000 else { return false }
        return ["accessibilityLabel", "accessibilityValue"].contains { get(e, $0) as? String == words } || (get(e, "accessibilityChildren") as? [NSObject] ?? []).contains(where: look)
    }
    return w.contentView.map(look) ?? false
}
/// 点写着这几个字的按钮
@MainActor private func tapped(_ w: NSWindow, _ label: String, _ nth: Int = 0) async -> Bool {
    guard let p = spotted(w, label, nth) else { return false }
    acceptFirstClicks(w.contentView!); await click(w, p.x, p.y, wait: 0.08); await pump(0.35); return true
}
@MainActor private func fields(_ v: NSView) -> [NSTextField] { (v as? NSTextField).map { $0.isEditable ? [$0] : [] } ?? v.subviews.flatMap(fields) }
@MainActor private func type(_ t: String, _ f: NSTextField) async {
    f.window!.makeFirstResponder(f); f.currentEditor()?.selectAll(nil); f.currentEditor()?.insertText(t); await pump(0.2)
}
private let cal0 = Calendar.current
private func day(_ n: Int) -> Date { cal0.date(byAdding: .day, value: n, to: cal0.startOfDay(for: Date()))! }

/// 某一天在年历里的中心点
@MainActor private func spot(_ d: Date, _ l: YearGrid.Layout) -> CGPoint {
    let c = cal0, m0 = c.dateInterval(of: .month, for: d)!.start
    let k = c.dateComponents([.month], from: c.dateInterval(of: .month, for: Date())!.start, to: m0).month!
    let n = c.component(.day, from: d) - 1 + (c.component(.weekday, from: m0) - c.firstWeekday + 7) % 7
    return CGPoint(x: CGFloat(k % l.cols) * (l.month.width + l.gap) + (CGFloat(n % 7) + 0.5) * l.cell.width, y: CGFloat(k / l.cols) * (l.month.height + l.rowGap) + YearGrid.Layout.header + (CGFloat(n / 7) + 0.5) * l.cell.height)
}

/// 测试按中文的字找按钮，不管这台电脑用哪种语言。只改测试自己的设置
@MainActor private func speak(_ l: Language) { UserDefaults.standard.removeObject(forKey: "language"); UserDefaults.standard.register(defaults: ["language": l.rawValue]); Language.now = l }

@MainActor func uiTest(_ part: String?) async -> Int32 {
    setvbuf(stdout, nil, _IONBF, 0); speak(.zh)
    // 没有人在用读屏时，SwiftUI 不会准备无障碍信息；测试要靠它找按钮
    if ["chat", "skin", "cards"].contains(part) { NSApp.perform(NSSelectorFromString("accessibilitySetValue:forAttribute:"), with: true as NSNumber, with: "AXEnhancedUserInterface" as NSString) }
    for (n, f) in [("window", windowTest), ("wall", wallTest), ("open", openTest), ("cards", cardsTest), ("mail", mailTest), ("letters", letterTest), ("fit", fitTest), ("chat", chatTest), ("skin", skinTest), ("english", englishTest)] as [(String, @MainActor () async -> Void)] where part == nil || part == n { await f() }
    print(bad == 0 ? "UI test \(part ?? "") passed" : "UI test \(part ?? ""): \(bad) failed")
    return bad
}

/// 照真正启动的顺序摆出壁纸，日程里有要折成两行的长标题。必须在“启动完成”那一步里做：
/// 进程里第一次折行时，系统会在排版的中途登记自己的默认设置，并发出“设置变了”。
@MainActor final class LaunchTest: NSObject, NSApplicationDelegate {
    private let del = AppDelegate(demo: true), d = UserDefaults.standard
    private func set(_ scale: Double) { d.setVolatileDomain(["wpScale": scale, "wpBoard": true, "wpEnabled": true, "wpBackground": "photo"], forName: UserDefaults.argumentDomain) } // 只影响这个进程

    func applicationDidFinishLaunching(_ n: Notification) {
        setvbuf(stdout, nil, _IONBF, 0); speak(.zh)
        let cal = del.model.calendar; var notices = 0
        set(1)
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: nil) { _ in notices += 1 }
        cal.events.forEach { _ = cal.delete($0) } // 一天只有一件事，标题才会折行
        for (i, t) in ["截止：出展申込書・会場図面の提出", "上课：デザイン概論（応用編） 第3回", "截止：示例文化財団 2027年度助成事業の募集"].enumerated() {
            var e = cal.blank(at: day(i + 1).addingTimeInterval(14 * 3600)); e.title = t; cal.save(e)
        }
        del.startWallpaper(shift: -6000)
        check(notices > 0, "the system changes a setting while the first text is laid out", notices)
        let wall = del.wallpaper.walls[0], l = wall.layout
        check(wall.side.isVisible && wall.board.isVisible && l?.board != nil, "the wallpaper survives it")
        set(0.8); NotificationCenter.default.post(name: UserDefaults.didChangeNotification, object: d)
        check(wall.layout == l, "a changed setting waits until the current step is done")
        Task {
            await pump(0.5); check(wall.layout != l && wall.layout?.board != nil, "and is applied right after", wall.layout as Any)
            print(bad == 0 ? "UI test launch passed" : "UI test launch: \(bad) failed"); exit(bad)
        }
    }
}

/// 大窗口：拖动、拉长、撤销、双击新建；年视图的点击、提示和悬停
@MainActor private func windowTest() async {
    let m = AppModel(demo: true), cal = m.calendar, c = cal0, size = CGSize(width: 1240, height: 800)
    let w = TestWindow(contentRect: NSRect(x: -6000, y: -6000, width: size.width, height: size.height), styleMask: .borderless, backing: .buffered, defer: false)
    w.contentView = NSHostingView(rootView: MainView(cal: cal, hourHeight: 52).environmentObject(m)); w.collectionBehavior = .stationary
    w.orderBack(nil); await pump(1.5); acceptFirstClicks(w.contentView!)
    func drag(_ a: CGPoint, _ dx: CGFloat, _ dy: CGFloat) async {
        await send(w, .leftMouseDown, a)
        for i in 1...10 { await send(w, .leftMouseDragged, CGPoint(x: a.x + dx * CGFloat(i) / 10, y: a.y + dy * CGFloat(i) / 10)) }
        await send(w, .leftMouseUp, CGPoint(x: a.x + dx, y: a.y + dy)); await pump(0.4)
    }
    func ev() -> CalEvent { cal.events.first { $0.title == "录音棚预约" }! }
    func at(_ day: Date, _ h: Int, _ mi: Int = 0) -> Date { c.date(bySettingHour: h, minute: mi, second: 0, of: day)! }

    let week = c.dateInterval(of: .weekOfYear, for: Date())!.start, days = (0..<7).map { c.date(byAdding: .day, value: $0, to: week)! }
    let idx = c.dateComponents([.day], from: week, to: day(0)).day!, step = idx < 6 ? 1 : -1, target = day(step)
    let bars = planWeek(bars: cal.split(days).bars.map { ($0.first, $0.last) }, lines: [Int](repeating: 0, count: 7), rows: 4).bars
    let head = MainView.bar + TimeGrid.head + (bars.isEmpty ? 0 : CGFloat(bars.map(\.row).max()! + 1) * TimeGrid.barRow + 5) + 1
    let col = (size.width - MainView.inbox - TimeGrid.gutter) / 7, first = TimeGrid.opening(days, size.height - MainView.bar, 52), top = head + 0.02 * (size.height - head - 52) // 最上面那个钟点所在的高度
    func y(_ h: Double) -> CGFloat { top + (h - Double(first)) * 52 }
    let x = TimeGrid.gutter + CGFloat(idx) * col + 40

    await drag(CGPoint(x: x, y: y(14.85)), CGFloat(step) * col, 52)
    check(ev().start == at(target, 15) && ev().end == at(target, 17), "drag moves day and hour", (ev().start, ev().end))
    await drag(CGPoint(x: x + CGFloat(step) * col, y: y(17) - 4), 0, 26)
    check(ev().start == at(target, 15) && ev().end == at(target, 17, 30), "drag bottom edge resizes", (ev().start, ev().end))
    cal.undo(); await pump(0.3); check(ev().end == at(target, 17), "undo", ev().end)
    let n = cal.events.count, p = CGPoint(x: x, y: y(17.2))
    await click(w, p.x, p.y); await pump(0.6); check(w.attachedSheet == nil, "one click on an empty hour does nothing")
    await twice(w, p.x, p.y); await pump(1)
    check(w.attachedSheet != nil, "double-click opens editor"); check(cal.events.count == n, "nothing saved before confirming")
    // 点编辑窗口外面就关掉，写了一半的下次还在
    func title() -> NSTextField? { w.attachedSheet?.contentView.flatMap { fields($0).first } }
    if let t = title() { await type("写了一半", t) }
    await click(w, 300, 20); check(await soon { w.attachedSheet == nil } && cal.events.count == n, "a click beside the editor closes it", w.attachedSheet as Any); await pump(0.6)
    await twice(w, p.x, p.y); await pump(1); check(title()?.stringValue == "写了一半", "what was typed is still there", title()?.stringValue as Any)
    watcher(w.attachedSheet?.contentView)?.clickedOutside(.zero, 1) { _ in 0 }; check(await soon { w.attachedSheet == nil }, "so does a click in another app"); await pump(0.6)
    // 日程也要双击才打开
    let own = CGPoint(x: x + CGFloat(step) * col, y: y(15.5))
    await click(w, own.x, own.y); await pump(0.6); check(w.attachedSheet == nil, "one click on an event does nothing")
    await twice(w, own.x, own.y); await pump(1); check(title()?.stringValue == "录音棚预约", "double-click opens the event", title()?.stringValue as Any)
    await click(w, 300, 20); _ = await soon { w.attachedSheet == nil }

    var picked: (Date, ViewMode)?
    let l = YearGrid.Layout(cols: 4, cell: CGSize(width: 28, height: 26), gap: 20)
    let v = NSWindow(contentRect: NSRect(x: -6000, y: -6000, width: l.size.width, height: l.size.height), styleMask: .borderless, backing: .buffered, defer: false)
    v.contentView = NSHostingView(rootView: YearGrid(cal: cal, start: Date(), today: Date(), layout: l) { picked = ($0, $1) }); v.orderBack(nil); await pump(0.5)
    for ahead in [0, 45, 200, 330] {
        let d = day(ahead), p = spot(d, l); picked = nil
        await click(v, p.x, p.y); await pump(0.1); let once = picked == nil
        await twice(v, p.x, p.y); await pump(0.1)
        check(once && picked?.0 == d && picked?.1 == .day, "year view: day +\(ahead)", (once, picked as Any))
    }
    picked = nil; await click(v, l.month.width + l.gap + 24, 13); await pump(0.1)
    check(picked?.0 == c.date(byAdding: .month, value: 1, to: c.dateInterval(of: .month, for: Date())!.start) && picked?.1 == .month, "year view: month title", picked as Any)
    picked = nil; await click(v, l.month.width + l.gap / 2, 100); check(picked == nil, "year view: nothing between the months", picked as Any)
    let q = spot(day(301), l), hit = v.contentView!.hitTest(NSPoint(x: q.x, y: l.size.height - q.y)) as? MonthCanvas
    let inside = hit?.convert(NSPoint(x: q.x, y: l.size.height - q.y), from: nil) ?? .zero
    check(hit?.view(hit!, stringForToolTip: 0, point: inside, userData: nil).contains("体检") == true && cal.on(day(352)).contains { $0.title == "年度总结会" }, "the tooltip lists events almost a year ahead", hit as Any)
    let before = hit?.layer?.contents as AnyObject?
    hit?.mouseMoved(with: mouse(v, .mouseMoved, q)); await pump(0.2)
    check(hit != nil && before != nil && hit?.layer?.contents as AnyObject? !== before, "a day lights up under the mouse")
    check(hit?.trackingAreas.contains { $0.options.contains(.activeAlways) } == true, "also while another app is active")
}

/// 壁纸：用真实的窗口和层级，不做“接受首次点击”之类的特殊处理
@MainActor private func wallTest() async {
    let del = AppDelegate(demo: true), cal = del.model.calendar, c = cal0, d = UserDefaults.standard
    var hits: [WallAction] = [], seen = 0
    let ctl = WallpaperController(del.model) { a, _ in hits.append(a) }
    ctl.shift = -6000; ctl.onSeen = { seen += 1 }; ctl.rebuild(); await pump(1)
    let wall = ctl.walls[0], side = wall.side, board = wall.board, icon = Int(CGWindowLevelForKey(.desktopIconWindow)), M = WallLayout.margin
    func reads(_ a: WallAction, _ d: Date) -> Bool { if case .day(let x) = a { return c.isDate(x, inSameDayAs: d) }; return false }
    /// 在同一条竖线上从上到下双击一遍，得到依次触发的动作
    func sweep(_ w: NSWindow, _ x: CGFloat, _ from: CGFloat = 4, _ to: CGFloat? = nil, _ by: CGFloat = 9) async -> [WallAction] {
        hits = []
        for y in stride(from: from, to: to ?? w.frame.height, by: by) { await twice(w, x, y, rest: 0) }
        await pump(0.6)
        return hits.reduce(into: []) { if $0.last != $1 { $0.append($1) } }
    }
    func tap(_ w: NSWindow, _ x: CGFloat, _ y: CGFloat) async -> [WallAction] { hits = []; await click(w, x, y); await pump(0.25); return hits }
    func dtap(_ w: NSWindow, _ x: CGFloat, _ y: CGFloat) async -> [WallAction] { hits = []; await twice(w, x, y); await pump(0.25); return hits }

    check(wall.base == nil && wall.back == nil && side.level.rawValue > icon && board.level.rawValue > icon && !board.ignoresMouseEvents, "only two small windows, above the icons", (side.level, board.level))
    // 别的程序全屏的那些空间里没有这两个窗口。有的话，从那里回到桌面时，要等切换的动画放完它们才出现
    check([side, board].allSatisfy { $0.collectionBehavior.isSuperset(of: [.canJoinAllSpaces, .fullScreenNone]) }, "on every desktop, but not in full-screen spaces", side.collectionBehavior)
    check(side.isVisible && side.frame.minX + M == wall.screen.minX + 40 && side.frame.width == 300 + 2 * M && wall.card.minX == side.frame.maxX - M + 16, "both placed", (side.frame, board.frame))
    check(NSScreen.main!.frame.width < 1500 || wall.screen.maxX - wall.card.maxX >= 244, "room for the desktop icons", wall.screen.maxX - wall.card.maxX)
    ctl.seen(true); check(ctl.clock.running && seen >= 1, "the clock runs while the desktop is visible"); ctl.seen(false); check(!ctl.clock.running, "and stops when it is covered")

    // 右侧默认是本月
    let W = wall.card.width, H = wall.layout!.board!.height, strip = wall.layout!.strip!
    var clock = Date()
    func weeks(_ month: Date) -> [MonthGrid.Week] { MonthGrid.weeks(month, today: clock, height: H - BoardCard.head - MonthGrid.head - MonthGrid.edge, k: 1) }
    func cell(_ day: Date, in month: Date) -> CGRect {
        let l = weeks(month), i = c.dateComponents([.day], from: l[0].first, to: day).day!, w = (W - 2 * MonthGrid.edge - 6 * MonthGrid.gap) / 7
        return CGRect(x: M + MonthGrid.edge + CGFloat(i % 7) * (w + MonthGrid.gap), y: M + BoardCard.head + MonthGrid.head + l[i / 7].y, width: w, height: l[i / 7].height)
    }
    /// 双击格子上面写日期的那一行
    func number(_ day: Date, in month: Date) async -> [WallAction] { let r = cell(day, in: month); return await dtap(board, r.midX, r.minY + 14) }
    let this = c.dateInterval(of: .month, for: Date())!, next = this.end, shown = weeks(this.start)
    check(shown.first!.first <= this.start && shown.last!.first >= c.date(byAdding: .day, value: -7, to: next)! && abs(shown.last!.y + shown.last!.height + BoardCard.head + MonthGrid.head + MonthGrid.edge - H) < 0.5, "the whole month fits", shown)
    check(shown.allSatisfy { $0.slim == ($0.first < c.dateInterval(of: .weekOfYear, for: Date())!.start) && ($0.slim || $0.height >= MonthGrid.least) }, "weeks that are over are narrow, the others have room", shown)
    for d in [shown[0].first, day(0), c.date(byAdding: .day, value: 6, to: shown.last!.first)!] { let h = await number(d, in: this.start); check(h == [.day(d)], "month: \(Fmt.md.string(from: d))", h) }
    let r = cell(day(0), in: this.start), i0 = c.component(.weekday, from: Date()) - c.firstWeekday, row = (0..<7).map { c.date(byAdding: .day, value: $0 - (i0 + 7) % 7, to: day(0))! }, (_, bars, lines) = cal.tiles(row)
    // 今天的放不下时，先排还没结束的
    let ti = (i0 + 7) % 7, slots = Int((r.height - MonthGrid.date + 2) / 25)
    var mine = lines[ti]; if mine.count > slots { mine = Array((mine.filter { !$0.over(clock) } + mine.filter { $0.over(clock) }).prefix(slots)) }
    let across = bars.filter { $0.first <= ti && ti <= $0.last }.map { WallAction.event($0.e) }, wanted: [WallAction] = [.day(day(0))] + across + mine.map { .event($0) }
    // 两块之间留了 2 个点的空，点在空上打开的是这一天
    let got = await sweep(board, r.midX, r.minY + 3, r.maxY - 4, 6), blocks = got.enumerated().filter { $0.offset == 0 || $0.element != .day(day(0)) }.map(\.element)
    check(blocks == wanted, "month: each block opens its own event", got)
    // 只点一下什么都不打开
    let r0 = await tap(board, r.midX, r.minY + 14), r1 = await tap(board, r.midX, r.maxY - 12), r2 = await tap(side, 150, M + 16 + DayPlan.top + DayPlan.title + 12)
    check(r0.isEmpty && r1.isEmpty && r2.isEmpty, "one click on a day or an event opens nothing", (r0, r1, r2))
    // 只有一条的那天整格都是它，日期那一行仍然打开当天
    let solo = (1...20).lazy.map(day).first { d in shown.last!.first > d && cal.on(d).count == 1 && cal.on(d).allSatisfy { !$0.isNote && !$0.manyDays } }!, q = cell(solo, in: this.start)
    let whole = await sweep(board, q.midX, q.minY + 3, q.maxY - 2, 6); check(whole == [.day(solo), .event(cal.on(solo)[0])], "month: a single event fills the day", whole)
    // 公共假期：日期那一行不让日程盖住；自己加的假期不算要做的事，但双击能打开来改
    let off = (5...20).lazy.map(day).first { d in shown.last!.first > d && cal.on(d).isEmpty }!, z = cell(off, in: this.start)
    var rest = cal.blank(at: off, allDay: true); rest.title = "日本假期：元日"; cal.save(rest); await pump(0.3)
    check(cal.on(off)[0].isNote && !DayMark.isFree(cal.on(off)) && DayMark(cal.on(off)).names == ["元日"] && !DayPlan(cal, Date(), room: 2000, feet: 0).next!.contains { $0.day == off }, "a holiday noted by yourself is a mark, not something to do", cal.on(off))
    let that = DayPlan(cal, off.addingTimeInterval(9 * 3600), room: 2000, feet: 0); check(that.today.isEmpty && !that.next!.contains { $0.events.contains(where: \.isNote) }, "on a holiday the list on the left does not name it either", that.today)
    let h0 = await sweep(board, z.midX, z.minY + 3, z.maxY - 2, 6); check(h0 == [.day(off)], "month: a holiday has no block of its own", h0)
    var plan0 = cal.blank(at: off.addingTimeInterval(36000)); plan0.title = "取包裹"; cal.save(plan0); await pump(0.3)
    let h1 = await sweep(board, z.midX, z.minY + 3, z.maxY - 5, 6), its = cal.on(off).first { !$0.allDay }!; check(h1 == [.day(off), .event(its)], "month: on a holiday the date line stays free above the event", h1)
    let block = await sweep(board, z.midX, z.minY + MonthGrid.date - 3, z.minY + MonthGrid.date - 2, 1); check(block == [.day(off)], "month: nothing covers the holiday's name", block)
    for e in cal.on(off) { _ = cal.delete(e) }; await pump(0.3)

    // 切到全年再回来
    let look = NSHostingView(rootView: Button {} label: { HStack(spacing: 4) { Image(systemName: "paintpalette"); Text("外观") } }.buttonStyle(Ghost())).fittingSize.width + 2
    let bar = M + 31, year = M + W - 70 - look, month = M + W - 109 - look, fwd = M + W - 152 - look, now = M + W - 182 - look, prev = M + W - 220 - look, big = M + W - 26
    let l = BoardCard.layout(CGSize(width: W, height: H - BoardCard.head), 1)!, x0 = M + (W - l.size.width) / 2, y0 = M + BoardCard.head
    _ = await tap(board, year, bar)
    for ahead in [0, 1, 40, 150, 330] { let p = spot(day(ahead), l), h = await dtap(board, x0 + p.x, y0 + p.y); check(h == [.day(day(ahead))], "year: day +\(ahead)", h) }
    var h = await tap(board, big - 13 - look / 2, bar); check(h == [.look], "the look of the desktop has its own button", h)
    h = await tap(board, big, bar); var ok = false; if case .open(let d, .year)? = h.first { ok = c.isDateInToday(d) }; check(ok, "enlarge from the year", h)
    h = await tap(board, x0 + l.month.width + l.gap + 24, y0 + 13); let mid = c.date(byAdding: .day, value: 14, to: next)!
    check(h.isEmpty, "a month title stays on the desktop", h); h = await number(mid, in: next); check(h == [.day(mid)], "and shows that month", h)
    _ = await tap(board, now, bar); h = await number(day(0), in: this.start); check(h == [.day(day(0))], "back to this month", h)
    _ = await tap(board, fwd, bar); h = await number(mid, in: next); check(h == [.day(mid)], "next month", h)
    _ = await tap(board, prev, bar); _ = await tap(board, prev, bar); let last = c.date(byAdding: .day, value: -9, to: this.start)!; h = await number(last, in: last); check(h == [.day(last)], "previous month", h)
    _ = await tap(board, year, bar); _ = await tap(board, month, bar); h = await number(day(0), in: this.start); check(h == [.day(day(0))], "from the year back to this month", h)
    h = await tap(board, big, bar); ok = false; if case .open(let d, .month)? = h.first { ok = c.isDateInToday(d) }; check(ok, "enlarge from the month", h)

    // 左侧：和算好的排法一致
    let mail = height(SideColumn(cal: cal, clock: ctl.clock) { _ in }.tools(del.model.mailRows).padding(.top, 13).padding(.bottom, 8).frame(width: 252).environmentObject(del.model)), mem = MemoryStrip.height + 16, room = side.frame.height - 2 * M - 16 - mail - mem - 30
    let plan = DayPlan(cal, Date(), room: room, feet: 2), rows = await sweep(side, 150)
    let list = plan.today.map { WallAction.event($0) } + (plan.more > 0 ? [.day(day(0))] : []) + plan.next!.flatMap { $0.events.map { .event($0) } } + [.expand, .memory, .chat, .mail]
    check(rows.count == list.count && zip(rows, list).allSatisfy { a, b in if case .day(let d) = b { return reads(a, d) }; return a == b }, "each row opens its own event, then the memory, the assistant and the mailboxes", rows)
    h = await tap(side, M + 60, side.frame.height - M - mail - 16 - 50); check(h == [.memory], "one click on the memory", h)
    d.set(false, forKey: "wpMem"); await pump(0.4); let more = DayPlan(cal, Date(), room: room + mem, feet: 2), all = await sweep(side, 150)
    check(!all.contains(.memory) && all.count == more.today.count + (more.more > 0 ? 1 : 0) + more.next!.flatMap(\.events).count + 3, "without it there is room for more events", all); d.removeObject(forKey: "wpMem"); await pump(0.4)
    let dates = await sweep(side, M + 40).filter { if case .day = $0 { return true }; return false }
    check(dates.count == plan.next!.count && zip(dates, plan.next!).allSatisfy { reads($0, $1.day) }, "each date opens that day", dates)
    h = await tap(side, M + 270, M + 16 + DayPlan.top + 31); ok = false; if case .new(let d)? = h.first { ok = c.isDateInToday(d) }; check(ok, "new", h)
    h = await tap(side, M + 60, side.frame.height - M - 20); check(h == [.mail], "manage mailboxes", h)
    h = await tap(side, M + 270, side.frame.height - M - 20); check(h == [.settings], "the settings are beside them", h)
    h = await tap(side, M + 40, side.frame.height - M - mail + 30); check(h == [.chat], "the folded assistant", h)

    // 日历下面：额度和工作区
    let low = M + strip.minY - wall.layout!.right!.minY, spaces = del.model.ai.spaces
    check(abs(strip.maxY - wall.layout!.side.maxY) < 1 && strip.minY - wall.layout!.board!.maxY == 16 && strip.width == W, "the AI cards line up with the rest", (strip, wall.layout as Any))
    h = await tap(board, M + W - 60, low + 22); check(h == [.spaces], "the title opens the list of all workspaces", h)
    let work = await sweep(board, M + W - 60, low + 42, low + strip.height - 6, 6)
    check(!work.isEmpty && work.allSatisfy { a in if case .space(let s) = a { return spaces.contains(s) }; return false } && Set(work.map { a -> String in if case .space(let s) = a { return s.id }; return "" }).count == work.count, "each workspace opens itself", work)
    // 三个圆环占得宽，工作区只剩一列：四个都要列出来，正在运行的不能被“另外几个”挡住
    let was = (del.model.ai.meters, spaces.flatMap(\.sessions)), t0 = Date()
    func ses(_ f: String, _ s: AISession.State) -> AISession { AISession(id: f, app: "Claude", folder: "/demo/" + f, name: "在做的事", state: s, since: t0.addingTimeInterval(-900), host: "claude-vscode") }
    let rings = [("Claude", 300), ("Claude", 10080), ("Codex", 43200)].map { AIMeter(app: $0.0, minutes: $0.1, used: 30, resets: t0.addingTimeInterval(7200), read: t0) }
    del.model.ai.show(rings, [ses("甲", .working), ses("乙", .working), ses("丙", .working), ses("丁", .idle)]); await pump(0.4)
    func opened(_ l: [WallAction]) -> [String] { l.compactMap { if case .space(let s) = $0 { return s.name }; return nil } }
    let four = opened(await sweep(board, M + W - 60, low + 34, low + strip.height - 6, 4)); check(Set(four) == ["甲", "乙", "丙", "丁"] && four.count == 4 && four.last == "丁", "four workspaces beside three rings are all there", four)
    del.model.ai.show(rings, ["甲", "乙", "丙", "丁", "戊", "己"].map { ses($0, $0 == "己" ? .idle : .working) }); await pump(0.4)
    let six = opened(await sweep(board, M + W - 60, low + 34, low + strip.height - 6, 4)); check(six.count == 3 && AIStrip.more(Array(del.model.ai.spaces.dropFirst(3))) == "另外 3 个，2 个在运行", "with more than that the last line says how many are running", (six, AIStrip.more(Array(del.model.ai.spaces.dropFirst(3)))))
    check(AIStrip.fit(3, 1) == (3, 3) && AIStrip.fit(4, 1) == (4, 4) && AIStrip.fit(5, 1) == (4, 3) && AIStrip.fit(6, 2) == (3, 6) && AIStrip.fit(8, 2) == (4, 8) && AIStrip.fit(9, 2) == (4, 7), "rows for the workspaces")
    del.model.ai.show(was.0, was.1); await pump(0.3)
    d.set(false, forKey: "wpAI"); await pump(0.4); check(wall.layout?.strip == nil && wall.layout?.board?.height == wall.layout?.side.height, "the AI cards can be turned off", wall.layout as Any)
    d.removeObject(forKey: "wpAI"); await pump(0.4); check(wall.layout?.strip == strip, "and on again", wall.layout as Any)

    // 第二天
    _ = await tap(board, fwd, bar)
    clock = day(1); ctl.clock.set(day(1).addingTimeInterval(30)); await pump(0.5)
    h = await number(day(1), in: day(1)); check(h == [.day(day(1))], "the next day it shows the current month again", h)
    let tomorrow = await sweep(side, 150, M + 16 + DayPlan.top + DayPlan.title, 300); check(tomorrow.first == cal.on(day(1)).first.map { .event($0) }, "and that day's events", tomorrow)
    clock = Date(); ctl.clock.set(clock); await pump(0.3)

    // 点右边的桌面图标时，日历让到图标下面
    let icons = NSPoint(x: wall.screen.maxX - 60, y: wall.screen.midY), over = NSPoint(x: wall.card.midX, y: wall.card.midY)
    func up() -> Bool { !wall.aside && board.isVisible && board.level.rawValue > icon && !board.ignoresMouseEvents && wall.back?.isVisible != true && board.alphaValue == 1 }
    func down() -> Bool { wall.aside && board.isVisible && board.level.rawValue == icon - 1 && board.ignoresMouseEvents && wall.back?.isVisible == true }
    /// 前面是全屏的 app 时，这些窗口不在那个空间里，所以要连别的空间一起问
    func front(_ a: NSWindow, _ b: NSWindow) -> Bool {
        let l = NSWindow.windowNumbers(options: .allSpaces) ?? []; guard let x = l.firstIndex(of: a.windowNumber as NSNumber), let y = l.firstIndex(of: b.windowNumber as NSNumber) else { return false }
        return x < y
    }
    ctl.clickedOutside(icons) { _ in false }; ctl.clickedOutside(NSPoint(x: wall.screen.minX + 10, y: over.y)) { _ in true }
    check(up(), "clicks in other windows or left of the calendar change nothing")
    ctl.clickedOutside(icons) { _ in true }; await pump(0.2); check(await soon(down), "steps aside for the icons", board.level)
    let back = wall.back!
    check(wall.card.contains(NSPoint(x: back.frame.midX, y: back.frame.midY)) && back.frame.width > 60 && back.level.rawValue > icon, "the way back is on the calendar", back.frame)
    ctl.leftDesktop(); check(up(), "comes back after switching to another app")
    ctl.clickedOutside(icons) { _ in true }; ctl.clickedOutside(over) { _ in true }; ctl.leftDesktop(); check(down(), "stays aside while icons lie on it")
    await click(back, back.frame.width / 2, back.frame.height / 2); await pump(0.2); check(await soon(up), "one click brings it back")

    // 设置
    d.set("plain", forKey: "wpBackground"); await pump(0.3)
    check(wall.base?.isVisible == true && wall.base?.level.rawValue == icon - 1 && wall.base?.ignoresMouseEvents == true && wall.base?.frame == wall.screen, "plain background", wall.base as Any)
    ctl.clickedOutside(icons) { _ in true }; await pump(0.2); check(await soon { down() && front(board, wall.base!) }, "steps aside in front of the plain background", NSWindow.windowNumbers(options: .allSpaces) as Any)
    // 反过来放一次，确认这个问法真的分得出前后
    wall.base!.order(.above, relativeTo: board.windowNumber); check(await soon { !front(board, wall.base!) }, "and the other way round is noticed"); ctl.leftDesktop()
    d.removeObject(forKey: "wpBackground"); await pump(0.3); check(wall.base == nil && up(), "my own picture again")
    d.set(false, forKey: "wpBoard"); await pump(0.3); check(wall.layout?.board == nil && wall.layout?.strip != nil && board.isVisible && side.isVisible, "the calendar can be turned off", wall.layout as Any)
    d.set(false, forKey: "wpAI"); await pump(0.3); check(!board.isVisible && board.contentView == nil && side.isVisible, "with nothing left on the right the window goes away", board.contentView as Any); d.removeObject(forKey: "wpAI")
    d.removeObject(forKey: "wpBoard"); await pump(0.3); check(up() && wall.layout?.board != nil && board.contentView != nil, "and on again", board.contentView as Any)
    d.set(1.25, forKey: "wpScale"); await pump(0.4); check(side.frame.width == 375 + 2 * M && wall.screen.contains(wall.card) && wall.card.minX == side.frame.maxX - M + 20, "larger", (side.frame, wall.card))
    d.removeObject(forKey: "wpScale"); await pump(0.4); check(side.frame.width == 300 + 2 * M, "normal size", side.frame)

    // 权限和邮箱
    del.model.calendar.access = .unknown; await pump(0.4)
    let ask = await sweep(side, 80, 4, side.frame.height - mail - 40); check(ask.first == .allow && wall.layout?.board == nil, "asks for calendar access on the wallpaper", ask)
    del.model.calendar.access = .granted; del.model.config.accounts = []; del.model.config.forwards = nil; await pump(0.6); check(up(), "the calendar appears once access is granted")
    h = await tap(side, M + 60, side.frame.height - M - 20); check(h == [.mail], "offers to connect a mailbox", h)
    ctl.walls.flatMap(\.windows).forEach { $0.orderOut(nil) }

    // 各种屏幕和大小都放得下
    for s in [(1280, 800), (1440, 900), (1512, 982), (1728, 1117), (1920, 1080), (2560, 1440), (3440, 1440)].map({ CGSize(width: $0.0, height: $0.1) }) { for k in [0.7, 1, 1.25, 1.5] {
      for ai in [false, true] {
        let l = WallLayout(s, scale: k, showBoard: true, showAI: ai), all = CGRect(origin: .zero, size: s)
        let fits = l.board.map { b in all.contains(l.right!) && !l.right!.intersects(l.side) && (l.strip != nil) == ai && l.strip?.intersects(b) != true && s.width - b.maxX >= 131 && BoardCard.layout(CGSize(width: b.width, height: b.height - BoardCard.head * l.boardScale), l.boardScale) != nil }
        if !all.contains(l.side) || !(fits ?? (s.width - l.side.maxX - 16 * k - 132 < 560)) { check(false, "layout", (s, k, l)) }
      }
    } }

    // 自动启动的设置文件，以及“只运行一个”
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("lock-\(getpid())")
    check(Autostart.isOnlyInstance(tmp) && !Autostart.isOnlyInstance(tmp), "only one copy runs")
    let f = tmp.appendingPathComponent("agents/a.plist"), job = Autostart.job("/x/DeskCalendar")
    let one = try? Autostart.write(job, to: f), again = try? Autostart.write(job, to: f), moved = try? Autostart.write(Autostart.job("/y/DeskCalendar"), to: f)
    check(one == true && again == false && moved == true && NSDictionary(contentsOf: f)?["ProgramArguments"] as? [String] == ["/y/DeskCalendar", "--login"], "autostart file is only rewritten when it changes", (one as Any, again as Any, moved as Any))
    check(!Autostart.possible, "no autostart from a build folder")
    try? FileManager.default.removeItem(at: tmp)
}

/// 点了桌面之后：小编辑窗口、当天的卡片、大窗口、⌘Q，以及关掉后放掉内容
@MainActor private func openTest() async {
    let del = AppDelegate(demo: true), cal = del.model.calendar, c = cal0; del.quiet = true; del.watch()
    let at = NSRect(x: 900, y: 500, width: 80, height: 0), e0 = cal.on(Date())[0]
    func fresh(_ d: Date) -> NSWindow? { del.editors["new \(c.startOfDay(for: d))"] }
    del.handle(.event(e0), at: at); await pump(0.5)
    let ed = del.editors[e0.id]!
    check(ed.isVisible && ed.contentLayoutRect.width == 440 && ed.contentLayoutRect.height > 300, "editor opens from the wallpaper", ed.frame)
    del.handle(.event(e0), at: at); check(del.editors.count == 1 && del.editors[e0.id] === ed, "same event does not open twice")
    acceptFirstClicks(ed.contentView!); await click(ed, 392, ed.contentView!.bounds.height - 35, wait: 0.08); await pump(0.4)
    check(!ed.isVisible && cal.events.contains(e0) && del.editors.isEmpty, "save closes the editor and lets it go", del.editors.count)
    del.handle(.new(day(2)), at: at); await pump(0.3); let started = fresh(day(2)); check(started?.isVisible == true, "new event opens an editor")

    // 点别处就关掉；写了一半的留着，下次接着填
    del.startWallpaper(shift: -6000); await pump(0.5); let desk = del.wallpaper.walls[0].side, mid = desk.frame.width / 2
    func title(_ w: NSWindow?) -> NSTextField? { w?.contentView.flatMap { fields($0).first } }
    if let t = title(started) { await type("写了一半", t) }
    await click(started!, 220, 20); await pump(0.2); check(started!.isVisible, "a click inside keeps the editor")
    await click(desk, mid, 60); check(await soon { !started!.isVisible } && del.editors.isEmpty, "a click on the desktop closes it", del.editors.count)
    del.handle(.new(day(2)), at: at); await pump(0.4); check(title(fresh(day(2)))?.stringValue == "写了一半", "what was typed is still there", title(fresh(day(2)))?.stringValue as Any)
    let eye = watcher(fresh(day(2))?.contentView)
    eye?.clickedOutside(.zero, 1) { _ in 101 }; eye?.clickedOutside(.zero, 2) { _ in 0 }; await pump(0.2); check(eye != nil && fresh(day(2))?.isVisible == true, "the input method and the second half of a double-click do not count")
    eye?.clickedOutside(.zero, 1) { _ in 0 }; check(await soon { del.editors.isEmpty }, "a click in another app closes it")
    del.handle(.new(day(2)), at: at); await pump(0.4); if let w = fresh(day(2)) { acceptFirstClicks(w.contentView!); await click(w, 325, w.contentView!.bounds.height - 35, wait: 0.08) }; await pump(0.4)
    del.handle(.new(day(2)), at: at); await pump(0.4); check(title(fresh(day(2)))?.stringValue == "", "cancel throws it away", title(fresh(day(2)))?.stringValue as Any)
    await click(desk, mid, 60); _ = await soon { del.editors.isEmpty }
    // 没有安排的日子直接新建
    let free = (5...60).lazy.map(day).first { cal.on($0).isEmpty }!
    del.handle(.day(free), at: at); await pump(0.3); check(del.card == nil && fresh(free)?.isVisible == true, "an empty day starts a new event right away"); await click(desk, mid, 60); _ = await soon { del.editors.isEmpty }

    // 当天日程的小卡片：双击一条就改，也能新建和放大
    func card(_ d: Date) async -> (NSWindow, CGFloat) { del.handle(.day(d), at: at); await pump(0.5); acceptFirstClicks(del.card!.contentView!); return (del.card!, del.card!.contentView!.bounds.height) }
    var (w, h) = await card(day(0))
    check(w.isVisible && !w.styleMask.contains(.titled) && w.frame.width == 320 + 2 * WallLayout.margin && h > 200, "a date opens a small card", w.frame)
    await click(desk, mid, 60); check(await soon { del.card == nil } && !w.isVisible, "a click elsewhere closes the card"); (w, h) = await card(day(0))
    await click(w, 320 + WallLayout.margin - 25, 56, wait: 0.08); check(await soon { del.card == nil } && !w.isVisible, "so does the cross"); (w, h) = await card(day(0))
    await click(w, 186, 93, wait: 0.08); await pump(0.4); check(w.isVisible && del.editors.isEmpty, "one click on an event does nothing"); await twice(w, 186, 93); await pump(0.5)
    check(!w.isVisible && del.card == nil && del.editors[e0.id]?.isVisible == true, "an event on the card opens its editor", del.editors.keys)
    (w, h) = await card(day(3)); await click(w, 80, h - 57, wait: 0.08); await pump(0.5)
    let third = fresh(day(3)); check(!w.isVisible && third?.isVisible == true && del.editors.count == 1, "new on the card starts a new event for that day, the older window closes", del.editors.keys)
    del.handle(.new(day(3)), at: at); check(fresh(day(3)) === third, "new on the same day reuses the open window")
    (w, h) = await card(day(3)); w.cancelOperation(nil); await pump(0.2); check(!w.isVisible && del.card == nil, "Esc closes the card")
    (w, h) = await card(day(3)); await click(w, 291, h - 57, wait: 0.08); await pump(0.5)
    check(!w.isVisible && del.mainWindow?.isVisible == true && del.model.jump?.mode == .day && del.model.jump?.date == day(3), "enlarge opens the big window on that day")
    let next = c.dateInterval(of: .month, for: Date())!.end
    del.handle(.open(next, .month), at: at); await pump(0.3); check(del.model.jump?.mode == .month && del.model.jump?.date == next, "month view in the big window")

    del.handle(.settings, at: at); del.handle(.mail, at: at); del.handle(.new(day(3)), at: at); await pump(0.5)
    let main = del.mainWindow!, settings = del.settingsWindow!, mail = del.mailWindow!
    check(main.contentLayoutRect.size == CGSize(width: 1240, height: 800) && settings.contentLayoutRect.size == CGSize(width: 560, height: 640) && mail.contentLayoutRect.width == 560, "windows have the right size", (main.contentLayoutRect, settings.contentLayoutRect, mail.contentLayoutRect))
    del.closeWindows(); await pump(0.4)
    check(!main.isVisible && !settings.isVisible && !mail.isVisible && fresh(day(3)) == nil, "⌘Q hides the windows")
    check(main.contentView!.subviews.isEmpty && settings.contentView!.subviews.isEmpty && del.mailWindow == nil && del.editors.isEmpty && del.model.jump == nil, "closed windows let go of their contents", (main.contentView as Any, del.editors.count))
    del.openMain(); await pump(0.4); check(main.isVisible && !main.contentView!.subviews.isEmpty && main.contentLayoutRect.size == CGSize(width: 1240, height: 800), "and open again at the same size", main.contentLayoutRect)
    // 关掉大窗口：助手、设置、邮箱、小卡片和编辑窗口都跟着关，写了一半的留着
    del.handle(.chat, at: at); del.handle(.settings, at: at); del.handle(.mail, at: at); del.handle(.new(day(3)), at: at); del.handle(.look, at: at); await pump(0.5)
    let subs = [del.chatWindow, del.settingsWindow, del.mailWindow, del.card, fresh(day(3))].compactMap { $0 }; check(subs.count == 5 && subs.allSatisfy(\.isVisible), "five panels are open", subs.count)
    del.model.chat.draft = "写了一半"; main.close()
    check(await soon { !main.isVisible && subs.allSatisfy { !$0.isVisible } && del.chatWindow == nil && del.card == nil && del.editors.isEmpty && del.mailWindow == nil }, "closing the big window closes every panel", (main.isVisible, subs.map(\.isVisible), del.chatWindow == nil, del.card == nil, del.editors.count, del.mailWindow == nil))
    check(del.wallpaper?.walls.isEmpty != false || del.wallpaper.walls[0].side.isVisible, "the desktop stays"); check(del.model.chat.draft == "写了一半", "nothing typed is lost", del.model.chat.draft); del.model.chat.draft = ""
    del.openMain(); await pump(0.3); main.miniaturize(nil); del.closeWindows(); await pump(0.3)

    // 助手：从桌面打开、收起，对话留着
    del.handle(.chat, at: at); await pump(0.5)
    let chat = del.chatWindow!, box = (chat.firstResponder as? PasteText)
    check(chat.isVisible && !chat.styleMask.contains(.titled) && chat.canBecomeKey && chat.frame.width == ChatPanel.width + 2 * WallLayout.margin && box != nil, "the assistant opens with the cursor in the box", (chat.frame, chat.firstResponder as Any))
    del.model.chat.run = { _ in AssistantAnswer("好的") }
    box?.insertText("你好", replacementRange: NSRange(location: NSNotFound, length: 0)); await pump(0.2); check(del.model.chat.draft == "你好", "typing reaches the assistant", del.model.chat.draft)
    box?.doCommand(by: #selector(NSResponder.insertNewline(_:))); await pump(0.5); check(del.model.chat.lines.map(\.text) == ["你好", "好的"] && box?.string.isEmpty == true, "return sends it", del.model.chat.lines.map(\.text))
    del.handle(.chat, at: at); check(del.chatWindow === chat, "only one window")
    box?.doCommand(by: #selector(NSResponder.cancelOperation(_:))); await pump(0.2); check(!chat.isVisible && del.chatWindow == nil && del.model.chat.lines.count == 2, "Esc folds it and keeps the conversation")
    del.toggleChat(); await pump(0.3); check(del.chatWindow?.isVisible == true, "opens again"); del.closeWindows(); await pump(0.2); check(del.chatWindow == nil, "⌘Q folds it too")
    del.showSettings(.chat); await pump(0.3); check(UserDefaults.standard.string(forKey: "settingsPage") == SettingsView.Page.chat.rawValue, "the settings open on the right page"); del.closeWindows(); UserDefaults.standard.removeObject(forKey: "settingsPage")

    let v = NSRect(x: 0, y: 0, width: 1512, height: 949), sz = NSSize(width: 440, height: 500)
    for p in [NSRect(x: 14, y: 900, width: 326, height: 0), NSRect(x: 1100, y: 5, width: 80, height: 0), NSRect(x: 620, y: 500, width: 80, height: 0)] {
        let f = NSRect(origin: AppDelegate.origin(beside: p, sz, in: v), size: sz); check(v.contains(f) && !f.intersects(p.insetBy(dx: 0, dy: -1)), "small windows stay on screen, next to the click", f)
    }
}

/// 从桌面弹出的“全部工作区”和“内存”。真的关掉程序那一段，只关自己开的替身
@MainActor private func cardsTest() async {
    let del = AppDelegate(demo: true), mem = del.model.memory; del.quiet = true; del.watch(); del.startWallpaper(shift: -6000); await pump(0.5)
    let at = NSRect(x: 900, y: 500, width: 80, height: 0), desk = del.wallpaper.walls[0].side
    func open(_ a: WallAction) async -> NSWindow {
        del.handle(a, at: at); let w = del.card!, s = w.frame.size; await pump(0.6)
        check(w.frame.size == s && s.height > 200, "the card has its size from the start", (s, w.frame.size)); return w
    }

    // 工作区：每一个都在，点一下就去那里
    var w = await open(.spaces); let spaces = del.model.ai.spaces
    check(w.isVisible && w.frame.width == SpacesCard.width + 2 * WallLayout.margin && spaces.count == 5, "all workspaces open beside the desktop", w.frame)
    for (i, s) in spaces.enumerated() {
        if del.card == nil { w = await open(.spaces) }
        let ok = await tapped(w, "切到这个工作区", i); check(ok && del.card == nil && del.went == .folder(URL(fileURLWithPath: s.folder)), "a click goes to workspace \(i + 1) and closes the list", del.went as Any)
    }
    _ = await open(.spaces); await click(desk, desk.frame.width / 2, 60); check(await soon { del.card == nil }, "a click elsewhere closes the list")
    // 去哪里：已经开着的那个窗口，绝不新开
    let a = URL(fileURLWithPath: "/demo/A.app"), b = URL(fileURLWithPath: "/demo/B.app"), codex = URL(fileURLWithPath: "/demo/Codex.app"), other = URL(fileURLWithPath: "/demo/Terminal.app")
    func win(_ u: URL, _ n: String, _ f: [String]) -> Desk.Place { Desk.Place(app: u, window: EditorWindow(target: URL(fileURLWithPath: "/demo/\(n).code-workspace"), folders: f, name: n)) }
    let all = [win(a, "甲", ["/demo/甲", "/demo/共用"]), win(b, "乙", ["/demo/乙"])]
    func way(_ f: String, _ owner: URL?, _ app: String = "Claude", codex c: URL? = nil) -> Desk.Way { Desk.way(AISpace(folder: "/demo/" + f, sessions: [AISession(id: f, app: app, folder: "/demo/" + f, name: nil, state: .idle, since: nil, host: "")]), owner: owner, codex: c, all) }
    let one = Desk.Way.window(app: a, target: all[0].window.target)
    check(way("甲", a) == one && way("共用", a) == one && way("甲/里面", a) == one && way("甲", nil) == one, "a workspace that is open: its window", way("甲", a))
    check(way("乙", a) == .app(a) && way("乙", nil) == .window(app: b, target: all[1].window.target), "only windows of the app the session runs in", way("乙", a))
    check(way("甲", other) == .app(other) && way("别处", nil) == .folder(URL(fileURLWithPath: "/demo/别处")), "a session in a terminal, and one nobody has open", way("甲", other))
    check(way("甲", a, "Codex", codex: codex) == .app(codex) && way("甲", a, "Codex") == one, "Codex has its own app", way("甲", a, "Codex", codex: codex))
    // 没有 AI 会话的窗口也列出来
    var jumped: [String] = []; let v = TestWindow(contentRect: NSRect(x: -6000, y: -6000, width: SpacesCard.width, height: 560), styleMask: .borderless, backing: .buffered, defer: false)
    v.contentView = NSHostingView(rootView: SpacesCard(ai: del.model.ai, others: all, open: { _ in }, jump: { jumped.append($0.name) }, close: {})); v.orderBack(nil); await pump(0.5)
    var ok = await tapped(v, "切到这个窗口", 1); ok = await tapped(v, "切到这个窗口") && ok; check(ok && jumped == ["乙", "甲"], "other windows can be opened too", jumped); v.orderOut(nil)

    // 很多个时滚动，不会高过屏幕
    let crowd = AppModel(demo: true); crowd.ai.show([], (0..<30).map { AISession(id: "\($0)", app: "Claude", folder: "/demo/\($0)", name: "在做的事", state: .idle, since: Date(), host: "") })
    var lots = crowd.memory.use!; lots.apps = (0..<30).map { i in MemoryApp(id: "\(i)", bundle: "/demo/\(i).app", procs: [MemoryProc(pid: Int32(90_000 + i), parent: 1, path: "/demo/\(i).app/x", bytes: 1 << 30)]) }; crowd.memory.show(lots)
    let tall = (height(SpacesCard(ai: crowd.ai, others: all, open: { _ in }, jump: { _ in }, close: {})), height(MemoryCard(memory: crowd.memory, ai: crowd.ai, close: {})))
    check(tall.0 > 540 && tall.0 < 620 && tall.1 > 480 && tall.1 < 600, "long lists scroll", tall)

    // 内存：先问，再关；不肯退出的可以强制
    w = await open(.memory); let top = w.frame.maxY; let apps = mem.use!.apps, first = apps[0], music = apps[1], mail = apps[2]
    func has(_ x: MemoryApp) -> Bool { mem.use!.apps.contains { $0.id == x.id } }
    check(w.isVisible && w.frame.width == MemoryCard.width + 2 * WallLayout.margin && mem.steps.isEmpty, "the memory opens beside the desktop", w.frame)
    ok = await tapped(w, "关闭" + music.name); check(ok && mem.step(music) == .ask && has(music), "closing a program asks first", mem.steps)
    ok = await tapped(w, "取消"); check(ok && mem.steps.isEmpty && has(music), "cancel leaves it alone", mem.steps)
    ok = await tapped(w, "关闭" + music.name); ok = await tapped(w, "关闭" + mail.name) && ok; check(ok && mem.steps == [mail.id: .ask], "one question at a time", mem.steps)
    ok = await tapped(w, "确定关闭"); check(ok && mem.step(mail) == .stuck && has(mail) && abs(w.frame.maxY - top) < 1, "one that does not quit is still there", (mem.steps, w.frame.maxY, top))
    ok = await tapped(w, "强制关闭"); check(ok && !has(mail) && mem.steps.isEmpty, "until it is forced", mem.steps)
    ok = await tapped(w, "关闭" + music.name); ok = await tapped(w, "确定关闭") && ok; check(ok && !has(music) && has(first) && mem.use!.apps.count == apps.count - 2, "the others stay", mem.use!.apps.map(\.id))
    ok = await tapped(w, "关闭" + first.name); await click(desk, desk.frame.width / 2, 60); check(await soon { del.card == nil && mem.steps.isEmpty } && ok && has(first), "a click elsewhere closes the card and forgets the question", mem.steps)
    del.wallpaper.walls.flatMap(\.windows).forEach { $0.orderOut(nil) }

    // 真的关掉一个进程
    func within(_ s: Double, _ f: () -> Bool) async -> Bool { for _ in 0..<Int(s / 0.05) { if f() { return true }; await pump(0.05) }; return f() }
    let real = MemoryStatus(demo: false), exe = Bundle.main.executableURL!; real.patience = 1
    func proc(_ pid: Int32) -> MemoryProc? { MemoryUse.now()?.apps.flatMap(\.procs).first { $0.pid == pid } }
    for stubborn in [false, true] {
        let p = Process(); p.executableURL = exe; p.arguments = ["--nap"] + (stubborn ? ["stubborn"] : []); try! p.run(); await pump(0.6); defer { kill(p.processIdentifier, SIGKILL) }
        guard let m = proc(p.processIdentifier) else { check(false, "the stand-in is not listed"); continue }
        let x = MemoryApp(id: "\(m.pid)", bundle: nil, procs: [m]); var reused = m; reused.start = m.start.addingTimeInterval(-60)
        Quit.send(MemoryApp(id: "x", bundle: nil, procs: [reused]), force: true); await pump(0.2); check(x.isOpen && p.isRunning, "a process that only took over the number is left alone")
        real.close(x)
        if stubborn { check(await within(5) { real.step(x) == .stuck } && p.isRunning, "a process that ignores it is reported", real.steps); real.close(x, force: true) }
        check(await within(5) { !p.isRunning && real.step(x) == nil }, stubborn ? "and can be forced" : "a process is closed", real.steps)
    }
    if let m = proc(getpid()) { let me = MemoryApp(id: "me", bundle: nil, procs: [m]); real.close(me, force: true); Quit.send(me, force: true); check(me.isMe && real.steps.isEmpty, "never closes itself") } else { check(false, "this process is not listed") }
    // 真的请一个 app 退出
    let fm = FileManager.default, dir = fm.temporaryDirectory.appendingPathComponent("nap-\(getpid())"), body = dir.appendingPathComponent("Nap.app/Contents"); defer { try? fm.removeItem(at: dir) }
    try! fm.createDirectory(at: body.appendingPathComponent("MacOS"), withIntermediateDirectories: true); try! fm.copyItem(at: exe, to: body.appendingPathComponent("MacOS/Nap"))
    (["CFBundleIdentifier": "local.deskcalendar.nap\(getpid())", "CFBundleExecutable": "Nap", "CFBundlePackageType": "APPL", "LSBackgroundOnly": true] as NSDictionary).write(to: body.appendingPathComponent("Info.plist"), atomically: true)
    for stubborn in [false, true] {
        let c = NSWorkspace.OpenConfiguration(); c.activates = false; c.addsToRecentItems = false; c.createsNewApplicationInstance = true; c.arguments = ["--nap"] + (stubborn ? ["stubborn"] : [])
        guard let r = try? await NSWorkspace.shared.openApplication(at: body.deletingLastPathComponent(), configuration: c) else { check(false, "the stand-in app does not start"); continue }
        await pump(0.8); defer { kill(r.processIdentifier, SIGKILL) }
        guard let x = MemoryUse.now(open: [r.processIdentifier: r.bundleURL!.path])?.apps.first(where: { $0.procs.contains { $0.pid == r.processIdentifier } }) else { check(false, "the stand-in app is not listed"); continue }
        check(x.bundle?.hasSuffix("/Nap.app") == true && x.procs.count == 1 && x.running.map(\.processIdentifier) == [r.processIdentifier] && x.isOpen && !x.isMe && x.name == "Nap", "an app is one row", x)
        real.close(x)
        if stubborn { check(await within(5) { real.step(x) == .stuck } && x.isOpen, "an app that wants to stay is reported", real.steps); real.close(x, force: true) }
        check(await within(5) { !x.isOpen && real.step(x) == nil }, stubborn ? "and can be forced" : "an app is asked to quit", real.steps)
    }
    del.closeWindows()
}

/// 自测用的替身：什么也不做，等着被关掉，最多一分钟。stubborn：不肯自己退出
private final class Napper: NSObject, NSApplicationDelegate {
    let stubborn: Bool
    init(_ s: Bool) { stubborn = s }
    func applicationShouldTerminate(_ a: NSApplication) -> NSApplication.TerminateReply { stubborn ? .terminateCancel : .terminateNow }
}
@MainActor func nap(stubborn: Bool) -> Never {
    if stubborn { signal(SIGTERM, SIG_IGN) }
    let n = Napper(stubborn); NSApp.setActivationPolicy(.prohibited); NSApp.delegate = n
    DispatchQueue.main.asyncAfter(deadline: .now() + 60) { exit(0) }
    withExtendedLifetime(n) { NSApp.run() }; exit(0)
}

/// 管理邮箱：真的往输入框里打字、点按钮，但登录用假的函数代替
@MainActor private func mailTest() async {
    let m = AppModel(demo: true); m.config.accounts = []; m.config.forwards = nil
    var tried: [(MailAccount, String)] = [], fail = true
    let w = TestWindow(contentRect: NSRect(x: -6000, y: -6000, width: 560, height: 400), styleMask: .borderless, backing: .buffered, defer: false)
    func open() async {
        let h = NSHostingController(rootView: MailView(login: { a, s in tried.append((a, s)); if fail { throw AppError("登录失败") } }).environmentObject(m))
        h.sizingOptions = .preferredContentSize; w.contentViewController = h; w.orderBack(nil); await pump(0.6)
    }
    func all() -> [NSTextField] { fields(w.contentView!) }
    func secret() -> NSTextField? { all().first { $0 is NSSecureTextField } }
    func press(_ x: CGFloat, _ y: CGFloat) async { acceptFirstClicks(w.contentView!); await click(w, x, y < 0 ? w.contentView!.bounds.height + y : y, wait: 0.08); await pump(0.6) }
    let connect: (CGFloat, CGFloat) = (508, -37), add: (CGFloat, CGFloat) = (75, -37)
    func row(_ i: Int) -> CGFloat { 94 + 61.1 * CGFloat(i) }

    await open()
    check(all().count == 1 && secret() == nil, "without a mailbox it asks for the address right away", all().count)
    await type("someone@gmail.com", all()[0]); await pump(0.5); check(secret() != nil, "a Gmail address shows the Gmail steps")
    await press(connect.0, connect.1); check(tried.isEmpty, "cannot connect without the code")
    if let f = secret() { await type("abcd efgh ijkl mnop", f) }
    await press(connect.0, connect.1)
    check(tried.count == 1 && tried[0].0.host == "imap.gmail.com" && tried[0].1 == "abcdefghijklmnop" && m.config.accounts.isEmpty && secret()?.stringValue.isEmpty == false, "a failed login keeps the form and saves nothing", tried)
    fail = false; await press(connect.0, connect.1)
    check(m.config.accounts.map(\.email) == ["someone@gmail.com"] && all().isEmpty, "after connecting only the list is left", (m.config.accounts, all().count))
    await press(add.0, add.1); check(all().count == 1, "add another one")
    await type("10001@qq.com", all()[0]); await pump(0.5); if let f = secret() { await type(" qqcode \n", f) }
    await press(connect.0, connect.1); check(m.config.accounts.count == 2 && tried.last?.0.host == "imap.qq.com" && tried.last?.1 == "qqcode", "second mailbox", tried.last as Any)
    await press(add.0, add.1); await type("Someone@hotmail.com", all()[0]); await pump(0.5); check(secret() == nil, "Outlook asks for no password")
    await press(114, -165); check(m.config.forwards?.map(\.id) == ["someone@hotmail.com"] && m.config.forwards?.first?.to == "someone@gmail.com" && m.mailRows.last?.state == .forward, "remembers the forwarding", m.config.forwards as Any)
    await press(add.0, add.1); check(all().count == 1, "form open"); await press(449, connect.1); check(all().isEmpty && m.mailRows.count == 3, "cancel")

    // 移除：先确认
    func confirm(_ title: String) async {
        func find(_ v: NSView) -> NSButton? { (v as? NSButton).flatMap { $0.title == title ? $0 : nil } ?? v.subviews.lazy.compactMap(find).first }
        if let b = w.attachedSheet?.contentView.flatMap(find) { b.performClick(nil) } else { check(false, "no button \(title)", w.attachedSheet as Any) }
        await pump(0.6)
    }
    await press(505, row(1)); check(m.mailRows.count == 3 && w.attachedSheet != nil, "asks before removing"); await confirm("移除")
    check(m.config.accounts.map(\.provider) == [.gmail] && m.mailRows.count == 2, "removes the right mailbox", m.config.accounts)
    await press(505, row(1)); await confirm("移除"); check(m.config.forwards?.isEmpty == true && m.config.accounts.count == 1, "removes the forwarding", m.config.forwards as Any)

    // 连不上的邮箱：重新填授权码，仍是同一个账号
    let t = AppModel(demo: true); t.demoTrouble(); let old = t.config.accounts[1]; tried = []
    check(t.mailRows.map(\.state) == [.reading, .bad, .waiting, .forward] && t.mailRows[1].detail.contains("授权码"), "states", t.mailRows)
    let h = NSHostingController(rootView: MailView(login: { a, s in tried.append((a, s)) }).environmentObject(t)); h.sizingOptions = .preferredContentSize; w.contentViewController = h; await pump(0.6)
    await press(438, row(1)); check(all().first?.stringValue == old.email && secret() != nil, "reconnect fills in the address", all().map(\.stringValue))
    if let f = secret() { await type("newcode", f) }
    await press(connect.0, connect.1); check(tried.map(\.1) == ["newcode"] && t.config.accounts.count == 3 && t.config.accounts[1].id == old.id, "reconnect keeps the account", tried)

    // 知道微软应用 ID 的 Outlook：直接登录，仍是同一个账号，不再显示转发
    let o = AppModel(demo: true), first = MailAccount(provider: .outlook, email: "me@outlook.com", clientID: "app-1"); o.config.accounts = [first]; o.config.forwards = [Forward(email: "me@outlook.com", to: "x@gmail.com")]
    var shown = 0, answers: [Result<String, AppError>] = [.failure(AppError("登录的是别的账号")), .success("token")]
    let k = NSHostingController(rootView: MailView(login: { a, s in tried.append((a, s)) }, signIn: { a, show in
        tried.append((a, "")); show("CODE", "https://example.com"); shown += 1; await pump(0.4); return (try answers.removeFirst().get(), 3)
    }).environmentObject(o)); k.sizingOptions = .preferredContentSize; w.contentViewController = k; await pump(0.6); tried = []
    await press(add.0, add.1); await type("Me@Outlook.com", all()[0]); await pump(0.5)
    check(all().map(\.stringValue) == ["Me@Outlook.com", "app-1"] && secret() == nil, "a known app ID is filled in", all().map(\.stringValue))
    await press(connect.0, connect.1); await pump(0.5); check(shown == 1 && all().count == 2 && o.config.forwards?.count == 1, "a refused sign-in keeps the form", (shown, all().count))
    await press(connect.0, connect.1); await pump(0.5)
    check(tried.allSatisfy { $0.0.clientID == "app-1" && $0.1.isEmpty } && all().isEmpty && o.config.accounts.map(\.id) == [first.id] && o.config.forwards?.isEmpty == true && o.mailRows.count == 1, "Outlook connected directly", (tried, o.mailRows))
    w.orderOut(nil)

    var saved = ScanConfig(); _ = saved.connect(MailAccount(provider: .gmail, email: "from-terminal@gmail.com")); saved.addForward("x@outlook.com", to: "from-terminal@gmail.com")
    UserDefaults.standard.set(try! JSONEncoder().encode(saved), forKey: "scanConfig"); m.reloadConfig(); UserDefaults.standard.removeObject(forKey: "scanConfig")
    check(m.config.accounts.map(\.email) == ["from-terminal@gmail.com"] && m.mailRows.count == 2, "picks up a mailbox connected from the command line", m.config.accounts)
}

/// 从邮件自动加入日历：加哪些、不加哪些、撤销、改时间、改名字，以及看邮件原文
@MainActor private func letterTest() async {
    func made(_ t: String, _ d: Int, _ h: Double, _ hours: Double = 1, sure: Bool? = true, key: String? = nil, notes: String = "", hint: String? = nil) -> Candidate {
        let s = day(d).addingTimeInterval(h * 3600)
        var c = Candidate(title: t, start: s, end: s.addingTimeInterval(hours * 3600), allDay: false, location: "", notes: notes, kind: .mail, sourceKey: key ?? t, sourceTitle: "邮件：" + t, sourceLink: "", snippet: "", lowConfidence: true)
        c.sure = sure; c.hint = hint; c.mail = MailText(from: "someone <a@example.com>", date: Date(), text: "正文 " + t); return c
    }
    func report(_ l: [Candidate]) -> ScanReport { var r = ScanReport(); r.found = l; r.processed = Set(l.map(\.sourceKey)); r.mails = l.count; return r }
    let m = AppModel(demo: true), cal = m.calendar, flight = cal.events.first { $0.title == "坐飞机去巴黎" }
    func on(_ t: String) -> [CalEvent] { cal.events.filter { $0.title == t } }
    check(flight != nil && m.added.map(\.title) == ["坐飞机去巴黎"] && m.fresh == 1 && m.pending.count == 2 && flight!.notes.contains("来源："), "a booked flight is on the calendar by itself", (m.added.count, m.pending.count))

    let a = made("开会：示例项目", 6, 14), b = made("说不准的会", 6, 16, sure: false, hint: "发给很多人的通知"), busy = made("面试：示例公司", 4, 10), same = made("项目进度汇报", 4, 10, key: "again"), old = made("已经开过的会", -1, 10)
    m.finish(report([a, b, busy, same, old]), "x")
    check(on(a.title).count == 1 && on(b.title).isEmpty && on(busy.title).isEmpty && on("项目进度汇报").count == 1 && on(old.title).isEmpty, "adds what is certain, new and still to come", cal.events.map(\.title))
    let names = Set(m.pending.map(\.title)); check(names.isSuperset(of: [b.title, busy.title]) && !names.contains(a.title) && !names.contains(same.title) && m.clash(m.pending.first { $0.title == busy.title }!)?.title == "项目进度汇报", "asks about the rest", names)
    check(m.summary.contains("自动加入 1 条") && m.summary.contains("待确认"), "says so", m.summary)
    m.finish(report([a, b]), "x"); check(on(a.title).count == 1 && m.added.count == 2, "reading the same mail again adds nothing", on(a.title).count)

    // 电脑忙，有几封没读：等内存不紧张了自己补读，不用等下一次定时扫描
    var held = report([]); held.busy = true; held.deferred = 3; AppModel.pause = 0.2; var tight = true; AppModel.tight = { tight }
    let n0 = m.tries; m.finish(held, "x"); m.finish(held, "x"); await pump(0.7); check(m.tries == n0, "still tight: does not read yet", m.tries - n0)
    tight = false; await pump(0.5); check(m.tries == n0 + 1, "calm again: reads the rest once", m.tries - n0); await pump(0.4); check(m.tries == n0 + 1, "and only once", m.tries - n0)
    m.finish(report([]), "x"); await pump(0.4); check(m.tries == n0 + 1, "nothing left: no more reading", m.tries - n0); AppModel.pause = 600; AppModel.tight = { Pressure.tight }

    // 撤销之后不再加
    m.undoAdd(m.added.first { $0.title == a.title }!); check(on(a.title).isEmpty && m.added.map(\.title) == ["坐飞机去巴黎"], "undo removes it")
    m.finish(report([a]), "x"); check(on(a.title).isEmpty && !m.pending.contains { $0.title == a.title }, "and it stays away")
    // 在日历里删掉的也不再加
    let gone = made("开会：另一个", 7, 9); m.finish(report([gone]), "x"); _ = cal.delete(on(gone.title)[0]); m.finish(report([gone]), "x"); check(on(gone.title).isEmpty && !m.pending.contains { $0.title == gone.title }, "one deleted from the calendar does not come back")
    // 关掉自动加入
    m.config.autoAdd = false; let c = made("看牙医：示例诊所", 8, 9); m.finish(report([c]), "x"); check(on(c.title).isEmpty && m.pending.contains { $0.title == c.title }, "switched off: everything waits")
    m.config.autoAdd = true; m.finish(report([]), "x"); check(on(c.title).count == 1 && !m.pending.contains { $0.title == c.title }, "switched on again: added next time")

    // 航班改了时间：改原来的那一条
    var late = made("坐飞机去巴黎", 4, 22.5, 2.8, sure: false, key: "change", notes: "XX0123  22:30 伦敦希思罗机场 T5 → 01:20 巴黎戴高乐机场 T2"); late.hint = "航班时间有变动"
    m.finish(report([late]), "x"); let p = m.pending.first { $0.start == late.start }
    check(p != nil && m.moved(p!)?.id == flight!.id && on("坐飞机去巴黎").count == 1, "a changed flight waits and knows which event it is about", p as Any)
    if let p { m.accept(p) }; check(on("坐飞机去巴黎").map(\.start) == [late.start] && !m.pending.contains { $0.start == late.start }, "accepting it moves that event", on("坐飞机去巴黎").map(\.start))

    // 以前按邮件主题起名的：你没改过的才换名字
    let plain = made("机票订单确认（附件：行程单）", 20, 19.5, key: "t1"), mine = made("预约通知", 21, 9, key: "t2")
    m.config.autoAdd = false; m.finish(report([plain, mine]), "x"); for x in m.pending where [plain.title, mine.title].contains(x.title) { m.accept(x) }; m.config.autoAdd = true
    var edited = on(mine.title)[0]; edited.notes += "\n记得带医保卡"; cal.save(edited)
    m.finish(report([made("坐飞机去北京", 20, 19.5, 3, key: "t1"), made("看医生：示例医院", 21, 9, key: "t2")]), "x")
    let better = on("坐飞机去北京"); check(on(plain.title).isEmpty && better.count == 1 && better[0].end.timeIntervalSince(better[0].start) == 10800 && m.summary.contains("改好 1 条"), "an accepted event gets its better name and end", (better, m.summary))
    check(on(mine.title).count == 1 && on("看医生：示例医院").isEmpty, "one that was edited keeps its name", cal.events.map(\.title))
    check(m.source(of: better[0])?.mail?.text == "正文 坐飞机去北京", "and still knows its mail")

    // 规则改好以后，以前自动加错的（随你去不去的）撤回来，你改过的不动。每一版规则只查一次
    let old1 = AppModel(demo: true), oc = old1.calendar
    func offer(_ t: String, _ d: Int) -> Candidate {
        var c = made(t, d, 17, key: t); c.sourceTitle = "【案内】" + t; c.mail = MailText(from: "学生課 <a@example.ac.jp>", date: Date(), text: "\(t)の参加者を募集します。参加を希望する方は、\(Fmt.md.string(from: c.start))17:00までに申し込んでください。参加は任意です。"); return c
    }
    let x1 = offer("農村体験プログラム", 12), x2 = offer("文化交流プログラム", 13)
    old1.finish(report([x1, x2]), "x")
    let was = [x1, x2].map { t in oc.events.filter { $0.title == t.title }.count }
    if was == [1, 1] {
        var e = oc.events.first { $0.title == x2.title }!; e.notes += "\n想去"; oc.save(e); old1.forgetRules()
        old1.finish(report([]), "x")
        check(!oc.events.contains { $0.title == x1.title } && oc.events.contains { $0.title == x2.title } && old1.summary.contains("撤回 1 条") && !old1.pending.contains { $0.title == x1.title }, "takes back what was added by mistake, but not what you edited", (old1.summary, oc.events.map(\.title)))
        old1.finish(report([]), "x"); check(!old1.summary.contains("撤回"), "and only once", old1.summary)
    } else { check(false, "the sample offers were not added", was) }

    // 邮件很多、一次没读完：接着读。本机大模型忙、什么都没读成、或者用 Claude 时不接着读
    func goesOn(_ change: (inout ScanReport) -> Void, claude: Bool = false) -> Bool { let g = AppModel(demo: true); g.config.useClaude = claude; var r = ScanReport(); r.left = 120; r.processed = ["x"]; change(&r); g.finish(r, "x"); return g.again }
    check(goesOn { _ in } && !goesOn { $0.left = nil } && !goesOn { $0.busy = true } && !goesOn { $0.processed = [] } && !goesOn({ _ in }, claude: true), "a full mailbox: reads on by itself, but not in circles")

    // 界面：撤销、看邮件、修改
    let u = AppModel(demo: true); var draft: Draft?
    let w = TestWindow(contentRect: NSRect(x: -6000, y: -6000, width: MainView.inbox, height: 800), styleMask: .borderless, backing: .buffered, defer: false)
    w.contentView = NSHostingView(rootView: InboxView(draft: Binding(get: { draft }, set: { draft = $0 }), openMail: {}).environmentObject(u).frame(width: MainView.inbox, height: 800)); w.orderBack(nil); await pump(0.6)
    func press(_ x: CGFloat, _ y: CGFloat) async { acceptFirstClicks(w.contentView!); await click(w, x, y, wait: 0.08); await pump(0.6) }
    func popover() -> NSWindow? { NSApp.windows.first { $0.isVisible && $0.className.contains("Popover") } }
    let line: CGFloat = 215 // 第一张卡片的按钮
    await press(254, line); check(popover().map { $0.frame.width >= 420 && $0.frame.height >= 460 } == true, "shows the mail itself", popover()?.frame as Any)
    popover()?.close(); await pump(0.4)
    await press(36, line); check(draft?.event.title == "坐飞机去巴黎" && draft?.event.id.isEmpty == false && draft?.candidate == nil, "edit opens the event that was added", draft as Any)
    await press(75, line); check(u.added.isEmpty && !u.calendar.events.contains { $0.title == "坐飞机去巴黎" }, "undo with one click", u.added.map(\.title))
    let first = u.pending[0]; await press(48, 170); check(u.calendar.events.contains { $0.title == first.title } && u.pending.count == 1, "add with one click", u.pending.map(\.title))
    w.orderOut(nil)
    // 从桌面点开日程，里面能看邮件
    let e = AppModel(demo: true), x = e.calendar.events.first { $0.title == "坐飞机去巴黎" }!
    let v = TestWindow(contentRect: NSRect(x: -6000, y: -6000, width: 440, height: 600), styleMask: .borderless, backing: .buffered, defer: false)
    v.contentView = NSHostingView(rootView: EditorView(cal: e.calendar, draft: Draft(event: x), close: {}).environmentObject(e).frame(width: 440, height: 600)); v.orderBack(nil); await pump(0.6)
    acceptFirstClicks(v.contentView!); await click(v, 392, 418, wait: 0.08); await pump(0.6)
    check(popover() != nil, "an event on the desktop leads to its mail"); popover()?.close(); v.orderOut(nil); await pump(0.2)
}

/// 英文界面：每一页都打开一遍，不该还有中文
@MainActor private func englishTest() async {
    speak(.en); let left = snapshot(nil, nil); speak(.zh); check(left.isEmpty, "nothing is left in Chinese", left)
}

/// 日程卡片：算出来的高度和实际画出来的一致，各种大小都放得下
@MainActor private func fitTest() async {
    let demo = AppModel(demo: true), busy = AppModel(demo: true)
    for d in 0..<14 { for h in 0..<9 { var e = busy.calendar.blank(at: day(d).addingTimeInterval(Double(9 + h) * 3600 + 900)); e.title = "安排 \(h)：很长很长很长很长很长很长很长"; e.location = h % 2 == 0 ? "地点" : ""; busy.calendar.save(e) } }
    let morning = day(0).addingTimeInterval(8 * 3600), night = day(0).addingTimeInterval(23.9 * 3600)
    for (name, m) in [("demo", demo), ("busy", busy)] {
        var off: CGFloat = 0, spill = 0, shown = Set<String>()
        for k in [0.7, 1, 1.25, 1.5] { for t in [morning, night] { for room in stride(from: 260.0, through: 900, by: 80) {
            let p = DayPlan(m.calendar, t, room: room, feet: 1), real = height(SideColumn(cal: m.calendar, clock: Clock(), scale: k) { _ in }.schedule(p, 2, 0, []).frame(width: 252 * k)) / k
            off = max(off, abs(real - p.height - DayPlan.line)); if real > room + 1 && p.today.count > 1 { spill += 1 }
            shown.insert("\(p.today.count)+\(p.next?.reduce(0) { $0 + $1.events.count } ?? -1)")
        } } }
        check(off <= 1.5 && spill == 0 && shown.count > 4, "\(name): the rows fit", (off, spill, shown)); print("    ", name, "off by", off, shown.sorted())
    }
    let c = DayPlan.changed, e = demo.calendar.on(Date()), nine = day(0).addingTimeInterval(9.5 * 3600)
    check(!c(e, nine.addingTimeInterval(-600), nine.addingTimeInterval(-60)) && c(e, nine.addingTimeInterval(-60), nine) && !c(e, nine, nine.addingTimeInterval(60)) && c(e, morning, nine.addingTimeInterval(9000)) && c([], night, day(1)), "only rearranged when something starts, ends, or a new day begins")
}

/// AI 助手：用假的回答，真的改示例日历。加、问了再加、改、删、撤销、停下、出错和图片
@MainActor private func chatTest() async {
    let m = AppModel(demo: true), cal = m.calendar, a = m.chat
    var jobs: [AssistantJob] = [], next: () throws -> AssistantAnswer = { AssistantAnswer("好") }
    a.run = { j in jobs.append(j); return try next() }
    func on(_ t: String) -> [CalEvent] { cal.events.filter { $0.title == t } }
    /// 说一句，给出这样的回答，返回回答里的几张卡片
    func say(_ t: String, _ r: @escaping (AssistantJob) -> AssistantAnswer) async -> [Assistant.Card] {
        next = { r(jobs.last!) }; a.draft = t; a.send(); check(a.busy && a.draft.isEmpty, "sending empties the box", a.draft); await pump(0.15); return a.lines.last!.cards
    }
    func id(_ j: AssistantJob, _ t: String) -> Int { j.schedule.first { $0.title == t }!.id }
    func at(_ d: Int, _ h: Double) -> Date { day(d).addingTimeInterval(h * 3600) }
    func card() -> Assistant.Card { a.lines.last { !$0.cards.isEmpty }!.cards[0] }

    // 加
    var c = await say("后天下午三点体检", { _ in AssistantAnswer("", [.init(.add, title: "体检报告", start: at(2, 15), end: at(2, 16), allDay: false, place: "示例医院", notes: "空腹")]) })
    check(c.map(\.state) == [.done] && on("体检报告").map(\.location) == ["示例医院"] && on("体检报告")[0].notes == "空腹" && c[0].note == nil, "adds it at once", c)
    c = await say("再说一遍", { _ in AssistantAnswer("", [.init(.add, title: "体检报告", start: at(2, 15), allDay: false)]) })
    check(c.map(\.state) == [.had] && on("体检报告").count == 1, "does not add the same thing twice", c)
    c = await say("撞车", { _ in AssistantAnswer("", [.init(.add, title: "取包裹", start: at(4, 10.5), allDay: false)]) })
    check(c[0].state == .done && c[0].note?.contains("项目进度汇报") == true && on("取包裹")[0].end == at(4, 11.5), "mentions what is on at the same time", c)
    a.undo(card()); check(on("取包裹").isEmpty && card().state == .undone, "undo takes it out again", card())
    c = await say("昨天", { _ in AssistantAnswer("", [.init(.add, title: "旧的事", start: at(-3, 9), allDay: false)]) })
    check(c[0].state == .asking && on("旧的事").isEmpty, "asks before adding something in the past", c)
    a.confirm(card()); check(on("旧的事").count == 1 && card().state == .done, "and adds it when told to", card())
    c = await say("三天的会", { _ in AssistantAnswer("", [.init(.add, title: "年会", start: at(40, 0), end: at(42, 0), allDay: true), .init(.add, title: "很久以后", start: at(700, 9), allDay: false)]) })
    check(c.allSatisfy { $0.state == .done } && on("年会").map { [$0.start, $0.end] } == [[day(40), day(42)]] && on("很久以后").count == 1, "several days, and far ahead", c)

    // 改
    check(jobs.last!.schedule.first { $0.title == "体检报告" }?.fresh == true && jobs.last!.schedule.first { $0.title == "组会" }?.fresh == false && jobs.last!.schedule.contains { $0.title == "春节" && $0.locked }, "the assistant knows what was just added and what is read-only")
    check(jobs.last!.turns.contains { !$0.mine && $0.text.contains("已加入日历") && $0.text.contains("体检报告") } && jobs.last!.turns.contains { $0.text.contains("用户撤销了") && $0.text.contains("取包裹") }, "and what happened so far", jobs.last!.turns)
    c = await say("体检改到四点", { j in AssistantAnswer("", [.init(.change, event: id(j, "体检报告"), start: at(2, 16))]) })
    check(c[0].state == .asking && on("体检报告")[0].start == at(2, 15), "a change waits for a click", c)
    a.confirm(card()); check(on("体检报告").map { [$0.start, $0.end] } == [[at(2, 16), at(2, 17)]] && on("体检报告")[0].location == "示例医院", "moves it and keeps its length and place", on("体检报告"))
    a.undo(card()); check(on("体检报告").map { [$0.start, $0.end] } == [[at(2, 15), at(2, 16)]] && card().state == .undone, "and back", on("体检报告"))
    c = await say("改成全天", { j in AssistantAnswer("", [.init(.change, event: id(j, "体检报告"), start: day(3), allDay: true)]) }); a.confirm(card())
    check(on("体检报告").map { [$0.start, $0.end] } == [[day(3), day(3)]] && on("体检报告")[0].allDay, "to a whole day", on("体检报告"))
    c = await say("改回几点", { j in AssistantAnswer("", [.init(.change, event: id(j, "体检报告"), start: at(3, 9), allDay: false)]) }); a.confirm(card())
    check(on("体检报告").map { [$0.start, $0.end] } == [[at(3, 9), at(3, 10)]], "and to an hour", on("体检报告"))
    c = await say("改春节", { j in AssistantAnswer("", [.init(.change, event: id(j, "春节"), title: "过年")]) }); check(c[0].state == .skipped && c[0].note?.contains("只读") == true && !on("春节").isEmpty, "read-only events stay", c)
    c = await say("没有要改的", { j in AssistantAnswer("", [.init(.change, event: id(j, "组会"), title: "组会")]) }); check(c.isEmpty && a.lines.last!.text.contains("已经是这样"), "says so when nothing changes", a.lines.last!.text)
    c = await say("改它", { j in AssistantAnswer("", [.init(.change, event: id(j, "晚饭"), start: at(0, 20))]) }); a.skip(card()); check(card().state == .skipped && on("晚饭")[0].start == at(0, 19), "no means no", card())
    c = await say("改它", { j in AssistantAnswer("", [.init(.change, event: id(j, "晚饭"), start: at(0, 20))]) }); _ = cal.delete(on("晚饭")[0]); a.confirm(card()); check(card().state == .asking && card().failed != nil && on("晚饭").isEmpty, "an event deleted meanwhile is not brought back", card())

    // 公共假期：先当作日程加过的，改那一条，不再加一条。改好以后每天都标着，没有色块
    func off(_ t: String, _ z: Int) -> AssistantAnswer.Action { .init(.add, title: t, start: day(50), end: day(z), allDay: true) }
    let days = (50...53).map(day)
    c = await say("元旦放假", { _ in AssistantAnswer("", [off("元旦放假", 53), off("出差", 53)]) }); check(c.map(\.state) == [.done, .done] && cal.tiles(days).bars.count == 2, "days off are an event when nobody says where", c)
    c = await say("作为公共假期添加", { j in AssistantAnswer("", [off("日本假期：元旦", 53), .init(.delete, event: id(j, "元旦放假"))]) })
    check(c.map(\.kind) == [.change] && c[0].state == .asking && c[0].old?.title == "元旦放假" && on("日本假期：元旦").isEmpty, "the event becomes the holiday, and no second one is added", c)
    a.confirm(card()); var t = cal.tiles(days); check(on("元旦放假").isEmpty && on("日本假期：元旦").map { [$0.start, $0.end] } == [[day(50), day(53)]] && t.marks.allSatisfy { $0.names == ["元旦"] && $0.place == "日本假期" } && t.bars.map(\.e.title) == ["出差"], "every day of it is marked, without a block", t)
    a.undo(card()); check(on("元旦放假").count == 1 && on("日本假期：元旦").isEmpty, "undo makes it an event again", on("元旦放假"))
    c = await say("改成公共假期", { j in AssistantAnswer("", [.init(.change, event: id(j, "元旦放假"), title: "日本假期：元旦")]) }); a.confirm(card())
    c = await say("再说一遍", { j in AssistantAnswer("请确认修改。", [.init(.change, event: id(j, "日本假期：元旦"), title: "日本元旦放假")]) }); check(c.isEmpty && a.lines.last!.text == "“元旦”已经标成公共假期了。", "says so when it already is one", a.lines.last!.text)
    c = await say("再加一次", { _ in AssistantAnswer("", [off("日本元旦放假", 53)]) }); check(c.map(\.state) == [.had] && on("日本元旦放假").isEmpty, "a holiday is there only once", c)
    c = await say("多放一天", { _ in AssistantAnswer("", [off("日本假期：元旦", 54)]) }); check(c.map(\.kind) == [.change] && c[0].new?.end == day(54), "a longer holiday changes the one that is there", c)
    c = await say("改回日程", { j in AssistantAnswer("", [.init(.change, event: id(j, "日本假期：元旦"), title: "元旦放假（日本）")]) }); a.confirm(card()); t = cal.tiles(days); check(t.bars.count == 2 && t.marks.allSatisfy { !$0.isOff }, "and back to an event with a block", t)
    // 自己在日历里写的“日本元旦放假”也一样
    var mine = on("元旦放假（日本）")[0]; mine.title = "日本元旦放假"; cal.save(mine); t = cal.tiles(days); check(t.marks.allSatisfy { $0.names == ["元旦"] } && t.bars.map(\.e.title) == ["出差"], "a title that names the country and the holiday is enough", t)
    for x in on("日本元旦放假") + on("出差") { _ = cal.delete(x) }

    // 删
    c = await say("删掉两条", { j in AssistantAnswer("要删哪些？", [.init(.delete, event: id(j, "读书会")), .init(.delete, event: id(j, "期末考试"))]) })
    check(c.count == 2 && !on("读书会").isEmpty && a.lines.last!.text == "要删哪些？", "deleting asks first", c); let exam = on("期末考试")[0]
    a.confirm(c[1]); check(on("期末考试").isEmpty && !on("读书会").isEmpty && a.lines.last!.cards.map(\.state) == [.asking, .done], "deletes only the one that was clicked", a.lines.last!.cards)
    a.undo(a.lines.last!.cards[1]); check(on("期末考试").map(\.start) == [exam.start], "and puts it back", on("期末考试"))

    // 查
    c = await say("明天有什么", { j in AssistantAnswer("有两个：", show: [id(j, "客户视频会议"), 9999]) }); check(a.lines.last!.events.map(\.title) == ["客户视频会议"], "lists events and ignores numbers that do not exist", a.lines.last!.events)
    c = await say("空的", { _ in AssistantAnswer() }); check(!a.lines.last!.text.isEmpty, "never answers with nothing")

    // 出错、再试、停下
    next = { throw AppError("没有连上") }; a.draft = "你好"; a.send(); await pump(0.15); let n = a.lines.count
    check(a.lines.last?.who == .trouble && a.lines.last?.text == "没有连上" && a.canRetry && !a.busy, "shows what went wrong", a.lines.last as Any)
    next = { AssistantAnswer("在") }; a.again(); await pump(0.15); check(a.lines.count == n && a.lines.last?.text == "在" && jobs.last?.text == "你好" && !a.canRetry, "tries the same sentence again", a.lines.last as Any)
    a.run = { _ in try await Task.sleep(nanoseconds: 5_000_000_000); return AssistantAnswer("太晚了") }; a.draft = "慢"; a.send(); await pump(0.1); a.stop(); await pump(0.2)
    check(!a.busy && a.lines.last?.who == .trouble && !a.lines.contains { $0.text == "太晚了" }, "can be stopped", a.lines.last as Any); a.run = { j in jobs.append(j); return try next() }

    // 图片：从剪贴板来。带着文字的当文字
    let b = NSPasteboard.withUniqueName(), pic = Pictures.example()
    b.clearContents(); b.setData(pic, forType: .png); check(Assistant.pictures(on: b).count == 1, "a screenshot on the clipboard")
    b.clearContents(); b.setData(pic, forType: .png); b.setString("一段文字", forType: .string); check(Assistant.pictures(on: b).isEmpty, "text with a picture of itself stays text")
    b.clearContents(); b.setData(pic, forType: .png); b.setString("https://example.com/a.png", forType: .string); check(Assistant.pictures(on: b).count == 1, "a picture copied from a web page")
    let f = FileManager.default.temporaryDirectory.appendingPathComponent("chat-\(getpid()).png"), g = f.deletingPathExtension().appendingPathExtension("txt"); try? pic.write(to: f); try? Data("x".utf8).write(to: g)
    b.clearContents(); b.writeObjects([f as NSURL, g as NSURL]); check(Assistant.pictures(on: b).count == 1, "picture files copied in Finder"); b.releaseGlobally()
    a.attach([pic, pic, pic]); a.attach([pic, pic]); await pump(0.6); check(a.pictures.count == Assistant.most, "at most four", a.pictures.count)
    a.drop(a.pictures[0]); next = { AssistantAnswer("看到了") }; a.send(); await pump(0.2)
    check(jobs.last?.pictures.count == 3 && jobs.last?.text == "" && a.pictures.isEmpty && a.lines[a.lines.count - 2].pictures.count == 3, "sends the pictures without words", jobs.last?.pictures.count as Any)
    a.attach([pic]); a.draft = "看这个"; a.send(); await pump(0.5); check(jobs.last?.text == "看这个" && jobs.last?.pictures.count == 1 && a.lines.last?.text == "看到了", "return right after pasting waits for the picture", (jobs.last?.text as Any, a.lines.last as Any))
    try? FileManager.default.removeItem(at: f); try? FileManager.default.removeItem(at: g)

    // 联网的模型：只给两个月，加上提到的；看不了图片的记下来
    check(jobs.last!.schedule.contains { $0.title == "年度总结会" }, "on this Mac it sees the whole year")
    a.config.provider = "deepseek"; a.config.model = "x"; check(!a.ready, "not ready without a key"); try? a.setKey(" k ", a.config.source); check(a.ready && a.hasKey(a.config.source) && a.name == "x", "ready with a key", a.name)
    next = { var r = AssistantAnswer("好"); r.blind = true; return r }
    a.draft = "证书考试是哪天"; a.send(); await pump(0.2); let sent = Set(jobs.last!.schedule.map(\.title))
    check(sent.contains("组会") && sent.contains("证书考试") && !sent.contains("年度总结会") && !sent.contains("中期评审") && jobs.last!.schedule.allSatisfy { $0.start < day(61) || $0.title == "证书考试" }, "online it sees two months and what was asked about", sent)
    check(a.config.blind == ["deepseek/x"], "remembers a model that cannot see", a.config.blind)
    try? a.setKey("", a.config.source); check(!a.ready, "the key can be removed"); a.clear(); check(a.lines.isEmpty && !a.busy, "clear")

    // 查邮件：明说了要查，就直接去找；找到的先问要不要加
    func letter(_ i: Int, _ s: String) -> FoundMail { FoundMail(id: i, key: "demo|\(i)", box: "Gmail", subject: s, from: "示例大学 <a@example.edu>", date: day(-1).addingTimeInterval(36000), text: "各位同学：\n\n请准时参加。") }
    func found(_ j: AssistantJob) -> AssistantAnswer {
        var x = AssistantAnswer.Action(.offer, title: "参加示例公司的面试", start: at(6, 10), end: at(6, 11), allDay: false, place: "线上"), y = AssistantAnswer.Action(.offer, title: "参加第二轮面试", start: at(9, 10), allDay: false); x.mail = 1; y.mail = 2
        var r = AssistantAnswer("面试有两场。", [x, y]); r.mails = [letter(1, "面试安排"), letter(2, "第二轮面试安排")]; return r
    }
    a.config.provider = "local"; jobs = []; check(a.boxes == ["Gmail", "163", "QQ"] && a.whereTo.contains("不离开"), "knows which mailboxes there are", a.boxes)
    c = await say("查一下邮件里面试的时间", found)
    check(jobs.count == 1 && jobs[0].look?.words.first == "面试" && jobs[0].accounts.count == 3 && jobs[0].boxes == a.boxes, "asked for the mail: goes there at once", jobs.map(\.look))
    check(c.map(\.state) == [.asking, .asking] && on("参加示例公司的面试").isEmpty && a.lines.last!.mails.count == 2, "what it found is offered, not added", c)
    a.confirm(c[0]); let had = on("参加示例公司的面试")
    check(had.count == 1 && had[0].notes.contains("来源：面试安排") && had[0].location == "线上" && m.source(of: had[0])?.mail?.text.contains("准时参加") == true, "added with the mail it came from", had)
    a.undo(a.lines.last!.cards[0]); check(on("参加示例公司的面试").isEmpty && m.state.candidates.first { $0.sourceKey == "demo|1" }?.status == .dismissed, "taken out again, and the scan leaves it alone")
    next = { AssistantAnswer("好") }; a.draft = "第二场在哪"; a.send(); await pump(0.15); check(jobs.last!.turns.contains { $0.text.contains("根据这些邮件") && $0.text.contains("面试安排") } && jobs.last!.look == nil, "the next question knows which mails were read", jobs.last!.turns)
    // 联网的模型：先问它要找什么。邮箱只在这时候交给负责查找的进程
    a.clear(); a.config.provider = "codex"; jobs = []; var seen: [String?] = []
    a.run = { j in
        jobs.append(j); seen.append(a.doing); try await Task.sleep(nanoseconds: 60_000_000)
        if j.look == nil { var r = AssistantAnswer(); r.look = MailQuery(["seminar", "ゼミ"]); return r }; return found(j)
    }
    a.draft = "seminar 是几点"; a.send(); await pump(0.5)
    check(jobs.count == 2 && jobs[0].accounts.isEmpty && jobs[0].secrets.isEmpty && jobs[0].boxes.count == 3 && jobs[1].look?.words == ["seminar", "ゼミ"] && jobs[1].accounts.count == 3 && seen[1] == "正在翻邮件…" && a.doing == nil, "the model asks for the mail first", (jobs.count, seen))
    check(a.whereTo.contains("问到邮件时"), "says that found mails are sent", a.whereTo)
    // 设置里关掉了
    a.clear(); a.config.mail = false; jobs = []; a.run = { j in jobs.append(j); var r = AssistantAnswer("看不了邮件"); r.look = MailQuery(["x"]); return r }; a.draft = "查一下邮件里面试的时间"; a.send(); await pump(0.2)
    check(jobs.count == 1 && jobs[0].look == nil && jobs[0].boxes.isEmpty && jobs[0].mailOff && jobs[0].accounts.isEmpty && !a.whereTo.contains("邮件"), "never when it is switched off", jobs.count)
    a.clear(); a.config.mail = nil; a.config.provider = "local"; a.run = { j in jobs.append(j); return try next() }

    // 界面：点按钮
    let u = AppModel(demo: true), w = TestWindow(contentRect: NSRect(x: -6000, y: -6000, width: ChatPanel.width, height: ChatPanel.height), styleMask: .borderless, backing: .buffered, defer: false)
    var opened: [CalEvent] = [], folded = 0, settings = 0
    u.chat.run = { j in j.text == "加" ? AssistantAnswer("", [.init(.add, title: "看展", start: at(5, 14), allDay: false)]) : AssistantAnswer("", [.init(.delete, event: j.schedule.first { $0.title == "看展" }!.id)], show: []) }
    w.contentView = NSHostingView(rootView: ChatPanel(chat: u.chat, cal: u.calendar, openSettings: { settings += 1 }, openEvent: { opened.append($0) }, fold: { folded += 1 }).environmentObject(u).frame(width: ChatPanel.width, height: ChatPanel.height)); w.orderBack(nil); await pump(0.6)
    var ok = await tapped(w, "明天下午三点开组会"); check(ok && u.chat.draft == "明天下午三点开组会", "an example fills the box", u.chat.draft)
    u.chat.draft = "加"; await pump(0.2); ok = await tapped(w, "发送（回车）"); check(ok && u.calendar.events.contains { $0.title == "看展" }, "the arrow sends it", u.chat.lines)
    ok = await tapped(w, "修改"); check(ok && opened.map(\.title) == ["看展"], "edit opens the event", opened)
    ok = await tapped(w, "撤销"); check(ok && !u.calendar.events.contains { $0.title == "看展" }, "undo on the card", u.chat.lines)
    u.chat.draft = "加"; u.chat.send(); await pump(0.3); u.chat.draft = "删"; u.chat.send(); await pump(0.4); ok = await tapped(w, "确认删除"); check(ok && !u.calendar.events.contains { $0.title == "看展" }, "delete after confirming", u.chat.lines.last as Any)
    // 邮件里找到的几件事：看原文、一次全部加入
    let plain = u.chat.run; u.chat.run = { j in found(j) }; u.chat.draft = "查一下邮件里面试的时间"; u.chat.send(); await pump(0.5)
    ok = await tapped(w, "看原文"); func letterOpen() -> NSWindow? { NSApp.windows.first { $0.isVisible && $0.className.contains("Popover") } }
    check(ok && letterOpen().map { $0.frame.width >= 420 } == true, "a click shows the mail itself", letterOpen()?.frame as Any); letterOpen()?.close(); await pump(0.4)
    ok = await tapped(w, "全部加入日历（2）"); check(ok && ["参加示例公司的面试", "参加第二轮面试"].allSatisfy { t in u.calendar.events.contains { $0.title == t } } && spotted(w, "全部加入日历（2）") == nil, "adds all of them with one click", u.chat.lines.last as Any); u.chat.run = plain
    // 换模型：本机、装好的订阅工具、填过 key 的。对话中途换，要写清楚话会发给谁
    u.chat.findTools(); let plans = Plan.all.map(\.id); check(u.chat.tools == Plan.all && u.chat.choices.map(\.id) == ["local"] + plans + ["claude"], "offers this Mac, the subscriptions and what has a key", u.chat.choices.map(\.name))
    try? u.chat.setKey("k", AIProvider.all.first { $0.id == "openai" }!); check(u.chat.choices.map(\.id) == ["local"] + plans + ["claude", "openai"], "and a new key", u.chat.choices.map(\.name))
    let kept = u.chat.lines.count; u.chat.use("claude"); check(u.chat.ready && u.chat.lines.count == kept + 1 && u.chat.lines.last?.who == .note && u.chat.lines.last!.text.contains("会发给 Claude"), "says where the words go", u.chat.lines.last as Any)
    for p in Plan.all { u.chat.use(p.id); check(u.chat.name == p.account + " 订阅" && u.chat.ready && u.chat.lines.count == kept + 1 && u.chat.lines.last!.text.contains("会发给 " + p.company), "only the last change is noted: \(p.account)", u.chat.lines.last as Any) }
    var asked: AssistantJob?; let before = u.chat.run; u.chat.run = { j in asked = j; return AssistantAnswer("好") }; u.chat.draft = "在吗"; u.chat.send(); await pump(0.3)
    check(asked?.config.provider == "codex" && asked?.key == nil && asked?.turns.contains { $0.text.contains("已换成") } == false, "the note is not part of the talk", asked?.turns as Any); u.chat.run = before
    u.chat.use("local"); check(u.chat.whereTo.contains("不离开这台电脑"), "back on this Mac", u.chat.whereTo)
    ok = await tapped(w, "收起（Esc）"); check(ok && folded == 1, "fold")
    ok = await tapped(w, "清空对话。已经加进日历的不受影响"); check(ok && u.chat.lines.isEmpty, "clear with a click", u.chat.lines.count)
    // 输入框跟着字数变高；收起再打开，写了一半的话也看得全
    func field() -> PasteText? { func find(_ v: NSView) -> PasteText? { v as? PasteText ?? v.subviews.lazy.compactMap(find).first }; return w.contentView.flatMap(find) }
    func box() -> CGFloat { field()?.enclosingScrollView?.frame.height ?? 0 }
    let long = "第二张是下个月的，时间按日本的算，名字写短一点就行，地点也记上"
    let one = box(); u.chat.draft = long; await pump(0.4); let two = box(); u.chat.draft = String(repeating: long, count: 9); await pump(0.4); let full = box()
    check(one == InputBox.line && two > one + 12 && two < one * 2 + 8 && full == InputBox.most, "the box grows with the text, up to a limit", (one, two, full))
    u.chat.draft = long; await pump(0.4); w.contentView = NSHostingView(rootView: ChatPanel(chat: u.chat, cal: u.calendar, openSettings: {}, openEvent: { _ in }, fold: {}).environmentObject(u).frame(width: ChatPanel.width, height: ChatPanel.height)); await pump(0.5)
    check(box() == two, "a half-written sentence is fully visible when opened again", (box(), two)); u.chat.draft = ""; await pump(0.3)
    // 用输入法拼字：字还没定下来，提示就要让开；拼的删光了，提示回来
    let hint = "说一句话，或者粘贴截图", none = NSRange(location: NSNotFound, length: 0); func spell(_ s: String) async { field()?.setMarkedText(s, selectedRange: NSRange(location: s.utf16.count, length: 0), replacementRange: none); await pump(0.25) }
    let empty = written(w, hint); await spell("xaaaa"); let during = written(w, hint), given = u.chat.draft
    check(empty && !during && given.isEmpty && field()?.hasMarkedText() == true, "the hint makes room while a word is being spelled", (empty, during, given))
    await spell(""); check(written(w, hint), "and comes back when the letters are deleted")
    await spell("xian'a"); field()?.insertText("先啊", replacementRange: none); await pump(0.25); check(u.chat.draft == "先啊" && field()?.hasMarkedText() == false && !written(w, hint), "the chosen word is what counts", u.chat.draft)
    u.chat.draft = ""; await pump(0.25); await spell(long + long); check(box() > one + 12, "the box grows while spelling too", box()); await spell("")
    w.orderOut(nil)
}

/// 外观：主题色上的字看得清、透明度只管桌面、改了马上生效
@MainActor private func skinTest() async {
    func light(_ c: NSColor) -> Double {
        let c = c.usingColorSpace(.sRGB)!; func f(_ v: CGFloat) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * f(c.redComponent) + 0.7152 * f(c.greenComponent) + 0.0722 * f(c.blueComponent)
    }
    func contrast(_ a: NSColor, _ b: NSColor) -> Double { let x = light(a), y = light(b); return (max(x, y) + 0.05) / (min(x, y) + 0.05) }
    // 透明以后：按壁纸透上来的颜色算，正文、灰字和色块上的字都要看得清。卡片的深浅和壁纸一致（选“自动”就是这样）
    for n in [NSAppearance.Name.aqua, .darkAqua] { let a = NSAppearance(named: n)!; a.performAsCurrentDrawingAppearance { for x in Theme.allCases { for clear in [0.3, 0.5, 0.655, Skin.most] {
        Ink.theme = x; let dark = n == .darkAqua, s = Skin(theme: x, tint: .of("purple"), clear: clear, tile: Skin.follow(clear), night: dark), name = "(\(x.name), \(dark ? "night" : "day"), \(clear))"
        func under(_ c: NSColor, _ f: Double, _ b: Skin.RGB) -> Skin.RGB { Skin.mix(b, Skin.rgb(c, a), f) }
        let walls = (dark ? [0.05, 0.2, 0.32] : [0.7, 0.85, 0.96]).map { Skin.RGB(repeating: $0) }, cards = walls.map { under(x.palette.window, s.solid, $0) }
        let words = cards.map { b in [s.nsText, s.nsSoft, s.nsFaint].map { Skin.contrast(Skin.rgb($0, a), b) } }
        check(words.allSatisfy { $0[0] >= 5.5 && $0[1] >= 4 && $0[2] >= 3 }, "words on a clear card \(name)", words)
        let alarm = cards.map { b in [s.warn.ns, s.red.ns].map { Skin.contrast(Skin.rgb($0, a), b) } }; check(alarm.allSatisfy { $0.min()! >= 3.2 }, "orange and red words on a clear card \(name)", alarm)
        for t in ["坐飞机去巴黎", "截止：提交报告", "上课：统计学", "作品发表会", "组会", "晚饭", "看牙医", "逛家具店"] { for today in [false, true] {
            let l = Look(t, .orange), got = cards.map { b in Skin.contrast(Skin.rgb(s.ink(l, today: today).ns, a), under(l.fill, s.alpha(today: today), today ? under(s.tint.nsFill, s.today, b) : under(NSColor(x.palette.tile), s.solid, b))) }
            check(got.min()! >= 3.2, "\(t) on a clear tile\(today ? " today" : "") \(name)", got)
        } }
        let day = cards.map { Skin.contrast(Skin.rgb(s.onToday.ns, a), under(s.tint.nsFill, s.today, $0)) }; check(day.min()! >= 3.2, "today \(name)", day)
    } }; Ink.theme = .plain } }
    let same = Skin(clear: 0.5, tile: 0.4), look = Look("组会", .orange); check(same.nsSoft === Skin(clear: 0.5, tile: 0.4).nsSoft && same.ink(look).ns === same.ink(Look("组会", .orange)).ns, "the same colour is the same object, nothing is redrawn for no reason")
    check(Skin().ink(look).ns == look.ink && Skin().nsSoft === Ink.nsSoft && Skin().alpha() == 1 && Skin().nsHalo == nil, "solid cards look as before")
    for n in [NSAppearance.Name.aqua, .darkAqua] { let a = NSAppearance(named: n)!; check(Skin.rgb(Skin().warn.ns, a) == Skin.rgb(NSColor(Ink.warn), a) && Skin.rgb(Skin().red.ns, a) == Skin.rgb(Ink.nsRed, a), "orange and red are unchanged on solid cards") }
    for n in [NSAppearance.Name.aqua, .darkAqua] { NSAppearance(named: n)!.performAsCurrentDrawingAppearance {
        for x in Theme.allCases {
            Ink.theme = x; let name = "(\(x.name), \(n == .aqua ? "light" : "dark"))", p = x.palette
            for t in Tint.all { check(contrast(t.nsFill, t.nsOn) >= 4.5 && contrast(t.nsFill, Ink.window) >= 2.8, "\(t.name) is readable \(name)", (contrast(t.nsFill, t.nsOn), contrast(t.nsFill, Ink.window))) }
            let on = [p.window, NSColor(p.tile), NSColor(p.weekend)].map { (contrast(p.nsText, $0), contrast(p.nsSoft, $0), contrast(p.nsFaint, $0)) }
            check(on.allSatisfy { $0.0 >= 10 && $0.1 >= 4.5 && $0.2 >= 2.7 }, "text is readable \(name)", on)
            for t in ["坐飞机去巴黎", "截止：提交报告", "上课：统计学", "作品发表会", "组会", "晚饭", "看牙医", "逛家具店"] { let l = Look(t, .orange); check(contrast(l.fill, l.ink) >= 4.5, "\(t) \(name)", contrast(l.fill, l.ink)) }
            // 分不出类的用日历自己的颜色：系统给的每一种，还有很浅很深的
            let own: [Color] = [.red, .orange, .yellow, .green, .mint, .teal, .cyan, .blue, .indigo, .purple, .pink, .brown, .gray, .white, .black]
            let poor = own.compactMap { c in let l = Look("逛家具店", c), v = contrast(l.fill, l.ink); return v < 4.5 ? "\(c) \(v)" : nil }
            check(poor.isEmpty, "every calendar colour \(name)", poor)
        }
        // 圣诞外观的绿色顶带上的字。从上到下是两种绿，中间过渡
        let s = Skin(theme: .xmas).onField, band = [Festive.field.0, Festive.field.1].map { c in [s.nsText, s.nsSoft, s.nsFaint].map { contrast($0, c) } }
        check(band.allSatisfy { $0[0] >= 6 && $0[1] >= 4.5 && $0[2] >= 4 }, "words on the green band \(n == .aqua ? "light" : "dark")", band)
        Ink.theme = .plain
    } }
    check(Skin().isPlain && Skin(clear: 0.5).solid == 0.5 && Skin(clear: 3).solid > 0.15 && !Skin(glass: true).isPlain && Tint.of("nothing") == .ink, "limits")
    // 桌面跟着设置变，弹出的窗口不透明
    let d = UserDefaults.standard; var desk: Skin?, popup: Skin?
    struct Probe: View { @Environment(\.skin) var skin; let got: (Skin) -> Void; var body: some View { got(skin); return Color.clear } }
    let w = NSWindow(contentRect: NSRect(x: -6000, y: -6000, width: 60, height: 60), styleMask: .borderless, backing: .buffered, defer: false)
    w.contentView = NSHostingView(rootView: VStack { Skinned(desk: true) { Probe { desk = $0 } }; Skinned { Probe { popup = $0 } } }); w.orderBack(nil); await pump(0.3)
    check(desk == Skin() && popup == Skin(), "the default looks as before", desk as Any)
    d.set("rose", forKey: "skinTint"); d.set(0.4, forKey: "skinClear"); d.set(true, forKey: "skinGlass"); await pump(0.3)
    check(desk == Skin(tint: .of("rose"), clear: 0.4, glass: true, tile: Skin.follow(0.4)) && popup == Skin(tint: .of("rose")), "changes show right away, windows stay solid", (desk as Any, popup as Any))
    d.set(0.1, forKey: "skinTile"); await pump(0.2); check(desk?.tile == 0.1 && popup?.tile == 0, "tiles have their own", desk as Any)
    d.set(true, forKey: "deskDark"); await pump(0.2); check(desk?.night == true && popup?.night == nil && Skin.tone == .darkAqua, "a night wallpaper gets dark cards", (desk as Any, Skin.tone as Any))
    d.set("light", forKey: "skinMode"); check(Skin.tone == nil, "unless the user chose"); d.removeObject(forKey: "skinMode"); d.set("plain", forKey: "wpBackground"); check(Skin.tone == nil, "or there is no wallpaper"); d.removeObject(forKey: "wpBackground")
    d.set(0.2, forKey: "skinClear"); check(Skin.tone == nil, "or the cards are nearly solid"); d.set(0.4, forKey: "skinClear"); d.set(false, forKey: "deskDark"); check(Skin.tone == .aqua, "a bright one gets light cards"); d.removeObject(forKey: "deskDark"); d.removeObject(forKey: "skinTile")
    d.set("dark", forKey: "skinMode"); NSApp.applyTone(); check(NSApp.appearance?.name == .darkAqua && NSApp.effectiveAppearance.name == .darkAqua, "always dark", NSApp.appearance as Any)
    d.set("light", forKey: "skinMode"); NSApp.applyTone(); check(NSApp.appearance?.name == .aqua, "always light")
    ["skinTint", "skinClear", "skinGlass", "skinMode"].forEach(d.removeObject); NSApp.applyTone(); await pump(0.2); check(NSApp.appearance == nil && desk == Skin(), "back to the system's")
    d.set("xmas", forKey: "skinTheme"); await pump(0.3); check(Ink.theme == .xmas && desk?.theme == .xmas && popup?.theme == .xmas && desk?.tint.name == "圣诞红", "the Christmas look", (Ink.theme, desk as Any))
    d.set("blue", forKey: "skinTint"); await pump(0.2); check(desk?.tint.name == "圣诞红", "keeps its own colour", desk as Any); d.set("plain", forKey: "skinTheme"); await pump(0.3); check(desk?.tint.name == "海蓝", "and so does the plain one", desk as Any)
    Skin.reset(); await pump(0.3); check(Ink.theme == .plain && desk == Skin() && desk?.tint.name == "墨黑" && Skin.untouched, "and back", (Ink.theme, desk as Any))
    w.orderOut(nil)

    // 设置窗口：三页都放得下，点颜色就换
    let m = AppModel(demo: true), v = TestWindow(contentRect: NSRect(x: -6000, y: -6000, width: 560, height: 700), styleMask: .borderless, backing: .buffered, defer: false)
    v.setContentSize(NSSize(width: 560, height: 900)); v.contentView = NSHostingView(rootView: Skinned { SettingsView(chat: m.chat, height: 900).environmentObject(m) }); v.orderBack(nil); await pump(0.6)
    var ok = await tapped(v, "海蓝"); check(ok && d.string(forKey: "skinTint") == "blue", "a colour is one click", d.string(forKey: "skinTint") as Any)
    ok = await tapped(v, "圣诞"); check(ok && Ink.theme == .xmas, "so is the Christmas look", Ink.theme)
    ok = await tapped(v, "恢复默认外观"); check(ok && d.string(forKey: "skinTint") == nil && Ink.theme == .plain, "and one click back", d.string(forKey: "skinTint") as Any)
    ok = await tapped(v, "AI 助手"); check(ok && d.string(forKey: "settingsPage") == SettingsView.Page.chat.rawValue, "the assistant's page", d.string(forKey: "settingsPage") as Any)
    m.chat.config.provider = "openai"; m.chat.run = { _ in throw AppError("API key 不对") }; try? m.chat.setKey("k", m.chat.config.source); m.chat.config.model = "m"; await pump(0.4); ok = await tapped(v, "试一下"); check(ok, "can be tried out")
    Skin.reset(); d.removeObject(forKey: "settingsPage"); v.orderOut(nil)

    // 桌面上的“外观”：改了马上生效，小卡片留在那里
    let del = AppDelegate(demo: true); del.quiet = true; del.watch(); del.startWallpaper(shift: -6000); await pump(0.6)
    func shade(_ w: NSWindow) -> NSColor? { // 卡片左边缘里面一点的底色
        guard let h = w.contentView, let r = h.bitmapImageRepForCachingDisplay(in: h.bounds) else { return nil }
        h.cacheDisplay(in: h.bounds, to: r); return r.colorAt(x: Int((WallLayout.margin + 8) * CGFloat(r.pixelsWide) / h.bounds.width), y: r.pixelsHigh / 2)?.usingColorSpace(.sRGB)
    }
    let side = del.wallpaper.walls[0].side, white = shade(side)
    del.handle(.look, at: NSRect(x: 900, y: 500, width: 80, height: 0)); await pump(0.5); let c = del.card
    check(c?.isVisible == true && c?.frame.width == 330 + 2 * WallLayout.margin, "the look opens beside the calendar", c?.frame as Any)
    if let c { ok = await tapped(c, "圣诞") }; await pump(0.3); let cream = shade(side)
    check(ok && Ink.theme == .xmas && c?.isVisible == true && white != nil && cream != nil && white!.blueComponent - cream!.blueComponent > 0.02, "the desktop changes while the card stays open", (white as Any, cream as Any))
    if let c { ok = await tapped(c, "深色") }; check(ok && d.string(forKey: "skinMode") == "dark", "dark"); if let c { ok = await tapped(c, "恢复默认") }; check(ok && Skin.untouched && Ink.theme == .plain, "back to the start", Ink.theme)
    // 壁纸的深浅：看菜单栏就知道。桌面看不见时（全屏）不算
    del.wallpaper.bar = { NSAppearance(named: .vibrantDark) }; d.set(0.5, forKey: "skinClear"); del.wallpaper.seen(false); del.wallpaper.sense(); await pump(1.3); check(d.object(forKey: "deskDark") == nil, "nothing is decided while the desktop is hidden")
    del.wallpaper.seen(true); await pump(1.5); let wall = del.wallpaper.walls[0]
    check(d.bool(forKey: "deskDark") && wall.side.appearance?.name == .darkAqua && wall.board.appearance?.name == .darkAqua && NSApp.appearance == nil, "the cards follow a night wallpaper", (d.object(forKey: "deskDark") as Any, wall.side.appearance as Any))
    del.wallpaper.bar = { NSAppearance(named: .vibrantLight) }; del.wallpaper.sense(); await pump(1.3); check(wall.side.appearance?.name == .aqua, "and a bright one", wall.side.appearance as Any)
    d.removeObject(forKey: "skinClear"); d.removeObject(forKey: "deskDark"); await pump(0.2); check(wall.side.appearance == nil && Skin.untouched, "solid cards follow the system", wall.side.appearance as Any)
    if let c { ok = await tapped(c, "更多设置…") }; await pump(0.3); check(ok && del.card == nil && del.settingsWindow?.isVisible == true && d.string(forKey: "settingsPage") == SettingsView.Page.look.rawValue, "the rest is in the settings")
    del.closeWindows(); del.wallpaper.walls.flatMap(\.windows).forEach { $0.orderOut(nil) }; Skin.reset(); d.removeObject(forKey: "settingsPage"); NSApp.applyTone()
}
#endif
