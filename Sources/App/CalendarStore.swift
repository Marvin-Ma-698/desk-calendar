import AppKit
import Core
import EventKit
import SwiftUI

struct CalInfo: Identifiable, Hashable { var id: String; var title: String; var color: Color; var editable: Bool }

struct CalEvent: Identifiable, Equatable {
    var id: String
    var title: String
    var start: Date
    /// 全天日程：最后一天的零点；其他：结束时刻
    var end: Date
    var allDay: Bool
    var location = "", notes = ""
    var calendarID: String
    var color: Color
    var editable = true
    /// 只读的：是哪个日历里的。假期是中国的还是日本的，看它的名字
    var source = ""
    var recurring = false
    /// 新建时说了要重复的；从日历里读出来的不填
    var rule: Chat.Repeat?

    /// 在月历里画成色条：全天的，或者超过一整天的
    var isBar: Bool { allDay || end.timeIntervalSince(start) >= 86400 }
    /// 鼠标停在上面时显示的说明
    var tip: String {
        let t = Fmt.time.string(from:), d = Fmt.md.string(from:), one = Calendar.current.isDate(start, inSameDayAs: end)
        let when = allDay ? (one ? L("全天") : d(start) + " – " + d(end)) : one ? t(start) + " – " + t(end) : d(start) + " " + t(start) + " – " + d(end) + " " + t(end)
        return when + "  " + title + (location.isEmpty ? "" : "\n" + location) + (editable ? "" : L("（只读日历）"))
    }
}

extension NotificationCenter {
    /// 系统可能在排文字的中途发来通知（例如第一次折行时，它会登记自己的默认设置）。
    /// 当场改界面，会和正在进行的排版撞在一起而崩溃，所以一律等手上这一步做完再处理。
    @MainActor func later(_ n: Notification.Name, from object: Any? = nil, _ f: @escaping @MainActor (Notification) -> Void) {
        addObserver(forName: n, object: object, queue: nil) { x in DispatchQueue.main.async { MainActor.assumeIsolated { f(x) } } }
    }
}

/// 读写 macOS 自带日历。demo 模式只在内存里操作，不接触真实日历。
@MainActor final class CalendarStore: ObservableObject {
    enum Access { case unknown, granted, denied }
    @Published var access: Access = .unknown
    @Published private(set) var events: [CalEvent] = [] { didSet { index() } }
    /// 每天零点 → 当天的日程。年视图要查几百天，逐条筛选会很慢。
    private var byDay: [Date: [CalEvent]] = [:]
    private var reloadTask: Task<Void, Never>?
    @Published private(set) var calendars: [CalInfo] = []
    @Published var error: String?
    @Published private(set) var undoLabel: String?
    /// 刚存好的那条的编号（EKEvent.calendarItemIdentifier）
    private(set) var savedID = ""
    private var undoAction: (() -> Void)?
    private var undoTimer: Task<Void, Never>?
    private let ek = EKEventStore()
    private var raw: [String: EKEvent] = [:]
    private var range: (Date, Date), indexed = (Date.distantPast, Date.distantPast)
    /// 日历变了，但当时没有窗口看得见，还没重新读
    private var stale = false
    /// 至少读到这么多天以后：一年多一点，年视图翻到哪里都够 12 个月
    private static let ahead = 400
    let demo: Bool

    init(demo: Bool) {
        self.demo = demo
        let c = Calendar.current, t = c.startOfDay(for: Date())
        range = (c.date(byAdding: .day, value: -45, to: t)!, c.date(byAdding: .day, value: Self.ahead + 60, to: t)!)
        if demo { access = .granted; loadDemo(); return }
        if EKEventStore.authorizationStatus(for: .event) == .fullAccess { access = .granted }
        NotificationCenter.default.later(.EKEventStoreChanged, from: ek) { [weak self] _ in self?.reloadSoon() }
        NotificationCenter.default.later(NSWindow.didChangeOcclusionStateNotification) { [weak self] _ in if let self, self.stale, self.seen { self.reload() } }
        reload()
    }

    func requestAccess() async {
        guard !demo else { return }
        let ok = (try? await ek.requestFullAccessToEvents()) ?? false
        access = ok ? .granted : .denied
        reload()
    }

    /// 点按钮时用：还没问过就弹出系统询问，拒绝过就打开系统设置
    func askAccess() {
        if access == .denied { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!) }
        else { Task { await requestAccess() } }
    }

    /// 权限也可能是在系统设置里打开的，这样不用重新启动
    func refreshAccess() {
        guard !demo, access != .granted, EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return }
        ek.reset(); access = .granted; reload()
    }

    /// 换了时区：每天零点的时刻变了，日程没变也要重新分到各天
    func rezone() { indexed = (.distantPast, .distantPast); reload() }

    /// 保证这一天往后一年的日程已经载入。每次多读 60 天，避免翻页时反复读取。
    func ensure(_ day: Date) {
        let c = Calendar.current, a = c.date(byAdding: .day, value: -45, to: day)!, b = c.date(byAdding: .day, value: Self.ahead, to: day)!
        guard a < range.0 || b > range.1 else { return }
        if a < range.0 { range.0 = c.date(byAdding: .day, value: -60, to: a)! }
        if b > range.1 { range.1 = c.date(byAdding: .day, value: 60, to: b)! }
        reload()
    }

    /// 日历同步时系统会连续发很多次通知，合并成一次读取
    private func reloadSoon() {
        reloadTask?.cancel()
        reloadTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard let self, !Task.isCancelled else { return }
            if self.seen { self.reload() } else { self.stale = true }
        }
    }
    /// 有没有哪个窗口正看得见，菜单栏图标不算
    private var seen: Bool { NSApp.windows.contains { $0.level != .statusBar && $0.isVisible && $0.occlusionState.contains(.visible) } }

    #if DEBUG
    func rehearse(_ e: [CalEvent]) { events = e } // 量内存用
    #endif
    private func index() {
        var d: [Date: [CalEvent]] = [:]
        for e in events { for day in coveredDays(start: e.start, end: e.end, allDay: e.allDay, from: range.0, to: range.1) { d[day, default: []].append(e) } }
        byDay = d; indexed = range
    }

    func reload() {
        guard !demo, access == .granted else { return }
        stale = false
        let cals = ek.calendars(for: .event).map { CalInfo(id: $0.calendarIdentifier, title: $0.title, color: Color(cgColor: $0.cgColor), editable: $0.allowsContentModifications) }
        if cals != calendars { calendars = cals }
        raw = [:]
        var out: [CalEvent] = [], lo = range.0
        while lo < range.1 { // 系统一次最多查询 4 年
            let hi = min(range.1, Calendar.current.date(byAdding: .year, value: 3, to: lo)!)
            for e in ek.events(matching: ek.predicateForEvents(withStart: lo, end: hi, calendars: nil)) {
                let id = "\(e.calendarItemIdentifier)|\(e.startDate.timeIntervalSince1970)"
                guard raw[id] == nil else { continue }
                raw[id] = e
                let end = e.isAllDay ? Calendar.current.startOfDay(for: max(e.startDate, e.endDate.addingTimeInterval(-1))) : e.endDate!
                out.append(CalEvent(id: id, title: e.title ?? L("（无标题）"), start: e.startDate, end: end, allDay: e.isAllDay,
                                    location: e.location ?? "", notes: e.notes ?? "", calendarID: e.calendar.calendarIdentifier,
                                    color: Color(cgColor: e.calendar.cgColor), editable: e.calendar.allowsContentModifications, source: e.calendar.allowsContentModifications ? "" : e.calendar.title,
                                    recurring: e.hasRecurrenceRules || e.isDetached))
            }
            lo = hi
        }
        out.sort { ($0.start, $0.title) < ($1.start, $1.title) }
        // 同步时经常只是通知一声，内容并没有变，这时不要让界面重画
        if out != events || indexed != range { events = out }
    }

    /// 日历账号里出现的邮箱地址，连接邮箱时可以直接选
    var addresses: [String] {
        guard !demo else { return ["demo2@example.com"] }
        return (ek.sources.map(\.title) + calendars.map(\.title)).reduce(into: []) { out, t in
            if t.range(of: "^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$", options: .regularExpression) != nil, !t.hasSuffix("calendar.google.com"), !out.contains(t) { out.append(t) }
        }
    }

    /// 连续几天里的日程，分成色条（占第几天到第几天）和每天的单行日程。跨过零点但不到一天的，只算在开始那天
    func split(_ days: [Date]) -> (bars: [(e: CalEvent, first: Int, last: Int)], lines: [[CalEvent]]) {
        var bars: [(e: CalEvent, first: Int, last: Int)] = [], lines: [[CalEvent]] = []
        for (i, d) in days.enumerated() {
            let ev = on(d)
            for e in ev where e.isBar { if let j = bars.firstIndex(where: { $0.e.id == e.id }) { bars[j].last = i } else { bars.append((e, i, i)) } }
            lines.append(ev.filter { !$0.isBar && $0.start >= d })
        }
        return (bars, lines)
    }
    /// 月历上一周的内容：每天的假期和节日、跨天的日程（占第几天到第几天）、每天的其他日程
    func tiles(_ days: [Date]) -> (marks: [DayMark], bars: [(e: CalEvent, first: Int, last: Int)], lines: [[CalEvent]]) {
        var marks: [DayMark] = [], bars: [(e: CalEvent, first: Int, last: Int)] = [], lines: [[CalEvent]] = []
        for (i, d) in days.enumerated() {
            let ev = on(d)
            for e in ev where e.manyDays && !e.isNote { if let j = bars.firstIndex(where: { $0.e.id == e.id }) { bars[j].last = i } else { bars.append((e, i, i)) } }
            marks.append(DayMark(ev)); lines.append(ev.filter { !$0.manyDays && !$0.isNote && $0.start >= d })
        }
        return (marks, bars, lines)
    }
    func on(_ day: Date) -> [CalEvent] { byDay[Calendar.current.startOfDay(for: day)] ?? [] }
    var defaultCalendarID: String {
        if !demo, let d = ek.defaultCalendarForNewEvents?.calendarIdentifier { return d }
        return calendars.first { $0.editable }?.id ?? ""
    }

    /// 新建日程的默认时间：那一天的下一个整点
    static func nextHour(on day: Date = Date()) -> Date {
        let c = Calendar.current
        return c.date(bySettingHour: min(23, c.component(.hour, from: Date()) + 1), minute: 0, second: 0, of: day)!
    }
    func blank(at start: Date, allDay: Bool = false) -> CalEvent {
        let id = defaultCalendarID
        return CalEvent(id: "", title: "", start: start, end: allDay ? start : start.addingTimeInterval(3600), allDay: allDay,
                        calendarID: id, color: calendars.first { $0.id == id }?.color ?? .blue)
    }

    /// id 为空表示新建。返回是否成功。
    @discardableResult
    func save(_ e: CalEvent, future: Bool = false, undoable: Bool = false) -> Bool {
        let old = events.first { $0.id == e.id }
        if demo {
            var n = e
            n.color = calendars.first { $0.id == e.calendarID }?.color ?? e.color
            events.removeAll { $0.id == e.id }
            if n.id.isEmpty { n.id = UUID().uuidString }
            events = (events + [n]).sorted { $0.start < $1.start }; savedID = n.id
            if undoable, let old { offerUndo(L("已移动“\(e.title)”")) { [weak self] in self?.save(old) } }
            return true
        }
        guard let ev = e.id.isEmpty ? EKEvent(eventStore: ek) : raw[e.id] else { error = L("这条日程已经在别处改动，请重新打开后再改。"); return false }
        ev.title = e.title; ev.isAllDay = e.allDay; ev.startDate = e.start
        ev.endDate = e.end
        ev.location = e.location.isEmpty ? nil : e.location
        ev.notes = e.notes.isEmpty ? nil : e.notes
        if ev.calendar?.calendarIdentifier != e.calendarID {
            guard let c = ek.calendar(withIdentifier: e.calendarID) ?? ek.defaultCalendarForNewEvents else { error = L("没有可写入的日历。"); ek.reset(); reload(); return false }
            ev.calendar = c
        }
        if e.id.isEmpty, let r = e.rule {
            let c = Calendar.current, last = r.until.map { c.date(byAdding: .day, value: 1, to: c.startOfDay(for: $0))!.addingTimeInterval(-1) }
            ev.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: r.unit == .day ? .daily : r.unit == .week ? .weekly : r.unit == .month ? .monthly : .yearly, interval: r.step, end: last.map(EKRecurrenceEnd.init(end:))))
        }
        do { try ek.save(ev, span: future ? .futureEvents : .thisEvent, commit: true) }
        catch { self.error = L("保存失败：\(error.localizedDescription)"); ek.reset(); reload(); return false }
        let item = ev.calendarItemIdentifier; savedID = item
        reload()
        if undoable, let old {
            let newID = "\(item)|\(e.start.timeIntervalSince1970)"
            offerUndo(L("已移动“\(e.title)”")) { [weak self] in var o = old; o.id = newID; self?.save(o) }
        }
        return true
    }

    /// 按存好时的编号找。同步之后编号可能会变，那就找同一时间、同样标题的
    func find(_ id: String?, title: String, start: Date) -> CalEvent? {
        (id.flatMap { i in events.first { $0.id == i || $0.id.hasPrefix(i + "|") } }) ?? events.first { abs($0.start.timeIntervalSince(start)) < 60 && EventNames.canonical($0.title) == EventNames.canonical(title) }
    }

    /// 返回是否成功
    func delete(_ e: CalEvent, future: Bool = false) -> Bool {
        if demo { events.removeAll { $0.id == e.id }; return true }
        guard let ev = raw[e.id] else { error = L("这条日程已经不存在。"); return false }
        defer { reload() }
        do { try ek.remove(ev, span: future ? .futureEvents : .thisEvent, commit: true); return true }
        catch { self.error = L("删除失败：\(error.localizedDescription)"); return false }
    }

    private func offerUndo(_ label: String, _ act: @escaping () -> Void) {
        undoLabel = label; undoAction = act; undoTimer?.cancel()
        undoTimer = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            if !Task.isCancelled { self?.undoLabel = nil; self?.undoAction = nil }
        }
    }
    func undo() { let a = undoAction; undoAction = nil; undoLabel = nil; undoTimer?.cancel(); a?() }

    private func loadDemo() {
        calendars = [CalInfo(id: "w", title: L("工作"), color: .blue, editable: true), CalInfo(id: "p", title: L("个人"), color: .orange, editable: true),
                     CalInfo(id: "cn", title: L("中国节假日"), color: .green, editable: false), CalInfo(id: "jp", title: L("日本の祝日"), color: .red, editable: false)]
        let c = Calendar.current, t0 = c.startOfDay(for: Date())
        func add(_ day: Int, _ h: Double, _ len: Double, _ title: String, _ cal: Int, _ loc: String = "", all: Bool = false, ro: Bool = false) {
            let d = c.date(byAdding: .day, value: day, to: t0)!
            let s = all ? d : d.addingTimeInterval(h * 3600)
            events.append(CalEvent(id: UUID().uuidString, title: title, start: s, end: all ? s : s.addingTimeInterval(len * 3600), allDay: all, location: loc,
                                   calendarID: calendars[cal].id, color: calendars[cal].color, editable: !ro, source: ro ? calendars[cal].title : ""))
        }
        add(0, 9.5, 1, L("组会"), 0, L("三楼会议室")); add(0, 10, 1.5, L("和小林过一遍方案"), 0); add(0, 14, 2, L("录音棚预约"), 0, L("二号棚"))
        add(0, 19, 1.5, L("晚饭"), 1, L("车站北口")); add(1, 13, 1, L("客户视频会议"), 0, "Zoom")
        add(2, 11, 3, L("逛家具店"), 1); add(4, 10, 1, L("项目进度汇报"), 0); add(4, 15, 0.5, L("牙医复诊"), 1); add(6, 23, 0.98, L("截止：季度报告"), 0)
        add(-1, 16, 1, L("读书会"), 1); add(3, 9, 8, L("短途旅行"), 1); add(9, 10, 2, L("期末考试"), 0); add(12, 0, 0, L("交房租"), 1, all: true)
        // 之后一年里零散的安排
        for i in 1...11 { add(i * 30 + 5, 0, 0, L("交房租"), 1, all: true); add(i * 28 + 3, 10, 1.5, L("月度汇报"), 0) }
        for (d, n, t) in [(128, 3, L("行业大会")), (226, 6, L("暑假旅行"))] { add(d, 0, 0, t, 1, all: true); events[events.count - 1].end = c.date(byAdding: .day, value: d + n - 1, to: t0)! }
        // 订阅来的节假日，放在真的日期上：中国的一部分按农历算，日本的有几个是第几个星期一
        let cn = ["1-1": L("元旦"), "1-2": L("元旦（休）"), "1-3": L("元旦（休）"), "5-1": L("劳动节"), "5-2": L("劳动节（休）"), "5-3": L("劳动节（休）"), "10-1": L("国庆节"), "10-2": L("国庆节（休）"), "10-3": L("国庆节（休）"), "10-4": L("国庆节（休）"), "10-5": L("国庆节（休）"), "12-25": L("圣诞节")]
        let old = ["12-24": L("春节（班）"), "1-1": L("春节"), "1-2": L("春节（休）"), "1-3": L("春节（休）"), "1-4": L("春节（休）"), "1-5": L("春节（休）"), "5-5": L("端午节"), "8-15": L("中秋节")]
        let jp = ["1-1": L("元日"), "2-11": L("建国記念の日"), "2-23": L("天皇誕生日"), "4-29": L("昭和の日"), "5-3": L("憲法記念日"), "5-4": L("みどりの日"), "5-5": L("こどもの日"), "8-11": L("山の日"), "11-3": L("文化の日"), "11-23": L("勤労感謝の日")], monday = ["1-2": L("成人の日"), "7-3": L("海の日"), "9-3": L("敬老の日"), "10-2": L("スポーツの日")]
        var moon = Calendar(identifier: .chinese); moon.timeZone = c.timeZone
        for n in -45...Self.ahead {
            let d = c.date(byAdding: .day, value: n, to: t0)!, p = c.dateComponents([.month, .day, .weekday], from: d), l = moon.dateComponents([.month, .day], from: d), key = "\(p.month!)-\(p.day!)"
            for t in [cn[key], l.isLeapMonth == true ? nil : old["\(l.month!)-\(l.day!)"]] { if let t { add(n, 0, 0, t, 2, all: true, ro: true) } }
            if let t = jp[key] ?? (p.weekday == 2 ? monday["\(p.month!)-\((p.day! + 6) / 7)"] : nil) { add(n, 0, 0, t, 3, all: true, ro: true) }
        }
        add(74, 14, 2, L("中期评审"), 0); add(163, 9, 3, L("证书考试"), 0); add(301, 13, 1, L("体检"), 1); add(352, 9, 8, L("年度总结会"), 0)
        events.sort { $0.start < $1.start }
    }
}
