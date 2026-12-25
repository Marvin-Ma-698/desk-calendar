import Core
import SwiftUI

enum ViewMode: CaseIterable {
    case day, week, month, year
    var name: String { switch self { case .day: L("日"); case .week: L("周"); case .month: L("月"); case .year: L("年") } }
}
/// 正在编辑的一条
struct Draft: Identifiable {
    let id = UUID()
    var event: CalEvent
    let candidate: Candidate?
    /// 刚打开时的样子
    let first: CalEvent
    /// 里面是上次没存就关掉的内容
    var kept = false
    init(event: CalEvent, candidate: Candidate? = nil) { self.event = event; self.candidate = candidate; first = event }
    /// 是哪一条。新建的按打开时的那一天认，填的时候改了日期也找得回来
    var key: String { candidate.map { "candidate " + $0.id } ?? (first.id.isEmpty ? "new \(Calendar.current.startOfDay(for: first.start))" : first.id) }
}

struct MainView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var cal: CalendarStore
    @State var mode: ViewMode = .week
    @State var date = Date()
    @State var draft: Draft?
    @State var showInbox = true
    @AppStorage("hourHeight") var hourHeight = 52.0
    @Environment(\.skin) private var skin
    var openSettings: () -> Void = {}
    var openMail: () -> Void = {}, openChat: () -> Void = {}
    static let bar: CGFloat = 54, inbox: CGFloat = 300

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            if cal.access != .granted { accessPrompt } else {
                HStack(spacing: 0) {
                    Group {
                        switch mode {
                        case .year: YearView(cal: cal, date: $date, mode: $mode)
                        case .month: MonthGrid(cal: cal, month: date, now: Date(), pickDay: pick, pickEvent: { draft = Draft(event: $0) })
                        default: TimeGrid(cal: cal, days: days, hourHeight: $hourHeight, draft: $draft)
                        }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                    if showInbox { InboxView(draft: $draft, openMail: openMail).frame(width: Self.inbox) }
                }
            }
        }
        .foregroundStyle(Ink.text).frame(minWidth: 900, minHeight: 560).background(Ink.card)
        .overlay(alignment: .bottom) {
            if let u = cal.undoLabel {
                HStack(spacing: 14) { Text(u).font(13).lineLimit(1); Button(L("撤销")) { cal.undo() }.buttonStyle(Pill()).keyboardShortcut("z") }
                    .padding(.leading, 18).padding(.trailing, 10).padding(.vertical, 9).card(22).padding(20)
            }
        }
        .sheet(item: $draft) { EditorView(cal: cal, draft: model.resume($0)).environmentObject(model) }
        .alert(L("日历"), isPresented: Binding(get: { cal.error != nil }, set: { if !$0 { cal.error = nil } })) { Button(L("好")) {} } message: { Text(cal.error ?? "") }
        .onChange(of: date) { _, d in cal.ensure(d) }
        .onAppear { go(model.jump) }.onChange(of: model.jump) { _, j in go(j) }
    }
    private func go(_ j: Jump?) { if let j { date = j.date; mode = j.mode } }
    /// 月历上双击了一天：有安排就看这一天，没有就新建
    private func pick(_ d: Date) {
        if DayMark.isFree(cal.on(d)) { draft = Draft(event: cal.blank(at: CalendarStore.nextHour(on: d))) } else { date = d; mode = .day }
    }

    private var days: [Date] {
        let c = Calendar.current, d = c.startOfDay(for: date)
        guard mode == .week else { return [d] }
        let s = c.dateInterval(of: .weekOfYear, for: d)!.start
        return (0..<7).map { c.date(byAdding: .day, value: $0, to: s)! }
    }
    @ViewBuilder private var title: some View {
        switch mode {
        case .day: Text(Fmt.mdw.string(from: date)).font(24, .bold)
        case .week: Text(Fmt.md.string(from: days[0]) + " – " + Fmt.md.string(from: days[6])).font(24, .bold)
        case .month: MonthTitle(from: date, size: 24)
        case .year: MonthTitle(from: date, to: Calendar.current.date(byAdding: .month, value: 11, to: date)!, size: 24)
        }
    }
    private func step(_ n: Int) {
        date = Calendar.current.date(byAdding: mode == .day ? .day : mode == .week ? .weekOfYear : mode == .month ? .month : .year, value: n, to: date)!
    }

    private var toolbar: some View {
        HStack(spacing: 2) {
            title.lineLimit(1).padding(.trailing, 8)
            Button { step(-1) } label: { Image(systemName: "chevron.left") }.keyboardShortcut(.leftArrow, modifiers: .command).help(L("上一页（⌘←）"))
            Button(L("今天")) { date = Date() }.keyboardShortcut("t").help(L("回到今天（⌘T）"))
            Button { step(1) } label: { Image(systemName: "chevron.right") }.keyboardShortcut(.rightArrow, modifiers: .command).help(L("下一页（⌘→）"))
            Spacer()
            if mode == .day || mode == .week {
                Slider(value: $hourHeight, in: 28...200) { Text(L("时间轴高度")) } minimumValueLabel: { Image(systemName: "minus.magnifyingglass").font(11) } maximumValueLabel: { Image(systemName: "plus.magnifyingglass").font(11) }
                    .labelsHidden().controlSize(.mini).foregroundStyle(Ink.faint).frame(width: 140).padding(.trailing, 12).help(L("放大或缩小时间轴，也可以在触控板上双指捏合"))
            }
            Segments(items: ViewMode.allCases.map { ($0, $0.name) }, value: $mode).padding(.trailing, 10)
            Button { draft = Draft(event: cal.blank(at: CalendarStore.nextHour(on: date))) } label: { Label(L("新建"), systemImage: "plus") }.buttonStyle(Pill(main: true)).keyboardShortcut("n").disabled(cal.access != .granted).padding(.trailing, 6)
            Button { showInbox.toggle() } label: { HStack(spacing: 4) { Image(systemName: "tray"); if !showInbox && !model.pending.isEmpty { Text("\(model.pending.count)") } } }.help(L("显示或隐藏待确认"))
            Button(action: openChat) { Image(systemName: "sparkles") }.help(L("AI 助手（⌃⌥A）"))
            Button(action: openMail) { Image(systemName: "envelope") }.help(L("管理邮箱"))
            Button(action: openSettings) { Image(systemName: "gearshape") }.help(L("设置：外观、邮件和文件、AI 助手"))
        }.buttonStyle(Ghost()).padding(.leading, 20).padding(.trailing, 12).frame(height: Self.bar).foregroundStyle(skin.onField.text)
            // 圣诞外观的顶带一直铺到窗口最上面
            .background { if Festive.on { FirBand(band: .init(from: 84, scene: .house, left: lead + 130, right: mode == .day || mode == .week ? 570 : 385)).padding(.bottom, -7).ignoresSafeArea(.container, edges: .top) } }.environment(\.skin, skin.onField)
    }
    /// 标题写出来有多宽
    private var lead: CGFloat {
        switch mode {
        case .day: wide(Fmt.mdw.string(from: date), 24, .bold)
        case .week: wide(Fmt.md.string(from: days[0]) + " – " + Fmt.md.string(from: days[6]), 24, .bold)
        case .month: MonthTitle.width(date, nil, 24)
        case .year: MonthTitle.width(date, Calendar.current.date(byAdding: .month, value: 11, to: date), 24)
        }
    }
    private var accessPrompt: some View {
        VStack(spacing: 12) {
            Text(L("需要访问你的日历")).font(20, .semibold)
            Text(L("日程保存在 macOS 自带的“日历”里，这里会显示并修改同一份日程。")).font(13).foregroundStyle(Ink.soft)
            if cal.access == .denied { Text(L("日历权限没有打开，请在系统设置里把“桌面日程”设为“完全访问”。")).font(13) }
            Button(cal.access == .denied ? L("打开系统设置") : L("允许访问日历")) { cal.askAccess() }.buttonStyle(Pill(main: true)).padding(.top, 6)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: 日 / 周时间轴

struct TimeGrid: View {
    @ObservedObject var cal: CalendarStore
    let days: [Date]
    @Binding var hourHeight: Double
    @Binding var draft: Draft?
    @State private var pinchBase: Double?
    @State private var dragDay: Int?
    @Environment(\.skin) private var skin
    static let gutter: CGFloat = 56, head: CGFloat = 42, barRow: CGFloat = 25
    private var gutter: CGFloat { Self.gutter }
    /// 打开时最上面是几点：平时 8 点；晚上打开的往下一些，让“现在”不会贴着窗口的下边
    static func opening(_ days: [Date], _ height: CGFloat, _ hour: CGFloat) -> Int {
        guard days.contains(where: Calendar.current.isDateInToday) else { return 8 }
        let now = Calendar.current.component(.hour, from: Date()), fit = Double((height - head - barRow) / hour)
        return now < 8 ? max(0, now - 1) : max(8, min(now - Int(fit * 0.75), Int(24 - fit)))
    }

    var body: some View {
        GeometryReader { g in
            let w = max(40, (g.size.width - gutter) / CGFloat(days.count))
            VStack(alignment: .leading, spacing: 0) {
                header(w)
                ScrollViewReader { sv in
                    ScrollView {
                        ZStack(alignment: .topLeading) {
                            lines(width: w * CGFloat(days.count))
                            nowLine(w) // 在日程下面，不从名字上划过去
                            ForEach(Array(days.enumerated()), id: \.element) { i, d in column(i, d, w).offset(x: gutter + CGFloat(i) * w).zIndex(dragDay == i ? 1 : 0) }
                        }
                        .frame(width: gutter + w * CGFloat(days.count), height: hourHeight * 24 + 12, alignment: .topLeading)
                    }
                    .onAppear { sv.scrollTo("h\(Self.opening(days, g.size.height, hourHeight))", anchor: UnitPoint(x: 0, y: 0.02)) }
                    // 底不跟着滚动，圆角一直看得见
                    .background(alignment: .topLeading) {
                        HStack(spacing: 0) {
                            ForEach(days, id: \.self) { d in
                                let r = UnevenRoundedRectangle(topLeadingRadius: 13, topTrailingRadius: 13, style: .continuous)
                                r.fill(Calendar.current.isDateInToday(d) && days.count > 1 ? Ink.fill : Ink.tile).overlay { if DayMark(cal.on(d)).isOff { r.fill(Rest.pale) } }
                                    .padding(.horizontal, 3).frame(width: w)
                            }
                        }.padding(.leading, gutter)
                    }
                }
                .gesture(MagnifyGesture().onChanged { v in
                    if pinchBase == nil { pinchBase = hourHeight }
                    hourHeight = min(200, max(28, pinchBase! * v.magnification))
                }.onEnded { _ in pinchBase = nil })
            }
        }
    }

    /// 星期和日期；下面是全天和跨天的日程
    private func header(_ w: CGFloat) -> some View {
        let c = Calendar.current, all = cal.split(days).bars, bars = all.filter { $0.e.isNote } + all.filter { !$0.e.isNote }, marks = days.map { DayMark(cal.on($0)) }
        let p = planWeek(bars: bars.map { ($0.first, $0.last) }, lines: [Int](repeating: 0, count: 7), rows: 4)
        let rows = max((p.bars.map(\.row).max() ?? -1) + 1, p.more.contains { $0 > 0 } ? 4 : 0)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                ForEach(Array(days.enumerated()), id: \.element) { i, d in
                    let now = c.isDateInToday(d)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(Fmt.day.string(from: d)).font(17, .semibold).monospacedDigit()
                        Text(Fmt.weekday.string(from: d)).font(12, .medium).opacity(now ? 0.8 : 0.6)
                        ForEach(marks[i].tags, id: \.self) { RestTag(work: $0, size: 16, on: now ? skin.restToday : nil).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3.5 } }
                    }.foregroundStyle(now ? skin.tint.on : marks[i].isOff ? skin.rest.color : Ink.text).padding(.horizontal, 11).frame(height: 28).background { if now { Capsule().fill(skin.tint.fill) } }.frame(width: w)
                }
            }.frame(height: Self.head)
            if rows > 0 {
                ZStack(alignment: .topLeading) {
                    ForEach(p.bars, id: \.item) { b in
                        let e = bars[b.item].e, l = e.look, old = e.over(Date()), off = e.holiday?.work == false, r = RoundedRectangle(cornerRadius: 7, style: .continuous)
                        // 节假日只用淡色，不和要做的事抢眼；公共假期是浅橙色加一道边
                        HStack(spacing: 5) {
                            if !e.isNote, let i = l.icon { Image(systemName: i).font(9.5, .semibold) }
                            Text(e.name).font(12, .semibold).lineLimit(1)
                            if let h = e.holiday { Spacer(minLength: 0); if w > 118 { Text(h.place(h.work)).font(11, .medium).lineLimit(1).fixedSize().opacity(0.8) } }
                        }
                            .foregroundStyle(off ? skin.rest.color.opacity(old ? 0.7 : 1) : e.isNote || old ? Ink.text.opacity(0.7) : l.text).padding(.horizontal, 9).frame(width: CGFloat(b.last - b.first + 1) * w - 6, height: Self.barRow - 3, alignment: .leading)
                            .background { r.fill(off ? Rest.tint : e.isNote ? Ink.fill : l.color.opacity(old ? 0.2 : 1)); if off { r.strokeBorder(Rest.line, lineWidth: 1) } }.contentShape(Rectangle()).onTwice { draft = Draft(event: e) }.help(e.tip + L("\n双击修改"))
                            .offset(x: CGFloat(b.first) * w + 3, y: CGFloat(b.row) * Self.barRow)
                    }
                    ForEach(0..<days.count, id: \.self) { i in
                        if p.more[i] > 0 { Text(L("还有 \(p.more[i]) 个")).font(11.5).foregroundStyle(Ink.soft).padding(.leading, 11).frame(height: Self.barRow - 3).offset(x: CGFloat(i) * w, y: 3 * Self.barRow) }
                    }
                }.frame(height: CGFloat(rows) * Self.barRow + 5, alignment: .topLeading)
            }
        }.padding(.leading, gutter)
    }

    private func lines(width: CGFloat) -> some View {
        VStack(spacing: 0) {
            ForEach(0..<24, id: \.self) { h in
                HStack(alignment: .top, spacing: 0) {
                    Text(h == 0 ? "" : String(format: "%02d:00", h)).font(10.5).monospacedDigit().foregroundStyle(Ink.faint).frame(width: gutter - 10, alignment: .trailing).padding(.trailing, 10).offset(y: h == 0 ? 0 : -6.5)
                    Rectangle().fill(Ink.card).frame(width: width, height: 1.5).opacity(h == 0 ? 0 : 1)
                }.frame(height: hourHeight, alignment: .top).id("h\(h)")
            }
        }
    }

    private func minutes(_ t: Date, _ day: Date) -> Double {
        let c = Calendar.current
        if t < day { return 0 }
        if !c.isDate(t, inSameDayAs: day) { return 1440 }
        return Double(c.component(.hour, from: t) * 60 + c.component(.minute, from: t))
    }

    private func column(_ idx: Int, _ day: Date, _ w: CGFloat) -> some View {
        let ev = cal.on(day).filter { !$0.isBar }
        let spans = ev.map { e -> (start: Double, end: Double) in let a = min(minutes(e.start, day), 1420); return (a, max(a + 20, minutes(e.end, day))) }
        let cols = layoutColumns(spans)
        return ZStack(alignment: .topLeading) {
            Color.primary.opacity(0.001).contentShape(Rectangle())
                .onTapGesture(count: 2, coordinateSpace: .local) { p in
                    let m = Int(p.y / hourHeight * 2) * 30
                    draft = Draft(event: cal.blank(at: Calendar.current.date(bySettingHour: min(23, m / 60), minute: m % 60, second: 0, of: day)!))
                }.zIndex(-1)
            ForEach(Array(ev.enumerated()), id: \.element.id) { i, e in
                let cw = (w - 10) / CGFloat(cols[i].cols)
                EventBlock(cal: cal, event: e, dayWidth: w, hourHeight: hourHeight, dayIndex: idx, dayCount: days.count,
                           size: CGSize(width: cw - 2, height: (spans[i].end - spans[i].start) / 60 * hourHeight - 2), draft: $draft, dragDay: $dragDay)
                    .offset(x: 6 + CGFloat(cols[i].col) * cw, y: spans[i].start / 60 * hourHeight + 1)
            }
        }.frame(width: w, height: hourHeight * 24, alignment: .topLeading)
    }

    @ViewBuilder private func nowLine(_ w: CGFloat) -> some View {
        TimelineView(.everyMinute) { ctx in
            if let i = days.firstIndex(where: { Calendar.current.isDate($0, inSameDayAs: ctx.date) }) {
                let y = minutes(ctx.date, days[i]) / 60 * hourHeight
                ZStack(alignment: .topLeading) {
                    Capsule().fill(skin.tint.fill).frame(width: w - 2, height: 2.5).overlay { Capsule().stroke(Ink.card, lineWidth: 1) }
                        .offset(x: gutter + CGFloat(i) * w + 1, y: y - 1).allowsHitTesting(false)
                    Text(Fmt.time.string(from: ctx.date)).font(10.5, .bold).monospacedDigit().foregroundStyle(skin.tint.on).padding(.horizontal, 6).frame(height: 18).background(Capsule().fill(skin.tint.fill))
                        .frame(width: gutter - 6, alignment: .trailing).background(Ink.card).offset(y: y - 9).allowsHitTesting(false)
                }
            }
        }
    }
}

struct EventBlock: View {
    @ObservedObject var cal: CalendarStore
    let event: CalEvent
    let dayWidth: CGFloat, hourHeight: Double, dayIndex: Int, dayCount: Int, size: CGSize
    @Binding var draft: Draft?
    @Binding var dragDay: Int?
    @State private var move = CGSize.zero
    @State private var stretch: CGFloat = 0

    private var movable: Bool { event.editable && Calendar.current.isDate(event.start, inSameDayAs: event.end.addingTimeInterval(-1)) }
    private func snap(_ dy: CGFloat) -> Int { Int((dy / hourHeight * 4).rounded()) * 15 }
    private func dayDelta(_ dx: CGFloat) -> Int { min(dayCount - 1 - dayIndex, max(-dayIndex, Int((dx / dayWidth).rounded()))) }
    private var moving: Bool { move != .zero || stretch != 0 }
    private var startShown: Date { event.start.addingTimeInterval(Double(snap(move.height)) * 60) }
    private var endShown: Date { event.end.addingTimeInterval(Double(snap(move.height) + snap(stretch)) * 60) }

    var body: some View {
        let h = max(16, size.height + stretch), l = event.look, old = event.over(Date()) && !moving, icon = size.width >= 84 && h > 40 ? l.icon : nil, thin = size.width < 44
        VStack(alignment: .leading, spacing: 1.5) {
            Text(event.name).font(thin ? 10.5 : h > 40 && size.width >= 84 ? 13.5 : 12, .semibold).lineLimit(thin ? max(1, Int((h - 8) / 13)) : h > 60 ? 3 : 1).padding(.trailing, icon == nil ? 0 : 18)
            if !thin && h > 32 || moving { Text(Fmt.time.string(from: startShown) + (size.width < 84 ? "" : " – " + Fmt.time.string(from: endShown))).font(11, .medium).monospacedDigit().lineLimit(1) }
            if !thin, h > 56, !event.location.isEmpty { Text(event.location).font(11, .medium).opacity(0.85).lineLimit(1) }
            if h > 130, !event.notes.isEmpty { Text(event.notes).font(11).opacity(0.85) }
        }
        .foregroundStyle(old ? Ink.text.opacity(0.62) : l.text)
        .padding(.leading, thin ? 4 : 9).padding(.trailing, thin ? 2 : 5).padding(.vertical, h > 32 ? thin ? 4 : 6 : h > 24 ? 3 : 0)
        .frame(width: max(10, size.width), height: h, alignment: h > 24 ? .topLeading : .leading)
        .overlay(alignment: .topTrailing) { if let icon { Image(systemName: icon).font(12, .semibold).foregroundStyle(old ? Ink.text.opacity(0.62) : l.text).padding(8) } }
        .background { ZStack { Ink.card; l.color.opacity(old ? 0.2 : 1) } }
        .clipShape(RoundedRectangle(cornerRadius: min(10, h / 3), style: .continuous))
        .overlay(alignment: .bottom) {
            if movable {
                Color.clear.frame(height: 7).contentShape(Rectangle()).onHover { $0 ? NSCursor.resizeUpDown.push() : NSCursor.pop() }
                    .highPriorityGesture(DragGesture(minimumDistance: 3, coordinateSpace: .global).onChanged { stretch = $0.translation.height }.onEnded { v in
                        var e = event; e.end = max(e.start.addingTimeInterval(900), e.end.addingTimeInterval(Double(snap(v.translation.height)) * 60))
                        stretch = 0; if e.end != event.end { cal.save(e, undoable: true) }
                    })
            }
        }
        .offset(move).zIndex(moving ? 10 : 0).opacity(moving ? 0.85 : 1)
        .onTapGesture(count: 2) { draft = Draft(event: event) }
        .gesture(movable ? DragGesture(minimumDistance: 4, coordinateSpace: .global).onChanged { move = $0.translation; dragDay = dayIndex }.onEnded { v in
            move = .zero; dragDay = nil
            let c = Calendar.current, len = event.end.timeIntervalSince(event.start)
            var e = event
            let day = c.date(byAdding: .day, value: dayDelta(v.translation.width), to: c.startOfDay(for: event.start))!
            let m = c.component(.hour, from: event.start) * 60 + c.component(.minute, from: event.start) + snap(v.translation.height)
            let mm = min(1425, max(0, m))
            e.start = c.date(bySettingHour: mm / 60, minute: mm % 60, second: 0, of: day)!
            e.end = e.start.addingTimeInterval(len)
            if e.start != event.start { cal.save(e, undoable: true) }
        } : nil)
        .help(event.tip + L("\n双击修改"))
    }
}

// MARK: 待确认

struct InboxView: View {
    @EnvironmentObject var model: AppModel
    @Binding var draft: Draft?
    var openMail: () -> Void
    @State private var reading: String?

    var body: some View {
        let list = model.pending, rows = model.mailRows, added = model.added
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                Text(L("待确认")).font(14, .semibold); Text("\(list.count)").font(13).foregroundStyle(Ink.soft)
                Spacer()
                if model.scanning { ProgressView().controlSize(.small).scaleEffect(0.8) } else { Button(L("扫描")) { model.scan() }.buttonStyle(Ghost()).help(L("现在读一遍邮件和文件")) }
            }.padding(.leading, 16).padding(.trailing, 10).frame(height: TimeGrid.head)
            VStack(alignment: .leading, spacing: 6) {
                if model.scanning || !model.summary.isEmpty { Text(model.scanning ? model.progress : model.summary).foregroundStyle(Ink.soft) }
                ForEach(model.problems, id: \.self) { Text($0).foregroundStyle(Ink.red).textSelection(.enabled) }
                ForEach(rows.filter { $0.state == .bad }) { r in Button { openMail() } label: { Text(L("\(r.name) 连不上，点这里查看")).foregroundStyle(Ink.red) }.buttonStyle(.plain) }
            }.font(12).padding(.horizontal, 16).padding(.bottom, 10)
            if list.isEmpty && added.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text(rows.isEmpty ? L("连接邮箱后，邮件里的日程会出现在这里。") : L("没有待确认的日程。")).font(13).foregroundStyle(Ink.soft)
                    if rows.isEmpty { Button(L("添加邮箱"), action: openMail).buttonStyle(Pill()) }
                }.padding(.horizontal, 16)
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        if !added.isEmpty {
                            Text(L("已自动加入日历")).font(12.5, .medium).foregroundStyle(Ink.soft).padding(.leading, 4)
                            ForEach(added) { card($0, done: true) }
                            if !list.isEmpty { Text(L("要你来定")).font(12.5, .medium).foregroundStyle(Ink.soft).padding(.leading, 4).padding(.top, 6) }
                        }
                        ForEach(list) { card($0, done: false) }
                    }.padding(.horizontal, 12).padding(.bottom, 14)
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top).background(Ink.weekend).overlay(alignment: .leading) { Rectangle().fill(Ink.line).frame(width: 1) }
    }
    private func when(_ c: Candidate) -> String {
        let d = Fmt.mdw.string(from: c.start)
        if c.allDay { return Calendar.current.isDate(c.start, inSameDayAs: c.end) ? d : Fmt.md.string(from: c.start) + " – " + Fmt.md.string(from: c.end) }
        return d + "  " + Fmt.time.string(from: c.start) + " – " + Fmt.time.string(from: c.end)
    }
    /// done：已经自动加入日历的
    private func card(_ c: Candidate, done: Bool) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .top, spacing: 8) { Badge(look: Look(c.title, .gray), size: 20).padding(.vertical, -1.5); Text(EventNames.shown(c.title)).font(13.5, .semibold).lineLimit(2) }
            Text(when(c)).font(12).monospacedDigit()
            if !c.location.isEmpty { Text(c.location).font(12).foregroundStyle(Ink.soft).lineLimit(1) }
            HStack(spacing: 5) { Image(systemName: c.kind == .mail ? "envelope" : "doc"); Text(c.sourceTitle).lineLimit(1).truncationMode(.middle) }.font(11.5).foregroundStyle(Ink.soft).help(c.mail == nil ? c.snippet : c.sourceTitle)
            if !done, let h = hint(c) { Text(h).font(11.5).foregroundStyle(Ink.orange).fixedSize(horizontal: false, vertical: true) }
            HStack(spacing: 2) {
                if done {
                    Button(L("修改")) { if let e = model.calendar.find(c.eventID, title: c.title, start: c.start) { draft = Draft(event: e) } }.padding(.leading, -6)
                    Button(L("撤销")) { model.undoAdd(c) }.help(L("从日历里删掉"))
                } else {
                    Button(L("加入")) { model.accept(c) }.buttonStyle(Pill(main: true, k: 0.94)).padding(.trailing, 4)
                    Button(L("修改")) { draft = Draft(event: model.event(from: c), candidate: c) }
                    Button(L("忽略")) { model.setStatus(c, .dismissed) }
                }
                Spacer()
                if c.mail != nil {
                    Button(L("看邮件")) { reading = c.id }.popover(isPresented: Binding(get: { reading == c.id }, set: { if !$0 { reading = nil } }), arrowEdge: .leading) { LetterView(c: c).environmentObject(model) }
                } else if !c.sourceLink.isEmpty { Button { model.openSource(c) } label: { Image(systemName: "arrow.up.right") }.help(c.kind == .file ? L("在访达中显示原文件") : L("打开原邮件或邮箱网页")) }
            }.buttonStyle(Ghost()).padding(.top, 3).padding(.trailing, -4)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading).background(Ink.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Ink.line).allowsHitTesting(false) }
    }
    /// 为什么没有自动加入。按别处的时间换算过的，也写上原来是几点
    private func hint(_ c: Candidate) -> String? {
        if let e = model.moved(c) { return L("日历里是 \(Fmt.mdw.string(from: e.start)) \(Fmt.time.string(from: e.start))，加入后会改成新的时间") }
        var l = [c.hint.map { L(Said($0)) } ?? model.clash(c).map { L("这个时间日历里已经有“\($0.title)”") } ?? ""]
        if !c.allDay, let z = c.zone.flatMap(TimeZone.init(identifier:)), z.secondsFromGMT(for: c.start) != TimeZone.current.secondsFromGMT(for: c.start) {
            let f = DateFormatter(); f.timeZone = z; f.dateFormat = "HH:mm"
            l.append(L("按\(Airport.all.first { $0.zone == z }.map { Places.shown($0.city) } ?? z.identifier)时间 \(f.string(from: c.start)) 换算"))
        }
        l.removeAll(where: \.isEmpty)
        return l.isEmpty ? nil : l.joined(separator: L("，"))
    }
}

/// 邮件原文
struct LetterView: View {
    @EnvironmentObject var model: AppModel
    let c: Candidate
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(c.sourceTitle).font(14, .semibold).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                if let m = c.mail { Text((m.from.isEmpty ? "" : m.from + "\n") + Fmt.mdw.string(from: m.date) + " " + Fmt.time.string(from: m.date)).font(12).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).textSelection(.enabled) }
            }.padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 12)
            Rectangle().fill(Ink.line).frame(height: 1)
            ScrollView { Text(c.mail?.text ?? c.excerpt).font(12.5).lineSpacing(3).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 18).padding(.vertical, 14) }
            if URL(string: c.sourceLink)?.scheme == "https" {
                Rectangle().fill(Ink.line).frame(height: 1)
                HStack { Spacer(); Button(L("在邮箱网页里打开")) { model.openSource(c) }.buttonStyle(Ghost()) }.padding(.horizontal, 12).padding(.vertical, 8)
            }
        }
        .frame(width: 420, height: 460).foregroundStyle(Ink.text).background(Ink.card)
    }
}

// MARK: 编辑

struct EditorView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var cal: CalendarStore
    @State var draft: Draft
    @State private var askDelete = false
    @State private var future = false
    @State private var problem: String?
    @State private var reading = false
    @Environment(\.dismiss) private var dismiss
    /// 从壁纸直接打开时是单独的窗口，由外面负责关掉
    private let close: (() -> Void)?

    init(cal: CalendarStore, draft: Draft, close: (() -> Void)? = nil) { self.cal = cal; self.close = close; _draft = State(initialValue: draft) }
    private func leave() { if let close { close() } else { dismiss() } }
    /// 存好了，或者不要了
    private func done() { model.forget(draft); leave() }
    private func fail() { problem = cal.error; cal.error = nil }
    private var isNew: Bool { draft.event.id.isEmpty }
    private var valid: Bool { !draft.event.title.trimmingCharacters(in: .whitespaces).isEmpty && (draft.event.allDay ? draft.event.end >= draft.event.start : draft.event.end > draft.event.start) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(!draft.event.editable ? L("日程（只读）") : isNew ? L("新建日程") : L("修改日程")).font(17, .semibold)
                if draft.kept { Text(L("这是上次没存的内容，不要的话点“取消”。")).font(12.5).foregroundStyle(Ink.soft) }
            }
            Form {
                TextField(L("标题"), text: $draft.event.title)
                Toggle(L("全天"), isOn: $draft.event.allDay)
                DatePicker(L("开始"), selection: Binding(get: { draft.event.start }, set: { n in
                    let len = draft.event.end.timeIntervalSince(draft.event.start); draft.event.start = n; draft.event.end = n.addingTimeInterval(max(0, len))
                }), displayedComponents: draft.event.allDay ? .date : [.date, .hourAndMinute])
                DatePicker(L("结束"), selection: $draft.event.end, displayedComponents: draft.event.allDay ? .date : [.date, .hourAndMinute])
                Picker(L("日历"), selection: $draft.event.calendarID) {
                    ForEach(cal.calendars.filter { $0.editable || $0.id == draft.event.calendarID }) { Text($0.title).tag($0.id) }
                }
                TextField(L("地点"), text: $draft.event.location)
                TextField(L("备注"), text: $draft.event.notes, axis: .vertical).lineLimit(3...8)
                if draft.event.recurring { Toggle(L("同时应用到以后的重复日程"), isOn: $future) }
            }.disabled(!draft.event.editable)
            if let c = draft.candidate ?? model.source(of: draft.event), c.mail != nil {
                HStack(spacing: 6) {
                    Image(systemName: "envelope"); Text(c.sourceTitle).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Button(L("看邮件")) { reading = true }.buttonStyle(Ghost()).popover(isPresented: $reading, arrowEdge: .trailing) { LetterView(c: c).environmentObject(model) }
                }.font(12.5).foregroundStyle(Ink.soft)
            } else if draft.candidate == nil, let c = model.source(of: draft.event), c.kind == .file {
                HStack(spacing: 6) {
                    Image(systemName: "doc"); Text(c.sourceTitle).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Button(L("看文件")) { model.openSource(c) }.buttonStyle(Ghost()).help(L("在访达中显示原文件"))
                }.font(12.5).foregroundStyle(Ink.soft)
            } else if let c = draft.candidate {
                Text(L("原文")).font(13, .semibold)
                let t = Text(c.excerpt).font(12).foregroundStyle(Ink.soft).textSelection(.enabled).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                if c.snippet.count > 240 { ScrollView { t }.frame(height: 140) } else { t }
            }
            if let problem { Text(problem).font(12.5).foregroundStyle(Ink.red).fixedSize(horizontal: false, vertical: true) }
            HStack {
                if !isNew && draft.event.editable { Button { askDelete = true } label: { Text(L("删除")).foregroundStyle(Ink.red) }.buttonStyle(Ghost()).padding(.leading, -6) }
                Spacer()
                Button(draft.event.editable ? L("取消") : L("关闭")) { done() }.buttonStyle(Pill()).keyboardShortcut(.cancelAction)
                if draft.event.editable { Button(L("保存"), action: save).buttonStyle(Pill(main: true)).keyboardShortcut(.defaultAction).disabled(!valid) }
            }
        }
        .padding(22).frame(width: 440).foregroundStyle(Ink.text).background(Ink.card)
        .onClickAway(leave).onChange(of: draft.event) { model.keep(draft) }
        .onChange(of: draft.event.allDay) { _, a in
            let c = Calendar.current
            if a { draft.event.start = c.startOfDay(for: draft.event.start); draft.event.end = c.startOfDay(for: draft.event.end) }
            else if draft.event.end <= draft.event.start {
                draft.event.start = c.date(bySettingHour: 9, minute: 0, second: 0, of: draft.event.start)!; draft.event.end = draft.event.start.addingTimeInterval(3600)
            }
        }
        .confirmationDialog(L("删除“\(draft.event.title)”？"), isPresented: $askDelete) {
            Button(draft.event.recurring && future ? L("删除这次和以后的重复日程") : L("删除"), role: .destructive) { if cal.delete(draft.event, future: future) { done() } else { fail() } }
        } message: { Text(L("会同时从 macOS 日历和同步的账号里删除。")) }
    }
    private func save() {
        guard cal.save(draft.event, future: future) else { fail(); return }
        if let c = draft.candidate { model.accepted(c) }
        done()
    }
}
