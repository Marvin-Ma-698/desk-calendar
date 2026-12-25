import Foundation
@testable import Core

/// AI 助手：听懂直接打字说的话。现在是 2026-12-24（周四）22:00
func chatTests() {
    let night = d("2026-12-24 22:00"), noon = d("2026-12-24 14:00"), c = Chat(now: night)
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "MM-dd HH:mm"
    func show(_ i: Chat.Item) -> String { let day = String(f.string(from: i.start).prefix(5)); return (i.allDay ? day : f.string(from: i.start)) + (i.end.map { e in "~" + (i.allDay ? String(f.string(from: e).prefix(5)) : String(f.string(from: e).suffix(5))) } ?? "") + " " + i.title }
    func add(_ t: String, _ want: [String], _ at: Chat? = nil) { let got = (at ?? c).items(t).map(show); check(got == want, "chat: \(t)", got) }

    add("明天下午三点和导师开会讨论论文", ["12-25 15:00 和导师开会讨论论文"])
    add("明天三点开会", ["12-25 15:00 开会"]); add("明天3点到5点开会", ["12-25 15:00~17:00 开会"]); add("后天上午十点半牙医", ["12-26 10:30 牙医"])
    add("二十九号晚上六点半和小王在新宿吃饭", ["12-29 18:30 和小王在新宿吃饭"]); add("28号晚7点吃饭", ["12-28 19:00 吃饭"]); add("3号去名古屋", ["01-03 去名古屋"])
    add("下周三三点组会", ["12-30 15:00 组会"]); add("下周五之前交报告", ["01-01 截止：交报告"]); add("1月25日前提交奖学金材料", ["01-25 截止：提交奖学金材料"])
    add("帮我加一个日程：1月6日上午10点30分 体检", ["01-06 10:30 体检"]); add("提醒我明早八点取快递", ["12-25 08:00 取快递"]); add("麻烦帮我记一下，周六下午2点搬家", ["12-26 14:00 搬家"])
    add("三天后交房租", ["12-27 交房租"]); add("两周后复诊", ["01-07 复诊"]); add("大后天去机场接人", ["12-27 去机场接人"]); add("一个小时后给妈妈打电话", ["12-24 23:00 给妈妈打电话"]); add("半小时后吃药", ["12-24 22:30 吃药"])
    add("1月5号到8号去札幌开学会", ["01-05~01-08 去札幌开学会"]); add("下个月5号还书", ["01-05 还书"]); add("月底交房租", ["12-31 交房租"]); add("周末爬山", ["12-26 爬山"]); add("元旦回家", ["01-01 回家"])
    add("明天3点开会，5点看牙医", ["12-25 15:00 开会", "12-25 17:00 看牙医"]); add("28号10点面试，29号下午2点答辩，地点在三楼", ["12-28 10:00 面试", "12-29 14:00 答辩"])
    add("十一点睡觉", ["12-24 23:00 睡觉"]); add("8点吃饭", ["12-24 20:00 吃饭"], Chat(now: noon)); add("9点开会", ["12-25 09:00 开会"]); add("明天8点吃晚饭", ["12-25 20:00 吃晚饭"])
    add("2027年3月9日17:00 论文提出", ["03-09 17:00 论文提出"]); add("明天19:30-21:00 看电影", ["12-25 19:30~21:00 看电影"]); add("周日凌晨1点看球", ["12-27 01:00 看球"]); add("明天三点一刻接孩子", ["12-25 15:15 接孩子"]); add("明天三点四十出发", ["12-25 15:40 出发"])
    add("Lunch with Tom tomorrow at 12:30", ["12-25 12:30 Lunch with Tom"]); add("明天写论文", ["12-25 写论文"]); add("帮我在明天下午三点加一个组会", ["12-25 15:00 组会"]); add("周六有机化学考试", ["12-26 有机化学考试"])
    add("明天10点我们组会", ["12-25 10:00 我们组会"]); add("明天有组会", ["12-25 组会"]); add("帮我安排一下明天10点体检", ["12-25 10:00 体检"]); add("明晚加班", ["12-25 晚上加班"]); add("明天15時からゼミ", ["12-25 15:00 ゼミ"])
    for t in ["早一点告诉我", "你好", "这个软件怎么用", "去3号楼找他", "十分感谢", "坐2号线"] { check(c.items(t).isEmpty, "no date in: \(t)", c.items(t).map(show)) }

    // 日期的各种写法。没写年份、已经过去的，说的是明年
    func day(_ t: String, _ w: String, _ title: String) { let i = c.items(t).first; check(i?.start == d(w + (w.count > 10 ? "" : " 00:00")) && i?.title == title && i?.allDay == (w.count <= 10), "chat: \(t)", i as Any) }
    for t in ["明年6/14入职示例公司", "明年6.14 入职示例公司", "2027/6/14 入职示例公司", "6/14入职示例公司", "6-14 入职示例公司", "6月14号入职示例公司", "27年6月14日入职示例公司", "二〇二七年六月十四日入职示例公司", "20270614 入职示例公司", "入职示例公司 6月14日", "我明年6月14日入职示例公司", "帮我加一下明年6/14入职示例公司"] { day(t, "2027-06-14", "入职示例公司") }
    day("8月1日去北海道", "2027-08-01", "去北海道"); day("11-3 组会", "2027-11-03", "组会"); day("6.14 面试 下午两点", "2027-06-14 14:00", "面试"); day("明天9.30开会", "2026-12-25 09:30", "开会"); day("明天3-5开会", "2026-12-25 15:00", "开会")
    day("两周后的周五复诊", "2027-01-08", "复诊"); day("过三天交房租", "2026-12-27", "交房租"); day("3月底交论文", "2027-03-31", "交论文"); day("明天中午和小王吃饭", "2026-12-25 12:00", "和小王吃饭"); day("9点30开会", "2026-12-25 09:30", "开会"); day("明天晚上12点看球", "2026-12-26 00:00", "看球")
    day("1/7(木) 下午两点 论文讨论", "2027-01-07 14:00", "论文讨论"); day("周三晚8点聚会", "2026-12-30 20:00", "聚会"); day("明天早上6点起床跑步", "2026-12-25 06:00", "起床跑步"); day("明天6点起床", "2026-12-25 06:00", "起床"); day("明天大概三点左右开会", "2026-12-25 15:00", "开会")
    day("春节回家", "2027-02-06", "回家"); day("除夕吃年夜饭", "2027-02-05", "吃年夜饭"); day("中秋节赏月", "2027-09-15", "赏月"); day("端午节包粽子", "2027-06-09", "包粽子"); day("清明扫墓", "2027-04-05", "扫墓"); day("明年圣诞节旅行", "2027-12-25", "旅行"); day("2027.2.14情人节聚餐", "2027-02-14", "情人节聚餐")
    // 名字：日期和时间之间的字留着，客气话去掉，不多切
    day("明天去银行下午3点", "2026-12-25 15:00", "去银行"); day("提醒我明天下午三点给妈妈打电话", "2026-12-25 15:00", "给妈妈打电话"); day("1月5日请假", "2027-01-05", "请假"); day("我妈生日1月5日", "2027-01-05", "我妈生日"); day("周六晚上9点去酒吧", "2026-12-26 21:00", "去酒吧"); day("明天三点去银行把美元换成日元", "2026-12-25 15:00", "去银行把美元换成日元")
    day("把1月5日体检加到日历", "2027-01-05", "体检"); day("今晚看展", "2026-12-24", "晚上看展"); day("报到 1月5日", "2027-01-05", "报到"); day("明天下午三点开会提醒我", "2026-12-25 15:00", "开会"); day("周六加班", "2026-12-26", "加班"); day("小王明天三点来", "2026-12-25 15:00", "小王来")
    day("1月29日论文截止", "2027-01-29", "截止：论文"); day("ddl 1月29日12点 论文", "2027-01-29 12:00", "截止：论文"); day("提醒我 作业一 1/12前交", "2027-01-12", "截止：作业一"); day("护照1月5日到期", "2027-01-05", "护照到期"); day("1月5日10時から12時まで会議", "2027-01-05 10:00", "会議")
    // 一句话里有几件事，或者一件事分成几句说
    add("1月5日下午三点开组会1月6日上午十点交报告", ["01-05 15:00 开组会", "01-06 10:00 交报告"]); add("明天上午9点开会下午3点看牙", ["12-25 09:00 开会", "12-25 15:00 看牙"]); add("论文1月29日摘要2月3日", ["01-29 论文", "02-03 摘要"]); add("明天3点开会和5点看牙医", ["12-25 15:00 开会", "12-25 17:00 看牙医"])
    add("下周二，下午三点，开组会", ["12-29 15:00 开组会"]); add("6月14号入职，上午9点", ["06-14 09:00 入职"]); add("1月5日答辩，下午3点开始", ["01-05 15:00 答辩"]); add("写论文，明天下午三点", ["12-25 15:00 写论文"]); add("帮我加两个日程，明天三点开会，后天体检", ["12-25 15:00 开会", "12-26 体检"])
    add("1月8日、15日、22日下午3点上课", ["01-08 15:00 上课", "01-15 15:00 上课", "01-22 15:00 上课"]); add("周一和周三下午3点健身", ["12-28 15:00 健身", "12-30 15:00 健身"]); add("明天9点和14点吃药", ["12-25 09:00 吃药", "12-25 14:00 吃药"]); add("3点开会，周五看牙", ["12-25 15:00 开会", "12-25 看牙"])
    // 到什么时候
    add("明天9点开会，11点结束", ["12-25 09:00~11:00 开会"]); add("明天9点开会到11点", ["12-25 09:00~11:00 开会"]); add("明天下午3点开会两小时", ["12-25 15:00~17:00 开会"]); add("明天晚上8点到10点看电影", ["12-25 20:00~22:00 看电影"]); add("今晚11点到1点值班", ["12-24 23:00~01:00 值班"]); add("明天3-5点开会", ["12-25 15:00~17:00 开会"])
    add("1/5-1/8 出差", ["01-05~01-08 出差"]); add("1月5日出差到1月8日", ["01-05~01-08 出差"]); add("1月5日出差三天", ["01-05~01-07 出差"]); add("12月30日到1月2日 滑雪", ["12-30~01-02 滑雪"]); add("15号到20号旅行", ["01-15~01-20 旅行"]); add("1月5日到7日每天9点培训", ["01-05 09:00 培训", "01-06 09:00 培训", "01-07 09:00 培训"])
    add("1月5日全天研修", ["01-05 研修"]); add("1月5日学习两小时", ["01-05 学习2小时"])
    add("下周一和周三下午3点健身", ["12-28 15:00 健身", "12-30 15:00 健身"], Chat(now: d("2026-12-21 09:00"))); add("下周五到周二出差", ["01-01~01-05 出差"], Chat(now: d("2026-12-21 09:00"))); add("周一到周三出差", ["12-28~12-30 出差"]); add("下下周一晚饭 with 小林", ["01-04 晚饭 with 小林"]); add("明天住两晚酒店", ["12-25~12-27 住酒店"])
    // 地点和补充的话
    func more(_ t: String, _ title: String, _ place: String?, _ notes: String? = nil) { let i = c.items(t).first; check(i?.title == title && i?.place == place && i?.notes == notes, "chat: \(t)", i as Any) }
    more("明天下午3点在三楼会议室开组会", "开组会", "三楼会议室"); more("明天下午3点，图书馆，还书", "还书", "图书馆"); more("明天三点开组会 @综合楼B1", "开组会", "综合楼B1"); more("明天在家写论文", "写论文", "家"); more("明天和小王在新宿吃饭", "和小王在新宿吃饭", nil); more("明天在线开会", "在线开会", nil)
    more("明天三点开会，记得带电脑", "开会", nil, "带电脑"); more("明天三点开会，谢谢", "开会", nil); more("明天三点图书馆", "图书馆", nil)
    // 重复的
    func again(_ t: String, _ w: [String]) { let got = c.items(t).map { show($0) + " " + ($0.rule.map { "\($0.unit)\($0.step)" + ($0.until.map { "~" + f.string(from: $0).prefix(5) } ?? "") } ?? "-") }; check(got == w, "chat: \(t)", got) }
    again("每周三下午3点组会", ["12-30 15:00 组会 week1"]); again("每周一三五晚上7点健身", ["12-28 19:00 健身 week1", "12-30 19:00 健身 week1", "12-25 19:00 健身 week1"]); again("每周三下午3点组会，到3月底", ["12-30 15:00 组会 week1~03-31"]); again("每周三下午3点组会到3月底", ["12-30 15:00 组会 week1~03-31"]); again("每周三下午3点组会，一共8次", ["12-30 15:00 组会 week1~02-17"])
    again("每天早上8点吃药", ["12-25 08:00 吃药 day1"]); again("每晚11点吃药", ["12-24 23:00 吃药 day1"]); again("每月5号交房租", ["01-05 交房租 month1"]); again("每年3月5日妈妈生日", ["03-05 妈妈生日 year1"]); again("每两周的周五10点例会", ["12-25 10:00 例会 week2"]); again("every Monday at 10 group meeting", ["12-28 10:00 group meeting week1"])
    // 日语和英语
    add("来週の水曜 病院の予約", ["12-30 病院の予約"]); add("明後日 14時半 歯医者", ["12-26 14:30 歯医者"]); add("1/7(木) 午後2時 面接", ["01-07 14:00 面接"]); add("来週の金曜 締切 レポート提出", ["01-01 截止：レポート提出"]); add("明日の15時にゼミがあります", ["12-25 15:00 ゼミ"]); add("来月の5日 ビザ更新", ["01-05 ビザ更新"])
    add("dentist Jan 7 at 10:30", ["01-07 10:30 dentist"]); add("remind me to pay rent on the 10th", ["01-10 pay rent"]); add("in 3 days, 6pm, project kickoff", ["12-27 18:00 project kickoff"]); add("Tokyo trip Jan 5-8", ["01-05~01-08 Tokyo trip"]); add("meeting with Prof Tanaka next Tuesday at 2pm", ["12-29 14:00 meeting with Prof Tanaka"]); add("submit report by Jan 5", ["01-05 截止：submit report"])
    // 只说了哪天：名字空着，由助手来问
    check(c.items("明年6/14").map(\.title) == [""] && c.items("明天下午三点").first?.start == d("2026-12-25 15:00"), "a date alone has no name")
    for t in ["完成了1/2", "视力1.5", "跑了5.2公里", "去7-11买水", "3-5个人就够", "升级到iOS 18.2", "圣诞快乐", "今天好累", "明天会下雨", "今天吃了火锅", "天天开心", "买圣诞礼物"] { check(c.intent(t) != .add, "nothing to add in: \(t)", c.items(t).map(show)) }

    // 想做什么
    func wants(_ w: Chat.Intent, _ list: [String]) { for t in list { let got = c.intent(t); check(got == w, "intent: \(t)", got) } }
    wants(.add, ["明天三点开会", "帮我加一个取消订阅的提醒，明天", "明天三点去看看房子", "明天下午去银行取消信用卡", "北京→天津 1月3日9点的火车", "明天8点的飞机，提前两小时到机场", "周六有空去理发", "remind me to cancel the gym on Jan 5"])
    wants(.change, ["把明天的会改到四点", "周五的面试推迟一小时", "牙医改名叫洗牙", "组会地点改成三楼", "组会改到三楼会议室", "组会 3点→4点"])
    wants(.delete, ["取消明天的牙医", "删掉周六搬家", "明天不去健身了"])
    wants(.ask, ["下周有什么安排？", "论文什么时候交", "28号有空吗", "明天的安排", "看看明天的安排", "明天呢"])
    wants(.other, ["你好", "今天好累", "写论文"])

    // 问哪几天
    func days(_ t: String) -> String { c.range(t).map { String(f.string(from: $0.start).prefix(5)) + "~" + String(f.string(from: $0.end.addingTimeInterval(-1)).prefix(5)) } ?? "-" }
    func span(_ t: String, _ w: String) { let got = days(t); check(got == w, "range: \(t)", got) }
    span("今天有什么安排", "12-24~12-24"); span("明天呢", "12-25~12-25"); span("下周有什么安排", "12-28~01-03"); span("这周还有什么", "12-24~12-27"); span("周末有空吗", "12-26~12-27"); span("下个月有哪些事", "01-01~01-31")
    span("2月有什么", "02-01~02-28"); span("28号几点的飞机", "12-28~12-28"); span("周五忙不忙", "12-25~12-25"); span("最近有什么事", "12-24~01-06"); span("论文什么时候交", "-"); span("1月5号到8号有空吗", "01-05~01-08")

    // 找是哪一条、改成什么
    func e(_ i: Int, _ t: String, _ a: String, _ h: Double = 1, all: Bool = false, place: String = "", fresh: Bool = false) -> Chat.Entry { let s = d(a); return Chat.Entry(id: i, title: t, start: s, end: all ? s : s.addingTimeInterval(h * 3600), allDay: all, place: place, fresh: fresh) }
    let list = [e(1, "视频面试", "2026-12-25 13:00"), e(2, "看牙医：示例诊所", "2026-12-25 15:00"), e(3, "组会", "2026-12-28 10:00", place: "三楼"), e(4, "坐飞机去首尔", "2026-12-28 18:10", 2.5), e(5, "截止：提交论文摘要", "2027-01-05 00:00", all: true), e(6, "组会", "2027-01-04 10:00")]
    func which(_ t: String, _ w: [Int]) { let got = c.find(t, in: list).map(\.id); check(got == w, "which one: \(t)", got) }
    which("把明天的面试改到四点", [1]); which("取消牙医", [2]); which("28号的组会推迟一小时", [3]); which("飞机是几点", [4]); which("论文摘要什么时候交", [5]); which("删掉组会", [3, 6]); which("把明天的事取消", [1, 2]); which("取消滑雪", [])
    check(c.find("改到四点", in: list + [e(9, "喝咖啡", "2026-12-26 15:00", fresh: true)]).map(\.id) == [9], "the one just added is meant when nothing else is said")
    func to(_ t: String, _ i: Int) -> String {
        guard let x = c.change(t, list[i - 1]) else { return "-" }
        var s = ""
        if let a = x.start { s += f.string(from: a) }
        if let b = x.end { s += "~" + f.string(from: b) }
        return s + (x.title ?? "") + (x.place ?? "") + (x.allDay == false ? " timed" : "")
    }
    func turns(_ t: String, _ i: Int, _ w: String) { let got = to(t, i); check(got == w, "change: \(t)", got) }
    turns("把明天的面试改到四点", 1, "12-25 16:00~12-25 17:00 timed"); turns("面试改到周六", 1, "12-26 13:00~12-26 14:00"); turns("面试改到后天上午9点", 1, "12-26 09:00~12-26 10:00 timed")
    turns("飞机推迟一个半小时", 4, "12-28 19:40~12-28 22:10"); turns("组会提前半小时", 3, "12-28 09:30~12-28 10:30"); turns("论文摘要延后两天", 5, "01-07 00:00~01-07 00:00")
    turns("组会改名叫周例会", 3, "周例会"); turns("组会地点改成五楼会议室", 3, "五楼会议室"); turns("组会改到3点到5点", 3, "12-28 15:00~12-28 17:00 timed"); turns("组会改到五楼会议室", 3, "五楼会议室"); turns("组会随便改改", 3, "-")
}

/// SelfTest --corpus 文件：每行是一句话、开始、结束、名字里要有的字、不能有的字，用制表符隔开。今天是 2026-12-25（周五）
func corpusTrial(_ path: String) {
    let c = Chat(now: d("2026-12-25 09:00")), f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm"
    func stamp(_ t: Date, _ day: Bool) -> String { String(f.string(from: t).prefix(day ? 10 : 16)) }
    func told(_ i: Chat.Item) -> String {
        let to = i.end.map { "~" + stamp($0, i.allDay) } ?? "", at = i.place.map { " @" + $0 } ?? ""
        return stamp(i.start, i.allDay) + to + " " + i.title + at
    }
    var wrong = 0, loose = 0, n = 0
    for row in ((try? String(contentsOfFile: path, encoding: .utf8)) ?? "").split(separator: "\n") {
        let x = row.split(separator: "\t", omittingEmptySubsequences: false).map(String.init); guard x.count >= 4 else { continue }
        n += 1
        let l = c.items(x[0]), got = l.map(told), need = x[3].split(separator: "|").map(String.init)
        let hit = l.first { i -> Bool in
            guard stamp(i.start, i.allDay) == x[1], x[2].isEmpty || i.end.map({ stamp($0, i.allDay) }) == x[2] else { return false }
            let all = i.title + " " + (i.place ?? "")
            return need.allSatisfy { all.localizedCaseInsensitiveContains($0) }
        }
        if hit == nil || c.intent(x[0]) != .add { wrong += 1; print("WRONG", x[0], " want", x[1], x[2], x[3], " got", got, c.intent(x[0])) }
        else if let h = hit, x.count > 4, let bad = x[4].split(separator: "|").first(where: { h.title.localizedCaseInsensitiveContains($0) }) { loose += 1; print("  kept “\(bad)”:", x[0], "→", h.title) }
    }
    print("\(n) sentences, \(wrong) wrong, \(loose) keep a word")
}
