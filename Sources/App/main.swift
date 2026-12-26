import AppKit
import Carbon.HIToolbox
import Combine
import Core
import SwiftUI

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let model: AppModel
    let demo: Bool
    var wallpaper: WallpaperController!
    var item: NSStatusItem!
    var mainWindow: NSWindow?, settingsWindow: NSWindow?, mailWindow: NSWindow?
    private(set) var chatWindow: ChatWindow?
    /// 打开助手之前在用的 app，收起后回到那里
    private var before: NSRunningApplication?
    var hotKeys: [EventHotKeyRef?] = [nil, nil]
    private var bar: NSKeyValueObservation?
    var bag = Set<AnyCancellable>()
    /// 菜单和窗口的名字现在是哪种语言
    private var spoken = Language.now

    init(demo: Bool) { self.demo = demo; model = AppModel(demo: demo) }

    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.mainMenu = makeMenu(); NSApp.applyTone()
        startWallpaper()
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName: "calendar", accessibilityDescription: L("桌面日程"))
        item.button?.imagePosition = .imageLeading
        let m = NSMenu(); m.delegate = self; item.menu = m
        model.$state.map { _ in }.merge(with: model.calendar.$events.map { _ in }).receive(on: DispatchQueue.main).sink { [weak self] in self?.count() }.store(in: &bag)
        registerHotKey(); watch()
        wallpaper.bar = { [weak self] in self?.item.button?.effectiveAppearance }
        bar = item.button?.observe(\.effectiveAppearance) { [weak self] _, _ in DispatchQueue.main.async { MainActor.assumeIsolated { self?.wallpaper.sense() } } }
        if demo { return }
        Autostart.ensure()
        // 还没有权限就直接询问，不用先打开窗口
        if model.calendar.access != .granted { Task { await model.calendar.requestAccess() } }
        DistributedNotificationCenter.default().addObserver(forName: Self.openRequest, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.openMain() } }
        DistributedNotificationCenter.default().addObserver(forName: Self.reloadRequest, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.model.reloadConfig() } }
        // 系统自动启动时只显示壁纸；手动打开才显示大窗口
        if !Self.startedBySystem { openMain() }
    }
    /// shift 仅测试用：把窗口整体移到屏幕外
    func startWallpaper(shift: CGFloat = 0) {
        wallpaper = WallpaperController(model) { [weak self] a, r in self?.handle(a, at: r) }
        wallpaper.shift = shift
        wallpaper.onSeen = { [weak self] in // 权限可能刚在系统设置里打开；系统没有按时叫醒的话，这时补上扫描
            guard let m = self?.model else { return }
            m.calendar.refreshAccess(); m.calendar.ensure(Date()); m.autoScan()
        }
        wallpaper.rebuild()
    }
    /// 跨天、换时区、关窗口之后要做的事
    func watch() {
        func on(_ n: Notification.Name, _ f: @escaping @MainActor (AppDelegate, Notification) -> Void) {
            NotificationCenter.default.later(n) { [weak self] x in if let self { f(self, x) } }
        }
        on(.NSCalendarDayChanged) { d, _ in d.model.calendar.ensure(Date()); d.model.calendar.objectWillChange.send(); d.count() }
        on(.NSSystemTimeZoneDidChange) { d, _ in d.model.calendar.rezone(); d.model.rezone() }
        on(UserDefaults.didChangeNotification) { d, _ in NSApp.applyTone(); d.repaint(); d.speak() }
        on(NSWindow.willCloseNotification) { d, n in if let w = n.object as? NSWindow { d.closed(w) } }
    }
    /// 菜单栏图标旁边的数字：几条待确认
    private func count() { let c = model.pending.count; item.button?.title = c > 0 ? " \(c)" : "" }
    nonisolated static let openRequest = Notification.Name("local.deskcalendar.app.open"), reloadRequest = Notification.Name("local.deskcalendar.app.reload")
    nonisolated static var startedBySystem: Bool { CommandLine.arguments.contains("--login") || ProcessInfo.processInfo.systemUptime < 180 }
    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows: Bool) -> Bool { openMain(); return false }

    func menuNeedsUpdate(_ m: NSMenu) {
        m.removeAllItems()
        func add(_ t: String, _ a: Selector, _ k: String = "") { let i = m.addItem(withTitle: t, action: a, keyEquivalent: k); i.target = self }
        add(L("打开日程（⌃⌥D）"), #selector(openMain))
        if !model.pending.isEmpty { m.addItem(withTitle: L("\(model.pending.count) 条待确认"), action: nil, keyEquivalent: "") }
        if model.scanning { m.addItem(withTitle: L("正在扫描…"), action: nil, keyEquivalent: "") } else { add(L("扫描邮件和文件"), #selector(scan)) }
        add(L("AI 助手（⌃⌥A）"), #selector(openChat))
        add(L("管理邮箱…"), #selector(openMail))
        m.addItem(.separator())
        add(L("外观…"), #selector(openLook))
        add(L("设置…"), #selector(openSettings), ",")
        add(L("退出（壁纸也会关掉）"), #selector(quit))
    }
    @objc func scan() { model.scan() }
    @objc func quit() { NSApp.terminate(nil) }

    /// 仅测试用：窗口不可见，也不激活 app
    var quiet = false
    private func show(_ w: NSWindow) {
        if quiet { w.alphaValue = 0; w.setFrameOrigin(NSPoint(x: -6000, y: -6000)); w.orderBack(nil); return }
        NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil)
    }
    @objc func openMain() {
        if mainWindow == nil {
            let w = Self.big(); w.collectionBehavior = [.moveToActiveSpace, .fullScreenPrimary]
            w.center(); if !demo { w.setFrameAutosaveName("main") }; mainWindow = w
        }
        let w = mainWindow!
        if !w.isVisible && !w.isMiniaturized {
            w.contentView = NSHostingView(rootView: Skinned { [model] in MainView(cal: model.calendar, openSettings: { [weak self] in self?.openSettings() }, openMail: { [weak self] in self?.openMail() }, openChat: { [weak self] in self?.openChat() }).environmentObject(model) })
        }
        show(w)
    }
    @objc func openSettings() { showSettings(nil) }
    @objc func openLook() { showSettings(.look) }
    /// page：直接翻到哪一页
    func showSettings(_ page: SettingsView.Page?) {
        if settingsWindow == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 640), styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.title = L("设置"); w.isReleasedWhenClosed = false; w.collectionBehavior = .moveToActiveSpace
            w.center(); settingsWindow = w
        }
        let w = settingsWindow!
        if !w.isVisible { w.contentView = NSHostingView(rootView: Skinned { [model] in SettingsView(chat: model.chat, wallpaperChanged: { [weak self] in self?.wallpaper.rebuild() }, openMail: { [weak self] in self?.openMail() }).environmentObject(model) }) }
        if let page { UserDefaults.standard.set(page.rawValue, forKey: "settingsPage") }
        show(w)
    }
    @objc func openMail() {
        if let w = mailWindow, w.isVisible { show(w); return }
        let w = small(MailView(openSettings: { [weak self] in self?.openSettings() }))
        w.center(); mailWindow = w
        show(w)
    }
    /// 窗口关掉后放掉里面的内容，下次打开再建：藏着的界面既占内存，日历一变还要跟着重画
    private func closed(_ w: NSWindow) {
        guard !w.isVisible else { return }
        AppModel.tidy()
        if w === mainWindow { w.contentView = NSView(); model.jump = nil; foldAll() }
        else if w === settingsWindow { w.contentView = NSView() }
        else if w === mailWindow { mailWindow = nil }
        else if w === card { card = nil; model.memory.watch(false) }
        else { editors = editors.filter { $0.value !== w } }
    }
    /// 大窗口关掉以后，助手、设置、邮箱和小卡片都跟着关。填了一半的日程留着，下次接着填
    private func foldAll() {
        foldChat()
        for w in [settingsWindow, mailWindow, card].compactMap({ $0 }) + editors.values where w.isVisible && w.attachedSheet == nil { w.close() } // 正在等你确认的先不关
    }
    /// 换了主题：窗口的底色跟着换，里面的界面由 Skinned 重建
    private func repaint() { for w in [mainWindow, mailWindow].compactMap({ $0 }) + editors.values where w.backgroundColor != Ink.window { w.backgroundColor = Ink.window } }
    /// 换了语言：窗口的名字和菜单跟着换，里面的界面由 Skinned 重建
    private func speak() {
        let l = Language.pick(UserDefaults.standard.string(forKey: "language")); guard l != spoken else { return }
        Language.now = l; spoken = l; NSApp.mainMenu = makeMenu()
        settingsWindow?.title = L("设置"); chatWindow?.title = L("AI 助手")
        for w in [mainWindow, mailWindow].compactMap({ $0 }) + editors.values { w.title = L("桌面日程") }
    }
    /// 大窗口。内容一直铺到最上面，圣诞外观的顶带才能盖住标题栏
    static func big() -> NSWindow {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1240, height: 832), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        w.title = L("桌面日程"); plain(w); return w
    }
    /// 标题栏和内容连成一片
    private static func plain(_ w: NSWindow) { w.isReleasedWhenClosed = false; w.titlebarAppearsTransparent = true; w.titleVisibility = .hidden; w.backgroundColor = Ink.window }
    /// 内容多大就多大的小窗口
    private func small<V: View>(_ v: V, card: Bool = false) -> NSWindow {
        let c = NSHostingController(rootView: Skinned { [model] in v.environmentObject(model) })
        c.sizingOptions = .preferredContentSize
        let w = card ? CardWindow(contentViewController: c) : NSWindow(contentViewController: c)
        if card { w.styleMask = .borderless; w.isReleasedWhenClosed = false; w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false } else { w.styleMask = [.titled, .closable]; w.title = L("桌面日程"); Self.plain(w) }
        w.collectionBehavior = .moveToActiveSpace
        w.setContentSize(c.view.fittingSize)
        return w
    }
    /// 放在 r 旁边：右边放得下就放右边，否则放左边
    static func origin(beside r: NSRect, _ s: NSSize, in v: NSRect) -> NSPoint {
        let x = r.maxX + 12 + s.width <= v.maxX - 12 ? r.maxX + 12 : max(v.minX + 12, r.minX - 12 - s.width)
        return NSPoint(x: x, y: max(v.minY + 12, min(r.midY - s.height / 2, v.maxY - s.height - 12)))
    }
    private func put(_ w: NSWindow, beside r: NSRect) {
        let v = (NSScreen.screens.first { $0.frame.contains(NSPoint(x: r.midX, y: r.midY)) } ?? NSScreen.main)?.visibleFrame ?? r
        w.setFrameOrigin(Self.origin(beside: r, w.frame.size, in: v))
    }

    /// 壁纸上的点击。r 是点击的位置，小窗口弹在它旁边。
    func handle(_ a: WallAction, at r: NSRect) {
        switch a {
        case .day(let d): // 什么安排都没有的日子，直接新建
            if DayMark.isFree(model.calendar.on(d)) { handle(.new(d), at: r) } else { showDay(d, beside: r) }
        case .event(let e): edit(Draft(event: e), beside: r)
        case .new(let d): edit(Draft(event: model.calendar.blank(at: CalendarStore.nextHour(on: d))), beside: r)
        case .open(let d, let m): model.jump = Jump(date: d, mode: m); openMain()
        case .expand: openMain()
        case .allow: model.calendar.askAccess()
        case .mail: openMail()
        case .space(let s): open(s)
        case .spaces: showSpaces(beside: r)
        case .memory: pop(MemoryCard(memory: model.memory, ai: model.ai, close: { [weak self] in self?.card?.close() }), beside: r)
        case .chat: openChat()
        case .look: showLook(beside: r)
        case .settings: openSettings()
        }
    }

    // MARK: AI 助手

    /// 从桌面左下角那一栏的位置往上展开；从大窗口打开的，放在大窗口的右下角
    @objc func openChat() {
        if let w = chatWindow { show(w); w.aim(); return }
        if let a = NSWorkspace.shared.frontmostApplication, a != .current { before = a }
        let m = WallLayout.margin, big = mainWindow.flatMap { $0.isKeyWindow ? $0 : nil }, p = NSEvent.mouseLocation
        let wall = wallpaper?.walls.first { $0.screen.contains(p) } ?? wallpaper?.walls.first, screen = big?.screen ?? NSScreen.screens.first { $0.frame.contains(p) } ?? NSScreen.main, v = screen?.visibleFrame ?? .zero
        let at = big.map { NSPoint(x: $0.frame.maxX - ChatPanel.width - 14, y: $0.frame.minY + 14) } ?? wall.map { NSPoint(x: $0.side.frame.minX + m, y: $0.side.frame.minY + m) } ?? NSPoint(x: v.minX + 24, y: v.minY + 24)
        let size = CGSize(width: ChatPanel.width, height: quiet ? ChatPanel.height : min(ChatPanel.height, max(360, v.maxY - at.y - 12)))
        let w = ChatWindow(contentRect: NSRect(x: at.x - m, y: at.y - m, width: size.width + 2 * m, height: size.height + 2 * m), styleMask: .borderless, backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false; w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false; w.title = L("AI 助手"); w.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        w.fold = { [weak self] in self?.foldChat() }
        let h = NSHostingView(rootView: Skinned { [model] in
            ChatPanel(chat: model.chat, cal: model.calendar, openSettings: { [weak self] in self?.showSettings(.chat) },
                      openEvent: { [weak self, weak w] e in if let w { self?.edit(Draft(event: e), beside: w.frame.insetBy(dx: m, dy: 0)) } }, fold: { [weak self] in self?.foldChat() })
                .frame(width: size.width, height: size.height).card(20).padding(m).environmentObject(model)
        })
        h.sizingOptions = []; w.contentView = h; chatWindow = w
        show(w); w.aim(); model.chat.warmUp(); model.chat.findTools()
    }
    /// 收起：放掉窗口，对话还留着
    func foldChat() {
        guard let w = chatWindow else { return }
        chatWindow = nil; w.orderOut(nil); w.contentView = NSView()
        if !quiet, NSApp.isActive, !NSApp.windows.contains(where: { $0.isVisible && $0.styleMask.contains(.titled) }) { before?.activate() }
        before = nil
    }
    func toggleChat() { if let w = chatWindow, w.isKeyWindow { foldChat() } else { openChat() } }

    /// 切到一个 AI 工作区。测试时不真的切
    private func open(_ s: AISpace) {
        let codex = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.openai.codex")
        go(Desk.way(s, owner: s.top.pid.flatMap(Desk.owner)?.bundleURL, codex: codex, Desk.places()))
    }
    private func go(_ w: Desk.Way) { if quiet || demo { went = w } else { Desk.go(w) } }
    /// 仅测试用：本来要去哪里
    private(set) var went: Desk.Way?
    private func showSpaces(beside r: NSRect) {
        let used = Set(model.ai.spaces.compactMap(\.window)), others = demo ? [] : Desk.places().filter { !used.contains($0.window) }
        pop(SpacesCard(ai: model.ai, others: others, open: { [weak self] s in self?.card?.close(); self?.open(s) }, jump: { [weak self] p in self?.card?.close(); self?.go(.window(app: p.app, target: p.window.target)) }, close: { [weak self] in self?.card?.close() }), beside: r)
    }
    /// 从桌面上弹出的小卡片，一次只有一张。点别处、点右上角的叉、按 Esc 都会收起
    private(set) var card: NSWindow?
    private func pop<V: View>(_ v: V, beside r: NSRect) {
        card?.close()
        let w = small(v.card(16).padding(WallLayout.margin).onClickAway { [weak self] in self?.card?.close() }, card: true)
        card = w
        put(w, beside: r.insetBy(dx: WallLayout.margin - 4, dy: 0)); show(w) // 四周的阴影不算在距离里
    }
    private func showDay(_ d: Date, beside r: NSRect) {
        pop(DayCard(cal: model.calendar, day: d, act: { [weak self] a in self?.card?.close(); self?.handle(a, at: r) }, close: { [weak self] in self?.card?.close() }), beside: r)
    }
    private func showLook(beside r: NSRect) {
        pop(LookCard(more: { [weak self] in self?.card?.close(); self?.openLook() }, close: { [weak self] in self?.card?.close() }), beside: r)
    }
    /// 正在编辑的小窗口。同一条日程只开一个，新建的按日期区分。点别处就关掉，填了一半的内容留着，下次打开接着填
    private(set) var editors: [String: NSWindow] = [:]
    private func edit(_ d: Draft, beside r: NSRect) {
        let id = d.key
        editors = editors.filter { $0.value.isVisible }
        if let w = editors[id] { show(w); return }
        let w = small(EditorView(cal: model.calendar, draft: model.resume(d)) { [weak self] in self?.editors[id]?.close() })
        editors[id] = w
        put(w, beside: r); show(w)
    }
    /// ⌘Q 只收起窗口，壁纸还在；要完全退出，用菜单栏图标里的“退出”
    @objc func closeWindows() {
        foldChat()
        for w in NSApp.windows where w.isVisible && w.styleMask.contains(.titled) && w.sheetParent == nil {
            if w.attachedSheet == nil { w.close() } else { NSSound.beep() } // 正在编辑，先不关
        }
    }
    func toggleMain() { if let w = mainWindow, w.isKeyWindow { w.close() } else { openMain() } }

    private func registerHotKey() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, e, p in
            var k = EventHotKeyID(); GetEventParameter(e, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &k)
            let d = Unmanaged<AppDelegate>.fromOpaque(p!).takeUnretainedValue(), chat = k.id == 2
            DispatchQueue.main.async { MainActor.assumeIsolated { chat ? d.toggleChat() : d.toggleMain() } }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
        for (i, key) in [kVK_ANSI_D, kVK_ANSI_A].enumerated() { RegisterEventHotKey(UInt32(key), UInt32(controlKey | optionKey), EventHotKeyID(signature: 0x4443_414C, id: UInt32(i + 1)), GetApplicationEventTarget(), 0, &hotKeys[i]) }
    }
    /// 没有编辑菜单的话，输入框里 ⌘V 粘贴不会生效
    private func makeMenu() -> NSMenu {
        let main = NSMenu()
        func sub(_ t: String, _ items: [(String, Selector, String)]) {
            let i = NSMenuItem(), m = NSMenu(title: t); items.forEach { m.addItem(withTitle: $0.0, action: $0.1, keyEquivalent: $0.2) }; i.submenu = m; main.addItem(i)
        }
        sub(L("桌面日程"), [(L("设置…"), #selector(openSettings), ","), (L("收起窗口（壁纸保留）"), #selector(closeWindows), "q")])
        sub(L("编辑"), [(L("撤销"), Selector(("undo:")), "z"), (L("重做"), Selector(("redo:")), "Z"), (L("剪切"), #selector(NSText.cut(_:)), "x"), (L("拷贝"), #selector(NSText.copy(_:)), "c"), (L("粘贴"), #selector(NSText.paste(_:)), "v"), (L("全选"), #selector(NSText.selectAll(_:)), "a")])
        sub(L("窗口"), [(L("关闭"), #selector(NSWindow.performClose(_:)), "w"), (L("最小化"), #selector(NSWindow.performMiniaturize(_:)), "m")])
        return main
    }
}

let args = CommandLine.arguments
Language.now = .pick(UserDefaults.standard.string(forKey: "language")) // 从命令行加 -language en 也可以
if args.contains(ScanWorker.flag) { // 扫描时启动的另一个自己：不显示任何东西，扫完就结束
    Task { await ScanWorker.main(); exit(0) }
    dispatchMain()
}
if args.contains(AssistantWorker.flag) { // 助手回答一句话时启动的另一个自己
    Task { await AssistantWorker.main(); exit(0) }
    dispatchMain()
}
let app = NSApplication.shared
#if DEBUG
if let i = args.firstIndex(of: "--nap") { MainActor.assumeIsolated { nap(stubborn: args.dropFirst(i + 1).first == "stubborn") } }
if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
    app.setActivationPolicy(.prohibited)
    MainActor.assumeIsolated { snapshot(args[i + 1], i + 2 < args.count && !args[i + 2].hasPrefix("-") ? args[i + 2] : nil).forEach { print("still Chinese —", $0) } }
    exit(0)
}
if let i = args.firstIndex(of: "--peek") {
    app.setActivationPolicy(.prohibited)
    Task { @MainActor in await peek(Array(args.dropFirst(i + 1))); exit(0) }
    app.run()
}
if let i = args.firstIndex(of: "--bench") {
    app.setActivationPolicy(.prohibited)
    Task { @MainActor in await bench(i + 1 < args.count ? args[i + 1] : nil); exit(0) }
    app.run()
}
if let i = args.firstIndex(of: "--uitest") {
    app.setActivationPolicy(.prohibited) // 用 .accessory 的话，从终端启动时会抢走焦点
    let part = i + 1 < args.count ? args[i + 1] : nil
    if part == "launch" { let t = MainActor.assumeIsolated { LaunchTest() }; app.delegate = t; withExtendedLifetime(t) { app.run() } }
    Task { @MainActor in exit(await uiTest(part)) }
    app.run()
}
#else
// 正式版没有这些检查。不拦住的话，会真的再打开一份日历
if args.contains(where: ["--uitest", "--snapshot", "--bench", "--peek", "--nap"].contains) { print("only in the debug build"); exit(2) }
#endif
if let i = args.firstIndex(of: "--connect-mail"), i + 1 < args.count {
    app.setActivationPolicy(.prohibited)
    let id = args.firstIndex(of: "--client-id").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
    Task { exit(await connectFromCommandLine(args[i + 1], clientID: id)) }
    app.run()
}
if let i = args.firstIndex(of: "--forwarded-to"), i + 1 < args.count {
    app.setActivationPolicy(.prohibited)
    Task { exit(await forwardFromCommandLine(args[i + 1])) }
    app.run()
}
let demo = args.contains("--demo")
if args.contains("--autostart") { // 安装脚本用：写好自动启动的设置就结束
    do { try Autostart.set(true); exit(0) } catch { print(error.localizedDescription); exit(1) }
}
if !demo && !Autostart.isOnlyInstance() {
    if !AppDelegate.startedBySystem { // 已经在运行：让它显示大窗口
        DistributedNotificationCenter.default().postNotificationName(AppDelegate.openRequest, object: nil, userInfo: nil, deliverImmediately: true)
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
    }
    exit(0)
}
app.setActivationPolicy(.accessory)
let delegate = MainActor.assumeIsolated { AppDelegate(demo: demo) }
app.delegate = delegate
#if DEBUG
if args.contains("--quiet") { MainActor.assumeIsolated { delegate.quiet = true } } // 测试用：窗口都放到屏幕外
#endif
// app.delegate 是弱引用，必须在运行期间一直持有它
withExtendedLifetime(delegate) { app.run() }
