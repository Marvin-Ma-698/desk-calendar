import AppKit
import Core
import SwiftUI

/// 一条日程在界面上的颜色和图标：按内容分类，分不出类的用日历自己的颜色
struct Look {
    let icon: String?
    /// 底色，和压在上面的字。圣诞外观里，浅色和深色用的不一样
    let fill: NSColor, ink: NSColor
    /// 底色的数值
    let hex: Palette.Pair
    var code: UInt64 { UInt64(hex.0) << 32 | UInt64(hex.1) }
    var color: Color { Color(nsColor: fill) }
    var text: Color { Color(nsColor: ink) }

    private static func rgb(_ v: UInt32) -> NSColor { NSColor(srgbRed: CGFloat(v >> 16) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1) }
    private static let dark = rgb(0x2E2200)
    /// 橙色留给公共假期。日历自己是橙色的，换成旁边的金黄色
    private static func away(_ c: NSColor) -> NSColor {
        guard (0.02...0.118).contains(c.hueComponent), c.saturationComponent > 0.45, c.brightnessComponent > 0.6 else { return c }
        let g = NSColor(colorSpace: .sRGB, hue: 0.128, saturation: min(0.8, c.saturationComponent), brightness: c.brightnessComponent, alpha: 1)
        return NSColor(srgbRed: g.redComponent, green: g.greenComponent, blue: g.blueComponent, alpha: 1)
    }
    /// 系统的 blended 会换色彩空间，亮度就算不准了，所以自己混
    static func mix(_ a: NSColor, _ b: NSColor, _ f: CGFloat) -> NSColor {
        func m(_ x: CGFloat, _ y: CGFloat) -> CGFloat { x + (y - x) * f }
        return NSColor(srgbRed: m(a.redComponent, b.redComponent), green: m(a.greenComponent, b.greenComponent), blue: m(a.blueComponent, b.blueComponent), alpha: 1)
    }
    /// 每种底色上的字都读得清（对比度 4.5 以上），相邻两类也分得开
    private static let tones: [EventKind.Tone: (NSColor, NSColor)] = [
        .travel: (rgb(0x2B63E8), .white), .due: (rgb(0xD8343B), .white), .study: (rgb(0x7048C8), .white), .stage: (rgb(0xC92A82), .white),
        .meet: (rgb(0x0A7F84), .white), .life: (rgb(0xFFC53D), dark), .health: (rgb(0x178248), .white),
    ]
    /// 圣诞外观，浅色和深色各一种：夜空蓝、酒红（夜里是珊瑚红）、冷杉绿、星星的金色、姜饼棕、拐杖糖粉、薄荷绿。今天那一格是圣诞红，所以别的都不用正红
    private static let festive: [EventKind.Tone: (Palette.Pair, Palette.Pair)] = [
        .travel: ((0x2C74B8, 0x2F78B8), snow), .due: ((0x9F1733, 0xF2867B), (0xFFFFFF, 0x3A0D0B)), .study: ((0x1F7A55, 0x25805E), snow), .stage: ((0xF0BE4A, 0xFFD166), (0x3A2A05, 0x3A2A05)),
        .meet: ((0x8A4F31, 0x9A5A38), snow), .life: ((0xF4BDB4, 0xEFB5AB), (0x4A1512, 0x4A1512)), .health: ((0x8ECFAE, 0x8FD3AE), (0x10301F, 0x10301F)),
    ]
    private static let snow: Palette.Pair = (0xFFFFFF, 0xFFFFFF)
    /// 同样的颜色一直用同一个，不然界面以为颜色变了
    private static let candy = festive.mapValues { t, i in (fill: Ink.pair(t.0, t.1), ink: Ink.pair(i.0, i.1), hex: t) }
    private static var kinds: [String: EventKind] = [:]

    init(_ title: String, _ calendar: Color) {
        let k = Self.kinds[title] ?? EventKind.of(title); Self.kinds[title] = k
        self.init(k, calendar)
    }
    init(_ k: EventKind, _ calendar: Color) {
        icon = k.icon
        if Ink.theme == .xmas, let t = Self.candy[k.tone] { (fill, ink, hex) = t; return }
        /// 浅色和深色都用这一种
        func both(_ f: NSColor, _ i: NSColor) -> (NSColor, NSColor, Palette.Pair) { let h = Skin.hex(f); return (f, i, (h, h)) }
        if let t = Self.tones[k.tone] { (fill, ink, hex) = both(t.0, t.1); return }
        // 亮的颜色（黄、橙、浅绿）配深色字；其他的压暗到白字读得清
        // 圣诞外观里，日历自己的颜色太鲜艳，减掉一点颜色
        let own = Self.away(NSColor(calendar).usingColorSpace(.sRGB) ?? Self.rgb(0x2B63E8)), gray = (own.redComponent + own.greenComponent + own.blueComponent) / 3
        let c = Ink.theme == .xmas ? Self.mix(own, NSColor(srgbRed: gray, green: gray, blue: gray, alpha: 1), 0.22) : own
        func light(_ c: NSColor) -> CGFloat {
            func linear(_ v: CGFloat) -> CGFloat { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear(c.redComponent) + 0.7152 * linear(c.greenComponent) + 0.0722 * linear(c.blueComponent)
        }
        if light(c) > 0.34 { (fill, ink, hex) = both(c, Self.dark); return }
        var d = c; for _ in 0..<20 where light(d) > 0.18 { d = Self.mix(d, Self.rgb(0), 0.05) }
        (fill, ink, hex) = both(d, .white)
    }
}

func wide(_ t: String, _ size: CGFloat, _ weight: NSFont.Weight) -> CGFloat { (t as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: weight)]).width }

extension CalEvent {
    var look: Look { Look(title, color) }
    /// 色块上写的名字。颜色和图标已经说明是哪一类，“截止：”这样的标签移到时间后面
    var name: String { holiday?.name ?? EventKind.parts(title).name }
    /// 名字和时间怎么写。放不下时先省掉名字里括号中的，再把“第3回”挪到时间后面
    func label(_ fits: (String) -> Bool) -> (name: String, when: String) {
        if fits(name) { return (name, when) }
        let s = EventKind.short(name)
        if !fits(s), let p = EventKind.session(s) { return (p.name, manyDays ? when : (allDay ? "" : Fmt.time.string(from: start) + " ") + p.turn) }
        return (s, when)
    }
    /// 在一行里写名字。w：这一行多宽
    func name(_ size: CGFloat, in w: CGFloat) -> String { label { wide($0, size, .semibold) <= w }.name }
    /// 公共假期，和节气、别人的生日这类只读的全天日程：写在日期旁边，不占色块（见 DayMark）
    var isNote: Bool { allDay && (!editable || holiday != nil) }
    /// 已经结束了吗
    func over(_ now: Date) -> Bool { allDay ? Calendar.current.date(byAdding: .day, value: 1, to: end)! <= now : end < now }
    var manyDays: Bool { allDay ? end > start : end.timeIntervalSince(start) >= 86400 }
    /// 色块上写的时间
    var when: String {
        let d = Fmt.md.string(from:)
        if manyDays { return d(start) + " – " + (Calendar.current.isDate(start, equalTo: end, toGranularity: .month) ? Fmt.till.string(from: end) : d(end)) }
        let tag = EventKind.parts(title).tag.map { EventNames.shown($0) }
        if let h = holiday { return h.place(h.work) }
        if allDay { return tag == L("截止") ? L("截止日") : tag ?? L("全天") }
        return Fmt.time.string(from: start) + (tag.map { " " + ($0.first!.isASCII ? $0.lowercased() : $0) } ?? "")
    }
}

/// 一类日程的图标。很宽的（三个人、手柄）可以限定最宽多少，免得挤到边上
struct Glyph: View {
    let name: String, size: CGFloat, font: CGFloat
    init(_ name: String, _ size: CGFloat, widest: CGFloat = .infinity) { self.name = name; self.size = size; font = min(size, widest / Self.width(name)) }
    /// 字号是 1 时有多宽
    private static var widths: [String: CGFloat] = [:]
    private static func width(_ n: String) -> CGFloat {
        if let w = widths[n] { return w }
        let w = max(0.1, (NSImage(systemSymbolName: n, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 40, weight: .semibold))?.size.width ?? 40) / 40); widths[n] = w; return w
    }
    var body: some View { if name == EventKind.hospital { Hospital().frame(width: size * 1.16, height: size * 1.08) } else { Image(systemName: name).font(font, .semibold) } }
}

/// 医院：中间高、两边矮的楼，楼上一个十字，下面有门和窗。系统的图标里没有
struct Hospital: Shape {
    /// 画在边长 1 的格子里，用的时候再放大
    private static let unit: Path = {
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ round: CGFloat = 0) -> Path { Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: round) }
        let holes = [box(0.44, 0.1, 0.12, 0.38), box(0.31, 0.23, 0.38, 0.12), box(0.42, 0.7, 0.16, 0.3), box(0.07, 0.56, 0.1, 0.13), box(0.83, 0.56, 0.1, 0.13)]
        return holes.reduce(box(0.22, 0, 0.56, 1, 0.09).union(box(0, 0.42, 1, 0.58, 0.09))) { $0.subtracting($1) }
    }()
    func path(in r: CGRect) -> Path { Self.unit.applying(CGAffineTransform(translationX: r.minX, y: r.minY).scaledBy(x: r.width, y: r.height)) }
}

/// 列表里的小图标：圆角方块，颜色和日历上的色块一样。分不出类的只画一个圆点；公共假期是“休”或“班”
struct Badge: View {
    let look: Look, size: CGFloat
    /// 节气、生日这类不用做什么的，淡一些
    var soft = false
    /// 公共假期：true 是调休上班
    var rest: Bool?
    init(look: Look, size: CGFloat, soft: Bool = false) { self.look = look; self.size = size; self.soft = soft }
    init(_ e: CalEvent, size: CGFloat, soft: Bool = false) { look = e.look; self.size = size; self.soft = soft || e.isNote; rest = e.holiday?.work }
    @Environment(\.skin) private var skin
    var body: some View {
        if let work = rest {
            let r = RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
            Text(RestTag.text(work)).font(size * 0.56, .bold).minimumScaleFactor(0.5).lineLimit(1).foregroundStyle(work ? skin.soft : skin.rest.style).padding(.horizontal, size * 0.08).frame(width: size, height: size)
                .background { r.fill(work ? Ink.fill : Rest.tint); r.strokeBorder(work ? Ink.faint.opacity(0.5) : Rest.line, lineWidth: 1) }
        } else if let i = soft ? "star.fill" : look.icon {
            RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).fill(look.color.opacity(soft ? 0.3 : 1)).frame(width: size, height: size)
                .overlay { Glyph(i, size * 0.5, widest: size * 0.72).foregroundStyle(soft ? skin.soft : AnyShapeStyle(look.text)) }
        } else { Circle().fill(look.color).frame(width: size * 0.5, height: size * 0.5).frame(width: size, height: size) }
    }
}
