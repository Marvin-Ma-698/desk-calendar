import AppKit
import Core
import SwiftUI

/// 主题色：今天的格子、选中的按钮和主要按钮用它。字压在上面，每种都配好了字的颜色
struct Tint: Equatable, Identifiable {
    let id: String, nsFill: NSColor, nsOn: NSColor
    /// 中文名字
    let title: String
    var name: String { L(Said(title)) }
    let fill: Color, on: Color
    init(_ id: String, _ name: String, _ f: NSColor, on o: NSColor = .white) { self.id = id; title = name; nsFill = f; nsOn = o; fill = Color(nsColor: f); on = Color(nsColor: o) }
    /// 默认的主题色，跟着主题走
    static var ink: Tint { Ink.theme == .xmas ? ribbon : black }
    static var all: [Tint] { [ink] + others }
    private static let black = Tint("ink", "墨黑", Theme.plain.palette.nsText, on: Theme.plain.palette.window), ribbon = Tint("ink", "圣诞红", Ink.pair(0xC62430, 0xCF2F38))
    private static let others = [Tint("blue", "海蓝", Ink.pair(0x2F6BE6, 0x2F6BE6)), Tint("teal", "湖青", Ink.pair(0x0F7585, 0x137E8F)), Tint("green", "松绿", Ink.pair(0x1F7A4D, 0x238453)),
                      Tint("purple", "葡萄紫", Ink.pair(0x6B4FD8, 0x7558E2)), Tint("rose", "玫红", Ink.pair(0xC93A6B, 0xC93A6B)), Tint("clay", "陶土橙", Ink.pair(0xB8560F, 0xB8560F))]
    static func of(_ id: String) -> Tint { all.first { $0.id == id } ?? ink }
}

/// 外观。桌面上的卡片可以透明；弹出的窗口始终是实的，免得看不清
struct Skin: Equatable {
    var theme = Ink.theme
    var tint = Tint.ink
    /// 有多透明，0 是不透明
    var clear = 0.0
    /// 卡片后面的壁纸变模糊
    var glass = false
    /// 日程的色块有多透明
    var tile = 0.0
    /// 后面的壁纸是深色的吗。不知道的时候当作和卡片一样
    var night: Bool?
    /// 是给圣诞外观的绿色顶带上的字和按钮用的
    var field = false
    var onField: Skin { var s = self; s.field = theme == .xmas; return s }
    static let most = 0.8
    /// 正在用 --snapshot 画图：那种画法不会挖空影子，画出来是一块黑的，所以不画
    static var sketch = false
    /// 色块没有单独调过时，跟着卡片变，留得实一点。圣诞外观的颜色更实，不然红和金会发灰
    static func follow(_ clear: Double, _ t: Theme = Ink.theme) -> Double { clear * (t == .xmas ? 0.6 : 0.8) }
    /// 卡片底色的不透明度。毛玻璃上只盖薄薄一层，不然看不出模糊的效果
    var solid: Double { (1 - min(Self.most, max(0, clear))) * (glass ? 0.7 : 1) }
    var isPlain: Bool { solid >= 1 }
    /// 卡片上的浅灰底（输入框、切换按钮）跟着透明一些
    var veil: Double { 0.4 + 0.6 * solid }
    /// 切换按钮的底，和鼠标移到小按钮上时的底
    var trough: Color { field ? .black.opacity(0.24) : Ink.fill.opacity(veil) }
    var hover: Color { field ? .white.opacity(0.16) : Ink.fill }
    /// 平时的进度条。圣诞红的进度条看着像出错，所以用绿色
    var bar: Color { theme == .xmas && tint == .ink ? Ink.green : tint.fill }
    /// 桌面上的卡片用深色还是浅色，nil 是跟着 app。选的是“自动”、又调得比较透明时，跟着壁纸走：字的颜色才压得住
    static var tone: NSAppearance.Name? {
        let d = UserDefaults.standard
        guard d.string(forKey: "skinMode") ?? "auto" == "auto", d.string(forKey: "wpBackground") != "plain", d.double(forKey: "skinClear") >= 0.3, let n = d.object(forKey: "deskDark") as? Bool else { return nil }
        return n ? .darkAqua : .aqua
    }

    private static let keys = ["skinTheme", "skinMode", "skinTint", "skinTintXmas", "skinClear", "skinTile", "skinGlass", "wpScale", "wpBackground"]
    /// 外观是不是还没改过
    static var untouched: Bool { keys.allSatisfy { UserDefaults.standard.object(forKey: $0) == nil } }
    static func reset() { keys.forEach(UserDefaults.standard.removeObject) }
}
private struct SkinKey: EnvironmentKey { static let defaultValue = Skin() }
extension EnvironmentValues { var skin: Skin { get { self[SkinKey.self] } set { self[SkinKey.self] = newValue } } }

/// 套在每个窗口最外面：把外观设置交给里面的界面，改了马上生效
struct Skinned<V: View>: View {
    @AppStorage("skinTheme") private var theme = Theme.plain
    @AppStorage("skinTint") private var tint = "ink"
    @AppStorage("skinTintXmas") private var festive = "ink"
    @AppStorage("skinClear") private var clear = 0.0
    @AppStorage("skinTile") private var tile: Double?
    @AppStorage("skinGlass") private var glass = false
    @AppStorage("wpBackground") private var back = "photo"
    @AppStorage("deskDark") private var night: Bool?
    @AppStorage("language") private var language: String?
    /// 是不是桌面上的卡片
    var desk = false
    @ViewBuilder let content: V
    /// 每个主题各记各的主题色
    private var color: Tint { .of(theme == .xmas ? festive : tint) }
    var body: some View {
        let l = Language.pick(language), _ = { Ink.theme = theme; Language.now = l }()
        // 颜色和文字不是一个个传下去的，所以换主题、换语言时整个重建
        content.id(theme.rawValue + l.rawValue).environment(\.locale, l.locale).environment(\.skin, desk ? Skin(theme: theme, tint: color, clear: clear, glass: glass, tile: tile ?? Skin.follow(clear, theme), night: clear > 0 && back != "plain" ? night : nil) : Skin(theme: theme, tint: color))
    }
}

extension NSApplication {
    /// 跟随系统、浅色或深色，和选的主题
    func applyTone() {
        Ink.theme = .chosen
        let m = UserDefaults.standard.string(forKey: "skinMode"), a: NSAppearance.Name? = m == "light" ? .aqua : m == "dark" ? .darkAqua : nil
        if appearance?.name != a { appearance = a.flatMap(NSAppearance.init(named:)) }
    }
}

extension View {
    /// 卡片。阴影画在卡片外面，窗口要多留一圈
    func card(_ radius: CGFloat = 20) -> some View { modifier(Card(radius: radius)) }
}
private struct Card: ViewModifier {
    @Environment(\.skin) private var skin
    let radius: CGFloat
    func body(content: Content) -> some View {
        let r = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content.clipShape(r)
            .background {
                if skin.isPlain { r.fill(Ink.card).shadow(color: .black.opacity(0.2), radius: 13, y: 5) } else {
                    // 隔着透明的卡片会看到底下的影子，所以只留外面那一圈
                    if !Skin.sketch { r.fill(.black).shadow(color: .black.opacity(0.2), radius: 13, y: 5).overlay { r.inset(by: -0.5).fill(.black).blendMode(.destinationOut) }.compositingGroup() }
                    if skin.glass { Glass(radius: radius) }
                    r.fill(Ink.card.opacity(skin.solid))
                }
            }
            .overlay { r.strokeBorder(.primary.opacity(skin.isPlain ? 0.08 : 0.14), lineWidth: 0.5).allowsHitTesting(false) }
    }
}

/// 让后面的壁纸变模糊。只有选了毛玻璃才建
private struct Glass: NSViewRepresentable {
    let radius: CGFloat
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView(); v.material = .hudWindow; v.blendingMode = .behindWindow; v.state = .active // app 平时不在前台，也要一直是模糊的
        v.maskImage = Self.mask(radius); return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) { if v.maskImage?.capInsets.top != Self.cap(radius) { v.maskImage = Self.mask(radius) } }
    private static func cap(_ r: CGFloat) -> CGFloat { (r * 1.6).rounded(.up) }
    /// 和卡片一样的圆角
    private static func mask(_ r: CGFloat) -> NSImage {
        let c = cap(r), s = 2 * c + 1, p = RoundedRectangle(cornerRadius: r, style: .continuous).path(in: CGRect(x: 0, y: 0, width: s, height: s)).cgPath
        let i = NSImage(size: NSSize(width: s, height: s), flipped: false) { _ in
            let g = NSGraphicsContext.current!.cgContext; g.setFillColor(.black); g.addPath(p); g.fillPath(); return true
        }
        i.capInsets = NSEdgeInsets(top: c, left: c, bottom: c, right: c); i.resizingMode = .stretch
        return i
    }
}
