import Core
import SwiftUI

/// 一个月的日历，桌面和大窗口共用。每天一格，有事的日子涂满颜色：一条占整格，几条上下平分，跨天的把经过的几格连成一块。
/// 看本月时，已经过去的几周收窄，省下的地方多排后面几周：到了月底，看到的也是接下来的事，而不是一片空格子。
struct MonthGrid: View {
    @ObservedObject var cal: CalendarStore
    /// now：现在的时间，到分钟就行。今天已经结束的日程会变淡
    let month: Date, now: Date
    var k: CGFloat = 1
    let pickDay: (Date) -> Void, pickEvent: (CalEvent) -> Void
    /// 星期那一行、四周、格子之间、格子里写日期的那一行、收窄的一周、其他每周至少多高
    static let head: CGFloat = 25, edge: CGFloat = 16, gap: CGFloat = 6, date: CGFloat = 31, slim: CGFloat = 32, least: CGFloat = 112

    struct Week: Equatable { var first: Date, y: CGFloat, height: CGFloat, slim: Bool }
    /// 从上到下每一周的位置，y 从“星期”那一行下面算起
    static func weeks(_ month: Date, today: Date, height: CGFloat, k: CGFloat) -> [Week] {
        let c = Calendar.current, m = c.dateInterval(of: .month, for: month)!, f = c.dateInterval(of: .weekOfYear, for: m.start)!.start, t = c.startOfDay(for: today)
        func days(_ d: Date) -> Int { c.dateComponents([.day], from: f, to: d).day! }
        let all = (days(m.end) + 6) / 7, past = m.start <= t && t < m.end ? days(t) / 7 : 0
        let gap: CGFloat = Self.gap * k, low: CGFloat = Self.slim * k, room: CGFloat = height - CGFloat(past) * (low + gap)
        let n = past == 0 ? all : max(all - past, Int((room + gap) / (Self.least * k + gap))), high: CGFloat = (room + gap) / CGFloat(n) - gap
        var out: [Week] = [], y: CGFloat = 0
        for i in 0..<past + n {
            let slim = i < past, h = slim ? low : high
            out.append(Week(first: c.date(byAdding: .day, value: i * 7, to: f)!, y: y, height: h, slim: slim)); y += h + gap
        }
        return out
    }

    var body: some View {
        let c = Calendar.current, t = c.startOfDay(for: now), m = c.dateInterval(of: .month, for: month)!, this = m.start <= t && t < m.end
        GeometryReader { g in
            let w = (g.size.width - (2 * Self.edge + 6 * Self.gap) * k) / 7, weeks = Self.weeks(month, today: t, height: g.size.height - (Self.head + Self.edge) * k, k: k)
            ZStack(alignment: .topLeading) {
                ForEach(0..<7, id: \.self) { i in
                    let d = c.date(byAdding: .day, value: i, to: weeks[0].first)!, on = this && c.component(.weekday, from: d) == c.component(.weekday, from: t)
                    Text(Fmt.weekday.string(from: d)).font(12 * k, on ? .bold : .medium).foregroundStyle(on ? Ink.text : Ink.soft)
                        .frame(height: (Self.head - 7) * k).padding(.leading, 10 * k).offset(x: CGFloat(i) * (w + Self.gap * k))
                }
                ForEach(weeks, id: \.first) { r in
                    WeekRow(cal: cal, days: (0..<7).map { c.date(byAdding: .day, value: $0, to: r.first)! }, month: this ? DateInterval(start: m.start, end: .distantFuture) : m, now: now, slim: r.slim, w: w, h: r.height, k: k, pickDay: pickDay, pickEvent: pickEvent)
                        .offset(y: Self.head * k + r.y)
                }
            }.padding(.horizontal, Self.edge * k)
        }
    }
}

private struct WeekRow: View {
    @Environment(\.skin) private var skin
    @ObservedObject var cal: CalendarStore
    /// month：这段时间以外的日子淡一些。看本月时，后面几周和本月一样清楚
    let days: [Date], month: DateInterval, now: Date, slim: Bool, w: CGFloat, h: CGFloat, k: CGFloat
    let pickDay: (Date) -> Void, pickEvent: (CalEvent) -> Void
    @AppStorage("lunar") private var lunar: Bool?
    private var round: CGFloat { 13 * k }
    private var today: Date { Calendar.current.startOfDay(for: now) }
    private func x(_ i: Int) -> CGFloat { CGFloat(i) * (w + MonthGrid.gap * k) }

    var body: some View {
        let (marks, bars, all) = cal.tiles(days), lines = all.map(first)
        if slim {
            ZStack(alignment: .topLeading) { ForEach(0..<7, id: \.self) { i in narrow(days[i], marks[i], bars.filter { $0.first <= i && i <= $0.last }.map(\.e) + lines[i]).offset(x: x(i)) } }
        } else {
            // 今天和公共假期，写日期的那一行不让色块盖住：假期的标记和日程的颜色就不会叠在一起
            let keep = Set((0..<7).filter { days[$0] == today || !marks[$0].tags.isEmpty })
            let p = planTiles(bars: bars.map { ($0.first, $0.last) }, lines: lines.map(\.count), height: h / k, head: MonthGrid.date, gap: 2, least: Self.least, keep: keep)
            let count = (0..<7).map { i in p.more[i] + p.lines[i].count + p.bars.filter { $0.first <= i && i <= $0.last }.count }, notes = (0..<7).map { note(days[$0], marks[$0], busy: count[$0] > 0) }
            ZStack(alignment: .topLeading) {
                // 平安夜和圣诞节有一棵圣诞树：空着的格子里放大的，有安排时小的放在日期旁边。-1 是别的日子
                let fir = (0..<7).map { i in Festive.on && Festive.isDay(days[i]) ? count[i] : -1 }
                ForEach(0..<7, id: \.self) { i in base(days[i], marks[i], empty: count[i] == 0, fir: fir[i] == 0).offset(x: x(i)) }
                let icon = (0..<7).map { p.more[$0] == 0 && (notes[$0] == nil || spare(days[$0], marks[$0], notes[$0]) >= 20 * k) }
                ForEach(p.bars, id: \.item) { b in tile(bars[b.item].e, b, icon: icon[b.last], framed: false) }
                ForEach(0..<7, id: \.self) { i in ForEach(p.lines[i], id: \.item) { b in tile(lines[i][b.item], b, icon: icon[i], framed: days[i] == today || marks[i].isOff) } }
                if Festive.on, let i = days.firstIndex(of: today) { SnowCorners(radius: round, k: k).frame(width: w).offset(x: x(i)) }
                ForEach(0..<7, id: \.self) { i in
                    // 日期压在哪一块上；图标在那一块的右上角
                    let bar = p.bars.first { $0.top && $0.first <= i && i <= $0.last }, over = bar.map { bars[$0.item].e } ?? p.lines[i].first { $0.top }.map { lines[i][$0.item] }
                    date(days[i], marks[i], notes[i], over, p.more[i], icon: icon[i] && over?.look.icon != nil && bar?.last ?? i == i, fir: fir[i] > 0).offset(x: x(i))
                }
            }.frame(width: 7 * w + 6 * MonthGrid.gap * k, height: h, alignment: .topLeading)
        }
    }

    private static let least = 23.0
    /// 今天的放不下时，先显示还没结束的
    private func first(_ ev: [CalEvent]) -> [CalEvent] {
        guard ev.count > Int((h / k - MonthGrid.date + 2) / (Self.least + 2)), let e = ev.first, Calendar.current.isDate(e.start, inSameDayAs: now) else { return ev }
        return ev.filter { !$0.over(now) } + ev.filter { $0.over(now) }
    }
    private func faint(_ d: Date) -> Bool { d < today || d < month.start || d >= month.end }

    /// 格子的底：今天是主题色，公共假期是浅橙色加一道边，过去的和别的月份更淡。卡片透明时，格子也跟着透明一些
    private func base(_ d: Date, _ m: DayMark, empty: Bool, fir: Bool) -> some View {
        let r = RoundedRectangle(cornerRadius: round, style: .continuous), now = d == today
        return Hover { on in
            r.fill(now ? skin.tint.fill.opacity(skin.today) : on ? Ink.fill.opacity(skin.veil) : Ink.tile.opacity(skin.solid * (faint(d) ? 0.45 : 1)))
                .overlay(alignment: .bottomTrailing) { if fir { LittleTree(height: min(64 * k, h * 0.5)).opacity(faint(d) ? 0.5 : 1).padding(.trailing, 10 * k).padding(.bottom, 9 * k) } }
                .overlay { if m.isOff && !now { r.fill(faint(d) ? Rest.pale : Rest.tint); if !faint(d) { r.strokeBorder(Rest.line, lineWidth: 1) } } }
                .overlay(alignment: .bottomLeading) {
                    if empty && m.isOff {
                        VStack(alignment: .leading, spacing: 1.5 * k) {
                            Text(m.names.joined(separator: " · ")).font(13.5 * k, .bold).lineLimit(2)
                            Text(m.place).font(11 * k, .medium).lineLimit(1).minimumScaleFactor(0.8).opacity(skin.dim(0.8))
                        }.foregroundStyle(now ? skin.onToday.style : faint(d) ? skin.soft : skin.rest.style).padding(10 * k)
                    } else if empty && now { Text(L("没有安排")).font(12.5 * k, .medium).foregroundStyle(skin.onToday.style).opacity(0.75).padding(10 * k) }
                }
                .frame(width: w, height: h).contentShape(Rectangle()).onTapGesture(count: 2) { pickDay(d) }.help([m.tip, DayMark.isFree(cal.on(d)) ? L("双击新建") : ""].filter { !$0.isEmpty }.joined(separator: "\n"))
        }
    }

    /// 换了月份的 1 日写上月份
    private func number(_ d: Date) -> String {
        let c = Calendar.current, n = c.component(.day, from: d)
        return n == 1 && (faint(d) || month.end == .distantFuture && !c.isDate(d, inSameDayAs: month.start)) ? Fmt.md.string(from: d) : "\(n)"
    }
    /// “休”和“班”多大
    private static let tag: CGFloat = 16
    /// 写日期的那一行，写完日期、“休”和名字以后还剩多宽
    private func spare(_ d: Date, _ m: DayMark, _ note: String? = nil) -> CGFloat {
        let t = number(d), free = w - 25 * k - wide(t, (t.count > 2 ? 15 : 17) * k, .bold) - m.tags.reduce(0) { $0 + RestTag.width($1, Self.tag * k) + 5 * k }
        return max(0, free - (note.map { wide($0, 11 * k, .medium) + 5 * k } ?? 0))
    }
    /// 写在日期旁边的名字。节气、生日写不全就不写，缩小一点能写下的照写；假期至少写出前几个字。没有日程的假期，名字写在格子下面，这里不写
    private func note(_ d: Date, _ m: DayMark, busy: Bool) -> String? {
        func fits(_ t: String) -> Bool { spare(d, m) >= 0.8 * wide(t, 11 * k, .medium) + 5 * k }
        if m.tags.isEmpty { return m.text.flatMap { fits($0) ? $0 : nil } }
        if m.isOff && !busy { return nil }
        let all = m.names.joined(separator: " · ")
        return fits(all) ? all : fits(m.names[0]) || spare(d, m) >= 42 * k ? m.names[0] : nil
    }
    /// 日期、“休”和假期的名字，或者农历，盖在最上面。压在色块上时点它看这一天；没有色块的日子，点击由下面的格子接，少建一层
    @ViewBuilder private func date(_ d: Date, _ m: DayMark, _ note: String?, _ over: CalEvent?, _ more: Int, icon: Bool, fir: Bool) -> some View {
        let n = number(d), turn = n.count > 2, past = d < today, now = d == today
        // 放不下时先把“还有几个”写短，再省掉“今天”（主题色的格子就是今天）
        let free = spare(d, m, note), word = 5 * k + wide(L("今天"), 12 * k, .semibold), short = "+\(more)", long = L("还有 \(more)")
        let named = now && free - (more > 0 ? 5 * k + wide(short, 11 * k, .semibold) : 0) >= word, roomy = free - (named ? word : 0) >= 5 * k + wide(long, 11 * k, .semibold)
        let ink = now ? skin.onToday.style : over.map { past ? skin.soft : skin.ink($0.look).style } ?? (faint(d) ? skin.faint : m.isOff ? skin.rest.style : skin.text)
        let line = HStack(spacing: 5 * k) {
                Text(n).font((turn ? 15 : 17) * k, turn ? .bold : .semibold).monospacedDigit().fixedSize()
                if named { Text(L("今天")).font(12 * k, .semibold).fixedSize() }
                ForEach(m.tags, id: \.self) { t in RestTag(work: t, size: Self.tag * k, on: now ? skin.restToday : nil).opacity(past ? 0.55 : 1) }
                if let note { Text(note).font(11 * k, .medium).lineLimit(1).minimumScaleFactor(0.8).opacity(over == nil && !now && !m.isOff ? 0.75 : 0.9) }
                if fir && free - (named ? word : 0) - (more > 0 ? wide(short, 11 * k, .semibold) : icon ? 15 * k : 0) >= 24 * k { LittleTree(height: 19 * k).opacity(past ? 0.6 : 1) }
                Spacer(minLength: 0)
                if more > 0 { Text(roomy ? long : short).font(11 * k, .semibold).fixedSize() }
                else if icon { Spacer().frame(width: 15 * k) }
                else if !fir && over == nil && Language.lunar(lunar) && (m.tags.isEmpty ? note == nil && (!turn || w > 104 * k) : free - (named ? word : 0) >= 28 * k) { Text(Lunar.short(d)).font(10.5 * k).lineLimit(1).opacity(skin.dim(now ? 0.7 : faint(d) ? 0.8 : 0.5)) }
            }
            .foregroundStyle(ink).padding(.horizontal, 10 * k).frame(width: w, height: MonthGrid.date * k)
        if over == nil { line.allowsHitTesting(false) } else {
            Hover { on in
                line.background { if on { UnevenRoundedRectangle(topLeadingRadius: round, topTrailingRadius: round, style: .continuous).fill((now ? skin.onToday.color : over.map { past ? Ink.soft : skin.ink($0.look).color } ?? Ink.text).opacity(0.16)) } }
                    .contentShape(Rectangle()).onTapGesture(count: 2) { pickDay(d) }.help(L("双击查看这一天"))
            }
        }
    }

    private func tile(_ e: CalEvent, _ b: TilePlan.Block, icon: Bool, framed: Bool) -> some View {
        // 跨到上一周或下一周的那一头不画圆角；今天和假期的几条往里收一点，露出格子的边
        let c = Calendar.current, on = !e.manyDays && days[b.first] == today, inset: CGFloat = framed ? 3 * k : 0
        let head = !e.manyDays || e.start >= days[b.first], tail = !e.manyDays || c.startOfDay(for: e.allDay ? e.end : e.end.addingTimeInterval(-1)) <= days[b.last]
        let low = b.y + b.height > h / k - 0.5, big = round - inset, small = 5 * k
        let size = CGSize(width: x(b.last) + w - x(b.first) - 2 * inset, height: b.height * k - (low ? inset : 0))
        return EventTile(e: e, size: size, top: b.top ? MonthGrid.date * k : 0, icon: icon, past: e.over(now) || days[b.last] < today, dark: on, k: k,
                         shape: UnevenRoundedRectangle(topLeadingRadius: !head ? 0 : b.top ? big : small, bottomLeadingRadius: !head ? 0 : low ? big : small,
                                                       bottomTrailingRadius: !tail ? 0 : low ? big : small, topTrailingRadius: !tail ? 0 : b.top ? big : small, style: .continuous)) { pickEvent(e) }
            .offset(x: x(b.first) + inset, y: b.y * k)
    }

    /// 已经过去的一周，每天只留一行
    private func narrow(_ d: Date, _ m: DayMark, _ ev: [CalEvent]) -> some View {
        let tag = m.tags.reduce(0) { $0 + RestTag.width($1, 13 * k) + 5 * k }
        return Hover { on in
            HStack(spacing: 6 * k) {
                Text(Fmt.day.string(from: d)).font(13 * k, .medium).monospacedDigit().foregroundStyle(skin.faint)
                ForEach(m.tags, id: \.self) { t in RestTag(work: t, size: 13 * k).opacity(0.55) }
                if let e = ev.first { Text(e.name(11.5 * k, in: w - (ev.count > 1 ? 62 : 44) * k - tag)).font(11.5 * k, .medium).foregroundStyle(skin.soft).lineLimit(1) }
                else if !m.tags.isEmpty { Text(m.names[0]).font(11.5 * k, .medium).foregroundStyle(skin.soft).lineLimit(1) }
                Spacer(minLength: 0)
                if ev.count > 1 { Text("+\(ev.count - 1)").font(11 * k, .medium).foregroundStyle(skin.soft).fixedSize() }
            }
            .padding(.horizontal, 10 * k).frame(width: w, height: h)
            .background { RoundedRectangle(cornerRadius: 9 * k, style: .continuous).fill(ev.first.map { $0.look.color.opacity(on ? 0.26 : 0.16) } ?? (on ? Ink.fill : m.isOff ? Rest.pale : Ink.tile.opacity(skin.solid * 0.45))) }
            .contentShape(Rectangle()).onTapGesture(count: 2) { pickDay(d) }.help((ev.map(\.tip) + [m.tip, ev.isEmpty ? L("双击新建") : L("双击查看这一天")].filter { !$0.isEmpty }).joined(separator: "\n"))
        }
    }
}

/// 一条日程的色块。地方大就写大字、分几行，地方小就只写一行
private struct EventTile: View {
    @Environment(\.skin) private var skin
    let e: CalEvent, size: CGSize
    /// 上面留给日期的高度，0 表示日期不在这一块上
    let top: CGFloat, icon: Bool, past: Bool
    /// 垫在今天的格子上
    let dark: Bool
    let k: CGFloat, shape: UnevenRoundedRectangle
    let pick: () -> Void

    var body: some View {
        // 过去的字淡一些；卡片透明时不能靠变淡，用灰字
        let l = e.look, on = skin.ink(l, today: dark), old = past && (dark || skin.isPlain)
        let ink = !past ? on.style : dark ? skin.onToday.style : skin.isPlain ? skin.text : skin.soft, dim = !old ? 1 : dark && (skin.tint != .ink || skin.theme == .xmas) ? 0.8 : 0.62
        // 字能占的高度：上面让开日期，下面留一点边
        let room = (size.height - (top > 0 ? top : 5 * k)) / k - 5, two = room >= 31, large = top > 0 && room >= 60 && size.width >= 96 * k
        let wide = size.width - 20 * k, rows = large ? 3 : room >= 49 ? 2 : 1
        let (name, when) = e.label { t in large ? width(t, 13.5, .bold) <= 2.7 * wide : two ? width(t, 11.5, .semibold) <= CGFloat(rows) * wide * (rows > 1 ? 0.94 : 1) : width(t, 12.5, .semibold) <= size.width - 16 * k }
        // 差一点放不下时小一号，尽量把名字写全
        let f: CGFloat = large ? big(name, wide) : [13, 12, 11.5].first { width(name, $0, .semibold) <= CGFloat(rows) * wide * (rows > 1 ? 0.94 : 1) } ?? 12
        Hover { over in
            VStack(alignment: .leading, spacing: 2 * k) {
                if large { Spacer(minLength: 0) }
                if two {
                    Text(name).font(f * k, large ? .bold : .semibold).lineLimit(large ? min(3, Int((room - 17) / (f * 1.23))) : rows)
                    HStack(spacing: 4 * k) {
                        if top == 0, let i = l.icon { Image(systemName: i).font(9.5 * k, .semibold) }
                        Text(when).font((large ? 12.5 : 11.5) * k, .medium).monospacedDigit().lineLimit(1)
                    }
                } else {
                    // 名字和时间一行放不下时先缩小一点，再不行就只写名字
                    let g = [12.5, 11.5].first { width(name, $0, .semibold) + width(when, $0 - 1.5, .medium) + 6 * k <= size.width - 16 * k }
                    HStack(spacing: 0) {
                        Text(name).font((g ?? 12.5) * k, .semibold).lineLimit(1)
                        Spacer(minLength: 5 * k)
                        if let g { Text(when).font((g - 1.5) * k, .medium).monospacedDigit().fixedSize() }
                    }.padding(.horizontal, -2 * k)
                }
            }
            .foregroundStyle(ink).opacity(dim).padding(.horizontal, 10 * k).padding(.top, top).padding(.bottom, large ? 10 * k : top > 0 ? 5 * k : 0)
            .frame(width: size.width, height: size.height, alignment: large ? .topLeading : .leading)
            .overlay(alignment: .topTrailing) { if top > 0, icon, let i = l.icon { Image(systemName: i).font(14 * k, .semibold).foregroundStyle(ink).opacity(dim).frame(height: top).padding(.trailing, 10 * k) } }
            .background { shape.fill(l.color.opacity(skin.alpha(past: past, today: dark))).overlay { if over { shape.fill(.white.opacity(0.14)) } }
                // 透明以后靠一道边把色块撑起来，还是一眼能看到
                .overlay { if skin.tile > 0.05 && !past { shape.inset(by: 0.5).stroke(l.color.opacity(min(1, skin.tile * 1.3)), lineWidth: 1) } }
            }
            .contentShape(shape).onTwice(pick).help(e.tip + L("\n双击修改"))
        }
    }
    /// 大字用几号：三行以内写得完，最后一行也不要只剩一个字
    private func big(_ name: String, _ w: CGFloat) -> CGFloat {
        [15.5, 14.5, 13.5].first { f in
            let n = max(1, (w / (f * k)).rounded(.down)), c = (width(name, f, .bold) / (f * k) - 0.05).rounded(.up), rows = (c / n).rounded(.up)
            return rows <= 3 && (rows <= 1 || c - (rows - 1) * n > 1)
        } ?? 13.5
    }
    private func width(_ t: String, _ f: CGFloat, _ g: NSFont.Weight) -> CGFloat { wide(t, f * k, g) }
}
