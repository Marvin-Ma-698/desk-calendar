#if DEBUG
import AppKit
import Core
import SwiftUI

/// 桌面上的全部卡片
@MainActor private func cards(_ m: AppModel, _ scale: Double, year: Bool = false) -> some View {
    GeometryReader { g in
        let l = WallLayout(g.size, scale: scale, showBoard: m.calendar.access == .granted, showAI: true)
        ZStack(alignment: .topLeading) {
            SideColumn(cal: m.calendar, clock: Clock(), scale: scale) { _ in }.frame(height: l.side.height).offset(x: l.side.minX, y: l.side.minY)
            if let b = l.right { RightColumn(clock: Clock(), layout: l, year: year) { _ in }.environmentObject(m).frame(width: b.width, height: b.height).offset(x: b.minX, y: b.minY) }
        }
    }
}

/// --peek 透明度 毛玻璃(0/1) 深色(0/1) 秒：--snapshot 画不出透明和毛玻璃，所以把示例卡片放进真实窗口。它紧贴壁纸，在桌面图标和正在用的卡片下面，不接鼠标
@MainActor func peek(_ a: [String]) async {
    let m = AppModel(demo: true), n = a.compactMap(Double.init), f = NSScreen.main!.frame, w = NSWindow(contentRect: f, styleMask: .borderless, backing: .buffered, defer: false)
    guard n.count == 4 else { return }
    w.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1); w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]; w.ignoresMouseEvents = true
    w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false; w.isReleasedWhenClosed = false; w.appearance = NSAppearance(named: n[2] == 1 ? .darkAqua : .aqua)
    w.contentView = NSHostingView(rootView: cards(m, 1).environment(\.skin, Skin(tint: .of("ink"), clear: n[0], glass: n[1] == 1)).environmentObject(m).frame(width: f.width, height: f.height)); w.orderBack(nil)
    try? await Task.sleep(nanoseconds: UInt64(n[3] * 1e9))
}

/// 界面上写着的、读屏会念的每一句
@MainActor private func texts(_ v: NSView) -> [String] {
    var out: [String] = [], seen = 0
    func get(_ e: NSObject, _ k: String) -> Any? { e.responds(to: NSSelectorFromString(k)) ? e.value(forKey: k) : nil }
    func look(_ e: NSObject) {
        seen += 1; guard seen < 6000 else { return }
        for k in ["Label", "Value", "Help", "Title", "PlaceholderValue"] { if let t = get(e, "accessibility" + k) as? String { out.append(t) } }
        (get(e, "accessibilityChildren") as? [NSObject] ?? []).forEach(look)
    }
    look(v); return out
}

/// --snapshot 目录 [只画名字里带这几个字的]：用示例数据把各个界面画成图片，不显示窗口，也不读取真实数据。
/// 界面是英文时，返回还留着中文的地方，和两句话之间少了空格的地方；dir 为 nil 就只查不画
@MainActor @discardableResult func snapshot(_ dir: String?, _ only: String?) -> [String] {
    Skin.sketch = true; if let dir { try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true) }
    let m = AppModel(demo: true), english = Language.now == .en, wait = dir == nil ? 0.15 : 0.6; var left: [String] = [], drawn = 0
    // 这几张用的示例内容本来就是中文的
    let own = ["ai-many", "ai-four", "pop-spaces", "xmas-spaces", "pop-memory-ask", "xmas-memory", "inbox-why", "rest-", "tones", "icons", "desk-plan", "xmas-plan", "chat-list", "chat-switched", "chat-busy", "desk-busy", "busy-"]
    if english { NSApp.perform(NSSelectorFromString("accessibilitySetValue:forAttribute:"), with: true as NSNumber, with: "AXEnhancedUserInterface" as NSString) }
    func inspect(_ name: String, _ v: NSView) {
        drawn += 1; guard english, !own.contains(where: name.hasPrefix) else { return }
        left += Set(texts(v).filter { $0.range(of: Said.chinese + "|[a-z)][.;:!?][A-Z]", options: .regularExpression) != nil && $0 != "简体中文" }).sorted().map { name + ": " + $0 }
    }
    func shot<V: View>(_ name: String, _ size: CGSize, dark: Bool = false, _ v: V, on model: AppModel? = nil) {
        if let only, !name.contains(only) { return }
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: false)
        w.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let h = NSHostingView(rootView: v.environmentObject(model ?? m).environment(\.locale, Language.now.locale).frame(width: size.width, height: size.height).background(Ink.card))
        w.contentView = h; h.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(wait)); inspect(name, h); guard let dir else { return }
        let r = h.bitmapImageRepForCachingDisplay(in: h.bounds)!; h.cacheDisplay(in: h.bounds, to: r)
        try! r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
    }
    /// 大窗口，连同标题栏和左上角的三个按钮
    func framed(_ name: String, dark: Bool, _ m: AppModel, _ mode: ViewMode) {
        if let only, !name.contains(only) { return }
        let w = AppDelegate.big(); w.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        w.contentView = NSHostingView(rootView: MainView(cal: m.calendar, mode: mode).environment(\.skin, Skin()).environment(\.locale, Language.now.locale).environmentObject(m)); w.setContentSize(NSSize(width: 1240, height: 832))
        let f = w.contentView!.superview!; f.layoutSubtreeIfNeeded(); RunLoop.main.run(until: Date().addingTimeInterval(wait)); inspect(name, f); guard let dir else { return }
        let r = f.bitmapImageRepForCachingDisplay(in: f.bounds)!; f.cacheDisplay(in: f.bounds, to: r)
        try! r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
    }
    for dark in [false, true] { framed("window" + (dark ? "-dark" : ""), dark: dark, m, dark ? .month : .week) }
    /// 有颜色的背景，代替用户的壁纸，用来看卡片的边缘
    let back = ProcessInfo.processInfo.environment["BACK"].flatMap(NSImage.init(contentsOfFile:)) // BACK=图片：垫一张真的壁纸
    func desk(_ m: AppModel, _ scale: Double = 1) -> some View {
        cards(m, scale).background { if let back { Image(nsImage: back).resizable().scaledToFill() } else { LinearGradient(colors: [Color(red: 0.36, green: 0.55, blue: 0.68), Color(red: 0.86, green: 0.68, blue: 0.55)], startPoint: .topLeading, endPoint: .bottomTrailing) } }
    }
    let samples = Dictionary(uniqueKeysWithValues: Theme.allCases.map { x in Ink.theme = x; return (x, AppModel(demo: true)) }); Ink.theme = .plain
    func busy0(_ x: Theme) -> AppModel { samples[x]! }
    let big = CGSize(width: 1240, height: 800), screen = CGSize(width: 1512, height: 982), today = Date()
    shot("desk", screen, desk(m)); shot("desk-dark", screen, dark: true, desk(m))
    shot("desk-large", screen, desk(m, 1.5)); shot("desk-small-screen", CGSize(width: 1280, height: 800), desk(m)); shot("desk-big-screen", CGSize(width: 2560, height: 1440), desk(m))
    let board = CGSize(width: 912, height: 826)
    shot("board-year", board, BoardCard(cal: m.calendar, clock: Clock(), year: true) { _ in }); shot("board-year-dark", board, dark: true, BoardCard(cal: m.calendar, clock: Clock(), year: true) { _ in })
    shot("board-next", board, BoardCard(cal: m.calendar, clock: Clock(), offset: 1) { _ in })
    shot("week", big, MainView(cal: m.calendar)); shot("week-dark", big, dark: true, MainView(cal: m.calendar))
    shot("day", big, MainView(cal: m.calendar, mode: .day)); shot("month", big, MainView(cal: m.calendar, mode: .month)); shot("year", big, MainView(cal: m.calendar, mode: .year))
    shot("small-year", CGSize(width: 900, height: 560), MainView(cal: m.calendar, mode: .year)); shot("small-week", CGSize(width: 900, height: 560), MainView(cal: m.calendar))
    shot("editor", CGSize(width: 440, height: 560), EditorView(cal: m.calendar, draft: Draft(event: m.event(from: m.pending[0]), candidate: m.pending[0])))
    for (p, n, h) in [(SettingsView.Page.look, "look", 950), (.sources, "sources", 1330), (.chat, "chat", 560)] as [(SettingsView.Page, String, CGFloat)] {
        shot("settings-" + n, CGSize(width: 560, height: h), SettingsView(chat: m.chat, only: p, height: h)); shot("settings-\(n)-dark", CGSize(width: 560, height: h), dark: true, SettingsView(chat: m.chat, only: p, height: h))
    }
    let cloud = AppModel(demo: true); cloud.chat.config.provider = "deepseek"; cloud.chat.config.model = "example-model"; try? cloud.chat.setKey("k", cloud.chat.config.source)
    shot("settings-chat-cloud", CGSize(width: 560, height: 640), SettingsView(chat: cloud.chat, only: .chat, height: 640), on: cloud)
    for p in Plan.all {
        let x = AppModel(demo: true); x.chat.config.provider = p.id; shot("settings-chat-" + p.id, CGSize(width: 560, height: 640), SettingsView(chat: x.chat, only: .chat, height: 640), on: x)
        shot("settings-chat-out-" + p.id, CGSize(width: 560, height: 200), Form { Section(p.account) { PlanLogin(plan: p, ready: {}, fixed: .out) } }.formStyle(.grouped))
    }
    // 外观：主题色、透明
    for (n, s) in [("blue", Skin(tint: .of("blue"))), ("rose-clear", Skin(tint: .of("rose"), clear: 0.35)), ("green-most", Skin(tint: .of("green"), clear: Skin.most))] {
        shot("skin-" + n, screen, desk(m).environment(\.skin, s)); shot("skin-\(n)-dark", screen, dark: true, desk(m).environment(\.skin, s))
    }
    shot("skin-year", board, BoardCard(cal: m.calendar, clock: Clock(), year: true) { _ in }.environment(\.skin, Skin(tint: .of("purple")))); shot("skin-week", big, MainView(cal: m.calendar).environment(\.skin, Skin(tint: .of("teal"))))
    // 助手
    let talk = AppModel(demo: true), cal = talk.calendar, pane = CGSize(width: ChatPanel.width, height: ChatPanel.height)
    func panel(_ x: AppModel) -> some View { ChatPanel(chat: x.chat, cal: x.calendar).frame(width: pane.width, height: pane.height).background(Ink.card).environmentObject(x) }
    shot("chat-empty", pane, panel(talk), on: talk); shot("chat-empty-dark", pane, dark: true, panel(talk), on: talk)
    var fresh1 = cal.blank(at: Calendar.current.startOfDay(for: today).addingTimeInterval(86400 * 2 + 3600 * 14.5)); fresh1.title = L("看牙医：示例诊所", en: "Dentist: Example Clinic"); fresh1.location = L("示例路 12 号 3 楼", en: "12 Example Road, 3rd floor"); cal.save(fresh1); fresh1 = cal.find(cal.savedID, title: "", start: today)!
    let meet = cal.on(today).first { $0.title == L("组会") }!; var later = meet; later.start += 3600 * 6.5; later.end += 3600 * 6.5
    let dinner = cal.events.first { $0.title == L("晚饭") }!, tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: today)!
    let pic = NSImage(size: NSSize(width: 160, height: 120), flipped: false) { r in NSColor.systemTeal.setFill(); r.fill(); NSColor.white.setFill(); NSRect(x: 16, y: 70, width: 100, height: 12).fill(); NSRect(x: 16, y: 44, width: 70, height: 10).fill(); return true }
    // 贴进去的截图：一张预约单
    let slip = NSImage(size: NSSize(width: 200, height: 200), flipped: true) { r in
        NSColor(srgbRed: 0.93, green: 0.97, blue: 0.96, alpha: 1).setFill(); r.fill(); NSColor(srgbRed: 0.13, green: 0.5, blue: 0.45, alpha: 1).setFill(); NSRect(x: 0, y: 0, width: 200, height: 54).fill()
        func put(_ t: String, _ y: CGFloat, _ size: CGFloat, _ w: NSFont.Weight, _ c: NSColor) { (t as NSString).draw(at: NSPoint(x: 16, y: y), withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: w), .foregroundColor: c]) }
        let grey = NSColor(white: 0.35, alpha: 1), black = NSColor(white: 0.1, alpha: 1)
        put(L("示例诊所", en: "Example Clinic"), 15, 20, .semibold, .white); put(L("预约", en: "Appointment"), 68, 15, .medium, grey)
        put(Fmt.md.string(from: fresh1.start), 90, 27, .bold, black); put(Fmt.time.string(from: fresh1.start), 123, 27, .bold, black); put(L("示例路 12 号 3 楼", en: "12 Example Road"), 166, 14, .regular, grey)
        return true
    }
    let said: [Assistant.Line] = [.init(who: .me, text: "", pictures: [slip]), .init(who: .answer, cards: [.init(kind: .add, state: .done, new: fresh1, note: nil)]), .init(who: .me, text: L("把组会改到四点，晚饭不去了", en: "Move the team meeting to 4pm, and cancel dinner")),
                                  .init(who: .answer, text: L("好，确认一下：", en: "Sure. Please confirm:"), cards: [.init(kind: .change, old: meet, new: later), .init(kind: .delete, old: dinner)])]
    talk.chat.show(said); shot("chat", CGSize(width: pane.width, height: 760), ChatPanel(chat: talk.chat, cal: cal).environmentObject(talk).background(Ink.card), on: talk); shot("chat-dark", CGSize(width: pane.width, height: 760), dark: true, ChatPanel(chat: talk.chat, cal: cal).environmentObject(talk).background(Ink.card), on: talk)
    talk.chat.show([.init(who: .me, text: "这周还有什么安排？"), .init(who: .answer, text: "12月24日到12月26日有 \(cal.on(today).count + cal.on(tomorrow).count) 个安排：", events: cal.on(today) + cal.on(tomorrow)), .init(who: .me, text: "帮我看看这两张图里有没有要记的"), .init(who: .trouble, text: "没有连上 DeepSeek：请求超时。")],
                   pictures: [.init(pages: [], small: pic), .init(pages: [], small: pic)])
    talk.chat.draft = "第二张是下个月的，时间按日本的算，名字写短一点就行，地点也记上"
    shot("chat-list", pane, panel(talk), on: talk)
    talk.chat.findTools(); talk.chat.show([.init(who: .me, text: "明天下午三点开组会"), .init(who: .answer, text: "明天下午三点已经有“录音棚预约”。")]); talk.chat.use("codex"); shot("chat-switched", pane, panel(talk), on: talk); talk.chat.use("local")
    talk.chat.draft = ""; talk.chat.show([.init(who: .me, text: "看看这张", pictures: [pic])], busy: true); shot("chat-busy", pane, panel(talk), on: talk)
    // 查邮件
    let mails = [FoundMail(id: 1, key: "a", box: "Outlook", subject: L("摄影工作坊：换了教室", en: "Photo workshop: new room"), from: L("社区中心 <hello@example.org>", en: "Community center <hello@example.org>"), date: today.addingTimeInterval(-86400 * 2), text: "…"), FoundMail(id: 2, key: "b", box: "Gmail", subject: L("一月的活动安排", en: "Events in January"), from: "Office <office@example.org>", date: today.addingTimeInterval(-86400 * 9), text: "…")]
    func talkOf(_ h: Double, _ d: Int, _ t: String, _ p: String) -> Assistant.Card { var e = cal.blank(at: Calendar.current.startOfDay(for: today).addingTimeInterval(Double(d) * 86400 + h * 3600)); e.end = e.start.addingTimeInterval(5400); e.title = t; e.location = p; e.notes = L("来源：\(mails[0].subject)"); var k = Assistant.Card(kind: .add, new: e); k.mail = mails[0]; return k }
    let one = talkOf(15, 9, L("摄影工作坊", en: "Photo workshop"), L("社区中心 201", en: "Community center, room 201")), two = talkOf(15, 23, L("摄影工作坊", en: "Photo workshop"), L("社区中心 201", en: "Community center, room 201")), d1 = Fmt.mde.string(from: one.event.start), d2 = Fmt.md.string(from: two.event.start)
    let looked: [Assistant.Line] = [.init(who: .me, text: L("查一下邮件里工作坊的时间", en: "When is the photo workshop? Check my mail")), .init(who: .answer, text: L("下一次是 \(d1) 15:00–16:30，在社区中心 201。再下一次是 \(d2)，时间一样。", en: "The next one is on \(d1), 15:00–16:30, in room 201 of the community center. The one after that is on \(d2), at the same time."), cards: [one, two], mails: mails)]
    talk.chat.show(looked); shot("chat-mail", CGSize(width: pane.width, height: 720), ChatPanel(chat: talk.chat, cal: cal).environmentObject(talk).background(Ink.card), on: talk); shot("chat-mail-dark", CGSize(width: pane.width, height: 720), dark: true, ChatPanel(chat: talk.chat, cal: cal).environmentObject(talk).background(Ink.card), on: talk)
    talk.chat.show([looked[0]], busy: true, doing: L("正在翻 \("Outlook") 的邮件…")); shot("chat-looking", pane, panel(talk), on: talk)
    // AI 额度和工作区：三个圆环、没有会话、很多会话、额度快用完
    let hour = 3600.0
    func ring(_ app: String, _ min: Int, _ used: Int, _ h: Double) -> AIMeter { AIMeter(app: app, minutes: min, used: used, resets: today.addingTimeInterval(h * hour), read: today) }
    let three = AppModel(demo: true), full = AppModel(demo: true), idle = AppModel(demo: true), many = AppModel(demo: true)
    three.ai.show([ring("Claude", 300, 88, 2), ring("Claude", 10080, 71, 60), ring("Codex", 10080, 12, 100)], three.ai.spaces.flatMap(\.sessions)); idle.ai.show([ring("Claude", 300, 100, 1), ring("Claude", 10080, 95, 30)], [])
    func place(_ i: Int) -> AISession {
        let state: AISession.State = i % 4 == 0 ? .working : i == 1 ? .waiting : .idle
        return AISession(id: "\(i)", app: "Claude", folder: "/demo/很长的文件夹名字-\(i)", name: "会话 \(i)", state: state, reason: i == 1 ? "等你批准" : nil, since: today.addingTimeInterval(-Double(i) * 700), host: "cli")
    }
    many.ai.show(many.ai.meters, (0..<14).map(place))
    full.ai.show(three.ai.meters, [("Notebook 天气 app", "加上夜间模式", AISession.State.working, 1.0), ("小游戏", nil, .working, 1600), ("菜谱网站", "修登录页", .working, 5400), ("文档翻译", "整理词汇表", .idle, 13000)].map { f, n, s, ago in
        AISession(id: f, app: "Claude", folder: "/demo/" + f, name: n, state: s, since: today.addingTimeInterval(-ago), host: "claude-vscode") })
    for (n, x) in [("three", three), ("four", full), ("idle", idle), ("many", many)] { shot("ai-" + n, screen, desk(x).environmentObject(x), on: x) }
    // 全部工作区、内存
    func small<V: View>(_ n: String, _ w: CGFloat, _ h: CGFloat, _ v: V, on x: AppModel) { for dark in [false, true] { shot(n + (dark ? "-dark" : ""), CGSize(width: w + 52, height: h), dark: dark, v.card(16).environment(\.skin, Skin()), on: x) } }
    let there = [("数据整理", "x"), ("读书", "y")].map { Desk.Place(app: URL(fileURLWithPath: "/demo"), window: EditorWindow(target: URL(fileURLWithPath: "/demo/" + $0.1), folders: ["/demo/" + $0.1], name: $0.0)) }
    small("pop-spaces", SpacesCard.width, 480, SpacesCard(ai: three.ai, others: there, open: { _ in }, jump: { _ in }, close: {}), on: three); small("pop-spaces-many", SpacesCard.width, 640, SpacesCard(ai: many.ai, others: [], open: { _ in }, jump: { _ in }, close: {}), on: many)
    let mem = AppModel(demo: true), use = mem.memory.use!; small("pop-memory", MemoryCard.width, 560, MemoryCard(memory: mem.memory, ai: mem.ai, close: {}), on: mem)
    let crowd = AppModel(demo: true); var tight = use; tight.mood = .tight; tight.used = 23 << 30; tight.swapped = 9 << 30
    let host = tight.apps[0].procs[0]; crowd.ai.show(crowd.ai.meters, [("写报告", AISession.State.working), ("改网页", .waiting), ("整理数据", .idle)].map { AISession(id: $0.0, app: "Claude", folder: "/demo/" + $0.0, name: $0.0, state: $0.1, since: today, pid: host.pid, host: "claude-vscode") })
    crowd.memory.show(tight, [tight.apps[0].id: .ask, tight.apps[1].id: .closing, tight.apps[2].id: .stuck]); small("pop-memory-ask", MemoryCard.width, 600, MemoryCard(memory: crowd.memory, ai: crowd.ai, close: {}), on: crowd)
    // 从邮件自动加入的
    let ticket = m.calendar.events.first { $0.title == L("坐飞机去巴黎") }!
    shot("editor-mail", CGSize(width: 440, height: 600), EditorView(cal: m.calendar, draft: Draft(event: ticket)))
    shot("letter", CGSize(width: 420, height: 460), LetterView(c: m.added[0])); shot("letter-dark", CGSize(width: 420, height: 460), dark: true, LetterView(c: m.added[0]))
    let why = AppModel(demo: true), four = Calendar.current.date(byAdding: .day, value: 4, to: Calendar.current.startOfDay(for: today))!
    func ask(_ t: String, _ h: Double, _ hint: String?, _ notes: String = "", zone: String = "Asia/Tokyo") -> Candidate {
        let s = four.addingTimeInterval(h * 3600); var c = Candidate(title: t, start: s, end: s.addingTimeInterval(10200), allDay: false, notes: notes, kind: .mail, sourceKey: t, sourceTitle: "关于" + t, sourceLink: "https://example.com", snippet: "", lowConfidence: true)
        c.sure = hint == nil; c.hint = hint; c.zone = zone; c.mail = MailText(from: "a", date: today, text: "正文"); return c
    }
    var r = ScanReport(); r.found = [ask("坐飞机去巴黎", 22.5, "航班时间有变动", "XX0123  22:30 伦敦 → 01:20 巴黎"), ask("面试：示例科技", 10, nil), ask("开会：项目讨论", 15, "没写是哪里的时间", zone: "Asia/Shanghai")]; r.mails = 3; why.finish(r, "x")
    for (n, model) in [("inbox", m), ("inbox-why", why)] { shot(n, CGSize(width: MainView.inbox, height: 800), InboxView(draft: .constant(nil), openMail: {}), on: model) }
    shot("card", CGSize(width: 372, height: 340), DayCard(cal: m.calendar, day: today) { _ in }.card(16)); shot("card-empty", CGSize(width: 372, height: 190), DayCard(cal: m.calendar, day: today.addingTimeInterval(5 * 86400)) { _ in }.card(16))
    // 邮箱
    let mail = CGSize(width: 560, height: 420), form = CGSize(width: 560, height: 760)
    shot("mail", mail, MailView()); shot("mail-add", form, MailView(adding: "someone@163.com")); shot("mail-outlook", form, MailView(adding: "someone@outlook.com"))
    let direct = AppModel(demo: true); direct.config.accounts.append(MailAccount(provider: .outlook, email: "you@outlook.com", clientID: "00000000-0000-0000-0000-000000000000")); direct.config.forwards = nil
    shot("mail-outlook-direct", form, MailView(adding: "you@outlook.com"), on: direct)
    shot("mail-outlook-code", CGSize(width: 560, height: 420), AddMail(email: "you@outlook.com", code: ("ABCD1234", "https://example.com"), cancel: {}).padding(26).foregroundStyle(Ink.text), on: direct)
    shot("mail-add-dark", form, dark: true, MailView(adding: "someone@gmail.com"))
    let trouble = AppModel(demo: true); trouble.demoTrouble()
    shot("mail-trouble", mail, MailView(), on: trouble); shot("desk-trouble", screen, desk(trouble).environmentObject(trouble), on: trouble); shot("inbox-trouble", big, MainView(cal: trouble.calendar), on: trouble)
    let none = AppModel(demo: true); none.config.accounts = []; none.config.forwards = nil
    shot("mail-none", mail, MailView(), on: none); shot("desk-no-mail", screen, desk(none).environmentObject(none), on: none)
    // 圣诞外观
    Ink.theme = .xmas; let festive = AppModel(demo: true); UserDefaults.standard.register(defaults: ["skinTheme": "xmas"])
    func xmas<V: View>(_ name: String, _ size: CGSize, _ v: V) { for dark in [false, true] { shot(name + (dark ? "-dark" : ""), size, dark: dark, v.environment(\.skin, Skin()), on: festive) } }
    xmas("xmas-desk", screen, desk(festive).environmentObject(festive)); xmas("xmas-year", board, BoardCard(cal: festive.calendar, clock: Clock(), year: true) { _ in })
    for dark in [false, true] { framed("xmas-window" + (dark ? "-dark" : ""), dark: dark, festive, .month) }
    func whole(_ m: ViewMode) -> some View { MainView(cal: festive.calendar, mode: m).safeAreaPadding(.top, 32) } // 真的窗口里，最上面 32 是标题栏
    let tall = CGSize(width: 1240, height: 832); xmas("xmas-week", tall, whole(.week)); xmas("xmas-big-year", tall, whole(.year)); xmas("xmas-big-month", CGSize(width: 900, height: 588), whole(.month)); xmas("xmas-card", CGSize(width: 372, height: 340), DayCard(cal: festive.calendar, day: today) { _ in }.card(16)); xmas("xmas-look", CGSize(width: 382, height: 460), LookCard(more: {}, close: {}).card(16))
    small("xmas-spaces", SpacesCard.width, 480, SpacesCard(ai: three.ai, others: there, open: { _ in }, jump: { _ in }, close: {}), on: three); small("xmas-memory", MemoryCard.width, 600, MemoryCard(memory: crowd.memory, ai: crowd.ai, close: {}), on: crowd)
    shot("xmas-small-screen", CGSize(width: 1280, height: 800), desk(festive).environmentObject(festive).environment(\.skin, Skin()), on: festive); shot("xmas-large", screen, desk(festive, 1.5).environmentObject(festive).environment(\.skin, Skin()), on: festive)
    Ink.theme = .plain; UserDefaults.standard.register(defaults: ["skinTheme": "plain"]); shot("look", CGSize(width: 382, height: 460), LookCard(more: {}, close: {}).card(16))
    // 透明的卡片和色块：深色卡片（自动跟着夜景）、浅色卡片放在夜景上，各种程度
    for x in Theme.allCases { for (n, v, dark) in [("", 0.655, true), ("-light", 0.655, false), ("-little", 0.35, true), ("-most", Skin.most, true)] as [(String, Double, Bool)] {
        Ink.theme = x; let s = Skin(theme: x, tint: .of(x == .plain ? "purple" : "ink"), clear: v, tile: Skin.follow(v, x), night: back != nil ? true : nil)
        shot("clear-" + x.rawValue + n, screen, dark: dark, desk(busy0(x)).environmentObject(busy0(x)).environment(\.skin, s), on: busy0(x))
        if n.isEmpty { shot("clear-year-" + x.rawValue, screen, dark: dark, cards(busy0(x), 1, year: true).background { if let back { Image(nsImage: back).resizable().scaledToFill() } }.environmentObject(busy0(x)).environment(\.skin, s), on: busy0(x)) }
    } }
    Ink.theme = .plain
    // 日历权限
    let fresh = AppModel(demo: true); fresh.calendar.access = .unknown
    shot("first-run", big, MainView(cal: fresh.calendar), on: fresh); shot("desk-first-run", screen, desk(fresh), on: fresh)
    fresh.calendar.access = .denied; shot("desk-denied", screen, desk(fresh), on: fresh)
    // 忙的时候：今天没有安排，后面有航班、截止、上课和几天的会
    let busy = AppModel(demo: true); busy.calendar.events.filter(\.editable).forEach { _ = busy.calendar.delete($0) }
    func plan(_ day: Int, _ h: Double, _ title: String, days: Int = 1) {
        let c = Calendar.current, d = c.date(byAdding: .day, value: day, to: c.startOfDay(for: today))!, all = h < 0
        var e = busy.calendar.blank(at: all ? d : d.addingTimeInterval(h * 3600), allDay: all); e.title = title
        if days > 1 { e.end = c.date(byAdding: .day, value: days - 1, to: d)! }
        busy.calendar.save(e)
    }
    plan(4, 19.5, "坐飞机去巴黎"); plan(10, 16.5, "坐飞机回伦敦"); plan(14, 17, "截止：出展申込書・会場図面の提出")
    plan(16, -1, "行业大会（柏林）", days: 4); plan(18, 15, "项目进度汇报"); plan(21, 14.25, "上课：デザイン概論（応用編） 第3回"); plan(21, 16, "上课：デザイン概論（応用編） 第4回"); plan(25, -1, "截止：示例文化財団 2027年度助成事業の募集"); plan(28, 12, "截止：企画書の提出"); plan(-3, 18, "年终聚会")
    Ink.theme = .xmas; shot("xmas-plan", screen, desk(busy).environmentObject(busy).environment(\.skin, Skin()), on: busy)
    talk.chat.draft = ""; talk.chat.show(said); shot("xmas-chat", CGSize(width: pane.width + 52, height: 640), ChatPanel(chat: talk.chat, cal: cal).environmentObject(talk).frame(width: pane.width, height: 588).card(20).environment(\.skin, Skin()), on: talk); Ink.theme = .plain
    shot("desk-plan", screen, desk(busy).environmentObject(busy), on: busy); shot("desk-plan-dark", screen, dark: true, desk(busy).environmentObject(busy), on: busy)
    // 公共假期和日程放在一起：今天就是假期、假期里有安排、一件事跨过假期、调休上班、中国和日本各放各的
    for x in Theme.allCases {
        Ink.theme = x; let r = AppModel(demo: true); r.calendar.events.filter { !$0.editable || $0.start > today.addingTimeInterval(86400 * 9) }.forEach { _ = r.calendar.delete($0) }
        func rest(_ n: Int, _ t: String, _ source: String = "中国节假日") { var e = r.calendar.blank(at: Calendar.current.date(byAdding: .day, value: n, to: Calendar.current.startOfDay(for: today))!, allDay: true); e.title = t; e.editable = source.isEmpty; e.source = source; r.calendar.save(e) }
        rest(0, "国庆节"); for n in 1...3 { rest(n, "国庆节（休）") }; rest(6, "国庆节（班）"); rest(2, "日本假期：建国記念の日", ""); rest(4, "日本假期：スポーツの日", ""); rest(9, "秋分の日", "日本の祝日"); rest(9, "中秋节"); rest(11, "寒露"); rest(12, "端午节（班）")
        var trip = r.calendar.blank(at: Calendar.current.startOfDay(for: today).addingTimeInterval(86400 * 9), allDay: true); trip.title = "短途旅行"; trip.end = trip.start.addingTimeInterval(86400 * 2); r.calendar.save(trip)
        // 自己加的、连着几天的假期
        var long = r.calendar.blank(at: Calendar.current.startOfDay(for: today).addingTimeInterval(86400 * 14), allDay: true); long.title = "日本假期：年末年始"; long.end = long.start.addingTimeInterval(86400 * 4); r.calendar.save(long)
        var off = long; off.title = "年末放假"; var kept = trip; kept.title = "中国假期：国庆节"
        for dark in [false, true] {
            let n = "rest-" + x.rawValue + (dark ? "-dark" : "")
            shot(n, screen, dark: dark, desk(r).environmentObject(r).environment(\.skin, Skin()), on: r); shot(n + "-year", board, dark: dark, BoardCard(cal: r.calendar, clock: Clock(), year: true) { _ in }.environment(\.skin, Skin()), on: r)
            shot(n + "-week", big, dark: dark, MainView(cal: r.calendar).environment(\.skin, Skin()), on: r); shot(n + "-day", CGSize(width: 372, height: 330), dark: dark, DayCard(cal: r.calendar, day: today.addingTimeInterval(86400 * 2), act: { _ in }).card(16), on: r)
        }
        shot("rest-" + x.rawValue + "-clear", screen, dark: true, desk(r).environmentObject(r).environment(\.skin, Skin(clear: 0.6, tile: Skin.follow(0.6, x), night: back != nil ? true : nil)), on: r)
        shot("rest-" + x.rawValue + "-chat", CGSize(width: ChatPanel.width, height: 420), { let t = AppModel(demo: true); t.chat.show([.init(who: .me, text: "这几天放假吗"), .init(who: .answer, text: "放。国庆节从今天放到后天，6 天后要调休上班。", events: r.calendar.events.filter { $0.start >= Calendar.current.startOfDay(for: today) && $0.start < today.addingTimeInterval(86400 * 7) && $0.allDay })]); return ChatPanel(chat: t.chat, cal: t.calendar).environmentObject(t).background(Ink.card) }(), on: r)
        for dark in [false, true] {
            shot("rest-" + x.rawValue + "-card" + (dark ? "-dark" : ""), CGSize(width: ChatPanel.width, height: 640), dark: dark, {
                let t = AppModel(demo: true); t.calendar.save(kept); kept = t.calendar.find(t.calendar.savedID, title: "", start: kept.start) ?? kept
                t.chat.show([.init(who: .me, text: "这三天中国国庆放假"), .init(who: .answer, cards: [.init(kind: .add, state: .done, new: kept)]), .init(who: .me, text: "把年末放假改成日本的公共假期"), .init(who: .answer, cards: [.init(kind: .change, old: off, new: long)]),
                             .init(who: .me, text: "再改一次"), .init(who: .answer, cards: [.init(kind: .change, state: .undone, old: off, new: long)])])
                return ChatPanel(chat: t.chat, cal: t.calendar).environmentObject(t).background(Ink.card).environment(\.skin, Skin())
            }(), on: r)
        }
    }
    Ink.theme = .plain
    // 每一类的颜色和图标
    let tones = ["坐飞机去巴黎", "截止：提交报告", "上课：统计学", "作品发表会", "组会", "晚饭", "看牙医", "逛家具店"]
    for dark in [false, true] {
        shot(dark ? "tones-dark" : "tones", CGSize(width: 1040, height: 190), dark: dark, HStack(spacing: 8) {
            ForEach(tones, id: \.self) { t in
                VStack(alignment: .leading, spacing: 8) {
                    let l = Look(t, .orange)
                    RoundedRectangle(cornerRadius: 13).fill(l.color).overlay(alignment: .bottomLeading) { Text(EventKind.parts(t).name + "\n19:30").font(15, .bold).foregroundStyle(l.text).padding(10) }
                    Badge(look: l, size: 24)
                }
            }
        }.padding(16))
    }
    // 所有的图标：日历上那么大的、列表里的，和最小的
    for x in Theme.allCases { for dark in [false, true] {
        Ink.theme = x
        shot("icons" + (x == .xmas ? "-xmas" : "") + (dark ? "-dark" : ""), CGSize(width: 1180, height: 760), dark: dark, LazyVGrid(columns: Array(repeating: GridItem(.fixed(108), spacing: 8), count: 10), spacing: 8) {
            ForEach(Array(EventKind.all.enumerated()), id: \.offset) { _, e in
                let l = Look(e, .teal)
                HStack(spacing: 6) { Glyph(e.icon!, 9.5); Badge(look: l, size: 20); Spacer(minLength: 0); Glyph(e.icon!, 14, widest: 22) }.foregroundStyle(l.text).padding(.horizontal, 9).frame(height: 46).background(RoundedRectangle(cornerRadius: 11).fill(l.color))
            }
        }.padding(16))
    } }
    let chores = ["看牙医", "取快递", "做实验", "理发", "买菜", "搬家", "看电影", "写论文", "健身", "打疫苗", "去银行", "洗衣服", "修电脑", "接孩子"]
    for x in Theme.allCases {
        Ink.theme = x; let r = AppModel(demo: true); for e in r.calendar.events where !e.isNote { _ = r.calendar.delete(e) }
        for (d, t) in chores.enumerated() { var e = r.calendar.blank(at: Calendar.current.startOfDay(for: today).addingTimeInterval(Double(d + 1) * 86400 + 10 * 3600)); e.title = t; r.calendar.save(e) }
        shot("icons-month-" + x.rawValue, screen, dark: true, desk(r).environmentObject(r).environment(\.skin, Skin(theme: x, tint: .of(x == .plain ? "purple" : "ink"), clear: 0.655, tile: Skin.follow(0.655, x), night: true)), on: r)
    }
    Ink.theme = .plain
    // 排得很满的两周，检查卡片不会超出屏幕
    for d in 0..<14 { for h in 0..<9 {
        let t = Calendar.current.date(byAdding: .day, value: d, to: Calendar.current.startOfDay(for: today))!.addingTimeInterval(Double(9 + h) * 3600 + 900)
        var e = m.calendar.blank(at: t); e.title = "安排 \(h + 1)：很长很长很长很长很长很长很长很长的标题"; e.location = "地点"; m.calendar.save(e)
    } }
    shot("desk-busy", screen, desk(m)); shot("desk-busy-large", screen, desk(m, 1.5)); shot("busy-week", big, MainView(cal: m.calendar))
    if english { left += Said.missing.sorted().map { "no English: " + $0 }; if only == nil, drawn < 100 { left.append("only \(drawn) views") } }
    return left
}
#endif
