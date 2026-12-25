import Core
import SwiftUI

/// 桌面上点“外观”弹出的小卡片：改了马上看到效果。设置里的“外观”那一页用的是同样的几样东西
struct LookCard: View {
    @AppStorage("skinMode") private var mode = "auto"
    @AppStorage("skinGlass") private var glass = false
    @AppStorage("wpScale") private var scale = 1.0
    /// 只是为了改了以后更新“恢复默认”
    @AppStorage("skinClear") private var clear = 0.0
    @AppStorage("skinTile") private var tile: Double?
    @AppStorage("skinTint") private var tint = "ink"
    @AppStorage("skinTintXmas") private var festive = "ink"
    let more: () -> Void, close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack { Text(L("外观")).font(16, .semibold); Spacer(); CloseButton(act: close) }
            ThemePicker(width: 139)
            line(L("深浅")) { Segments(items: [("auto", L("自动")), ("light", L("浅色")), ("dark", L("深色"))], value: $mode, width: 58) }
            line(L("主题色")) { TintPicker(size: 18, gap: 3) }
            line(L("卡片透明")) { ClearSlider() }
            line(L("色块透明")) { TileSlider() }
            line(L("毛玻璃")) { Toggle(L("毛玻璃"), isOn: $glass).labelsHidden().toggleStyle(.switch).controlSize(.small) }
            line(L("大小")) { Slider(value: $scale, in: 0.7...1.5).labelsHidden().controlSize(.small) }
            HStack {
                Button(L("恢复默认")) { Skin.reset() }.buttonStyle(Ghost()).disabled(Skin.untouched).opacity(Skin.untouched ? 0.4 : 1).padding(.leading, -6)
                Spacer()
                Button(L("更多设置…"), action: more).buttonStyle(Pill())
            }.padding(.top, 2)
        }.foregroundStyle(Ink.text).padding(18).frame(width: 330)
    }
    private func line<V: View>(_ t: String, @ViewBuilder _ v: () -> V) -> some View {
        HStack(spacing: 12) { Text(t).font(13).foregroundStyle(Ink.soft).frame(width: 54, alignment: .leading); Spacer(minLength: 0); v() }.frame(minHeight: 24)
    }
}

/// 小卡片右上角的叉
struct CloseButton: View {
    let act: () -> Void
    var body: some View { Button(action: act) { Image(systemName: "xmark").font(11, .semibold) }.buttonStyle(Ghost()).help(L("关掉（点别处也可以）")).accessibilityLabel(L("关掉")).padding(.trailing, -6) }
}

/// 选主题：画一张缩小的日历
struct ThemePicker: View {
    @AppStorage("skinTheme") private var theme = Theme.plain
    let width: CGFloat
    @Environment(\.skin) private var skin
    var body: some View {
        HStack(spacing: 14) {
            ForEach(Theme.allCases) { t in
                Button { theme = t } label: {
                    VStack(spacing: 6) {
                        sample(t).frame(width: width, height: 80).overlay { RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(theme == t ? skin.tint.fill : .clear, lineWidth: 2).padding(-4) }
                        Text(t.name).font(12, theme == t ? .semibold : .regular).foregroundStyle(theme == t ? Ink.text : Ink.soft)
                    }.padding(.top, 5).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(t.name).accessibilityAddTraits(theme == t ? .isSelected : [])
            }
        }
    }
    private func sample(_ t: Theme) -> some View {
        func c(_ v: UInt32) -> Color { Color(nsColor: Ink.pair(v, v)) }
        let p = t.palette, x = t == .xmas, r = RoundedRectangle(cornerRadius: 8, style: .continuous)
        let own: [Int: Color] = x ? [3: c(0x25805E), 8: c(0xC62430), 10: c(0x2F78B8), 13: c(0xF0BE4A)] : [3: c(0x2B63E8), 8: p.text, 10: c(0xD8343B), 13: c(0xFFC53D)]
        return VStack(alignment: .leading, spacing: 3) {
            Capsule().fill(x ? .white : p.text).frame(width: 24, height: 5).padding(.bottom, x ? 9 : 2)
            ForEach(0..<3, id: \.self) { i in HStack(spacing: 3) { ForEach(0..<6, id: \.self) { j in RoundedRectangle(cornerRadius: 3).fill(own[i * 6 + j] ?? p.tile) } } }
        }
        .padding(.horizontal, 9).padding(.top, x ? 16 : 11).padding(.bottom, x ? 7 : 9)
        .background {
            ZStack(alignment: .top) {
                r.fill(p.card)
                if x { FirBand(k: 0.4, band: .init(scene: .tree, left: 150)).frame(height: 31).clipShape(UnevenRoundedRectangle(topLeadingRadius: 8, topTrailingRadius: 8, style: .continuous)) }
            }
        }
        .overlay { r.strokeBorder(.primary.opacity(0.14), lineWidth: 0.5) }
    }
}

/// 每个主题各记各的主题色
struct TintPicker: View {
    @AppStorage("skinTheme") private var theme = Theme.plain
    @AppStorage("skinTint") private var plain = "ink"
    @AppStorage("skinTintXmas") private var festive = "ink"
    let size: CGFloat, gap: CGFloat
    private var tint: String { get { theme == .xmas ? festive : plain } nonmutating set { if theme == .xmas { festive = newValue } else { plain = newValue } } }
    var body: some View {
        HStack(spacing: gap) {
            ForEach(Tint.all) { t in
                Button { tint = t.id } label: {
                    Circle().fill(t.fill).frame(width: size, height: size).overlay { if tint == t.id { Image(systemName: "checkmark").font(size * 0.45, .bold).foregroundStyle(t.on) } }
                        .padding(3).overlay { Circle().strokeBorder(tint == t.id ? t.fill : .clear, lineWidth: 1.5) }.contentShape(Circle())
                }.buttonStyle(.plain).help(t.name).accessibilityLabel(t.name).accessibilityAddTraits(tint == t.id ? .isSelected : [])
            }
        }
    }
}

struct ClearSlider: View {
    @AppStorage("skinClear") private var clear = 0.0
    var body: some View {
        HStack(spacing: 8) { Slider(value: $clear, in: 0...Skin.most).labelsHidden().controlSize(.small).accessibilityLabel(L("卡片透明度")); percent(clear).foregroundStyle(Ink.soft) }
    }
}

/// 日程色块的透明度。没有单独调过时跟着卡片变；调过以后，点右边的数字恢复跟随
struct TileSlider: View {
    @AppStorage("skinClear") private var clear = 0.0
    @AppStorage("skinTile") private var tile: Double?
    var body: some View {
        HStack(spacing: 8) {
            Slider(value: Binding(get: { tile ?? Skin.follow(clear) }, set: { tile = $0 }), in: 0...Skin.most).labelsHidden().controlSize(.small).accessibilityLabel(L("日程色块透明度"))
            if let tile { Button { self.tile = nil } label: { percent(tile).underline() }.buttonStyle(.plain).foregroundStyle(Ink.soft).help(L("点一下，改回跟着卡片一起变")) }
            else { Text(L("跟随")).font(12).foregroundStyle(Ink.faint).frame(width: 36, alignment: .trailing).help(L("跟着卡片一起变透明。拖动滑块可以单独调")) }
        }
    }
}
private func percent(_ v: Double) -> some View { Text("\(Int((v * 100).rounded()))%").font(12).monospacedDigit().frame(width: 36, alignment: .trailing) }
