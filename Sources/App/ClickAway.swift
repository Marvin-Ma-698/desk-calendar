import AppKit
import SwiftUI

extension NSWindow {
    /// 我们自己的窗口：桌面上的卡片、大窗口、设置、助手、别的小窗口。系统弹出来的日期选择、菜单、输入法候选框不算
    var isOurs: Bool { styleMask.contains(.titled) || self is CardWindow || self is ChatWindow || collectionBehavior.contains(.stationary) }
    /// 自己，或者从 w 里弹出来的（原文气泡、删除前的确认）
    func belongs(to w: NSWindow) -> Bool {
        var x: NSWindow? = self
        while let y = x { if y === w { return true }; x = y.sheetParent ?? y.parent }
        return false
    }
}

extension View {
    /// 点了这个窗口以外的地方。只看鼠标点在哪里，系统不要求任何权限
    func onClickAway(_ f: @escaping () -> Void) -> some View { background(ClickAway(away: f)) }
}

private struct ClickAway: NSViewRepresentable {
    let away: () -> Void
    func makeNSView(context: Context) -> ClickWatcher { let v = ClickWatcher(); v.away = away; return v }
    func updateNSView(_ v: ClickWatcher, context: Context) { v.away = away }
    static func dismantleNSView(_ v: ClickWatcher, coordinator: ()) { v.stop() }
}

/// 窗口开着的时候留意鼠标，关了就不看
final class ClickWatcher: NSView {
    var away: () -> Void = {}
    private var watching: [Any] = [], closing: NSObjectProtocol?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow(); stop()
        guard let w = window else { return }
        let kinds: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        // 点了我们自己的窗口
        watching = [NSEvent.addLocalMonitorForEvents(matching: kinds) { [weak self] e in MainActor.assumeIsolated { self?.clicked(e) ?? false } ? nil : e },
                    // 点了别的 app 或者桌面。测试时（.prohibited）不看：那是用户自己在用鼠标
                    NSApp.activationPolicy() == .prohibited ? nil : NSEvent.addGlobalMonitorForEvents(matching: kinds) { [weak self] e in
                        let p = e.locationInWindow, n = e.clickCount
                        MainActor.assumeIsolated { self?.clickedOutside(p, n) }
                    }].compactMap { $0 }
        closing = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: nil) { [weak self] _ in MainActor.assumeIsolated { self?.stop() } }
    }
    func stop() {
        watching.forEach(NSEvent.removeMonitor); watching = []
        if let c = closing { NotificationCenter.default.removeObserver(c); closing = nil }
    }

    /// 开着，而且没有正在问“要不要删除”
    private var open: NSWindow? { window.flatMap { $0.isVisible && $0.attachedSheet == nil ? $0 : nil } }
    /// 返回 true：这一下只用来关窗口，不再往下传
    private func clicked(_ e: NSEvent) -> Bool {
        // 双击的第二下不算：双击“新建”时，第二下会落在刚打开的窗口外面
        guard let w = open, let x = e.window, e.clickCount <= 1, x.isOurs, !x.belongs(to: w) else { return false }
        away()
        return x === w.sheetParent
    }
    /// p 是屏幕坐标；layer 查那里最上面的窗口在第几层，用到时才查
    func clickedOutside(_ p: NSPoint, _ count: Int, layer: @MainActor (NSPoint) -> Int? = WallpaperController.layer) {
        // 普通窗口和桌面在第 0 层和下面；菜单栏、程序坞、输入法的候选框在上面，点它们不算
        if open != nil, count <= 1, let l = layer(p), l <= 0 { away() }
    }
}
