import Foundation

/// 机票上的一段。时间、机场和航班号都来自原文，时间按机场所在的时区换算
public struct Leg: Equatable {
    public var from: Airport, to: Airport
    /// 例如“东京成田机场 T2”；原文只写了城市时就是城市名
    public var fromName: String, toName: String
    public var number: String
    public var start: Date, end: Date
    /// 原文里的当地时间，HH:mm
    public var departs: String, arrives: String
    /// 出发那天，yyyy-MM-dd，当地日期
    public var day: String
    /// 同一个航班写了两个时间，这是后面那个
    public var changed = false
}

/// 不靠大模型，直接从文字里认出机票：两个相邻的时间、它们旁边的两个机场，再加一个航班号
public enum Trips {
    private static func re(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p) }
    private static let kanji: [UInt16: UInt16] = Dictionary(uniqueKeysWithValues: zip("関広縄児浜済黒栄沢仏徳桜鉄駅県斉竜滝軽辺塩対気円観楽戸歯".utf16, "关广绳儿滨济黑荣泽佛德樱铁站县齐龙泷轻边盐对气圆观乐户齿".utf16))
    /// 繁体字和日文汉字换成简体。长度不变，所以找到的位置对原文仍然有效
    public static func simplified(_ s: String) -> String {
        let t = s.applyingTransform(StringTransform("Traditional-Simplified"), reverse: false) ?? s, same = t.utf16.count == s.utf16.count
        // 系统会把“大阪”换成“大坂”
        return String(decoding: zip(s.utf16, same ? t.utf16 : s.utf16).map { $0 == 0x962A ? $0 : kanji[$1] ?? $1 }, as: UTF16.self)
    }

    private static let flight = re("(?<![A-Za-z0-9])(?:[A-Z]{2}|[A-Z][0-9]|[0-9][A-Z]) ?[0-9]{2,4}(?![A-Za-z0-9:.])")
    /// A321、B787 这些是机型
    private static let plane = re("^(?:A[23][0-9]{2}|B7[0-9]{2}|E1[79][0-9])$")
    private static let code = re("(?<![A-Za-z0-9])[A-Z]{3}(?![A-Za-z0-9])")
    private static func any(_ s: [String]) -> String { "(" + Set(s).filter { !$0.isEmpty }.sorted { ($1.count, $0) < ($0.count, $1) }.joined(separator: "|") + ")" }
    private static let city = re(any(Airport.all.map(\.city)) + "(?:[ 　]?[（(・/]?[ 　]?" + any(Airport.all.map(\.name)) + ")?(?:国际)?(?:机场|空港)?")
    private static let name = re(any(Airport.all.map(\.name)) + "(?:国际)?(?:机场|空港)")
    /// “台北某某航空”“北京时间”里的城市不是目的地
    private static let airline = re("^(?:时间|\\p{Han}{0,3}航空| +(?:Air|Airlines|Airways|Express|[Tt]ime)\\b)")
    /// 英文和片假名写的机场和城市
    private static let foreign: [String: String] = {
        let t = """
        KIX:Kansai,Osaka,関空 ITM:Itami UKB:Kobe HND:Haneda,Tokyo NRT:Narita NGO:Nagoya,Chubu,Centrair CTS:Sapporo,New Chitose FUK:Fukuoka OKA:Okinawa,Naha SDJ:Sendai HIJ:Hiroshima KOJ:Kagoshima NGS:Nagasaki KMJ:Kumamoto
        PVG:Shanghai Pudong,Pudong,Shanghai SHA:Shanghai Hongqiao,Hongqiao PEK:Beijing Capital,Beijing PKX:Beijing Daxing,Daxing CAN:Guangzhou SZX:Shenzhen CTU:Shuangliu TFU:Chengdu,Tianfu CKG:Chongqing HGH:Hangzhou,Xiaoshan NKG:Nanjing XIY:Xi'an,Xian WUH:Wuhan CSX:Changsha XMN:Xiamen TAO:Qingdao TSN:Tianjin DLC:Dalian SHE:Shenyang HRB:Harbin KMG:Kunming FOC:Fuzhou NGB:Ningbo CGO:Zhengzhou TNA:Jinan SYX:Sanya HAK:Haikou
        HKG:Hong Kong,ホンコン MFM:Macau,Macao,マカオ TPE:Taoyuan,Taipei TSA:Songshan KHH:Kaohsiung ICN:Incheon,Seoul,ソウル,インチョン GMP:Gimpo PUS:Busan,プサン CJU:Jeju,チェジュ SIN:Singapore,Changi,シンガポール BKK:Bangkok,Suvarnabhumi,バンコク DMK:Don Mueang HKT:Phuket,プーケット CNX:Chiang Mai,チェンマイ KUL:Kuala Lumpur,クアラルンプール SGN:Ho Chi Minh City,Ho Chi Minh,ホーチミン HAN:Hanoi,ハノイ DAD:Da Nang,ダナン MNL:Manila,マニラ CEB:Cebu,セブ CGK:Jakarta,ジャカルタ DPS:Bali,Denpasar,バリ DEL:New Delhi,Delhi,デリー DXB:Dubai,ドバイ DOH:Doha,ドーハ IST:Istanbul,イスタンブール
        LHR:London Heathrow,Heathrow,London,ロンドン LGW:Gatwick CDG:Charles de Gaulle,Paris,パリ FRA:Frankfurt,フランクフルト MUC:Munich,ミュンヘン BER:Berlin,ベルリン AMS:Amsterdam,Schiphol,アムステルダム ZRH:Zurich,チューリッヒ VIE:Vienna,ウィーン FCO:Rome,ローマ MXP:Milan,ミラノ MAD:Madrid,マドリード BCN:Barcelona,バルセロナ HEL:Helsinki,ヘルシンキ CPH:Copenhagen,コペンハーゲン ARN:Stockholm,ストックホルム
        JFK:New York,ニューヨーク EWR:Newark LAX:Los Angeles,ロサンゼルス SFO:San Francisco,サンフランシスコ SEA:Seattle,シアトル ORD:Chicago,シカゴ BOS:Boston,ボストン IAD:Dulles HNL:Honolulu,ホノルル YVR:Vancouver,バンクーバー YYZ:Toronto,トロント SYD:Sydney,シドニー MEL:Melbourne,メルボルン AKL:Auckland,オークランド GUM:Guam,グアム
        """
        var d: [String: String] = [:]
        // 名字里可能有空格，所以按“空格+三个大写字母+冒号”来分
        for p in t.replacingOccurrences(of: "\\s+([A-Z]{3}:)", with: "\n$1", options: .regularExpression).split(separator: "\n") {
            let x = p.trimmingCharacters(in: .whitespaces); guard x.count > 4 else { continue }
            for n in x.dropFirst(4).split(separator: ",") where Airport.of(code: String(x.prefix(3))) != nil { d[Trips.simplified(String(n)).lowercased()] = String(x.prefix(3)) }
        }
        return d
    }()
    private static let abroad = try! NSRegularExpression(pattern: "(?<![A-Za-z])" + any(foreign.keys.map { NSRegularExpression.escapedPattern(for: $0) }) + "(?![A-Za-z])(?: +(?:International )?Airport)?", options: .caseInsensitive)
    /// 车票上的“G1234 北京南-济南西”很像航班号和机场
    private static let rail = re("车次|列车|高铁|动车|铁路|二等座|一等座|商务座|检票口|开车时间|新干线|のぞみ|ひかり|こだま|みずほ|さくら号|はやぶさ|乗车券|特急|バス|大巴|巴士|客运"), air = re("航班|机场|航站楼|空港|机票|航空|便名|登机|搭乘|フライト|[Ff]light|[Aa]irport|[Aa]irline|[Bb]oarding")
    private static let railNumber = re("^[GDCZTKYSL] ?[0-9]{1,4}$")
    /// “原起飞时间：08:45”“（原为 13:00）”“変更前”：已经作废的时间
    private static let former = re("(?:原(?:为|定|计划|先|本|时间)?|変更前|变更前|旧|[Pp]reviously|[Oo]riginal(?:ly)?|[Ww]as)[^0-9\\n]{0,8}$")
    private static let terminal = re("^[ 　)）,，]*(?:(?:T|Terminal ?|TERMINAL ?|ターミナル ?|第)([1-5])(?![0-9])|([1-5])号?航站楼)")
    private static let plusOne = re("^[ 　]?[（(]?[ 　]?(?:[+＋] ?1(?![0-9:])|次日|翌日|第二天|隔天)"), nextDay = re("(?:次日|翌日|第二天|隔天|翌)[ 　]?$")

    private struct Mention { var range: NSRange, airport: Airport, exact: Bool, code: Bool }
    private static func mentions(_ t: String) -> [Mention] {
        let s = t as NSString, all = NSRange(location: 0, length: s.length)
        var out = code.matches(in: t, range: all).compactMap { m in Airport.of(code: s.substring(with: m.range)).map { Mention(range: m.range, airport: $0, exact: true, code: true) } }
        for m in city.matches(in: t, range: all) {
            let c = s.substring(with: m.range(at: 1)), n = m.range(at: 2).location == NSNotFound ? "" : s.substring(with: m.range(at: 2)), after = NSMaxRange(m.range)
            if airline.firstMatch(in: t, range: NSRange(location: after, length: min(12, s.length - after))) != nil { continue }
            let list = Airport.all.filter { $0.city == c }
            out.append(Mention(range: m.range, airport: list.first { $0.name == n && !n.isEmpty } ?? list[0], exact: list.count == 1 || list.contains { $0.name == n && !n.isEmpty }, code: false))
        }
        for m in abroad.matches(in: t, range: all) where !out.contains(where: { NSIntersectionRange($0.range, m.range).length > 0 }) {
            let n = s.substring(with: m.range(at: 1)).lowercased(), after = NSMaxRange(m.range)
            guard let a = foreign[n].flatMap(Airport.of(code:)), airline.firstMatch(in: t, range: NSRange(location: after, length: min(12, s.length - after))) == nil else { continue }
            let several = Airport.all.filter { $0.city == a.city }.count > 1, whole = Set(["osaka", "tokyo", "shanghai", "beijing", "chengdu", "taipei", "seoul", "bangkok", "london", "paris", "new york", "milan"])
            out.append(Mention(range: m.range, airport: a, exact: !several || !whole.contains(n), code: false))
        }
        for m in name.matches(in: t, range: all) where !out.contains(where: { NSIntersectionRange($0.range, m.range).length > 0 }) {
            if let a = Airport.all.first(where: { $0.name == s.substring(with: m.range(at: 1)) }) { out.append(Mention(range: m.range, airport: a, exact: true, code: false)) }
        }
        return out.sorted { $0.range.location < $1.range.location }
    }

    static func date(_ day: String, _ time: String, _ z: TimeZone) -> Date? {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = z; f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: day + " " + time)
    }

    /// moments 是同一段文字里的时刻（DateFinder.moments）
    public static func legs(in text: String, _ moments: [DateFinder.Moment]) -> [Leg] {
        let t = simplified(DateFinder.normalize(text)), s = t as NSString, all = NSRange(location: 0, length: s.length)
        func has(_ r: NSRegularExpression, _ x: String) -> Bool { r.firstMatch(in: x, range: NSRange(location: 0, length: x.utf16.count)) != nil }
        let train = has(rail, t), fly = has(air, t)
        if train && !fly { return [] }
        let timed = moments.filter { m in
            guard m.time != nil else { return false }
            let a = max(0, m.range.location - 16); return !has(former, s.substring(with: NSRange(location: a, length: m.range.location - a)))
        }
        guard timed.count >= 2 else { return [] }
        let numbers = flight.matches(in: t, range: all).map(\.range).filter { let n = s.substring(with: $0); return !has(plane, n) && !(train && has(railNumber, n)) }
        // 没写航班号的，要有“航班”“机票”这类字眼，而且两头都写明了是哪个机场
        guard !numbers.isEmpty || fly else { return [] }
        let places = mentions(t)
        var out: [Leg] = [], i = 0
        while i + 1 < timed.count {
            let lo = i > 0 ? NSMaxRange(timed[i - 1].range) : 0, hi = i + 2 < timed.count ? timed[i + 2].range.location : s.length
            guard let l = leg(timed[i], timed[i + 1], s, lo, hi, places, numbers) else { i += 1; continue }
            // 中文、英文各写了一遍的只留一个；同一班写了两个时间的（“原计划……变更后……”），以后面的为准
            if let j = out.firstIndex(where: { $0.number == l.number && abs($0.start.timeIntervalSince(l.start)) < 43200 }) {
                if out[j].start != l.start || out[j].end != l.end { out[j] = l; out[j].changed = true }
            } else { out.append(l) }
            i += 2
        }
        return out.sorted { $0.start < $1.start }
    }

    /// lo 和 hi 是前一个、后一个时间的位置，不能越过去
    private static func leg(_ a: DateFinder.Moment, _ b: DateFinder.Moment, _ s: NSString, _ lo: Int, _ hi: Int, _ places: [Mention], _ numbers: [NSRange]) -> Leg? {
        guard b.range.location > a.range.location, b.range.location - a.range.location < 400 else { return nil }
        func line(_ p: Int) -> NSRange { s.lineRange(for: NSRange(location: min(max(0, p), s.length), length: 0)) }
        var from = max(lo, line(a.range.location).location), to = min(hi, NSMaxRange(line(b.range.location)))
        func cities(_ m: [Mention]) -> [String] { m.reduce(into: []) { if !$0.contains($1.airport.city) { $0.append($1.airport.city) } } }
        func between(_ x: Int, _ y: Int) -> [Mention] { places.filter { $0.range.location >= x && NSMaxRange($0.range) <= y } }
        /// 有两个机场代码时只看代码
        func pick(_ m: [Mention]) -> [String] { let c = cities(m.filter(\.code)); return c.count == 2 ? c : cities(m) }
        /// 时间下面（或上面）两行里最近的机场，以及隔了几行。不越过别的时间
        func below(_ r: NSRange, _ limit: Int) -> (m: [Mention], far: Int) {
            var p = NSMaxRange(line(r.location))
            for i in 1...2 where p < limit { let l = line(p), m = between(p, min(limit, NSMaxRange(l))); if !m.isEmpty { return (m, i) }; p = NSMaxRange(l) }
            return ([], 9)
        }
        func above(_ r: NSRange, _ limit: Int) -> (m: [Mention], far: Int) {
            var p = line(r.location).location
            for i in 1...2 where p > limit { let l = line(p - 1), m = between(max(limit, l.location), p); if !m.isEmpty { return (m, i) }; p = l.location }
            return ([], 9)
        }
        var here = between(from, to), c = pick(here)
        if c.count != 2 { // 时间和机场各占一行的
            // 机场写在时间上面还是下面：看哪边更近
            for (x, y) in [(below(a.range, b.range.location), below(b.range, hi)), (above(a.range, lo), above(b.range, NSMaxRange(a.range)))].sorted(by: { $0.0.far + $0.1.far < $1.0.far + $1.1.far }) {
                let u = pick(x.m), v = pick(y.m)
                if u.count == 1 && v.count == 1 && u != v { here = x.m + y.m; c = u + v; break }
            }
        }
        // 时间旁边没写机场的，往上看三行（例如“东京 - 台北 | 1月9日”），再往下看两行
        if c.count < 2 {
            for up in [true, true, true, false, false] where c.count < 2 {
                if up { if from > lo { from = max(lo, line(from - 1).location) } } else if to < hi { to = min(hi, NSMaxRange(line(to))) }
                here = between(from, to); c = pick(here)
            }
        }
        guard c.count == 2 else { return nil }
        /// 优先用写明了哪个机场的
        func best(_ city: String) -> Mention { let x = here.filter { $0.airport.city == city }; return x.first(where: \.code) ?? x.first(where: \.exact) ?? x[0] }
        func label(_ city: String) -> String {
            let b = best(city)
            guard b.exact else { return city }
            for x in here where x.airport.city == city { // 航站楼写在机场后面
                let p = NSMaxRange(x.range), end = min(p + 14, here.first { $0.range.location >= p && $0.airport.city != city }?.range.location ?? s.length)
                if let t = terminal.firstMatch(in: s as String, range: NSRange(location: p, length: max(0, end - p))) {
                    let r = t.range(at: 1).location == NSNotFound ? t.range(at: 2) : t.range(at: 1)
                    return b.airport.full + " T" + s.substring(with: r)
                }
            }
            return b.airport.full
        }
        let near = max(lo, line(max(0, line(from - 1).location - 1)).location), far = min(hi, NSMaxRange(line(to)))
        let r = numbers.first(where: { $0.location >= from && NSMaxRange($0) <= to }) ?? numbers.first(where: { $0.location >= near && NSMaxRange($0) <= far })
                ?? (Set(numbers.map { s.substring(with: $0).replacingOccurrences(of: " ", with: "") }).count == 1 ? numbers[0] : nil)
        guard r != nil || (numbers.isEmpty && best(c[0]).exact && best(c[1]).exact) else { return nil }
        let x = best(c[0]).airport, y = best(c[1]).airport
        guard let start = date(a.day, a.time!, x.zone), var end = date(b.day, b.time!, y.zone) else { return nil }
        let after = NSMaxRange(b.range), before = max(0, b.range.location - 4)
        let next = a.day == b.day && (plusOne.firstMatch(in: s as String, range: NSRange(location: after, length: min(8, s.length - after))) != nil || nextDay.firstMatch(in: s as String, range: NSRange(location: before, length: b.range.location - before)) != nil)
        if end <= start || next { end += 86400 }
        guard (1200...72000).contains(end.timeIntervalSince(start)) else { return nil }
        return Leg(from: x, to: y, fromName: label(c[0]), toName: label(c[1]), number: r.map { s.substring(with: $0).replacingOccurrences(of: " ", with: "") } ?? "", start: start, end: end, departs: a.time!, arrives: b.time!, day: a.day)
    }
}
