import AppKit
import Core
import SwiftUI

/// 一天的假期和节日。公共假期是“这一天”的事，画在格子上：浅橙的底、橙色的边和“休”。日程是压在格子上的实心色块，两样一眼分得开
struct DayMark: Equatable {
    /// 放假的；调休上班的；不放假的节日、节气和别人的生日
    private(set) var off: [Holiday] = [], work: [Holiday] = [], text: String?

    init(_ ev: [CalEvent]) {
        for e in ev where e.isNote {
            if let h = e.holiday { if h.work { if !work.contains(h) { work.append(h) } } else if !off.contains(h) { off.append(h) } } else if text == nil { text = e.title }
        }
    }
    var isOff: Bool { !off.isEmpty }
    /// 要写“休”（false）还是“班”（true）
    var tags: [Bool] { (off.isEmpty ? [] : [false]) + (work.isEmpty ? [] : [true]) }
    private var shown: [Holiday] { isOff ? off : work }
    var names: [String] { shown.reduce(into: []) { if !$0.contains($1.name) { $0.append($1.name) } } }
    /// 哪里的假期
    var place: String {
        let p = Set(shown.map(\.place))
        return p.count == 2 && isOff && !p.contains(.other) ? L("中国、日本假期") : p.count == 1 ? shown[0].place(shown[0].work) : shown.first.map { Holiday(name: "", place: .other, work: $0.work).place($0.work) } ?? ""
    }
    var tip: String { (off + work).map { L("\($0.name)（\($0.place($0.work))）") }.joined(separator: "\n") }
    /// 双击这一天时：没有要做的事，也没有自己加的假期可改
    static func isFree(_ ev: [CalEvent]) -> Bool { ev.allSatisfy { $0.isNote && !$0.editable } }

    private static var known: [String: Holiday?] = [:]
    fileprivate static func holiday(_ title: String, _ calendar: String?) -> Holiday? {
        let k = (calendar ?? "\u{1}") + "\u{2}" + title
        if let h = known[k] { return h }
        let h = Holiday.of(title, readOnly: calendar != nil, calendar: calendar ?? ""); known[k] = h; return h
    }
}

extension Holiday {
    /// “中国假期”“日本假期”“中国调休上班”
    func place(_ work: Bool) -> String {
        switch place { case .china: work ? L("中国调休上班") : L("中国假期"); case .japan: L("日本假期"); case .other: work ? L("调休上班") : L("公共假期") }
    }
}

extension CalEvent {
    /// 是不是公共假期。订阅的日历里的，和自己加的“日本假期：元日”都算
    var holiday: Holiday? { allDay ? DayMark.holiday(title, editable ? nil : source) : nil }
}

/// 公共假期的颜色：橙色只给它用，日程的色块都不是这个颜色
enum Rest {
    private static func clear(_ v: UInt32, _ light: CGFloat, _ dark: CGFloat) -> NSColor {
        let c = Ink.pair(v, v).usingColorSpace(.sRGB)!, l = c.withAlphaComponent(light), d = c.withAlphaComponent(dark)
        return NSColor(name: nil) { Skin.dark($0) ? d : l }
    }
    /// 格子的底，和过去了的或别的月份的
    static let nsTint = clear(0xFF8A1F, 0.17, 0.2), nsPale = clear(0xFF8A1F, 0.08, 0.09), nsLine = clear(0xE8710A, 0.62, 0.7)
    static let tint = Color(nsColor: nsTint), pale = Color(nsColor: nsPale), line = Color(nsColor: nsLine)
    /// “休”和“班”的底和字
    static let nsFill = Ink.pair(0xBF5A0A, 0xFFA24A), fill = Color(nsColor: nsFill), ink = Color(nsColor: Ink.pair(0xFFFFFF, 0x3A1D00))
    static let workFill = Color(nsColor: Ink.pair(0x5C6B7A, 0x93A4B5)), workInk = Color(nsColor: Ink.pair(0xFFFFFF, 0x14202B))
}

/// 日期旁边的“休”和“班”，只有公共假期才有
struct RestTag: View {
    var work = false
    let size: CGFloat
    /// 压在今天的格子上时用的颜色
    var on: (fill: Color, ink: Color)?
    static func text(_ work: Bool) -> String { work ? L("班") : L("休") }
    static func width(_ work: Bool, _ size: CGFloat) -> CGFloat { max(size, wide(text(work), size * 0.68, .bold) + size * 0.36) }
    var body: some View {
        Text(Self.text(work)).font(size * 0.68, .bold).fixedSize().foregroundStyle(on?.ink ?? (work ? Rest.workInk : Rest.ink)).frame(width: Self.width(work, size), height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).fill(on?.fill ?? (work ? Rest.workFill : Rest.fill)))
    }
}

extension Skin {
    /// 假期的名字和日期的颜色
    var rest: Letter { signal(6, (0xA84A05, 0xFFB566)) }
    /// 今天那一格上的“休”，颜色和格子反过来
    var restToday: (fill: Color, ink: Color) { (onToday.color, tint.fill) }
}
