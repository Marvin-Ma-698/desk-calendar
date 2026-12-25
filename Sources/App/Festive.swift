import AppKit
import CoreVideo
import IOSurface
import SwiftUI

extension NSView {
    /// 自己画进一块 8 位色彩、和系统共用的内存。交给系统画的话，支持高动态范围的屏幕上会用 16 位，内存多一倍；SwiftUI 的 Canvas 会启动 Metal，多占约 90 MB
    func paintLayer(_ draw: (CGContext) -> Void) {
        let k = window?.backingScaleFactor ?? 2, w = Int((bounds.width * k).rounded(.up)), h = Int((bounds.height * k).rounded(.up))
        guard w > 0, h > 0, let f = IOSurface(properties: [.width: w, .height: h, .bytesPerElement: 4, .pixelFormat: kCVPixelFormatType_32BGRA]) else { return }
        f.lock(options: [], seed: nil); defer { f.unlock(options: [], seed: nil); layer?.contents = f; layer?.contentsScale = k; layer?.contentsGravity = .topLeft }
        guard let g = CGContext(data: f.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: f.bytesPerRow, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return }
        g.translateBy(x: 0, y: CGFloat(h)); g.scaleBy(x: k, y: -k)
        NSGraphicsContext.saveGraphicsState(); defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: g, flipped: true)
        effectiveAppearance.performAsCurrentDrawingAppearance { draw(g) }
    }
}

/// 一幅画好就不动的画，不接鼠标。key 变了才重画
private struct Painted: NSViewRepresentable {
    let key: String, draw: (CGContext, CGSize) -> Void
    final class Paper: NSView {
        var key = "", draw: (CGContext, CGSize) -> Void = { _, _ in }
        override var isFlipped: Bool { true }
        override var wantsUpdateLayer: Bool { true }
        override func updateLayer() { paintLayer { draw($0, bounds.size) } }
        override func setFrameSize(_ s: NSSize) { let old = frame.size; super.setFrameSize(s); if s != old { needsDisplay = true } }
        override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); needsDisplay = true }
        override func hitTest(_ p: NSPoint) -> NSView? { nil }
    }
    func makeNSView(context: Context) -> Paper { let v = Paper(); v.wantsLayer = true; return v }
    func updateNSView(_ v: Paper, context: Context) { v.draw = draw; if v.key != key { v.key = key; v.needsDisplay = true } }
}

/// 圣诞外观的画：冷杉绿的顶带，上面挂着彩灯花环，下沿是一道雪边，雪地上站着小树和木屋。浅色是下雪的白天，深色是灯都亮着的圣诞夜。
/// 都是画好不动的，不用动画，也就不费电
enum Festive {
    static var on: Bool { Ink.theme == .xmas }
    /// 平安夜和圣诞节
    static func isDay(_ d: Date) -> Bool { let c = Calendar.current.dateComponents([.month, .day], from: d); return c.month == 12 && (c.day == 24 || c.day == 25) }

    // MARK: 颜色，白天的和夜里的

    private static let red = Ink.pair(0xD9363E, 0xF0525A), redDeep = Ink.pair(0xB3252F, 0xA8303A), gift = Ink.pair(0xC62430, 0xB02B36), gold = Ink.pair(0xF0BE4A, 0xFFD166), glint = Ink.pair(0xF5CE6E, 0xFFE39A), cream = Ink.pair(0xFFF1D2, 0xFFF4D6)
    private static let leaf = Ink.pair(0x3E9B73, 0x236B52), leafLight = Ink.pair(0x57B98D, 0x2F8366), leafDeep = Ink.pair(0x2C7A59, 0x18503D), bark = Ink.pair(0x7A4B32, 0x573524), wire = Ink.pair(0x0E3A2B, 0x0A251C), brass = Ink.pair(0xC9972B, 0xE0B24A)
    private static let snow = Ink.pair(0xFFFFFF, 0xD3E2E2), snowTree = Ink.pair(0xF3FAF4, 0xB4CCCA), white = Ink.pair(0xFFFFFF, 0xFFFFFF), starlight = Ink.pair(0xFFF1C9, 0xFFF1C9)
    private static let brick = Ink.pair(0xB8423C, 0x7F302D), brickDeep = Ink.pair(0x8B3B35, 0x5E2523), door = Ink.pair(0x6E2723, 0x431816), window = Ink.pair(0xFFD98A, 0xFFE7A6)
    /// 顶带从上到下
    static let field = (Ink.pair(0x1F6650, 0x0D2335), Ink.pair(0x185640, 0x12392F))
    private static var night: Bool { NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }

    private static func fade(_ a: NSColor, _ b: NSColor) -> CGGradient { CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [a.cgColor, b.cgColor] as CFArray, locations: [0, 1])! }
    /// 一团光，中间亮，边上没有
    private static func glow(_ g: CGContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ c: NSColor, _ a: CGFloat) {
        let c = c.usingColorSpace(.sRGB)!, p = CGPoint(x: x, y: y); g.drawRadialGradient(fade(c.withAlphaComponent(a), c.withAlphaComponent(0)), startCenter: p, startRadius: 0, endCenter: p, endRadius: r, options: [])
    }

    // MARK: 顶带

    enum Scene { case tree, house }
    /// 顶带上放什么。长度都按 1 倍算。left、right：两边写着字的地方有多宽，小场景放在剩下的中间，雪花和星星也不落在字上
    /// from：花环从哪里开始挂（大窗口左上角有三个按钮）
    struct Band: Equatable { var garland = true, from: CGFloat = 0, scene: Scene?, left: CGFloat = 0, right: CGFloat = 0, moon: CGPoint? }

    static func band(_ g: CGContext, _ w: CGFloat, _ h: CGFloat, _ b: Band, solid: CGFloat) {
        let night = night, per = w / 390, edge = Shape.drift(w, h, 1, 92, min(11, h * 0.15)), room = w - b.left - b.right, mid = b.left + room / 2
        func free(_ x: CGFloat, _ y: CGFloat) -> Bool { y < 24 || x > b.left && x < w - b.right }
        // 雪边以下是卡片自己的颜色，所以那里不画
        g.saveGState(); g.addRect(CGRect(x: 0, y: 0, width: w, height: h)); g.addPath(edge); g.clip(using: .evenOdd)
        g.drawLinearGradient(fade(field.0.usingColorSpace(.sRGB)!.withAlphaComponent(solid), field.1.usingColorSpace(.sRGB)!.withAlphaComponent(solid)), start: .zero, end: CGPoint(x: 0, y: h), options: [])
        g.paint(Shape.weave(w, h), white, night ? 0.035 : 0.055)
        if night {
            let p = CGMutablePath(); for (x, y, r) in Shape.strewn(w, h, Int(34 * per * h / 124), 11) where free(x, y) { p.dot(x, y, 0.4 + r * 0.6) }
            g.paint(p, starlight, 0.62)
            let q = CGMutablePath(); for (x, y, r) in Shape.strewn(w, h - 26, Int(9 * per * h / 110), 23) where free(x, y + 8) { q.addPath(Shape.sparkle, transform: .put(x, y + 8, 2.4 + r * 2.2)) }
            g.paint(q, starlight, 0.9)
            if let m = b.moon ?? (room > 300 && b.scene != nil ? CGPoint(x: mid - 110, y: 48) : nil) { glow(g, m.x, m.y, 20, starlight, 0.2); g.paint(Shape.moon.copy(using: [.put(m.x, m.y, 8.5, -0.49)])!, starlight) }
        }
        for (n, a, z, seed, alpha) in [(16, 0.7, 1.3, 7, 0.5), (11, 1.5, 2.5, 3, 0.85)] as [(CGFloat, CGFloat, CGFloat, Int, CGFloat)] {
            let p = CGMutablePath(); for (x, y, r) in Shape.strewn(w, h, Int(n * per * h / 150), seed) where free(x, y) { p.dot(x, y, a + r * (z - a)) }
            g.paint(p, white, alpha * (night ? 0.8 : 1))
        }
        g.paint(Shape.pines(w, h - 12), Ink.pair(0x2C7C5F, 0x0B2A2A), night ? 0.9 : 0.5)
        g.paint(Shape.drift(w, h, 5, 118, min(17, h * 0.21), 2), Ink.pair(0xCFE0D8, 0x1F4236), night ? 1 : 0.75)
        if let s = b.scene, room >= 88 { scene(g, s, mid, h - 6, min(0.94, (h - 26) / 62)) }
        if b.garland { g.translateBy(x: b.from, y: 0); garland(g, w - b.from, 8) }
        g.restoreGState()
        // 雪边最上面的一道亮边，下面多盖住一点，不露出绿色的毛边
        g.saveGState(); g.addPath(Shape.drift(w, h, night ? 3.2 : 4, 92, min(11, h * 0.15))); g.addPath(Shape.drift(w, h, 0.2, 92, min(11, h * 0.15))); g.clip(using: .evenOdd)
        g.setFillColor((night ? Ink.pair(0xB9CFC5, 0xB9CFC5) : white).withAlphaComponent(night ? 0.85 : 1).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h)); g.restoreGState()
    }

    /// 冷杉枝编的花环，隔一段钉一下，中间垂下来，挂着小灯。红色最多。夜里灯是亮的
    private static func garland(_ g: CGContext, _ w: CGFloat, _ y: CGFloat) {
        let night = night, n = max(2, Int((w / 128).rounded())), seg = w / CGFloat(n), sag: CGFloat = 11, line = CGMutablePath(), back = CGMutablePath(), front = CGMutablePath()
        func at(_ i: Int, _ t: CGFloat) -> (x: CGFloat, y: CGFloat, a: CGFloat) { ((CGFloat(i) + t) * seg, y + 4 * sag * t * (1 - t), atan2(4 * sag * (1 - 2 * t), seg)) }
        var lamps: [(x: CGFloat, y: CGFloat, a: CGFloat, c: NSColor)] = []
        for i in 0..<n {
            line.move(to: CGPoint(x: CGFloat(i) * seg, y: y)); line.addQuadCurve(to: CGPoint(x: CGFloat(i + 1) * seg, y: y), control: CGPoint(x: (CGFloat(i) + 0.5) * seg, y: y + 2 * sag))
            let twigs = Int((seg / 8.5).rounded()), here = max(2, Int((seg / 27).rounded()))
            for j in 0...twigs {
                let p = at(i, CGFloat(j) / CGFloat(twigs)), lean: CGFloat = j % 2 == 0 ? -0.78 : 0.78, l = 9.5 + CGFloat((j * 7 + i * 3) % 4)
                back.addPath(Shape.leaf, transform: .put(p.x, p.y, l, p.a + lean, tall: 2.5)); front.addPath(Shape.leaf, transform: .put(p.x + 2.5, p.y, l * 0.86, p.a + .pi + lean, tall: 2.2))
            }
            for j in 0..<here { let p = at(i, (CGFloat(j) + 0.5) / CGFloat(here)); lamps.append((p.x, p.y, p.a * 0.5, [red, gold, red, cream][lamps.count % 4])) }
        }
        if night { for l in lamps { glow(g, l.x, l.y + 6.5, 13, l.c === red ? Ink.pair(0xFF5A62, 0xFF5A62) : gold, 0.8) } }
        g.addPath(line); g.setStrokeColor(wire.cgColor); g.setLineWidth(1.6); g.strokePath()
        g.paint(back, Ink.pair(0x2C7A59, 0x1F5F47)); g.paint(front, Ink.pair(0x3E9B73, 0x2B7C5E))
        for l in lamps {
            g.setFillColor(brass.cgColor); g.fill(CGRect(x: l.x - 1.7, y: l.y + 0.2, width: 3.4, height: 2.8))
            g.paint(Shape.lamp.copy(using: [.put(l.x, l.y, 0.92, l.a)])!, l.c)
            g.move(to: CGPoint(x: l.x - 1.7, y: l.y + 4.6)); g.addQuadCurve(to: CGPoint(x: l.x - 1.9, y: l.y + 8.2), control: CGPoint(x: l.x - 2.6, y: l.y + 6.4))
            g.setStrokeColor(white.withAlphaComponent(night ? 0.8 : 0.55).cgColor); g.setLineWidth(1); g.setLineCap(.round); g.strokePath()
        }
    }

    // MARK: 雪地上的东西

    private static func scene(_ g: CGContext, _ s: Scene, _ x: CGFloat, _ ground: CGFloat, _ k: CGFloat) {
        let sparks: [(CGFloat, CGFloat, CGFloat)] = s == .house ? [(-46, 34, 5), (36, 50, 3.6)] : [(-44, 34, 5.4), (-30, 14, 3.2), (48, 42, 4.6)], p = CGMutablePath()
        for (dx, up, r) in sparks { p.addPath(Shape.sparkle, transform: .put(x + dx * k, ground - up * k, r * k)) }
        g.paint(p, glint)
        if s == .house { house(g, x - 38 * k, ground, 48 * k); cone(g, x + 12 * k, ground + k, 42 * k) } else { cone(g, x - 26 * k, ground, 56 * k); present(g, x + 22 * k, ground, 19 * k, 17 * k) }
    }
    private static func stand(_ g: CGContext, _ x: CGFloat, _ y: CGFloat, _ k: CGFloat, _ draw: () -> Void) { g.saveGState(); g.translateBy(x: x, y: y); g.scaleBy(x: k, y: k); draw(); g.restoreGState() }

    /// 戴帽子的条纹小树，h 是多高
    private static func cone(_ g: CGContext, _ x: CGFloat, _ ground: CGFloat, _ h: CGFloat) {
        stand(g, x, ground - h, h / 78) {
            g.setFillColor(bark.cgColor); g.fill(CGRect(x: 26.5, y: 68, width: 7, height: 10))
            for i in 0..<7 { g.paint(Shape.stripe(i), [leafLight, snowTree, leaf][i % 3]) }
            let hot: [(CGFloat, CGFloat, CGFloat)] = [(24, 40, 2.6), (38.5, 53, 2.8), (16.5, 63, 2.8)], warm: [(CGFloat, CGFloat, CGFloat)] = [(34, 34, 2.2), (27.5, 56, 2.6), (43.5, 66.5, 2.6)]
            for (l, c) in [(hot, red), (warm, gold)] { for (x, y, r) in l { if night { glow(g, x, y, r * 3, c, 0.7) }; g.paint(CGPath(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r), transform: nil), c) } }
            stand(g, 13.5, -8, 0.86) {
                g.translateBy(x: 18, y: 27); g.rotate(by: -0.105); g.translateBy(x: -18, y: -27)
                g.paint(Shape.hat, red); g.paint(Shape.fold, redDeep, 0.75)
                let fur = CGMutablePath(); fur.addRoundedRect(in: CGRect(x: 3.1, y: 22.8, width: 30.6, height: 8.6), cornerWidth: 4.3, cornerHeight: 4.3); fur.dot(36.2, 17.4, 3.8); g.paint(fur, snow)
            }
        }
    }
    private static func house(_ g: CGContext, _ x: CGFloat, _ ground: CGFloat, _ h: CGFloat) {
        stand(g, x, ground - h, h / 58) {
            func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: NSColor) { g.setFillColor(c.cgColor); g.fill(CGRect(x: x, y: y, width: w, height: h)) }
            func dots(_ l: [(CGFloat, CGFloat, CGFloat)], _ c: NSColor) { let p = CGMutablePath(); for (x, y, r) in l { p.dot(x, y, r) }; g.paint(p, c) }
            box(44, 8, 8, 16, brickDeep); box(8, 30, 48, 28, brick); box(8, 30, 48, 5, NSColor.black.withAlphaComponent(0.12))
            g.paint(CGPath(roundedRect: CGRect(x: 40.4, y: 5.4, width: 15.2, height: 4.4), cornerWidth: 2.2, cornerHeight: 2.2, transform: nil), snow); g.paint(Shape.roof, snow)
            let arch = CGMutablePath(); arch.dot(32, 44, 5); arch.addRect(CGRect(x: 27, y: 44, width: 10, height: 14)); g.paint(arch, door)
            for x in [13.5, 42.5] as [CGFloat] { if night { glow(g, x + 4, 45, 13, gold, 0.6) }; box(x, 41, 8, 8, window); box(x + 3.5, 41, 1, 8, brickDeep); box(x, 44.5, 8, 1, brickDeep) }
            dots([(32, 20, 4)], leafDeep); dots([(32, 20, 2)], snow); dots([(29.4, 22.6, 1), (34.6, 22.6, 1), (32, 16.6, 1), (34.6, 51, 0.9)], gold)
        }
    }
    private static func present(_ g: CGContext, _ x: CGFloat, _ ground: CGFloat, _ w: CGFloat, _ h: CGFloat) {
        stand(g, x, ground - h, 1) {
            let m = w / 2, lid = h * 0.16, box = CGMutablePath(), bow = CGMutablePath()
            box.addRoundedRect(in: CGRect(x: 0, y: h * 0.3, width: w, height: h * 0.7), cornerWidth: 1.6, cornerHeight: 1.6); box.addRect(CGRect(x: -1.5, y: lid, width: w + 3, height: h * 0.2)); g.paint(box, gift)
            g.setFillColor(NSColor.black.withAlphaComponent(0.12).cgColor); g.fill(CGRect(x: -1.5, y: h * 0.34, width: w + 3, height: 1.2))
            bow.addRect(CGRect(x: m - 1.8, y: lid, width: 3.6, height: h * 0.84)); let o = CGPoint(x: m, y: h * 0.17); bow.move(to: o)
            for s in [-1, 1] as [CGFloat] { bow.addCurve(to: o, control1: CGPoint(x: m + s * w * 0.47, y: -h * 0.2), control2: CGPoint(x: m + s * w * 0.58, y: h * 0.16)) }
            g.paint(bow, gold)
        }
    }

    /// 一整棵圣诞树：四层，压着雪，挂着小球，顶上一颗星。夜里灯是亮的
    static func tree(_ g: CGContext, _ x: CGFloat, _ y: CGFloat, _ h: CGFloat) {
        let night = night
        stand(g, x, y, h / 112) {
            g.setFillColor(bark.cgColor); g.fill(CGRect(x: 35.5, y: 100, width: 9, height: 12))
            for i in (0..<4).reversed() { g.paint(Shape.bough(i), i % 2 == 1 ? leaf : leafLight) }
            for i in 0..<4 { g.paint(Shape.cap(i), snowTree, night ? 0.42 : 1) }
            g.addPath(Shape.cord); g.setStrokeColor(Ink.pair(0xE7F3EA, 0xF6E7B4).withAlphaComponent(night ? 0.5 : 0.8).cgColor); g.setLineWidth(0.9); g.strokePath()
            for (x, y, c) in Shape.bulbs { let c = [red, gold, cream][c]; if night { glow(g, x, y, 9, c === cream ? gold : c, 0.6) }; g.paint(CGPath(ellipseIn: CGRect(x: x - 2.9, y: y - 2.9, width: 5.8, height: 5.8), transform: nil), c) }
            if night { glow(g, 40, 9, 18, gold, 0.55) }; g.paint(Shape.star.copy(using: [.put(40, 9, 8.5)])!, glint)
        }
    }

    /// 压在方块两个上角的雪。w：方块多宽，r：圆角
    static func corners(_ g: CGContext, _ w: CGFloat, _ r: CGFloat) {
        for (l, flip) in [(min(62, w * 0.5), false), (min(54, w * 0.42), true)] where l >= 40 {
            g.saveGState(); if flip { g.translateBy(x: w, y: 0); g.scaleBy(x: -1, y: 1) }
            let p = Shape.corner(l, r); g.paint(p, Ink.pair(0xF4F9FB, 0xE4EEF0)); g.addPath(p); g.setStrokeColor(Ink.pair(0xBFD1DA, 0xA9BFC6).cgColor); g.setLineWidth(0.7); g.strokePath(); g.restoreGState()
        }
    }
}

private extension CGContext {
    func paint(_ p: CGPath, _ c: NSColor, _ alpha: CGFloat = 1) { addPath(p); setFillColor((alpha < 1 ? c.usingColorSpace(.sRGB)!.withAlphaComponent(alpha) : c).cgColor); fillPath() }
}
private extension CGMutablePath {
    func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) { addEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)) }
}
private extension CGPath { func copy(using t: [CGAffineTransform]) -> CGPath? { var t = t[0]; return copy(using: &t) } }
private extension CGAffineTransform {
    /// 放到 (x, y)，转 a，放大 k 倍。tall：竖着的方向另外放大几倍
    static func put(_ x: CGFloat, _ y: CGFloat, _ k: CGFloat, _ a: CGFloat = 0, tall: CGFloat? = nil) -> CGAffineTransform { CGAffineTransform(translationX: x, y: y).rotated(by: a).scaledBy(x: k, y: tall ?? k) }
}

/// 画里用到的形状
private enum Shape {
    /// SVG 路径的写法，够用就行：M L H V C Q Z，小写是相对位置，数字之间用空格隔开
    static func svg(_ d: String) -> CGPath {
        let p = CGMutablePath(); var at = CGPoint.zero, i = d.startIndex
        while i < d.endIndex {
            let c = d[i], from = d.index(after: i), end = d[from...].firstIndex(where: \.isLetter) ?? d.endIndex, v = d[from..<end].split(separator: " ").map { CGFloat(Double($0) ?? 0) }, o = c.isLowercase ? at : .zero
            func q(_ j: Int) -> CGPoint { CGPoint(x: v[j] + o.x, y: v[j + 1] + o.y) }
            switch c.lowercased() {
            case "m": at = q(0); p.move(to: at)
            case "l": at = q(0); p.addLine(to: at)
            case "h": at.x = v[0] + o.x; p.addLine(to: at)
            case "v": at.y = v[0] + o.y; p.addLine(to: at)
            case "q": p.addQuadCurve(to: q(2), control: q(0)); at = q(2)
            case "c": p.addCurve(to: q(4), control1: q(0), control2: q(2)); at = q(4)
            default: p.closeSubpath()
            }
            i = end
        }
        return p
    }
    static let sparkle = svg("M0 -1Q0.16 -0.16 1 0Q0.16 0.16 0 1Q-0.16 0.16 -1 0Q-0.16 -0.16 0 -1Z"), leaf = svg("M0 0Q0.45 -1.5 1 0Q0.45 1.5 0 0Z"), lamp = svg("M-2 2.4C-4.2 5.6 -3.6 9.6 0 12.6C3.6 9.6 4.2 5.6 2 2.4Z")
    static let pine = svg("M0 -1L0.198 -0.62H0.108L0.288 -0.3H0.162L0.36 0H-0.36L-0.162 -0.3H-0.288L-0.108 -0.62H-0.198Z")
    static let hat = svg("M5.5 25.5C7 14.5 14.5 5.2 24.5 4.6C31 4.2 35.6 8.2 36.6 15.4C33.6 12.6 30.6 12.4 28.6 13.6C30.4 17 31 21 31 25.5Z"), fold = svg("M24.5 4.6C31 4.2 35.6 8.2 36.6 15.4C33.6 12.6 30.6 12.4 28.6 13.6C27.6 10.4 26 7 24.5 4.6Z")
    static let roof = svg("M32 5L62 30.5c1.6 3.6 -2 6.3 -5 4.4c-2 -1.4 -3.6 -1.2 -5 0.4c-1.8 1.8 -4.2 1.6 -6 0c-1.6 -1.5 -3.2 -1.4 -4.8 0c-1.8 1.6 -4.6 1.8 -6.4 0c-1.5 -1.5 -3.6 -1.5 -5.2 0c-1.9 1.8 -4.4 1.6 -6.2 0c-1.5 -1.4 -3.4 -1.2 -5 0c-2 1.6 -4.6 1.4 -6.4 -0.4c-1.4 -1.4 -3 -1.4 -5 0c-3 1.9 -6.6 -0.8 -5 -4.4Z")
    static let cord = svg("M33 31Q40 35 47 31M28 52Q34 57 40 56Q46 57 52 52M20 73Q26 79 32 78Q40 81 48 78Q54 79 60 73M12 92Q18 98 25 97Q32 100 40 99Q48 100 55 97Q62 98 68 92")
    static let bulbs: [(CGFloat, CGFloat, Int)] = [(33, 31, 0), (47, 31, 1), (28, 52, 2), (40, 56, 0), (52, 52, 1), (20, 73, 1), (32, 78, 2), (48, 78, 0), (60, 73, 2), (12, 92, 0), (25, 97, 1), (40, 99, 2), (55, 97, 0), (68, 92, 1)]
    static let moon = CGPath(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2), transform: nil).subtracting(CGPath(ellipseIn: CGRect(x: -0.316, y: -0.9, width: 1.8, height: 1.8), transform: nil))
    static let star: CGPath = { let p = CGMutablePath(); p.addLines(between: (0..<10).map { i in let a = CGFloat(i) * .pi / 5 - .pi / 2, r: CGFloat = i % 2 == 0 ? 1 : 0.46; return CGPoint(x: r * cos(a), y: r * sin(a)) }); p.closeSubpath(); return p }()

    /// 绿底上很淡的花纹：小树、星光、圆球、铃铛，一行行错开
    static func weave(_ w: CGFloat, _ h: CGFloat) -> CGPath {
        let p = CGMutablePath()
        for (row, y) in stride(from: 12, to: h + 10, by: 34).enumerated() { for (col, x) in stride(from: row % 2 == 1 ? 4 : 27, to: w + 10, by: 46).enumerated() {
            let k = (col + row * 2) % 4; p.addPath([small, sparkle, ball, bell][k], transform: .put(x, y, [0.95, 6.5, 0.95, 0.85][k]))
        } }
        return p
    }
    private static let small = svg("M0 -9l5 7h-2.2l4.2 6h-5.6v3h-2.8v-3h-5.6l4.2 -6h-2.2Z")
    private static let ball: CGPath = { let p = CGMutablePath(); p.dot(0, 1.5, 5); p.addRect(CGRect(x: -1.6, y: -7, width: 3.2, height: 2.4)); return p }()
    private static let bell: CGPath = { let p = CGMutablePath(); p.addPath(svg("M0 -7c4 0 5 3 5 6.5c0 2.5 1 3.4 2 4.5h-14c1 -1.1 2 -2 2 -4.5c0 -3.5 1 -6.5 5 -6.5Z")); p.dot(0, 6.4, 1.9); return p }()

    /// 一片起伏的雪，铺在 w × h 的底边上，至少 base 厚
    static func drift(_ w: CGFloat, _ h: CGFloat, _ base: CGFloat, _ span: CGFloat, _ rise: CGFloat, _ seed: CGFloat = 0) -> CGPath {
        let n = max(3, Int((w / span).rounded())), s = w / CGFloat(n), p = CGMutablePath(); p.move(to: CGPoint(x: 0, y: h)); p.addLine(to: CGPoint(x: 0, y: h - base))
        for i in 0..<n { let x = CGFloat(i) * s, top = h - base - rise * (0.55 + 0.45 * abs(sin((CGFloat(i + 1) + seed) * 2.1))); p.addCurve(to: CGPoint(x: x + s, y: h - base), control1: CGPoint(x: x + s * 0.28, y: top), control2: CGPoint(x: x + s * 0.72, y: top)) }
        p.addLine(to: CGPoint(x: w, y: h)); p.closeSubpath(); return p
    }
    /// 撒开的点：横着大致均匀，竖着随便。第三个数 0 到 1，定大小用。同样的 seed 每次都一样
    static func strewn(_ w: CGFloat, _ h: CGFloat, _ n: Int, _ seed: Int) -> [(CGFloat, CGFloat, CGFloat)] {
        var s = seed * 9301; func next() -> CGFloat { s = (s * 9301 + 49297) % 233280; return CGFloat(s) / 233280 }
        return (0..<max(0, n)).map { i in let x = (CGFloat(i) + 0.2 + next() * 0.6) / CGFloat(n) * w, y = next() * h; return (x, y, next()) }
    }
    /// 远处的一排冷杉
    static func pines(_ w: CGFloat, _ y: CGFloat) -> CGPath {
        let n = max(3, Int((w / 46).rounded())), p = CGMutablePath()
        for i in 0..<n { p.addPath(pine, transform: .put((CGFloat(i) + 0.5) * w / CGFloat(n) + CGFloat((i * 37) % 13) - 6, y, 15 + CGFloat((i * 53) % 15))) }
        return p
    }
    /// 条纹小树从上往下第 i 道
    static func stripe(_ i: Int) -> CGPath {
        func y(_ i: Int) -> CGFloat { 19 + 51 * CGFloat(i) / 7 }; func half(_ y: CGFloat) -> CGFloat { (y - 14) / 56 * 25 }; func dip(_ i: Int) -> CGFloat { 2.4 + CGFloat(i) * 1.5 }
        let (a, b) = (y(i), y(i + 1)), p = CGMutablePath(); p.move(to: CGPoint(x: 30 - half(a), y: a)); p.addQuadCurve(to: CGPoint(x: 30 + half(a), y: a), control: CGPoint(x: 30, y: a + dip(i)))
        p.addLine(to: CGPoint(x: 30 + half(b), y: b)); p.addQuadCurve(to: CGPoint(x: 30 - half(b), y: b), control: CGPoint(x: 30, y: b + dip(i + 1))); p.closeSubpath(); return p
    }
    /// 大树的第 i 层：尖、底、半边多宽
    private static let tiers: [(CGFloat, CGFloat, CGFloat)] = [(10, 40, 16), (26, 62, 24), (46, 84, 31), (66, 102, 37)]
    static func bough(_ i: Int) -> CGPath {
        let (top, base, half) = tiers[i], mid = (top + base) / 2, n = 4 + i, w = 2 * half / CGFloat(n), p = CGMutablePath(), tip = CGPoint(x: 40, y: top); p.move(to: tip)
        p.addCurve(to: CGPoint(x: 40 + half, y: base), control1: CGPoint(x: 40 + half * 0.3, y: mid), control2: CGPoint(x: 40 + half * 0.72, y: base - 7))
        for j in 0..<n { let x = 40 + half - CGFloat(j) * w; p.addQuadCurve(to: CGPoint(x: x - w, y: base), control: CGPoint(x: x - w / 2, y: base + 6.5)) }
        p.addCurve(to: tip, control1: CGPoint(x: 40 - half * 0.72, y: base - 7), control2: CGPoint(x: 40 - half * 0.3, y: mid)); p.closeSubpath(); return p
    }
    /// 压在那一层尖上的雪
    static func cap(_ i: Int) -> CGPath {
        let (top, base, half) = tiers[i], y = top + (base - top) * 0.42, w = half * 0.4, up = top + (y - top) * 0.45, p = CGMutablePath(), tip = CGPoint(x: 40, y: top)
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: 40 + x * w, y: y) }
        p.move(to: tip); p.addCurve(to: at(1, y), control1: at(0.5, up), control2: at(0.9, y - 3)); p.addQuadCurve(to: at(0.2, y - 0.5), control: at(0.55, y + 4.5)); p.addQuadCurve(to: at(-0.28, y), control: at(0, y + 5))
        p.addQuadCurve(to: at(-1, y), control: at(-0.62, y + 4.5)); p.addCurve(to: tip, control1: at(-0.9, y - 3), control2: at(-0.5, up)); p.closeSubpath(); return p
    }
    /// 压在左上角的雪，w 长，r 是那个角的圆角
    static func corner(_ w: CGFloat, _ r: CGFloat) -> CGPath {
        svg("M-0.6 \(r * 0.98)C-1.2 \(r * 0.32) \(r * 0.34) -2.6 \(r) -2.6H\(w - 7)C\(w - 2) -2.6 \(w + 1) -1 \(w) 0.8C\(w - 1.6) 3.6 \(w - 7) 2.4 \(w - 10) 2.6"
            + "C\(w - 14) 3 \(w - 14.4) 8.6 \(w - 19) 8.6C\(w - 23.6) 8.6 \(w - 23) 4 \(w - 28) 3.8" + (w < 52 ? "C\(w - 32) 3.6 \(r + 1) 4.4 \(r * 0.74) \(r * 0.62)" : "C\(w - 33) 3.6 \(w - 33.4) 6.2 \(w - 38) 6C\(w - 44) 5.8 \(r + 1) 4.4 \(r * 0.74) \(r * 0.62)")
            + "C\(r * 0.52) \(r * 0.94) \(r * 0.5) \(r * 1.3) \(r * 0.22) \(r * 1.3)C0 \(r * 1.3) -0.4 \(r * 1.14) -0.6 \(r * 0.98)Z")
    }
}

/// 卡片最上面的冷杉绿顶带。上面的字用 skin.onField 的颜色。卡片透明时它留得实一些，字才看得清
struct FirBand: View {
    var k: CGFloat = 1
    var band = Festive.Band()
    @Environment(\.skin) private var skin
    var body: some View {
        let solid = skin.isPlain ? 1 : 1 - skin.clear * 0.2
        Painted(key: "\(k) \(band) \(solid)") { g, s in g.scaleBy(x: k, y: k); Festive.band(g, s.width / k, s.height / k, band, solid: solid) }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// 平安夜和圣诞节的圣诞树
struct LittleTree: View {
    let height: CGFloat
    var body: some View { Painted(key: "\(height)") { g, _ in Festive.tree(g, 0, 0, height) }.frame(width: height * 80 / 112, height: height).allowsHitTesting(false).accessibilityHidden(true) }
}

/// 压在今天那一格两个上角的雪，比格子高出一点
struct SnowCorners: View {
    let radius: CGFloat, k: CGFloat
    private static let up: CGFloat = 4
    var body: some View {
        Painted(key: "\(radius) \(k)") { g, s in g.scaleBy(x: k, y: k); g.translateBy(x: Self.up, y: Self.up); g.scaleBy(x: 0.8, y: 0.8); Festive.corners(g, (s.width / k - 2 * Self.up) / 0.8, radius / k / 0.8) }
            .padding(.horizontal, -Self.up * k).frame(height: 28 * k).offset(y: -Self.up * k).allowsHitTesting(false).accessibilityHidden(true)
    }
}
