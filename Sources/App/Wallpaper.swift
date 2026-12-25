import AppKit
import Combine
import Core
import SwiftUI

/// 左右两侧的卡片在一个屏幕上的位置，原点在左上角。
struct WallLayout: Equatable {
    static let edge: CGFloat = 40, gap: CGFloat = 16
    /// 窗口比卡片大一圈，用来画阴影
    static let margin: CGFloat = 26
    var side: CGRect
    var board: CGRect?, boardScale: CGFloat = 1
    /// 日历下面的一条：AI 的额度和工作区。和日历在同一个窗口里
    var strip: CGRect?

    init(_ s: CGSize, scale: CGFloat, showBoard: Bool, showAI: Bool = false) {
        // 上面让开菜单栏，下面让开程序坞。屏幕很高时不拉满，放在中间
        let big = max(1, scale), room = s.height - 60 - 96, h = min(room, 980 * big), y = 60 + ((room - h) / 2).rounded()
        side = CGRect(x: Self.edge, y: y, width: SideColumn.width * scale, height: h)
        guard showBoard || showAI else { return }
        // 右边给桌面图标留位置：尽量留三列，不够宽就少留，至少留一列。实在放不下就不显示。
        let x = side.maxX + Self.gap * scale
        for (keep, least) in [(356, 900), (244, 700), (132, 560)] as [(CGFloat, CGFloat)] where s.width - x - keep >= least {
            let w = min(s.width - x - keep, 1240 * big)
            boardScale = min(scale, max(1, w / 760))
            let low = showAI ? (AIStrip.height * boardScale).rounded() : 0, up = h - (showAI ? low + Self.gap * boardScale : 0)
            if showAI { strip = CGRect(x: x, y: y + h - low, width: w, height: low) }
            if showBoard { board = CGRect(x: x, y: y, width: w, height: up) }
            return
        }
    }
    /// 右边的窗口要多大
    var right: CGRect? { board.map { b in strip.map(b.union) ?? b } ?? strip }
}

/// 右边的窗口：日历，下面是 AI 的额度和工作区
struct RightColumn: View {
    @EnvironmentObject var model: AppModel
    let clock: Clock, layout: WallLayout
    /// 一打开就是年历，画图用
    var year = false
    let act: (WallAction) -> Void
    var body: some View {
        VStack(spacing: WallLayout.gap * layout.boardScale) {
            if let b = layout.board { BoardCard(cal: model.calendar, clock: clock, k: layout.boardScale, year: year, act: act).frame(height: b.height) }
            if let s = layout.strip { AIStrip(ai: model.ai, clock: clock, k: layout.boardScale, act: act).frame(height: s.height) }
        }
    }
}

/// 背景选“纯色”时铺满屏幕的底色
struct PlainBack: View { var body: some View { LinearGradient(colors: [Ink.fill, Ink.line], startPoint: .top, endPoint: .bottom) } }

/// app 平时不在前台，第一次点击也要直接生效
final class ClickHost<V: View>: NSHostingView<V> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// 一个屏幕上的几个窗口。访达的桌面窗口铺满屏幕，在它下面的窗口收不到点击，所以要能点的都在图标上面。
@MainActor final class Wall {
    let screen: NSRect
    /// 背景选“纯色”时才有：铺满屏幕，在系统壁纸之上、桌面图标之下。保留系统壁纸时不建，全屏的透明窗口也占内存
    fileprivate(set) var base: NSWindow?
    /// 左侧：日程、AI 助手和邮箱
    let side: NSWindow
    /// 右侧：月历或年历，下面是 AI 的额度和工作区。平时在图标上面；用户去点图标时让到图标下面，免得挡住展开的图标
    let board: NSWindow
    /// 日历让开后，点它让日历回来。用到时才建
    fileprivate(set) var back: NSWindow?
    fileprivate(set) var layout: WallLayout?
    fileprivate(set) var aside = false
    /// 让开之后，用户又点了日历所在的地方：那里多半有图标，不要自动盖回去
    fileprivate var covered = false

    fileprivate init(_ r: NSRect) { screen = r; side = Self.window(r, WallpaperController.above); board = Self.window(r, WallpaperController.above) }
    fileprivate static func window(_ r: NSRect, _ level: Int) -> NSWindow {
        let w = NSWindow(contentRect: r, styleMask: .borderless, backing: .buffered, defer: true)
        w.level = NSWindow.Level(rawValue: level)
        // 只在桌面上，不进别的 app 全屏的空间。进了的话，从全屏切回桌面时，系统要等切换的动画全部结束才把它画出来，要一两秒
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false
        w.depthLimit = .twentyfourBitRGB // 广色域屏幕上默认用 16 位色彩，画出来的内容要多占一倍内存
        w.isReleasedWhenClosed = false; w.canHide = false
        w.allowsToolTipsWhenApplicationIsInactive = true
        return w
    }
    var windows: [NSWindow] { [base, side, board, back].compactMap { $0 } }
    /// 去掉四周阴影之后，日历卡片在屏幕上的位置
    var card: NSRect { board.frame.insetBy(dx: WallLayout.margin, dy: WallLayout.margin) }
}

@MainActor final class WallpaperController {
    /// 紧贴图标下面。不能用“桌面层 + 1”：系统在那一层放了不透明的窗口，会把壁纸盖住。
    static let below = Int(CGWindowLevelForKey(.desktopIconWindow)) - 1
    static let above = Int(CGWindowLevelForKey(.desktopIconWindow)) + 2
    private(set) var walls: [Wall] = []
    let clock = Clock()
    /// 看得见桌面吗。看不见时停掉时钟，也不留意鼠标
    private(set) var visible = false
    /// 桌面重新露出来时要做的事
    var onSeen: () -> Void = {}
    private var clicks: Any?, bag = Set<AnyCancellable>()
    /// 菜单栏现在是深是浅。菜单栏上的字会跟着壁纸变色，看它就知道壁纸的深浅，不用去读壁纸
    var bar: () -> NSAppearance? = { nil }
    private var sensing: Task<Void, Never>?
    private let model: AppModel
    /// 第二个参数是点击的位置，弹出的小窗口放在它旁边
    private let act: (WallAction, NSRect) -> Void
    /// 仅测试用：把窗口整体移到屏幕外
    var shift: CGFloat = 0

    init(_ m: AppModel, act: @escaping (WallAction, NSRect) -> Void) {
        model = m; self.act = act
        func on(_ n: Notification.Name, _ center: NotificationCenter = .default, _ f: @escaping @MainActor (WallpaperController, Notification) -> Void) {
            center.later(n) { [weak self] x in if let self { f(self, x) } }
        }
        // 屏幕没变时系统也会发这个通知，不必重建
        on(NSApplication.didChangeScreenParametersNotification) { c, _ in if c.screens != c.walls.map(\.screen) { c.rebuild() } }
        on(NSWindow.didChangeOcclusionStateNotification) { c, _ in c.look() }
        on(UserDefaults.didChangeNotification) { c, _ in c.walls.forEach(c.arrange) }
        on(.NSSystemClockDidChange) { c, _ in if c.visible { c.clock.run(true) } }
        on(NSWorkspace.didActivateApplicationNotification, NSWorkspace.shared.notificationCenter) { c, n in
            c.model.calendar.refreshAccess() // 可能刚从系统设置里打开权限回来
            if (n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier != "com.apple.finder" { c.leftDesktop() }
        }
        clock.$now.dropFirst().sink { [weak m] t in m?.ai.tick(t); m?.memory.tick() }.store(in: &bag)
        m.calendar.$access.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in if let self { self.walls.forEach(self.arrange) } }.store(in: &bag)
    }

    private var screens: [NSRect] { UserDefaults.standard.object(forKey: "wpEnabled") as? Bool ?? true ? NSScreen.screens.map { $0.frame.offsetBy(dx: shift, dy: 0) } : [] }

    func rebuild() {
        walls.flatMap(\.windows).forEach { $0.orderOut(nil); $0.contentView = nil }
        walls = screens.map(Wall.init)
        for w in walls {
            let act: (WallAction) -> Void = { [weak self, weak w] a in
                if let w { self?.act(a, NSRect(x: w.side.frame.minX, y: NSEvent.mouseLocation.y, width: w.side.frame.width - WallLayout.margin, height: 0)) }
            }
            w.side.contentView = Self.host(ClickHost(rootView: Skinned(desk: true) { [model, clock] in SideColumn(cal: model.calendar, clock: clock, act: act).padding(WallLayout.margin).environmentObject(model) }))
            arrange(w)
        }
        look()
    }

    /// 桌面露出来了，还是全被别的窗口挡住了
    private func look() { seen(walls.contains { $0.windows.contains { $0.isVisible && $0.occlusionState.contains(.visible) } }) }
    func seen(_ on: Bool) {
        guard on != visible else { return }
        visible = on; clock.run(on); follow(); model.memory.run(on)
        if let c = clicks { NSEvent.removeMonitor(c); clicks = nil }
        guard on else { return }
        // 只看鼠标点在哪里，系统不要求任何权限
        clicks = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] e in
            let p = e.locationInWindow
            MainActor.assumeIsolated { self?.clickedOutside(p) }
        }
        sense(); onSeen()
    }
    /// 记下壁纸是深是浅，透明的卡片按它选深色还是浅色。等一秒，变稳了再算；全屏时菜单栏总是黑的，不算
    func sense() {
        sensing?.cancel()
        sensing = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, let self, self.visible, let n = self.bar()?.bestMatch(from: [.aqua, .darkAqua, .vibrantLight, .vibrantDark]) else { return }
            let night = n == .darkAqua || n == .vibrantDark, d = UserDefaults.standard
            if d.object(forKey: "deskDark") as? Bool != night { d.set(night, forKey: "deskDark") }
        }
    }

    /// 看得见 AI 那几张卡片时，才去留意额度和工作区
    private func follow() { model.ai.run(visible && walls.contains { $0.layout?.strip != nil }) }

    /// 按现在的设置和权限摆放窗口
    private func arrange(_ w: Wall) {
        let d = UserDefaults.standard, plain = d.string(forKey: "wpBackground") == "plain"
        if plain != (w.base != nil) {
            w.base?.orderOut(nil); w.base = nil
            if plain {
                let b = Wall.window(w.screen, Self.below)
                b.ignoresMouseEvents = true; b.contentView = Self.host(NSHostingView(rootView: PlainBack())); b.orderFront(nil); w.base = b
                if w.aside { stack(w, aside: true) }
            }
        }
        let tone = Skin.tone
        for x in [w.side, w.board] where x.appearance?.name != tone { x.appearance = tone.flatMap(NSAppearance.init(named:)) }
        Ink.theme = .chosen // 下面的高度和主题有关
        let l = WallLayout(w.screen.size, scale: d.object(forKey: "wpScale") as? Double ?? 1, showBoard: (d.object(forKey: "wpBoard") as? Bool ?? true) && model.calendar.access == .granted,
                           showAI: AIStatus.wanted && (model.demo || AIStatus.installed))
        guard l != w.layout else { return }
        func rect(_ r: CGRect) -> NSRect { NSRect(x: w.screen.minX + r.minX, y: w.screen.maxY - r.maxY, width: r.width, height: r.height).insetBy(dx: -WallLayout.margin, dy: -WallLayout.margin) }
        w.side.setFrame(rect(l.side), display: true); w.side.orderFront(nil)
        if let r = l.right {
            let act: (WallAction) -> Void = { [weak self] a in let p = NSEvent.mouseLocation; self?.act(a, NSRect(x: p.x - 40, y: p.y, width: 80, height: 0)) }
            w.board.contentView = Self.host(ClickHost(rootView: Skinned(desk: true) { [model, clock] in RightColumn(clock: clock, layout: l, act: act).padding(WallLayout.margin).environmentObject(model) }))
            w.board.setFrame(rect(r), display: true)
        } else { w.board.contentView = nil }
        let had = w.layout?.strip != nil
        w.layout = l
        if had != (l.strip != nil) { follow() }
        stack(w, aside: w.aside)
    }

    /// 把日历放到图标上面，或者让到图标下面
    private func stack(_ w: Wall, aside: Bool) {
        guard w.layout?.right != nil else { w.aside = false; w.board.orderOut(nil); w.back?.orderOut(nil); return }
        w.aside = aside; w.covered = false
        w.board.level = NSWindow.Level(rawValue: aside ? Self.below : Self.above)
        w.board.ignoresMouseEvents = aside
        w.board.alphaValue = aside ? 0.6 : 1
        w.board.order(.above, relativeTo: aside ? w.base?.windowNumber ?? 0 : 0)
        guard aside else { w.back?.orderOut(nil); return }
        let b = w.back ?? {
            let b = Wall.window(.zero, Self.above), h = ClickHost(rootView: Skinned { BackButton { [weak self, weak w] in if let w { self?.stack(w, aside: false) } } })
            b.setContentSize(h.fittingSize); b.contentView = Self.host(h); w.back = b; return b
        }()
        b.setFrameOrigin(NSPoint(x: w.card.midX - b.frame.width / 2, y: w.card.maxY - b.frame.height - 16))
        b.orderFront(nil)
    }

    /// 点了别的 app 的窗口，或者桌面。p 是屏幕坐标；onIcons 判断是不是点在访达的桌面上，用到时才查。
    func clickedOutside(_ p: NSPoint, onIcons: @MainActor (NSPoint) -> Bool = WallpaperController.hitsDesktop) {
        for w in walls where w.screen.contains(p) && w.layout?.right != nil {
            if w.aside { if w.card.contains(p) && onIcons(p) { w.covered = true } }
            else if p.x > w.card.maxX && onIcons(p) { stack(w, aside: true) }
        }
    }
    /// 用户转去用别的 app
    func leftDesktop() { for w in walls where w.aside && !w.covered { stack(w, aside: false) } }

    static func hitsDesktop(_ p: NSPoint) -> Bool { layer(p) == Int(CGWindowLevelForKey(.desktopIconWindow)) }
    /// 屏幕上这一点最上面的窗口在第几层
    static func layer(_ p: NSPoint) -> Int? {
        let n = NSWindow.windowNumber(at: p, belowWindowWithWindowNumber: 0)
        let i = n > 0 ? CGWindowListCopyWindowInfo(.optionIncludingWindow, CGWindowID(n)) as? [[String: Any]] : nil
        return i?.first?[kCGWindowLayer as String] as? Int
    }

    private static func host<V: View>(_ h: NSHostingView<V>) -> NSView {
        h.sizingOptions = [] // 否则窗口会缩成内容的大小
        return h
    }
}

private struct BackButton: View {
    @Environment(\.skin) private var skin
    let act: () -> Void
    var body: some View {
        Button(action: act) {
            Label(L("切回日历"), systemImage: "calendar").font(12.5, .medium).foregroundStyle(skin.tint.on).fixedSize()
                .padding(.horizontal, 13).padding(.vertical, 6).background(Capsule().fill(skin.tint.fill)).contentShape(Capsule())
        }.buttonStyle(.plain).help(L("日历现在在桌面图标下面，点这里把它放回上面"))
    }
}
