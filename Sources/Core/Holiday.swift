import Foundation

/// 公共假期：从名字看出这一天放假还是调休上班，是哪里的假期。节气、情人节这类不放假的不算
public struct Holiday: Equatable, Sendable {
    public enum Place: Int, Sendable { case china, japan, other }
    public let name: String, place: Place
    /// 调休，这一天要上班
    public let work: Bool
    public init(name: String, place: Place, work: Bool = false) { self.name = name; self.place = place; self.work = work }

    private static func re(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: [.caseInsensitive]) }
    private static func groups(_ r: NSRegularExpression, _ s: String) -> [String?]? {
        r.firstMatch(in: s, range: NSRange(location: 0, length: s.utf16.count)).map { m in (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: s).map { String(s[$0]) } } }
    }
    /// 名字后面可以跟着“补休”“（振替休日）”“(observed)”
    private static let more = "(?:[ 　]*(?:补休|補假|補休|(?:の)?振替(?:休日)?|observed)|[ 　]*[（(][^）)]+[）)])?$"
    /// 中国，写在自己日历里也认得出的
    private static let china = re("^(?:(?:元旦|除夕|春节|清明|劳动|国际劳动|五一|端午|中秋|国庆)节?|spring festival|(?:chinese|lunar) new year(?:[’']?s (?:day|eve))?|qing ?ming(?: festival| day)?|tomb[- ]sweeping day|dragon boat festival|mid-?autumn festival)" + more)
    /// 只在中国的节假日日历里才算的
    private static let chinaOnly = re("^(?:(?:元旦|春节|清明|劳动|五一|端午|中秋|国庆)节?(?:小?长假|假期|假日|黄金周|放假|调休)(?:第.{1,2}天)?|new year[’']?s? day|labou?r day|may day|international (?:workers[’']?|labou?r) day|national day(?: holiday| golden week)?)" + more)
    private static let japan = re("^(?:元日|成人の日|建国記念(?:の)?日|天皇誕生日|春分の日|昭和の日|憲法記念日|みどりの日|(?:こども|子供|子ども)の日|海の日|山の日|敬老の日|秋分の日|スポーツの日|体育の日|文化の日|勤労感謝の日|国民の休日|振替休日"
        + "|成人之日|建国纪念之日|天皇诞生日|春分之日|昭和之日|绿之日|海之日|山之日|敬老之日|秋分之日|体育之日|文化之日|勤劳感谢(?:之)?日|coming of age day|national foundation day|showa day|greenery day|marine day|mountain day|respect for the aged day|labou?r thanksgiving day)" + more)
    /// 只在日本的节假日日历里才算的
    private static let japanOnly = re("^(?:元旦|新年|休日|成人[节日]|建国纪念日|天皇生日|春分日|昭和日|宪法(?:纪念)?日|绿化?日|儿童节|海洋?日|山岳?日|敬老[节日]|秋分日|(?:体育|运动)[节日]|文化[节日]|补假|振替|new year[’']?s? day|(?:the )?emperor[’']s birthday|(?:vernal|spring|autumnal|autumn) equinox(?: day)?|constitution(?: memorial)? day|children[’']s day|(?:health and )?sports day|culture day|(?:substitute|public|national|citizens?[’']?|bridge) (?:public )?holiday)" + more)
    private static let other = re("^(?:(?:農曆)?(?:春節|除夕|年初[一二三四])|農曆新年|清明節|勞動節|端午節|中秋節(?:翌日)?|國慶[日節]|重陽節|佛誕|(?:二二八)?和平紀念日|(?:中華民國)?開國紀念日|耶穌受難節(?:翌日)?|復活節星期一|香港特別行政區成立紀念日"
        + "|new year[’']?s? day|christmas day|good friday|easter monday|boxing day|(?:[a-z ]+ )?bank holiday|martin luther king,? jr\\.?(?: day)?|president[’']?s[’']? day|washington[’']s birthday|memorial day|juneteenth(?: .+)?|independence day|labou?r day|columbus day|indigenous peoples[’']? day|veterans day|thanksgiving(?: day)?"
        + "|victoria day|canada day|australia day|anzac day|(?:king|queen)[’']s birthday|national day|day of german unity|bastille day)" + more)
    /// 系统的中国节假日日历这样写：“春节（休）”“春节（班）”
    private static let tail = re("^(.+?)[ 　]*[（(][ 　]*(?:(休|放假|休息|公休|day off|off|holiday)|(班|上班|补班|補班|调休上班|working day|workday|work))[ 　]*[）)]$")
    /// 自己加的，或者 AI 助手替你加的：“日本假期：元日”
    private static let head = re("^(?:(中国|中國|中国大陆|china|chinese)|(日本|japan|japanese)|(香港|澳门|澳門|台湾|台灣|韩国|韓国|新加坡|美国|英国|法国|德国|加拿大|澳大利亚|hong kong|taiwan|korean?|singapore|us|u\\.s\\.|uk|british|french|german|canadian|australian))?(?:的|の)?[ 　]*(?:(公共假期|公众假期|公眾假期|法定(?:节)?假日|法定假期|国定假日|國定假日|节假日|節假日|祝日|(?:public|national|bank) holidays?)|假期|假日|holidays?)[ 　]*[:：][ 　]*(.+)$")
    private static let inChina = re("中国|中國|大陆|\\bchina\\b|chinese|\\bcn\\b"), inJapan = re("日本|japan|\\bjp\\b"), elsewhere = re("香港|澳門|澳门|台灣|台湾|臺灣|hong kong|macau|macao|taiwan")

    /// 不是公共假期时返回 nil。readOnly：来自订阅的日历，calendar 是那个日历的名字。
    /// 自己日历里的要认得出名字才算：“春节回家”是你的安排，不是假期
    public static func of(_ title: String, readOnly: Bool, calendar: String = "") -> Holiday? {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (2...70).contains(t.count) else { return nil }
        if let g = groups(head, t), g[1] ?? g[2] ?? g[3] ?? g[4] != nil {
            let name = g[5]!, x = of(name, readOnly: true)
            return Holiday(name: x?.name ?? name, place: g[1] != nil ? .china : g[2] != nil ? .japan : g[3] != nil ? .other : x?.place ?? .other, work: x?.work ?? false)
        }
        func fits(_ r: NSRegularExpression, _ s: String) -> Bool { groups(r, s) != nil }
        let home: Place? = !readOnly || fits(elsewhere, calendar) ? nil : fits(inChina, calendar) ? .china : fits(inJapan, calendar) ? .japan : nil
        func place(_ s: String) -> Place? {
            switch home {
            case .china: return fits(china, s) || fits(chinaOnly, s) ? .china : nil
            case .japan: return fits(japan, s) || fits(japanOnly, s) ? .japan : nil
            default: return fits(china, s) ? .china : fits(japan, s) ? .japan : fits(other, s) ? .other : nil
            }
        }
        if let g = groups(tail, t), let name = g[1] {
            let p = place(name)
            if p != nil || readOnly { return Holiday(name: name, place: home ?? p ?? (fits(inChineseMark, g[0]!) ? .china : .other), work: g[3] != nil) }
        }
        if !readOnly && fits(remark, t) { return nil } // “国庆（去北京）”
        return place(t).map { Holiday(name: t, place: $0) }
    }
    private static let inChineseMark = re("[休班]"), remark = re("[（(](?!(?:补休|補休|補假|振替|休日|observed|substitute))")
}
