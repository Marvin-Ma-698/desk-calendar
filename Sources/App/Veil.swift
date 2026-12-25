import AppKit
import SwiftUI

/// 字的颜色
struct Letter { let ns: NSColor, style: AnyShapeStyle; var color: Color { Color(nsColor: ns) } }

extension View {
    /// 卡片透明时，在字后面垫一圈光，压在灯光上也看得清。整块内容一起垫，由系统的窗口服务来画；
    /// 给每个字单独加影子的话，系统要在这个 app 里另开一套图形渲染，多占 110 MB
    @ViewBuilder func lit(_ s: Skin) -> some View { if let c = s.nsHalo { shadow(color: Color(nsColor: c), radius: 3) } else { self } }
}

/// 透明的卡片上，字和色块用什么颜色。不透明时就是原来的颜色
extension Skin {
    /// 透过去多少，0 到 1
    private var open: Double { 1 - solid }
    /// 正文、灰字、更淡的字。卡片越透明，灰字越往正文的颜色靠，不然压在壁纸上看不清
    var text: AnyShapeStyle { letter(0).style }
    var soft: AnyShapeStyle { letter(1).style }
    var faint: AnyShapeStyle { letter(2).style }
    var nsText: NSColor { letter(0).ns }
    var nsSoft: NSColor { letter(1).ns }
    var nsFaint: NSColor { letter(2).ns }
    /// 橙色的提醒和红色的出错
    var warn: Letter { signal(4, (0xF08A24, 0xFFA83D)) }
    var red: Letter { signal(5, (0xE5372C, 0xFF5147)) }
    /// 字后面那圈光，和卡片一个颜色
    var nsHalo: NSColor? { isPlain || field ? nil : Self.kept(key(3)) { let a = halo; return Self.make(NSColor(name: nil) { Self.dark($0) ? .black.withAlphaComponent(a) : .white.withAlphaComponent(a) }) }.ns }
    private var halo: Double { min(0.85, open * 1.1) * (glass ? 0.5 : 1) }

    private func letter(_ i: Int) -> Letter {
        if field { return Self.kept(Key(theme: theme, what: 40 + i)) { Self.make([Ink.pair(0xFFFFFF, 0xF7F1E6), Ink.pair(0xD3E7DC, 0xC4D8CD), Ink.pair(0xBBD8CB, 0xA9C2B6)][i]) } }
        if isPlain { return Self.kept(Key(theme: theme, what: i)) { Self.make([theme.palette.nsText, theme.palette.nsSoft, theme.palette.nsFaint][i]) } }
        return Self.kept(key(i)) {
            let h = theme.palette.hex, from = [h.text, h.soft, h.faint][i], open = open, night = night
            // 字的深浅和壁纸不配时（例如浅色卡片放在夜景上），再多靠一些
            let c = NSColor(name: nil) { a in let d = Self.dark(a); return Self.color(Self.mix(Self.rgb(from, d), Self.rgb(h.text, d), min(1, open * (night ?? d == d ? 1.2 : 1.6)))) }
            return Self.make(c)
        }
    }

    /// 有颜色的字：不透明时是原来的颜色，透明时往正文的颜色靠，靠到看得清为止
    func signal(_ i: Int, _ p: Palette.Pair) -> Letter {
        if isPlain { return Self.kept(Key(theme: theme, what: 30 + i)) { Self.make(Ink.pair(p.0, p.1)) } }
        let h = theme.palette.hex, solid = solid, night = night
        return Self.kept(key(i)) { Self.make(NSColor(name: nil) { a in
            let d = Self.dark(a), from = Self.rgb(p, d), to = Self.rgb(h.text, d)
            let cards = Self.walls(night ?? d).map { Self.mix(RGB(repeating: $0), Self.rgb(h.card, d), solid) }
            func clear(_ f: Double) -> Bool { cards.allSatisfy { Self.contrast(Self.mix(from, to, f), $0) >= 3.8 } }
            return Self.color(Self.mix(from, to, stride(from: 0, to: 0.8, by: 0.1).first(where: clear) ?? 0.8))
        }) }
    }
    /// 壁纸有亮有暗，按两头各算一次
    private static func walls(_ night: Bool) -> [Double] { night ? [0.06, 0.4] : [0.62, 0.96] }

    // MARK: 色块

    /// 要把字变淡时淡到多少。压在壁纸上的不能太淡
    func dim(_ v: Double) -> Double { isPlain ? v : max(v, 0.72) }
    /// 色块剩下多少颜色。past：已经过去的；today：垫在今天的格子上，透出来的是格子的颜色，不是壁纸，所以留得实一些，免得两种颜色混脏
    func alpha(past: Bool = false, today: Bool = false) -> Double { past ? (today ? 0.42 : 0.2) * (1 - tile * 0.4) : 1 - tile * (today ? 0.35 : 1) }
    /// 色块上的字：先算底下透上来以后是什么颜色，再看白字清楚还是深色字清楚。today：垫在今天的格子上
    func ink(_ l: Look, today on: Bool = false) -> Letter {
        let t = tint
        if tile <= 0 { return Self.kept(Key(theme: theme, what: 10, fill: l.code)) { Self.make(l.ink) } }
        return Self.kept(key(on ? 13 : 12, l.code, on ? t.id : "")) { over({ a in Self.rgb(l.hex, Self.dark(a)) }, alpha(today: on), on: on ? ({ a in Self.rgb(t.nsFill, a) }, today) : nil) }
    }
    /// 今天的格子留得比别的实一些，一眼能找到
    var today: Double { 1 - tile * 0.45 }
    var onToday: Letter {
        let t = tint
        return tile <= 0 ? Self.kept(Key(theme: theme, what: 20, tint: t.id)) { Self.make(t.nsOn) } : Self.kept(key(21, 0, t.id)) { over({ a in Self.rgb(t.nsFill, a) }, today) }
    }
    private func over(_ fill: @escaping (NSAppearance) -> RGB, _ alpha: Double, on under: (fill: (NSAppearance) -> RGB, alpha: Double)? = nil) -> Letter {
        let h = theme.palette.hex, solid = solid, night = night
        func pick(_ a: NSAppearance) -> RGB {
            let d = Self.dark(a), f = fill(a), deep = f * 0.2
            func worst(_ ink: RGB) -> Double {
                Self.walls(night ?? d).map { w in
                    let card = Self.mix(RGB(repeating: w), Self.rgb(h.card, d), solid), cell = under.map { Self.mix(card, $0.fill(a), $0.alpha) } ?? Self.mix(card, Self.rgb(h.tile, d), solid)
                    return Self.contrast(ink, Self.mix(cell, f, alpha))
                }.min()!
            }
            let white = RGB(repeating: 1); return worst(white) >= worst(deep) ? white : deep
        }
        return Self.make(NSColor(name: nil) { Self.color(pick($0)) })
    }

    // MARK: 颜色的计算

    typealias RGB = SIMD3<Double>
    static func dark(_ a: NSAppearance) -> Bool { a.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }
    static func rgb(_ p: Palette.Pair, _ dark: Bool) -> RGB { let v = dark ? p.1 : p.0; return RGB(Double(v >> 16), Double(v >> 8 & 255), Double(v & 255)) / 255 }
    static func rgb(_ c: NSColor, _ a: NSAppearance) -> RGB {
        var r = RGB(); a.performAsCurrentDrawingAppearance { if let c = c.usingColorSpace(.sRGB) { r = RGB(c.redComponent, c.greenComponent, c.blueComponent) } }; return r
    }
    static func mix(_ a: RGB, _ b: RGB, _ f: Double) -> RGB { a + (b - a) * f }
    static func color(_ c: RGB) -> NSColor { NSColor(srgbRed: c.x, green: c.y, blue: c.z, alpha: 1) }
    static func hex(_ c: NSColor) -> UInt32 {
        guard let c = c.usingColorSpace(.sRGB) else { return 0 }
        func b(_ v: CGFloat) -> UInt32 { UInt32((min(1, max(0, v)) * 255).rounded()) }
        return b(c.redComponent) << 16 | b(c.greenComponent) << 8 | b(c.blueComponent)
    }
    static func contrast(_ a: RGB, _ b: RGB) -> Double {
        func light(_ c: RGB) -> Double { func f(_ v: Double) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }; return 0.2126 * f(c.x) + 0.7152 * f(c.y) + 0.0722 * f(c.z) }
        let x = light(a), y = light(b); return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    // MARK: 算好的留着

    /// 同样的颜色要给出同一个对象，不然界面以为颜色变了，整个重画
    private struct Key: Hashable { var theme: Theme, what: Int, fill: UInt64 = 0, tint = "", clear = 0, tile = 0, glass = false, night: Bool? = nil }
    private func key(_ what: Int, _ fill: UInt64 = 0, _ tint: String = "") -> Key { Key(theme: theme, what: what, fill: fill, tint: tint, clear: Int((clear * 100).rounded()), tile: what < 10 ? 0 : Int((tile * 100).rounded()), glass: glass, night: night) }
    private static var made: [Key: Letter] = [:]
    private static func kept(_ k: Key, _ f: () -> Letter) -> Letter {
        if let l = made[k] { return l }
        if made.count > 600 { made = [:] } // 拖着滑块试颜色时会越攒越多
        let l = f(); made[k] = l; return l
    }
    private static func make(_ c: NSColor) -> Letter { Letter(ns: c, style: AnyShapeStyle(Color(nsColor: c))) }
}
