@testable import Core
import Foundation

/// 公共假期：看得出放假还是上班，和自己的安排分得开
func holidayTests() {
    func of(_ t: String, _ readOnly: Bool = true, in calendar: String = "") -> String { Holiday.of(t, readOnly: readOnly, calendar: calendar).map { "\($0.name)|\($0.place)|\($0.work ? "work" : "off")" } ?? "-" }
    func expect(_ a: String, _ b: String, _ name: String) { check(a == b, "holiday: " + name, a) }
    // 系统的中国节假日日历
    for t in ["元旦", "除夕", "春节", "清明", "清明节", "劳动节", "端午节", "中秋节", "国庆节"] { expect(of(t), "\(t)|china|off", t); expect(of(t, in: "中国大陆节假日"), "\(t)|china|off", t + " in its calendar") }
    expect(of("元旦（休）"), "元旦|china|off", "a day off"); expect(of("春节（班）"), "春节|china|work", "a day to work"); expect(of("国庆节、中秋节（休）"), "国庆节、中秋节|china|off", "two at once"); expect(of("春节 (休)"), "春节|china|off", "other brackets")
    expect(of("Spring Festival (day off)", in: "China Mainland Holidays"), "Spring Festival|china|off", "in English"); expect(of("National Day (working day)", in: "China Mainland Holidays"), "National Day|china|work", "in English, to work")
    expect(of("国庆节假期第3天", in: "中国节假日"), "国庆节假期第3天|china|off", "long holidays"); expect(of("New Year’s Day", in: "Chinese Holidays"), "New Year’s Day|china|off", "whose holiday it is")
    // 不放假的
    for t in ["小寒", "立春", "春分", "元宵节", "妇女节", "七夕", "圣诞节", "母亲节", "示例的生日", "Valentine’s Day", "Halloween"] { expect(of(t), "-", "\(t) is no day off"); expect(of(t, in: "中国大陆节假日"), "-", "\(t) is no day off in China") }
    expect(of("Christmas Day", in: "China Mainland Holidays"), "-", "no day off in China"); expect(of("Christmas Day", in: "US Holidays"), "Christmas Day|other|off", "a day off elsewhere")
    // 日本
    for t in ["元日", "成人の日", "建国記念の日", "天皇誕生日", "春分の日", "憲法記念日", "こどもの日", "スポーツの日", "勤労感謝の日", "振替休日"] { expect(of(t), "\(t)|japan|off", t) }
    expect(of("こどもの日 振替休日"), "こどもの日 振替休日|japan|off", "a substitute"); expect(of("元旦", in: "日本节假日"), "元旦|japan|off", "the same name in another country"); expect(of("Culture Day", in: "Holidays in Japan"), "Culture Day|japan|off", "in English")
    expect(of("休日", in: "日本の祝日"), "休日|japan|off", "only in that calendar"); expect(of("休日"), "-", "not in others")
    // 助手替你加进自己日历里的
    expect(of("日本假期：元日", false), "元日|japan|off", "says where"); expect(of("日本假期：成人の日", false), "成人の日|japan|off", "says where"); expect(of("中国假期：国庆节", false), "国庆节|china|off", "says where"); expect(of("祝日：山の日", false), "山の日|japan|off", "says it is one")
    expect(of("中国假期：春节（班）", false), "春节|china|work", "says where one has to work"); expect(of("Japan holiday: Marine Day", false), "Marine Day|japan|off", "says where, in English"); expect(of("Public holiday: Foundation Day", false), "Foundation Day|other|off", "says it is one, in English"); expect(of("元旦", false), "元旦|china|off", "noted by yourself")
    // 自己的安排，名字里带着节日也不是假期
    for t in ["春节回家", "国庆去北京", "假期：回老家", "寒假假期：回家", "元旦聚餐", "牙医（休）", "国庆（去北京）", "值班（班）", "Holiday: beach", "Christmas dinner", "成人の日の集まり", "休日出勤", "上课：中国近代史", "截止：假期申请", "儿童节", "Sports Day"] { expect(of(t, false), "-", "\(t) is a plan") }
    // 名字里写着哪里放假的也算，没写是哪里的可能是自己的安排
    for (t, n, p) in [("日本元旦放假", "元旦", "japan"), ("日本年末年始休み", "年末年始", "japan"), ("日本 山の日", "山の日", "japan"), ("中国国庆长假", "国庆", "china"), ("日本放假", "日本放假", "japan"), ("公共假期", "公共假期", "other"), ("日本公共假期 成人の日", "成人の日", "japan"), ("日本假期：日本元旦放假", "元旦", "japan"),
                      ("Public holiday in Japan", "Public holiday in Japan", "japan"), ("Chinese New Year’s Day", "Chinese New Year’s Day", "china"), ("US Independence Day", "Independence Day", "other")] { expect(of(t, false), "\(n)|\(p)|off", t) }
    for t in ["元旦放假", "国庆放假", "元旦放假（日本）", "日本元旦放假（去箱根）", "示例公司放假", "日本公司元旦放假", "去日本放假", "日本休假", "日本旅行", "日本文化节", "Japan holiday", "Japan trip", "公共假期去爬山", "公共假期值班日", "放假", "Join us for lunch"] { expect(of(t, false), "-", "\(t) may be a plan") }
    // 起的名字自己都认得；不当作假期时换的名字，就不再是了
    for (n, p) in [("元旦", Holiday.Place.japan), ("国庆节", .china), ("佛诞", .other), ("示例纪念活动", .japan), ("", .japan), ("", .china), ("", .other)] {
        let t = Holiday.title(n, p), h = Holiday.of(t, readOnly: false), u = Holiday.undone(t); check(h?.place == p && h?.name == (n.isEmpty ? t : n) && Holiday.of(u, readOnly: false) == nil, "holiday: \(t) and back", u)
    }
    for (t, w) in [("日本假期：元旦", "元旦放假（日本）"), ("中国假期：国庆节", "国庆节放假（中国）"), ("日本假期：年末年始", "年末年始（日本）"), ("日本放假", "放假（日本）"), ("公共假期", "放假"), ("元旦", "元旦放假"), ("体检", "体检")] { expect(Holiday.undone(t), w, "\(t) as a plan") }
    for (a, b, w) in [("日本放假", "年末年始", "日本假期：年末年始"), ("日本假期：元旦", "元日", "日本假期：元日"), ("元旦", "元旦聚餐", "元旦聚餐"), ("体检", "复查", "复查"), ("日本放假", "中国假期：元旦", "中国假期：元旦")] { expect(Holiday.renamed(a, b), w, "\(a) is now called \(b)") }
    // 别的地方
    for t in ["New Year’s Day", "New Year's Day", "Good Friday", "Early May Bank Holiday", "Martin Luther King Jr. Day", "Independence Day", "Labor Day", "Labour Day", "Thanksgiving", "Christmas Day", "Boxing Day"] { expect(of(t), "\(t)|other|off", t) }
    expect(of("Independence Day (observed)"), "Independence Day (observed)|other|off", "observed on another day"); expect(of("中秋節翌日", in: "香港節假日"), "中秋節翌日|other|off", "Hong Kong")
    // 有假期的日子，写日期的那一行空出来
    let p = planTiles(bars: [], lines: [1, 1, 0, 0, 0, 0, 0], height: 120, head: 30, gap: 2, least: 23, keep: [1])
    check(p.lines[0][0].top && p.lines[0][0].y == 0 && !p.lines[1][0].top && p.lines[1][0].y == 30, "holiday: its date line stays free", p.lines)
    let q = planTiles(bars: [(0, 2)], lines: [0, 0, 0, 1, 0, 0, 0], height: 120, head: 30, gap: 2, least: 23, keep: [2, 3])
    check(!q.bars[0].top && q.bars[0].y == 30 && !q.lines[3][0].top, "holiday: a block across it has the same height every day", q)
    // 同一天的节气、安排，和假期不是一件事
    func at(_ s: String) -> Date { let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; return f.date(from: s)! }
    func match(_ new: String, _ there: String, in calendar: String = "") -> Cleanup.Match {
        let d = at("2027-03-21"), c = Candidate(title: new, start: d, end: d, allDay: true, location: "", notes: "", kind: .mail, sourceKey: "", sourceTitle: "", sourceLink: "", snippet: "", lowConfidence: false)
        return Cleanup.match(c, in: [.init(id: "x", title: there, notes: "", start: d, end: d, allDay: true, calendar: calendar)])
    }
    check(match("春分の日", "春分") == .none, "holiday: a solar term is not the day off", match("春分の日", "春分")); check(match("日本假期：春分の日", "春分の日") == .same("x"), "holiday: the same day off is there only once", "")
    for t in ["日本假期：元旦", "日本元旦放假"] { check(match(t, "元旦", in: "中国大陆节假日") == .none && match(t, "元旦", in: "日本の祝日") == .same("x") && match(t, "日本假期：元旦") == .same("x"), "holiday: \(t) is not the one of China", match(t, "元旦", in: "中国大陆节假日")) }
    check(match("中国假期：元旦", "元旦", in: "中国大陆节假日") == .same("x") && match("日本元旦放假", "日本元旦放假") == .same("x"), "holiday: the one of China is there only once", "")
    check(match("元旦回家", "元旦") == .none, "holiday: a plan on that day is not there yet", ""); check(match("元旦", "元旦（休）") == .same("x"), "holiday: is known by its short name", "")
}
