import AppKit
import Core
import SwiftUI

/// 从某个月起连续 12 个月的小日历，大窗口和桌面共用。
/// 日期是自己画的：用 SwiftUI 给 365 天各建一个视图，要多占 30 多 MB 内存。
struct YearGrid: NSViewRepresentable {
    @ObservedObject var cal: CalendarStore
    let start: Date, today: Date
    let layout: Layout
    /// 双击了日期（.day），或者点了月份标题（.month）
    let pick: (Date, ViewMode) -> Void
    @Environment(\.skin) private var skin

    struct Layout: Equatable {
        var cols: Int, cell: CGSize, gap: CGFloat
        static let title: CGFloat = 26, header: CGFloat = 46 // 月份标题；月份标题 + 星期行
        var rows: Int { 12 / cols }
        /// 上下两个月之间空多少
        var rowGap: CGFloat { gap * 0.7 }
        var month: CGSize { CGSize(width: 7 * cell.width, height: Self.header + 6 * cell.height) }
        var size: CGSize { CGSize(width: CGFloat(cols) * (month.width + gap) - gap, height: CGFloat(rows) * (month.height + rowGap) - rowGap) }
        /// 在给定空间里选格子最大的排法；scrolls 为 true 时高度不够可以滚动
        static func best(in s: CGSize, gap: CGFloat, maxCell: CGFloat, minCell: CGFloat, scrolls: Bool) -> Layout? {
            [4, 3, 2, 6].compactMap { n -> Layout? in
                let rows = CGFloat(12 / n)
                let w = min(maxCell, (s.width - CGFloat(n - 1) * gap) / CGFloat(n * 7))
                var h = min(w * 1.2, ((s.height - (rows - 1) * gap * 0.7) / rows - header) / 6)
                if scrolls { h = max(h, minCell) }
                guard w >= minCell, h >= minCell else { return nil }
                return Layout(cols: n, cell: CGSize(width: w, height: h), gap: gap)
            }.max { min($0.cell.width, $0.cell.height) < min($1.cell.width, $1.cell.height) }
        }
    }

    func makeNSView(context: Context) -> YearCanvas { YearCanvas() }
    func sizeThatFits(_ p: ProposedViewSize, nsView: YearCanvas, context: Context) -> CGSize? { layout.size }
    func updateNSView(_ v: YearCanvas, context: Context) {
        let c = Calendar.current, s = c.dateInterval(of: .month, for: start)!.start, t = c.startOfDay(for: today)
        v.show((0..<12).map { MonthPage(c.date(byAdding: .month, value: $0, to: s)!, first: $0 == 0, today: t, cal, skin) }, layout, skin, pick)
    }
}

/// 年历里一个月的内容
struct MonthPage: Equatable {
    /// fills：有要做的事时涂满的颜色，最多两种；inks：压在每种颜色上的字；off：公共假期，数字和边是橙色；joined：同一件事延续到第二天，和右边一格连起来
    struct Day: Equatable { var date: Date, today: Bool, past: Bool, fills: [NSColor], inks: [NSColor], off: Bool, joined: Bool, tip: String }
    var date: Date, title: String, current: Bool, lead: Int, days: [Day]

    @MainActor init(_ m: Date, first: Bool, today: Date, _ cal: CalendarStore, _ skin: Skin = Skin()) {
        let c = Calendar.current
        date = m; current = c.isDate(m, equalTo: today, toGranularity: .month)
        title = (first || c.component(.month, from: m) == 1 ? Fmt.ym : Fmt.m).string(from: m)
        lead = (c.component(.weekday, from: m) - c.firstWeekday + 7) % 7
        days = (0..<c.range(of: .day, in: .month, for: m)!.count).map { n in
            let d = c.date(byAdding: .day, value: n, to: m)!, ev = cal.on(d), own = ev.filter { !$0.isNote }, looks = own.map(\.look).reduce(into: [Look]()) { a, l in if a.count < 2 && !a.contains(where: { $0.code == l.code }) { a.append(l) } }
            return Day(date: d, today: d == today, past: d < today, fills: looks.map(\.fill), inks: looks.map { skin.ink($0).ns }, off: ev.contains { $0.holiday?.work == false },
                       joined: own.count == 1 && own[0].manyDays && c.startOfDay(for: own[0].allDay ? own[0].end : own[0].end.addingTimeInterval(-1)) > d, tip: ([DayMark(ev).tip].filter { !$0.isEmpty } + ev.filter { $0.holiday == nil }.prefix(12).map(\.tip)).joined(separator: "\n"))
        }
    }
}

final class YearCanvas: NSView {
    private let months = (0..<12).map { _ in MonthCanvas() }
    override var isFlipped: Bool { true }
    init() { super.init(frame: .zero); months.forEach(addSubview) }
    required init?(coder: NSCoder) { fatalError() }

    func show(_ pages: [MonthPage], _ l: YearGrid.Layout, _ skin: Skin, _ pick: @escaping (Date, ViewMode) -> Void) {
        for (i, m) in months.enumerated() {
            m.frame = CGRect(origin: CGPoint(x: CGFloat(i % l.cols) * (l.month.width + l.gap), y: CGFloat(i / l.cols) * (l.month.height + l.rowGap)), size: l.month)
            m.pick = pick; m.skin = skin; m.cell = l.cell; m.page = pages[i]
        }
    }
}

final class MonthCanvas: NSView {
    var page: MonthPage? { didSet { if page != oldValue { reset() } } }
    var cell = CGSize.zero { didSet { if cell != oldValue { reset() } } }
    var skin = Skin() { didSet { if skin != oldValue { needsDisplay = true } } }
    private var tint: Tint { skin.tint }
    var pick: (Date, ViewMode) -> Void = { _, _ in }
    /// 鼠标停在哪里、按在哪里。-1 是月份标题，0 起是第几天
    private var over: Int? { didSet { if over != oldValue { needsDisplay = true } } }
    private var pressed: Int?
    private static let names = [Language.zh, .en].map { l in var c = Calendar.current; c.locale = l.locale; return c.veryShortStandaloneWeekdaySymbols }
    private static var weekdays: [String] { names[Language.now == .zh ? 0 : 1] }
    private static let titleFont = NSFont.systemFont(ofSize: 15, weight: .bold)

    init() {
        super.init(frame: .zero)
        // 用着别的 app 时，鼠标移到桌面上也要有反应
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        setAccessibilityElement(true); setAccessibilityRole(.group)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); needsDisplay = true }

    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { paintLayer(paint) }

    private func reset() {
        needsDisplay = true; removeAllToolTips()
        guard let p = page, cell.width > 0 else { return }
        setAccessibilityLabel(p.title); addToolTip(rect(-1), owner: self, userData: nil)
        for (i, d) in p.days.enumerated() where !d.tip.isEmpty { addToolTip(rect(i), owner: self, userData: nil) }
    }
    @objc func view(_ v: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint, userData: UnsafeMutableRawPointer?) -> String {
        guard let i = hit(point) else { return "" }
        return i < 0 ? L("查看这个月") : page!.days[i].tip
    }

    private var inset: CGFloat { max(0, cell.width / 2 - 7) } // 标题和下面的日期对齐
    private func rect(_ i: Int) -> NSRect {
        guard let p = page else { return .zero }
        if i < 0 { return NSRect(x: 0, y: 0, width: inset + (p.title as NSString).size(withAttributes: [.font: Self.titleFont]).width + 8, height: YearGrid.Layout.title) }
        let n = i + p.lead
        return NSRect(x: CGFloat(n % 7) * cell.width, y: YearGrid.Layout.header + CGFloat(n / 7) * cell.height, width: cell.width, height: cell.height)
    }
    private func hit(_ q: NSPoint) -> Int? {
        guard let p = page, cell.width > 0, bounds.contains(q) else { return nil }
        if rect(-1).contains(q) { return -1 }
        let i = Int((q.y - YearGrid.Layout.header) / cell.height) * 7 + Int(q.x / cell.width) - p.lead
        return q.y >= YearGrid.Layout.header && p.days.indices.contains(i) ? i : nil
    }
    private func hit(_ e: NSEvent) -> Int? { hit(convert(e.locationInWindow, from: nil)) }
    override func mouseMoved(with e: NSEvent) { over = hit(e) }
    override func mouseEntered(with e: NSEvent) { over = hit(e) }
    override func mouseExited(with e: NSEvent) { over = nil }
    override func mouseDown(with e: NSEvent) { pressed = hit(e) }
    override func mouseUp(with e: NSEvent) {
        defer { pressed = nil }
        guard let p = page, let i = pressed, i == hit(e) else { return }
        if i < 0 { pick(p.date, .month) } else if e.clickCount == 2 { pick(p.days[i].date, .day) }
    }

    private func paint(_ g: CGContext) {
        guard let p = page else { return }
        func text(_ s: String, _ f: NSFont, _ c: NSColor, center: NSPoint) {
            let a = NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: c]), z = a.size()
            lit(c) { a.draw(at: NSPoint(x: center.x - z.width / 2, y: center.y - z.height / 2)) }
        }
        // 卡片透明时，字后面垫一圈光：浅色的字垫黑的，深色的字垫白的
        func lit(_ c: NSColor, _ draw: () -> Void) {
            guard let halo = skin.nsHalo?.usingColorSpace(.sRGB), let c = c.usingColorSpace(.sRGB) else { return draw() }
            let bright = c.redComponent + c.greenComponent + c.blueComponent > 1.5
            g.saveGState(); g.setShadow(offset: .zero, blur: 5, color: (bright ? NSColor.black : .white).withAlphaComponent(halo.alphaComponent).cgColor); draw(); draw(); g.restoreGState()
        }
        func box(_ r: NSRect, _ c: NSColor, _ radius: CGFloat) { c.setFill(); NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill() }
        // 本月的标题是主题色的底
        let a = NSAttributedString(string: p.title, attributes: [.font: Self.titleFont, .foregroundColor: p.current ? tint.nsOn : skin.nsText]), z = a.size(), at = NSPoint(x: inset, y: (YearGrid.Layout.title - z.height) / 2)
        if p.current || over == -1 { box(NSRect(x: max(0, at.x - 8), y: at.y - 2, width: z.width + 16, height: z.height + 4), p.current ? tint.nsFill : Ink.nsFill, (z.height + 4) / 2) }
        if p.current { a.draw(at: at) } else { lit(skin.nsText) { a.draw(at: at) } }
        for i in 0..<7 { text(Self.weekdays[(Calendar.current.firstWeekday - 1 + i) % 7], .systemFont(ofSize: 10.5, weight: skin.isPlain ? .regular : .medium), skin.nsFaint, center: NSPoint(x: (CGFloat(i) + 0.5) * cell.width, y: (YearGrid.Layout.title + YearGrid.Layout.header) / 2)) }
        let side = min(cell.width, cell.height), size = min(15, max(10, side * 0.42)), box1 = side - max(3, side * 0.12), radius = box1 * 0.3
        let font = [NSFont.Weight.regular, .bold].map { NSFont.monospacedDigitSystemFont(ofSize: size, weight: $0) }
        for (i, d) in p.days.enumerated() {
            // 连续几天的同一件事连成一条：靠近的那一边伸到格子边上，不画圆角
            func link(_ a: Int) -> Bool { p.days.indices.contains(a) && p.days.indices.contains(a + 1) && p.days[a].joined && !p.days[a].today && !p.days[a + 1].today && (a + p.lead) % 7 < 6 }
            let c = rect(i), left = link(i - 1), right = link(i), x0 = left ? c.minX : c.midX - box1 / 2, x1 = right ? c.maxX : c.midX + box1 / 2
            // 公共假期是一个浅橙色的框；那天有日程时，色块放在框里面，两样都看得到
            let full = !d.fills.isEmpty, framed = d.off && !d.past, frame = NSRect(x: c.midX - box1 / 2, y: c.midY - box1 / 2, width: box1, height: box1), gap: CGFloat = framed && (full || d.today) ? 2.5 : 0
            if framed {
                let f = NSBezierPath(roundedRect: frame.insetBy(dx: 0.5, dy: 0.5), xRadius: radius, yRadius: radius)
                Rest.nsTint.setFill(); f.fill(); Rest.nsLine.setStroke(); f.lineWidth = 1; f.stroke()
            }
            let r = NSRect(x: x0 + (left ? 0 : gap), y: frame.minY + gap, width: x1 - x0 - (left ? 0 : gap) - (right ? 0 : gap), height: box1 - 2 * gap), radius = max(2, radius - gap), shape = NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius)
            if left { shape.appendRect(NSRect(x: r.minX, y: r.minY, width: radius, height: r.height)) }
            if right { shape.appendRect(NSRect(x: r.maxX - radius, y: r.minY, width: radius, height: r.height)) }
            func part(_ n: Int) -> NSRect { let w = r.width / CGFloat(d.fills.count); return NSRect(x: r.minX + CGFloat(n) * w, y: r.minY, width: w, height: r.height) }
            func number(_ ink: NSColor) { text("\(i + 1)", font[d.today || full || d.off ? 1 : 0], ink, center: NSPoint(x: c.midX, y: c.midY - (d.today && full ? box1 * 0.06 : 0))) }
            g.saveGState(); shape.addClip()
            if d.today {
                // 今天是主题色的方块，有事时下面一道颜色
                tint.nsFill.withAlphaComponent(skin.today).setFill(); r.fill()
                for (n, f) in d.fills.enumerated() { f.setFill(); let w = r.width / CGFloat(d.fills.count); NSRect(x: r.minX + CGFloat(n) * w, y: r.maxY - box1 * 0.16, width: w, height: box1 * 0.16).fill() }
            } else if full {
                for (n, f) in d.fills.enumerated() { f.withAlphaComponent(d.past ? skin.alpha(past: true) : 1 - skin.tile * 0.7).setFill(); part(n).fill() }
            } else if d.off && d.past { Rest.nsPale.setFill(); r.fill() }
            if over == i, !d.today { (full && !d.past ? NSColor.white.withAlphaComponent(0.2) : Ink.nsFill.withAlphaComponent(full || d.off ? 0.5 : 1)).setFill(); r.fill() }
            g.restoreGState()
            if d.today || d.past || d.inks.count < 2 { number(d.today ? skin.onToday.ns : d.past ? skin.nsFaint : d.inks.first ?? (d.off ? skin.rest.ns : skin.nsText)) } else {
                // 拼着两种颜色时，数字压在哪一半上，就用配那一半的颜色
                for (n, ink) in d.inks.enumerated() { g.saveGState(); g.clip(to: part(n)); number(ink); g.restoreGState() }
            }
        }
    }
}

/// 大窗口里的年视图
struct YearView: View {
    @ObservedObject var cal: CalendarStore
    @Binding var date: Date
    @Binding var mode: ViewMode

    var body: some View {
        GeometryReader { g in
            let space = CGSize(width: g.size.width - 56, height: g.size.height - 24)
            let l = YearGrid.Layout.best(in: space, gap: 30, maxCell: 60, minCell: 22, scrolls: true) ?? YearGrid.Layout(cols: 2, cell: CGSize(width: 24, height: 24), gap: 30)
            ScrollView {
                YearGrid(cal: cal, start: date, today: Date(), layout: l) { d, m in date = d; mode = m }.padding(.vertical, 12).frame(maxWidth: .infinity)
            }
        }
    }
}
