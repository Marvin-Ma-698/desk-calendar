import AppKit
import Core
import SwiftUI

/// 在日历上双击了某一天：列出当天的日程，双击一条就能改
struct DayCard: View {
    @ObservedObject var cal: CalendarStore
    let day: Date
    @AppStorage("lunar") private var lunar: Bool?
    @Environment(\.skin) private var skin
    let act: (WallAction) -> Void
    var close: () -> Void = {}

    var body: some View {
        let ev = cal.on(day)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(Fmt.mdw.string(from: day)).font(16, .semibold)
                if Calendar.current.isDateInToday(day) { Text(L("今天")).font(11, .semibold).foregroundStyle(skin.tint.on).padding(.horizontal, 7).padding(.vertical, 2).background(Capsule().fill(skin.tint.fill)) }
                if Language.lunar(lunar) { Text(Lunar.full(day)).font(12).foregroundStyle(Ink.faint) }
                Spacer(minLength: 0); CloseButton(act: close)
            }
            if ev.isEmpty { Text(L("没有安排")).font(13).foregroundStyle(Ink.soft) }
            else if ev.count > 9 { ScrollView { list(ev) }.frame(height: 380) }
            else { list(ev) }
            HStack {
                Button { act(.new(day)) } label: { Label(L("新建"), systemImage: "plus") }.buttonStyle(Pill(main: true))
                Spacer()
                Button { act(.open(day, .day)) } label: { Label(L("放大"), systemImage: "arrow.up.left.and.arrow.down.right") }.buttonStyle(Pill())
            }.padding(.top, 4)
        }
        .foregroundStyle(Ink.text).padding(18).frame(width: 320, alignment: .leading)
    }

    private func list(_ ev: [CalEvent]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(ev) { e in
                EventRow(open: { act(.event(e)) }) {
                    HStack(alignment: .top, spacing: 10) {
                        Text(e.allDay ? L("全天") : Fmt.time.string(from: max(e.start, Calendar.current.startOfDay(for: day)))).font(12.5).monospacedDigit().foregroundStyle(Ink.soft).frame(width: 36, alignment: .leading).padding(.top, 2.5)
                        Badge(e, size: 22)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(e.holiday?.name ?? e.title).font(13.5, .semibold).lineLimit(2).multilineTextAlignment(.leading).padding(.top, 2)
                            if let h = e.holiday { Text(h.place(h.work)).font(12).foregroundStyle(Ink.soft) }
                            if !e.location.isEmpty { Text(e.location).font(12).foregroundStyle(Ink.soft).lineLimit(1) }
                        }
                        Spacer(minLength: 0)
                    }
                }.help(e.tip + L("\n双击修改"))
            }
        }
    }
}

/// 不高时全部显示，高过 most 才滚动。一开始就知道有多高，弹出的窗口才能一次放对位置
struct Tall<V: View>: View {
    let most: CGFloat
    @ViewBuilder let content: () -> V
    var body: some View { ViewThatFits(in: .vertical) { content(); ScrollView { content() } }.frame(maxHeight: most) }
}

/// 没有标题栏的小卡片，点到别处或按 Esc 就收起
final class CardWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override func resignKey() { super.resignKey(); if isVisible { close() } }
    override func cancelOperation(_ sender: Any?) { close() }
    override func keyDown(with e: NSEvent) { if e.keyCode == 53 { close() } else { super.keyDown(with: e) } }
}
