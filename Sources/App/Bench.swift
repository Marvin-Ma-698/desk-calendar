#if DEBUG
import AppKit
import SwiftUI

/// --bench [项目]：在屏幕外用示例数据打开真实的窗口，量内存和处理器时间。不激活 app，也不接触真实数据。
@MainActor func bench(_ part: String?) async {
    setvbuf(stdout, nil, _IONBF, 0)
    func footprint() -> (now: Double, peak: Double) {
        var i = task_vm_info_data_t(), n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        _ = withUnsafeMutablePointer(to: &i) { p in p.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) } }
        return (Double(i.phys_footprint) / 1048576, Double(i.ledger_phys_footprint_peak) / 1048576)
    }
    func cpu() -> Double { var r = rusage(); getrusage(RUSAGE_SELF, &r); return Double(r.ru_utime.tv_sec + r.ru_stime.tv_sec) * 1000 + Double(r.ru_utime.tv_usec + r.ru_stime.tv_usec) / 1000 }
    func pump(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)) }
    var last = cpu()
    func say(_ t: String) { let f = footprint(), c = cpu(); print(t.padding(toLength: 26, withPad: " ", startingAt: 0), String(format: "%6.1f MB  peak %6.1f  cpu %7.1f ms", f.now, f.peak, c - last)); last = cpu() }
    func window(_ s: CGSize, _ v: some View) -> NSWindow {
        let w = NSWindow(contentRect: NSRect(origin: NSPoint(x: -6000, y: 0), size: s), styleMask: .borderless, backing: .buffered, defer: false)
        w.depthLimit = .twentyfourBitRGB; w.isReleasedWhenClosed = false; w.isOpaque = false; w.backgroundColor = .clear; w.contentView = NSHostingView(rootView: v); w.orderBack(nil); return w
    }
    let hold = CommandLine.arguments.contains("--hold") // 停住，方便用系统工具从外面看
    let clock = Clock(), m = AppModel(demo: true), board = CGSize(width: 964, height: 878)
    await pump(0.5); say("空壳")
    var w: NSWindow?
    switch part {
    case "plain": w = window(board, Color.white.padding(26))
    case "side": w = window(CGSize(width: 352, height: 878), SideColumn(cal: m.calendar, clock: clock) { _ in }.padding(26).environmentObject(m))
    case "month": w = window(board, BoardCard(cal: m.calendar, clock: clock) { _ in }.padding(26))
    case "year": w = window(board, BoardCard(cal: m.calendar, clock: clock, year: true) { _ in }.padding(26))
    case "main": w = window(CGSize(width: 1240, height: 800), MainView(cal: m.calendar).environmentObject(m))
    case "text": w = window(board, VStack { Text("你好 abc 123").font(13); Text("十二月").font(20, .semibold) }.padding(26))
    case "mini": w = window(board, VStack { Text("你好 abc 123").font(13); Image(systemName: "chevron.left"); Button("今天") {}.buttonStyle(Ghost()).help("x") }.padding(26))
    case "scan": // 扫描一遍：进度变很多次，日历刷新几次
        let c = WallpaperController(m) { _, _ in }; c.shift = -6000; c.rebuild(); await pump(1.5); say("壁纸，月")
        for i in 1...300 { m.rehearse("文件：第 \(i * 10) / 3000 个"); await pump(0.01) }
        say("进度变了 300 次"); m.rehearse(nil); let all = m.calendar.events
        for i in 1...12 { m.calendar.rehearse(Array(all.dropLast(i % 2))); await pump(0.05) }
        await pump(1); say("日历刷新 12 次"); malloc_zone_pressure_relief(nil, 0); await pump(0.5); say("归还空闲内存以后"); return withExtendedLifetime(c) {}
    case "use": // 平时用一圈：每样打开、关掉，看各留下多少
        let c = WallpaperController(m) { _, _ in }; c.shift = -6000; c.rebuild(); await pump(1.5); say("壁纸，月"); m.chat.findTools()
        var kept: [NSWindow] = []; let keep = CommandLine.arguments.contains("--keep") // 关掉的窗口还留着，看它的底图占多少
        func visit(_ n: String, _ s: CGSize, _ v: @autoclosure () -> some View) async {
            let w = window(s, v().environmentObject(m)); if keep { kept.append(w) }; await pump(0.6); say("打开 " + n); w.contentView = NSView(); w.orderOut(nil); await pump(0.3); malloc_zone_pressure_relief(nil, 0); await pump(0.3); say("关掉 " + n)
        }
        for _ in 1...(keep ? 1 : 2) {
            await visit("大窗口", CGSize(width: 1240, height: 800), MainView(cal: m.calendar)); await visit("设置", CGSize(width: 560, height: 672), SettingsView(chat: m.chat))
            await visit("助手", CGSize(width: ChatPanel.width, height: ChatPanel.height), ChatPanel(chat: m.chat, cal: m.calendar)); await visit("内存", CGSize(width: 380, height: 600), MemoryCard(memory: m.memory, ai: m.ai, close: {}))
        }
        return withExtendedLifetime((c, kept)) {}
    case "both":
        let a = window(CGSize(width: 352, height: 878), SideColumn(cal: m.calendar, clock: clock) { _ in }.padding(26).environmentObject(m))
        let b = window(board, BoardCard(cal: m.calendar, clock: clock) { _ in }.padding(26))
        await pump(1.5); say("两张卡片"); if hold { await pump(25) }
        return withExtendedLifetime((a, b)) {}
    default:
        let c = WallpaperController(m) { _, _ in }; c.shift = -6000; c.rebuild()
        await pump(1.5); say("壁纸，月"); print(c.walls.count, "个屏幕", c.walls.map { $0.windows.map(\.frame.size) }); if hold { await pump(25) }
        for i in 1...60 { c.clock.set(Date().addingTimeInterval(Double(i) * 60)); await pump(0.02) }
        say("走 60 分钟"); return withExtendedLifetime(c) {}
    }
    await pump(1.5); say(part!); if hold { await pump(25) }
    w?.contentView = nil; w?.orderOut(nil); w = nil
    await pump(1); say("关掉以后")
    malloc_zone_pressure_relief(nil, 0); say("归还空闲内存以后")
}
#endif
