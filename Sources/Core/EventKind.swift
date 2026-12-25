import Foundation

/// 按标题给日程分类。同一类在日历上用同一个颜色和图标，不用看字也能认出来；分不出类的用日历自己的颜色，没有图标。
public struct EventKind: Equatable, Sendable {
    /// 出行、截止、上课、要上台或应考、见人、生活、看病、其他
    public enum Tone: String, CaseIterable, Sendable { case travel, due, study, stage, meet, life, health, plain }
    public let tone: Tone
    /// SF Symbols 里的名字
    public let icon: String?

    private static func re(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: [.caseInsensitive]) }
    /// 从上往下，先对上的算
    private static let rules: [(NSRegularExpression, Tone, String)] = [
        (re("^截止|截止[日时時]|期限|締め?切|〆切|deadline|\\bdue\\b|\\bsubmit\\b|\\bhand in\\b|提交|提出|投稿|交(?:论文|作业|稿|报告|材料|卷)"), .due, "flag.fill"),
        (re("牙医|看牙|歯医者|歯科|医院|病院|看病|就诊|[复複]诊|再診|体检|健診|健康診断|疫苗|接種|ワクチン|住院|dentist|doctor|clinic|hospital|vaccin|check-?up"), .health, "cross.case.fill"),
        (re("飞机|飛行機|航班|フライト|机场|空港|\\bflights?\\b|^fly (?:back )?to\\b|airport"), .travel, "airplane"),
        (re("高铁|火车|动车|列车|新幹線|新干线|電車|电车|特急|\\btrain\\b|^rail to\\b|shinkansen"), .travel, "tram.fill"),
        (re("大巴|巴士|バス(?!ケ|タ)|\\bbus\\b"), .travel, "bus.fill"),
        (re("轮渡|渡轮|坐船|フェリー|\\bferry\\b"), .travel, "ferry.fill"),
        (re("^住(?![民所宅院])|酒店|ホテル|旅館|旅馆|民宿|入住|チェックイン|\\bhotel\\b|^stay at\\b|check-?in"), .travel, "bed.double.fill"),
        (re("旅行|旅游|出差|出張|回国|帰国|帰省|回家|\\btrip\\b|travel"), .travel, "suitcase.fill"),
        (re("面试|面接|面談|interview"), .stage, "briefcase.fill"),
        (re("考试|試験|考査|期末|期中|答辩|審査会|公聴会|口试|口試|资格考|\\bexam|\\bquiz\\b|\\bmidterms?\\b|\\bfinals\\b|defen[cs]e|托福|雅思|toefl|ielts"), .stage, "graduationcap.fill"),
        (re("汇报|発表|发表|演讲|presentation"), .stage, "mic.fill"),
        (re("生日|誕生日|birthday"), .life, "gift.fill"),
        (re("[早午晚]饭|吃饭|约饭|聚餐|火锅|烧烤|餐厅|飲み会|食事|ランチ|ディナー|忘年会|新年会|歓迎会|送別会|咖啡|\\b(?:dinner|lunch|brunch|breakfast|coffee|bbq)\\b|^meal\\b"), .life, "fork.knife"),
        (re("演唱会|音乐会|音乐节|电影|映画|ライブ|コンサート|话剧|演出|公演|展览|展覧|比赛|球赛|\\b(?:concert|movie|festival|show|exhibition|museum)\\b|^(?:game|match)\\b"), .life, "ticket.fill"),
        (re("健身|跑步|瑜伽|游泳|打球|爬山|徒步|滑雪|ジム|\\b(?:gym|yoga|workout|swim(?:ming)?|hik(?:e|ing)|ski(?:ing)?|jog(?:ging)?)\\b"), .life, "figure.run"),
        (re("学会|学术会议|学術会議|シンポジウム|symposium|conference"), .meet, "person.3.fill"),
        (re("上课|课程|课$|第 ?[0-9０-９一二三四五六七八九十]+ ?[回讲课]|講義|授業|特論|演習|ゼミ|讲座|講座|講演|レクチャー|培训|研修|講習|\\b(?:class|lecture|seminar|workshop|course)\\b|^talk(?:$|:)"), .study, "book.closed.fill"),
        (re("入职|入職|(?<!加)入社(?![团区会交])|报到|到岗|\\bfirst day\\b|onboarding"), .stage, "building.2.fill"),
        (re("[会會]$|会议|会議|开会|例会|讨论|討論|商量|沟通|见面|约谈|ミーティング|打ち?合わ?せ|\\b(?:meeting|mtg|zoom|teams|call|stand-?up|catch-?up)\\b"), .meet, "person.2.fill"),
    ]
    public static func of(_ title: String) -> EventKind {
        let r = NSRange(location: 0, length: title.utf16.count)
        for (p, tone, icon) in rules where p.firstMatch(in: title, range: r) != nil { return EventKind(tone: tone, icon: icon) }
        return EventKind(tone: .plain, icon: nil)
    }
    public static let icons = Set(rules.map(\.2))

    private static let aside = re("[ 　]*[（(][^）)]*[）)][ 　]*")
    /// 地方不够时，名字里括号中的先省掉：“都市環境特論（水と緑） 第3回”→“都市環境特論 第3回”
    public static func short(_ name: String) -> String {
        let t = aside.stringByReplacingMatches(in: name, range: NSRange(location: 0, length: name.utf16.count), withTemplate: " ").trimmingCharacters(in: .whitespaces)
        return t.count >= 2 ? t : name
    }

    private static let turn = re("^(.{2,}?)[ 　]+(第 ?[0-9０-９一二三四五六七八九十]+ ?[回讲講次课節节场場])$")
    /// “都市環境特論 第3回”拆成名字和“第3回”
    public static func session(_ name: String) -> (name: String, turn: String)? {
        let s = name as NSString
        return turn.firstMatch(in: name, range: NSRange(location: 0, length: s.length)).map { (s.substring(with: $0.range(at: 1)), s.substring(with: $0.range(at: 2))) }
    }

    /// “截止：企画書の提出”拆成标签“截止”和名字。色块上颜色和图标已经说明是哪一类，地方留给名字
    public static func parts(_ title: String) -> (tag: String?, name: String) {
        guard let i = title.firstIndex(where: { $0 == "：" || $0 == ":" }) else { return (nil, title) }
        let a = title[..<i].trimmingCharacters(in: .whitespaces), b = title[title.index(after: i)...].trimmingCharacters(in: .whitespaces)
        guard !b.isEmpty, EventNames.tags.contains(a) || ((1...4).contains(a.count) && !a.contains(where: \.isASCII)) else { return (nil, title) }
        return (a, b)
    }
}
