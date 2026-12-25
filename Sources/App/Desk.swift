import Core
import SwiftUI

/// 在桌面上点了什么。day：看这一天；new：在这一天新建；open：在大窗口里打开；space：切到一个 AI 工作区；spaces：列出全部工作区；memory：每个程序占多少内存；chat：打开助手；look：外观
enum WallAction: Equatable { case day(Date), event(CalEvent), new(Date), open(Date, ViewMode), expand, allow, mail, space(AISpace), spaces, memory, chat, look, settings }

/// 桌面左侧的三张卡片：上面是时间、今天和接下来的日程，中间是内存，下面是 AI 助手和邮箱。日程和日期要双击才打开，免得随手一点就弹窗口；按钮照常点一下
struct SideColumn: View {
    static let width: CGFloat = 300, roomy: CGFloat = 560
    @EnvironmentObject var model: AppModel
    @ObservedObject var cal: CalendarStore
    @Environment(\.skin) private var skin
    let clock: Clock
    @AppStorage("wpScale") var scale = 1.0
    @AppStorage("lunar") var lunar: Bool?
    @AppStorage("wpMem") var showMemory = true
    /// 按这个时间排日程。跨天、有日程开始或结束时才更新，不用每分钟重排一遍
    @State private var now = Date()
    let act: (WallAction) -> Void

    private func s(_ v: CGFloat) -> CGFloat { v * scale }

    var body: some View {
        let waiting = model.pending.count, fresh = model.fresh, feet = [waiting > 0, fresh > 0, !model.problems.isEmpty].filter { $0 }.count
        GeometryReader { all in
            VStack(spacing: s(WallLayout.gap)) {
                GeometryReader { g in
                    schedule(DayPlan(cal, now, room: g.size.height / scale, feet: feet), waiting, fresh, model.problems).frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
                }
                .padding(.horizontal, s(24)).padding(.top, s(Self.top)).padding(.bottom, s(14))
                .background(alignment: .top) { if Festive.on { FirBand(k: scale, band: Self.band).frame(height: s(Self.top + DayPlan.top + 13)) } }.card(s(20))
                // 屏幕矮、字又调得大时，地方留给日程
                if showMemory, all.size.height >= s(Self.roomy) { MemoryStrip(memory: model.memory, k: scale) { act(.memory) }.lit(skin).card(s(20)) }
                tools(model.mailRows).lit(skin).padding(.horizontal, s(24)).padding(.top, s(13)).padding(.bottom, s(8)).card(s(20))
            }
        }
        .foregroundStyle(skin.text).frame(width: s(Self.width))
        .onReceive(clock.$now) { t in if DayPlan.changed(cal.on(t), now, t) { now = t } }
    }

    private func title(_ t: String) -> some View { Text(t).font(s(13), .semibold) }
    /// 卡片上边留的空。圣诞外观的顶带盖住时间和日期，右边空着的地方放小树和月亮
    private static var top: CGFloat { Festive.on ? 21 : 16 }
    private static let band = Festive.Band(scene: .tree, left: 204, moon: CGPoint(x: 190, y: 54))

    // MARK: 日程

    func schedule(_ p: DayPlan, _ waiting: Int, _ fresh: Int, _ problems: [String]) -> some View {
        let top = skin.onField
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                ClockFace(clock: clock, size: s(54)).frame(height: s(DayPlan.top - 17))
                HStack(spacing: s(8)) {
                    Text(Fmt.mdw.string(from: now)).font(s(14), .medium)
                    if Language.lunar(lunar) { Text(Lunar.full(now)).font(s(12.5)).foregroundStyle(top.faint) }
                }.frame(height: s(17))
            }.foregroundStyle(top.text).lit(top)
            list(p, waiting, fresh, problems).lit(skin)
        }
    }
    private func list(_ p: DayPlan, _ waiting: Int, _ fresh: Int, _ problems: [String]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if cal.access != .granted {
                Text(cal.access == .denied ? L("日历权限没有打开。在系统设置里把“桌面日程”设为“完全访问”，这里就会显示你的日程。") : L("允许访问日历后，这里会显示你的日程。"))
                    .font(s(13)).foregroundStyle(skin.soft).lineSpacing(s(3)).fixedSize(horizontal: false, vertical: true).padding(.vertical, s(16))
                Button(cal.access == .denied ? L("打开系统设置") : L("允许访问日历")) { act(.allow) }.buttonStyle(Pill(main: true, k: scale))
            } else {
                HStack {
                    title(L("今天")); Spacer()
                    Button { act(.new(now)) } label: { Image(systemName: "plus") }.buttonStyle(Ghost(k: scale)).help(L("新建日程")).padding(.trailing, s(-7))
                }.frame(height: s(26)).padding(.top, s(DayPlan.title - 26))
                if p.today.isEmpty { none(L("没有安排")) }
                ForEach(p.today) { e in EventRow(k: scale, open: { act(.event(e)) }) { row(e, now) }.help(e.tip + L("\n双击修改")) }
                if p.more > 0 { more(p.more, now) }
                if let n = p.next { next(n) }
            }
            Spacer(minLength: s(DayPlan.gap))
            if !problems.isEmpty { foot(L("有内容没有读到"), "exclamationmark.circle", skin.red.style, problems.joined(separator: "\n")) }
            if fresh > 0 { foot(L("自动加入了 \(fresh) 条"), "checkmark.circle", skin.text, L("从邮件和文件里读到的，已经放进日历。点开可以查看、修改或撤销")) }
            if waiting > 0 { foot(L("\(waiting) 条待确认"), "tray", skin.text, L("从邮件和文件里找到的日程，确认后才会加入日历")) }
        }
    }
    private func none(_ t: String) -> some View { Text(t).font(s(13)).foregroundStyle(skin.soft).frame(height: s(DayPlan.line)) }
    /// 一行的高度固定，不随字体变：DayPlan 靠它算放得下几条
    private func line(_ extra: CGFloat = 0) -> CGFloat { s(DayPlan.line - 8 + extra) }
    private func more(_ n: Int, _ d: Date) -> some View {
        Button { act(.day(d)) } label: { Text(L("还有 \(n) 个")).font(s(12)).foregroundStyle(skin.soft).frame(height: line()) }.buttonStyle(Row(k: scale)).help(L("查看这一天的全部日程"))
    }

    private func row(_ e: CalEvent, _ now: Date) -> some View {
        let past = !e.allDay && e.end < now, live = !e.allDay && e.start <= now && e.end >= now
        return HStack(alignment: .top, spacing: s(10)) {
            Text(e.allDay ? L("全天") : Fmt.time.string(from: e.start)).font(s(12.5)).monospacedDigit().foregroundStyle(skin.soft).frame(width: s(36), alignment: .leading).padding(.top, s(0.5))
            Badge(e, size: s(20)).padding(.vertical, s(-2)).padding(.trailing, s(-1))
            VStack(alignment: .leading, spacing: s(1)) {
                Text(e.name(s(13.5), in: s(live ? 118 : 172))).font(s(13.5), .semibold).lineLimit(1)
                if !e.location.isEmpty { Text(e.location).font(s(11.5)).foregroundStyle(skin.soft).lineLimit(1) }
            }
            Spacer(minLength: 0)
            if live { Text(L("进行中")).font(s(10.5), .semibold).foregroundStyle(e.look.text).fixedSize().padding(.horizontal, s(7)).frame(height: s(18)).background(Capsule().fill(e.look.color)) }
        }
        .frame(height: line(e.location.isEmpty ? 0 : DayPlan.place)).opacity(past ? skin.dim(0.45) : 1)
    }

    @ViewBuilder private func next(_ days: [DayPlan.Next]) -> some View {
        title(L("接下来")).frame(height: line()).padding(.top, s(DayPlan.nextTitle - DayPlan.line + 4)).padding(.bottom, s(4))
        if days.isEmpty { none(L("半年内没有安排")) }
        ForEach(days, id: \.day) { x in
            ForEach(x.events) { e in
                HStack(spacing: s(10)) {
                    // 两周以后的只写星期会认错，写上月份
                    Text(e.id != x.events[0].id ? "" : x.day.timeIntervalSince(now) > 13 * 86400 ? Fmt.md.string(from: x.day) : Fmt.weekday.string(from: x.day) + " " + Fmt.day.string(from: x.day)).font(s(12)).monospacedDigit().foregroundStyle(skin.soft)
                        .lineLimit(1).fixedSize().frame(width: s(44), alignment: .leading).contentShape(Rectangle()).onTwice { act(.day(x.day)) }.help(L("双击查看这一天"))
                    EventRow(k: scale, open: { act(.event(e)) }) {
                        HStack(spacing: s(9)) {
                            Badge(e, size: s(20)).padding(.vertical, s(-2))
                            Text(e.name(s(13), in: s(116))).font(s(13), .medium).lineLimit(1)
                            Spacer(minLength: 0)
                            Text(x.more > 0 && e.id == x.events.last?.id ? "+\(x.more)" : e.allDay ? L("全天") : Fmt.time.string(from: e.start)).font(s(11.5)).monospacedDigit().foregroundStyle(skin.soft).fixedSize()
                        }.frame(height: line())
                    }.help(e.tip + L("\n双击修改"))
                }
            }
        }
    }

    private func foot(_ t: String, _ icon: String, _ color: AnyShapeStyle, _ help: String) -> some View {
        Button { act(.expand) } label: {
            HStack(spacing: s(8)) { Image(systemName: icon).font(s(12.5)); Text(t).font(s(13), .medium); Spacer(); Image(systemName: "chevron.right").font(s(10), .semibold).foregroundStyle(skin.faint) }.foregroundStyle(color).frame(height: line())
        }.buttonStyle(Row(k: scale)).help(help)
    }

    // MARK: AI 助手和邮箱

    /// 收起来的助手：看着像一个输入框，点了才打开。图片可以直接拖上来
    private var bar: some View {
        Button { act(.chat) } label: {
            HStack(spacing: s(8)) {
                Image(systemName: "sparkles").font(s(12.5), .semibold).foregroundStyle(skin.text)
                Text(L("问 AI，或贴截图加日程")).font(s(13)).foregroundStyle(skin.soft)
                Spacer(minLength: 0)
                Text("⌃⌥A").font(s(11)).foregroundStyle(skin.faint)
            }.lineLimit(1).padding(.horizontal, s(11)).frame(height: s(34)).background(RoundedRectangle(cornerRadius: s(10), style: .continuous).fill(Ink.fill.opacity(skin.veil))).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(L("打开 AI 助手（⌃⌥A）"))
        .onDrop(of: [.fileURL, .image], isTargeted: nil) { l in guard model.chat.receive(l) else { return false }; act(.chat); return true }
    }
    /// 下面的卡片：助手，和一行邮箱
    func tools(_ rows: [MailRow]) -> some View {
        VStack(alignment: .leading, spacing: s(5)) {
            bar.padding(.horizontal, s(-9))
            HStack(spacing: s(12)) {
                Button { act(.mail) } label: { mail(rows) }.buttonStyle(Row(k: scale)).help(L("管理邮箱"))
                Button { act(.settings) } label: { Image(systemName: "gearshape") }.buttonStyle(Ghost(k: scale)).help(L("设置")).accessibilityLabel(L("设置")).padding(.trailing, s(-7))
            }
        }
    }
    private func mail(_ rows: [MailRow]) -> some View {
                HStack(spacing: s(11)) {
                    if rows.isEmpty { Image(systemName: "envelope").font(s(12)); Text(L("连接邮箱，找出邮件里的日程")).font(s(12.5)) }
                    ForEach(rows.prefix(5)) { r in
                        HStack(spacing: s(5)) { MailDot(state: r.state, size: s(7)); Text(r.name).font(s(12)).foregroundStyle(r.state == .bad ? skin.red.style : skin.soft).truncationMode(.middle) }.help(r.email + "\n" + r.text + L("，") + r.detail)
                    }
                    Spacer(minLength: 0)
                }.lineLimit(1).foregroundStyle(skin.soft).frame(height: line())
    }
}

private struct ClockFace: View {
    @ObservedObject var clock: Clock
    let size: CGFloat
    var body: some View { Text(Fmt.time.string(from: clock.now)).font(.system(size: size, weight: .light)).tracking(-size / 54) }
}

/// 日程卡片里放哪几条。先按行高算好再画：让系统从几种排法里挑的话，每种都要建一遍，多占 8 MB 内存。
struct DayPlan {
    struct Next { let day: Date, events: [CalEvent], more: Int }
    private(set) var today: [CalEvent] = [], more = 0
    /// nil 表示放不下“接下来”
    private(set) var next: [Next]?
    // 大小为 1 时各部分的高度：时间和日期、“今天”、一行、地点多占的、“接下来”、底部留空
    static let top: CGFloat = 80, title: CGFloat = 44, line: CGFloat = 24, place: CGFloat = 15, nextTitle: CGFloat = 36, gap: CGFloat = 12

    /// room：能用的高度；feet：底部还有几行提示
    @MainActor init(_ cal: CalendarStore, _ now: Date, room: CGFloat, feet: Int) {
        let c = Calendar.current, all = cal.on(now).filter { !$0.isNote }, left = all.filter { $0.allDay || $0.end >= now }
        // 半年内有安排的日子，放得下几条就列几条。跨天的只在开始那天列出。假期、节日、节气不是要做的事，今天的和以后的都不列，只在月历上标出来
        let days = (1...183).lazy.compactMap { i -> (Date, [CalEvent])? in
            let d = c.date(byAdding: .day, value: i, to: c.startOfDay(for: now))!, ev = cal.on(d).filter { $0.start >= d && !$0.isNote }
            return ev.isEmpty ? nil : (d, ev)
        }.prefix(18)
        for (t, n) in stride(from: 18, to: 9, by: -1).map({ (9, $0) }) + [(9, 9), (8, 8), (7, 7), (6, 6), (6, 5), (5, 5), (5, 4), (5, 3), (4, 4), (4, 3), (4, 2), (3, 3), (3, 2), (3, 1), (3, 0), (2, 0), (1, 0)] {
            // 今天的放不下时，先显示还没结束的
            let list = all.count <= t ? all : left.isEmpty ? all.suffix(t) : left
            today = Array(list.prefix(t)); more = list.count - today.count
            next = n == 0 ? nil : days.reduce(into: [Next]()) { out, x in // 每天最多两条
                let k = min(2, x.1.count, n - out.reduce(0) { $0 + $1.events.count })
                if k > 0 { out.append(Next(day: x.0, events: Array(x.1.prefix(k)), more: x.1.count - k)) }
            }
            if height + CGFloat(feet) * Self.line <= room { return }
        }
    }
    var height: CGFloat {
        let a = today.isEmpty ? Self.line : today.reduce(0) { $0 + Self.line + ($1.location.isEmpty ? 0 : Self.place) }
        let b = next.map { Self.nextTitle + CGFloat(max(1, $0.reduce(0) { $0 + $1.events.count })) * Self.line } ?? 0
        return Self.top + Self.title + a + (more > 0 ? Self.line : 0) + b + Self.gap
    }
    /// 从 a 到 b 之间，要不要重排：换了一天，或者有日程开始、结束
    static func changed(_ today: [CalEvent], _ a: Date, _ b: Date) -> Bool {
        !Calendar.current.isDate(a, inSameDayAs: b) || today.contains { e in [e.start, e.end].contains { a < $0 && $0 <= b } }
    }
}

/// 桌面右侧的卡片：默认是本月日程，点“年”换成从本月起的 12 个月
struct BoardCard: View {
    @ObservedObject var cal: CalendarStore
    let clock: Clock
    var k: CGFloat = 1
    @State var year = false
    /// 离本月几个月。到了第二天回到本月
    @State var offset = 0
    /// 跨天、今天有日程开始或结束时才更新，不用每分钟重画一遍
    @State private var now = Date()
    @Environment(\.skin) private var skin
    let act: (WallAction) -> Void
    /// 圣诞外观的顶带上挂着花环，标题往下让一点
    static var head: CGFloat { 62 + garland }
    static var garland: CGFloat { Festive.on ? 20 : 0 }

    var body: some View {
        let c = Calendar.current, this = c.dateInterval(of: .month, for: now)!.start, first = c.date(byAdding: .month, value: offset, to: this)!, last = year ? c.date(byAdding: .month, value: 11, to: first)! : nil, top = skin.onField
        VStack(spacing: 0) {
            HStack(spacing: 2 * k) {
                MonthTitle(from: first, to: last, size: 26 * k)
                Spacer()
                Button { offset -= year ? 12 : 1 } label: { Image(systemName: "chevron.left") }.help(year ? L("前 12 个月") : L("上个月"))
                Button(L("今天")) { offset = 0 }
                Button { offset += year ? 12 : 1 } label: { Image(systemName: "chevron.right") }.help(year ? L("后 12 个月") : L("下个月"))
                Segments(items: [(false, L("月")), (true, L("年"))], value: Binding(get: { year }, set: { year = $0; offset = 0 }), k: k).padding(.horizontal, 8 * k)
                Button { act(.look) } label: { HStack(spacing: 4 * k) { Image(systemName: "paintpalette"); Text(L("外观")) } }.help(L("主题、深浅、颜色和透明度"))
                Button { act(.open(offset == 0 ? Date() : first, year ? .year : .month)) } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }.help(L("打开大窗口（⌃⌥D）"))
            }.buttonStyle(Ghost(k: k)).lit(top).padding(.leading, 20 * k).padding(.trailing, 12 * k).padding(.top, Self.garland * k).frame(height: Self.head * k)
                .background { if Festive.on { FirBand(k: k, band: .init(scene: .house, left: 34 + MonthTitle.width(first, last, 26), right: 310)) } }.environment(\.skin, top)
            if year {
                GeometryReader { g in
                    if let l = Self.layout(g.size, k) {
                        YearGrid(cal: cal, start: first, today: now, layout: l) { d, m in
                            if m == .month { year = false; offset = c.dateComponents([.month], from: this, to: d).month! } else { act(.day(d)) }
                        }.frame(width: g.size.width)
                    }
                }
            } else { MonthGrid(cal: cal, month: first, now: now, k: k, pickDay: { act(.day($0)) }, pickEvent: { act(.event($0)) }) }
        }
        .onReceive(clock.$now) { t in
            if !c.isDate(t, inSameDayAs: now) { year = false; offset = 0 }
            if DayPlan.changed(cal.on(t), now, t) { now = t }
        }
        .onChange(of: first) { _, f in cal.ensure(f) }
        .foregroundStyle(skin.text).card(20 * k)
    }
    static func layout(_ s: CGSize, _ k: CGFloat) -> YearGrid.Layout? { .best(in: CGSize(width: s.width - 36 * k, height: s.height - 14 * k), gap: 26 * k, maxCell: 44 * k, minCell: 14, scrolls: false) }
}
