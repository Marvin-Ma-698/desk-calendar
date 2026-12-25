import AppKit
import Core
import SwiftUI

enum Fmt {
    /// 一种写法，中文和英文各一个样子
    struct Style {
        private let zh, en: DateFormatter
        init(_ z: String, _ e: String) {
            func f(_ p: String, _ l: Language) -> DateFormatter { let f = DateFormatter(); f.locale = l.locale; f.dateFormat = p; return f }
            zh = f(z, .zh); en = f(e, .en)
        }
        func string(from d: Date) -> String { (Language.now == .zh ? zh : en).string(from: d) }
    }
    static let time = Style("HH:mm", "HH:mm"), weekday = Style("EEE", "EEE"), md = Style("M月d日", "MMM d"), mdw = Style("M月d日 EEEE", "EEEE, MMM d"), mde = Style("M月d日 EEE", "EEE, MMM d"), ymde = Style("yyyy年M月d日 EEE", "EEE, MMM d, yyyy")
    static let ym = Style("yyyy年M月", "MMMM yyyy"), m = Style("M月", "MMMM"), y = Style("yyyy", "yyyy"), day = Style("d", "d"), till = Style("d日", "d")
    /// 今天 14:17、昨天 09:00、12月20日 09:00
    static func when(_ d: Date) -> String {
        let c = Calendar.current
        return (c.isDateInToday(d) ? L("今天", en: "today") : c.isDateInYesterday(d) ? L("昨天", en: "yesterday") : md.string(from: d)) + " " + time.string(from: d)
    }
}

/// 一套界面颜色，每种都有浅色和深色
struct Palette {
    let window, nsText, nsSoft, nsFaint, nsFill: NSColor
    let card, text, soft, faint, fill, tile, line, weekend: Color
    typealias Pair = (UInt32, UInt32)
    /// 上面几种颜色的数值，算透明以后的颜色时用
    let hex: (card: Pair, text: Pair, soft: Pair, faint: Pair, tile: Pair)
    init(card c: Pair, text t: Pair, soft s: Pair, faint f: Pair, fill l: Pair, tile i: Pair, line n: Pair, weekend w: Pair) {
        func p(_ x: Pair) -> NSColor { Ink.pair(x.0, x.1) }
        hex = (c, t, s, f, i)
        window = p(c); nsText = p(t); nsSoft = p(s); nsFaint = p(f); nsFill = p(l)
        card = Color(nsColor: window); text = Color(nsColor: nsText); soft = Color(nsColor: nsSoft); faint = Color(nsColor: nsFaint); fill = Color(nsColor: nsFill)
        tile = Color(nsColor: p(i)); line = Color(nsColor: p(n)); weekend = Color(nsColor: p(w))
    }
}

/// 外观主题。圣诞：暖白或墨绿的卡片，圣诞红标今天和选中的，冷杉绿的顶带和装饰见 Festive
enum Theme: String, CaseIterable, Identifiable {
    case plain, xmas
    var id: String { rawValue }
    var name: String { self == .plain ? L("简洁") : L("圣诞") }
    var palette: Palette { self == .plain ? Self.white : Self.winter }
    private static let white = Palette(card: (0xFFFFFF, 0x1C1C1E), text: (0x1D1D1F, 0xF2F2F5), soft: (0x6A6A70, 0xA6A6AC), faint: (0x929298, 0x7E7E84), fill: (0xF0F0F4, 0x2F2F33), tile: (0xF4F4F7, 0x29292D), line: (0xE6E6EB, 0x343438), weekend: (0xF8F8FA, 0x232326))
    private static let winter = Palette(card: (0xFBF7F2, 0x0F1C17), text: (0x2A1F1D, 0xF7F1E6), soft: (0x6B5E5A, 0xA9B6AE), faint: (0x918580, 0x7F8F86), fill: (0xF1E8DE, 0x25382F), tile: (0xFFFFFF, 0x192B24), line: (0xEADFD4, 0x2A4036), weekend: (0xF8F2EB, 0x13231D))
    /// 设置里选的
    static var chosen: Theme { UserDefaults.standard.string(forKey: "skinTheme").flatMap(Theme.init) ?? .plain }
}

/// 全 app 共用的颜色：浅底、更浅或更深一点的格子，日程是实心的色块（颜色见 Look），主题色标今天，红色标出错。系统切到深色模式时自动换成深色。
enum Ink {
    /// 正在用的主题。换主题时 Skinned 先改它，再把界面重建一遍
    static var theme = Theme.plain
    static func pair(_ light: UInt32, _ dark: UInt32) -> NSColor {
        func c(_ v: UInt32) -> NSColor { NSColor(srgbRed: CGFloat(v >> 16) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1) }
        let l = c(light), d = c(dark)
        return NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? d : l }
    }
    static var window: NSColor { theme.palette.window }
    static var nsText: NSColor { theme.palette.nsText }
    static var nsSoft: NSColor { theme.palette.nsSoft }
    static var nsFaint: NSColor { theme.palette.nsFaint }
    static var nsFill: NSColor { theme.palette.nsFill }
    static var card: Color { theme.palette.card }
    static var text: Color { theme.palette.text }
    static var soft: Color { theme.palette.soft }
    static var faint: Color { theme.palette.faint }
    static var fill: Color { theme.palette.fill }
    static var tile: Color { theme.palette.tile }
    static var line: Color { theme.palette.line }
    static var weekend: Color { theme.palette.weekend }
    static let nsRed = pair(0xE5372C, 0xFF5147), red = Color(nsColor: nsRed)
    private static let lime = Color(nsColor: pair(0x34B257, 0x3DCB66)), fir = Color(nsColor: pair(0x2B9463, 0x63CF9C))
    static var green: Color { theme == .xmas ? fir : lime }
    static let orange = Color(nsColor: pair(0xC76A00, 0xFFA83D)), warn = Color(nsColor: pair(0xF08A24, 0xFFA83D))
}

extension View {
    func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> some View { font(.system(size: size, weight: weight)) }
}

/// 日历最上面的标题：月份大而粗，年份跟在后面，细而淡。to：连续几个月时的最后一个月
struct MonthTitle: View {
    let from: Date
    var to: Date?
    let size: CGFloat
    @Environment(\.skin) private var skin
    private func one(_ d: Date, year: Bool) -> Text {
        let m = Text(Fmt.m.string(from: d)).font(.system(size: size, weight: .bold)).foregroundStyle(skin.text)
        return year ? m + Text(" " + Fmt.y.string(from: d)).font(.system(size: size, weight: skin.isPlain ? .light : .regular)).foregroundStyle(skin.faint) : m
    }
    var body: some View {
        if let to { (one(from, year: !Calendar.current.isDate(from, equalTo: to, toGranularity: .year)) + Text(" – ").font(.system(size: size, weight: .light)).foregroundStyle(skin.faint) + one(to, year: true)).lineLimit(1) }
        else { one(from, year: true).lineLimit(1) }
    }
    /// 写出来有多宽
    static func width(_ from: Date, _ to: Date?, _ size: CGFloat) -> CGFloat {
        ([from] + (to.map { [$0] } ?? [])).reduce(to == nil ? 0 : wide(" – ", size, .light)) { $0 + wide(Fmt.m.string(from: $1), size, .bold) + wide(" " + Fmt.y.string(from: $1), size, .regular) }
    }
}

/// 几选一的切换。width：每一格至少这么宽，写不下的时候一起变宽
struct Segments<T: Hashable>: View {
    let items: [(value: T, name: String)]
    @Binding var value: T
    var k: CGFloat = 1, width: CGFloat = 38
    @Environment(\.skin) private var skin
    private var each: CGFloat { max(width, (items.map { wide($0.name, 12.5, .semibold) }.max() ?? 0).rounded(.up) + 14) * k }
    var body: some View {
        HStack(spacing: 0) {
            ForEach(items, id: \.value) { i in
                Button { value = i.value } label: {
                    Text(i.name).font(12.5 * k, value == i.value ? .semibold : .medium).foregroundStyle(value == i.value ? AnyShapeStyle(skin.tint.on) : skin.soft).lineLimit(1).frame(width: each, height: 23 * k)
                        .background { if value == i.value { Capsule().fill(skin.tint.fill) } }
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(value == i.value ? .isSelected : [])
            }
        }.padding(2 * k).background(Capsule().fill(skin.trough))
    }
}

/// 小按钮。main：一处只用一个，主题色的底
struct Pill: ButtonStyle {
    var main = false, k: CGFloat = 1
    @Environment(\.isEnabled) private var enabled
    @Environment(\.skin) private var skin
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(12.5 * k, .medium).foregroundStyle(main ? skin.tint.on : Ink.text).lineLimit(1).fixedSize()
            .padding(.horizontal, 13 * k).padding(.vertical, 5.5 * k).background(Capsule().fill(main ? skin.tint.fill : Ink.fill))
            .contentShape(Capsule()).opacity(!enabled ? 0.35 : c.isPressed ? 0.6 : 1)
    }
}

/// 没有底色的图标或文字按钮，鼠标移上去才出现浅灰底
struct Ghost: ButtonStyle {
    var k: CGFloat = 1
    @Environment(\.skin) private var skin
    func makeBody(configuration c: Configuration) -> some View {
        Hover { over in
            c.label.font(12.5 * k, .medium).foregroundStyle(skin.soft).lineLimit(1).fixedSize().padding(.horizontal, 6 * k).frame(minWidth: 26 * k, minHeight: 26 * k)
                .background(RoundedRectangle(cornerRadius: 7 * k).fill(skin.hover).opacity(over || c.isPressed ? 1 : 0)).contentShape(Rectangle())
        }
    }
}

/// 整行都能点，鼠标移上去出现浅灰底
struct Row: ButtonStyle {
    var k: CGFloat = 1
    /// 文字上下各留多少
    var pad: CGFloat = 4
    func makeBody(configuration c: Configuration) -> some View { Hover { Self.line(c.label, k, pad, lit: $0 || c.isPressed) } }
    static func line<V: View>(_ v: V, _ k: CGFloat, _ pad: CGFloat, lit: Bool) -> some View {
        v.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, pad * k)
            .background(RoundedRectangle(cornerRadius: 7 * k).fill(Ink.fill).padding(.horizontal, -8 * k).opacity(lit ? 1 : 0)).contentShape(Rectangle())
    }
}

/// 一条日程，样子和 Row 一样，但要双击才打开：桌面上随手一点不会弹出编辑窗口
struct EventRow<V: View>: View {
    var k: CGFloat = 1
    let open: () -> Void
    @ViewBuilder let content: V
    var body: some View { Hover { Row.line(content, k, 4, lit: $0) }.onTwice(open) }
}
extension View {
    /// 双击才生效。读屏软件里仍然是一个按钮
    func onTwice(_ f: @escaping () -> Void) -> some View { onTapGesture(count: 2, perform: f).accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityAction { f() } }
}

struct Hover<V: View>: View {
    @ViewBuilder let content: (Bool) -> V
    @State private var over = false
    var body: some View { content(over).onHover { over = $0 } }
}
