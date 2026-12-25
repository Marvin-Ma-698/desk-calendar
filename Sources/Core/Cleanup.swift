import Foundation

/// 本机整理规则：去掉广告邮件、给文件里的日程取标题、合并同一件事。
public enum Cleanup {
    private static func re(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: [.caseInsensitive]) }
    private static func has(_ r: NSRegularExpression, _ s: String) -> Bool { r.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)) != nil }
    private static func strip(_ r: NSRegularExpression, _ s: String, _ with: String = "") -> String {
        r.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: (s as NSString).length), withTemplate: with)
    }

    // MARK: 广告

    private static let unsubscribe = re("退订|退訂|取消订阅|取消訂閱|配信停止|配信を?解除|メールマガジン|メルマガ|配信の停止|unsubscribe|opt[ -]?out|(?:email|notification) preferences")
    /// 只有和本人直接有关的邮件才会这样写，标题或正文出现都保留
    private static let strong = re("予約番号|予約(?:を|が)?(?:完了|確定|確認)|ご予約(?:いただき|ありがとう|内容の確認)|受付番号|注文番号|ご注文(?:ありがとう|内容の確認|の確認)|抽選結果|当落|ご当選|面接日時|订单号|訂單編號|预订号|預訂編號|票号|取票码|出票成功|预[订約约]成功|成功预[订約约]|面试(?:时间|邀请|通知)|booking (?:reference|confirmation|number|id)|confirmation (?:number|code)|reservation (?:number|code|is confirmed)|order (?:number|confirmation|#)|e-?ticket (?:number|receipt)|your (?:booking|reservation|order|flight|interview|appointment) (?:is|has been|with)")
    /// 只看标题：与本人有关的事
    private static let personal = re("预订|預訂|预约|預約|订单|訂單|确认|確認|行程单|行程單|航班|机票|登机|面试|面試|课程|課程|讲座|教务|教務|研究生院|会议|會議|邀请函|报名成功|缴费|账单|帳單|登录|验证|驗證|安全提醒|截止|予約|注文|発送|お届け|請求|支払|領収|面接|選考|講義|授業|休講|大学院|研究科|学生(?:の皆|各位|へ)|奨学金|セミナー|ゼミ|説明会|研究会|学会|勉強会|例会|シンポジウム|ワークショップ|組会|组会|研讨|研討|学术|學術|报告会|報告会|締切|締め切り|期限|抽選結果|当選|お知らせ【重要|【重要|\\b(?:confirm(?:ed|ation)|booking|reservation|your (?:order|ticket|trip)|receipt|invoice|payment|itinerary|flight|boarding|check-?in|interview|appointment|course|lecture|class|seminar|webinar|symposium|workshop|colloquium|conference|deadline|due|meeting|invit(?:e|ation)|security|sign-?in|log-?in|verif)")
    /// 标题里出现就基本是推销
    private static let adSubject = re("大促|促销|促銷|特[价價惠卖賣]|优惠|優惠|折扣|[0-9.]+ ?折|满减|福袋|抢购|开抢|秒杀|限时|倒计时|囤|チケット情報|先行(?:抽選|発売|販売|受付)|一般発売|セール|クーポン|キャンペーン|お得|半額|[0-9]+ ?[%％] ?(?:off|オフ|還元)|ポイント.{0,4}倍|ポイント.{0,16}(?:もらえる|プレゼント|進呈)|新商品|新着|おすすめ|メルマガ|\\bsale\\b|\\bdeals?\\b|coupon|discount|newsletter|black friday|cyber monday|limited[- ]time|free shipping|当たる|抽選で|山分け|^(?:建议|推荐|recommended)[:：]")
    private static let lottery = re("(?:抽選で|抽奖|抽獎).{0,20}(?:当たる|プレゼント|送|赢|贏)|(?:が|も)当たる|山分け")
    /// 积分、优惠券到期
    static let perk = re("(?:ポイント|クーポン|マイル)[^。]{0,40}(?:有効期限|受取期限|失効)|(?:有効期限|受取期限|失効)[^。]{0,40}(?:ポイント|クーポン|マイル)|(?:积分|優惠券|优惠券|里程|代金券)[^。]{0,30}(?:到期|过期|過期|失效|清零|有效期)|(?:到期|过期|失效|清零)[^。]{0,30}(?:积分|優惠券|优惠券|里程|代金券)|\\b(?:points?|coupons?|vouchers?|miles)\\b[^。]{0,60}\\b(?:expir\\w*|valid (?:until|thru|through))|\\bexpir\\w*[^。]{0,40}\\b(?:points?|coupons?|vouchers?|miles)\\b")
    /// 群发的招聘和奖学金汇总。通知你去面试、笔试的不算
    private static let digest = re("校招|社招|春招|秋招|校园招聘|招聘(?:会|启动|开启|信息|季)|网申|宣讲会|岗位(?:推荐|等你)|新卒採用|合同説明会|求人|転職|スカウト|job alert|career fair|hiring|奨学金(?:情報|リマイン|ニュース|一覧|リスト)|新着(?:奨学金|インターン|イベント)"), chosen = re("(?:笔试|测评|面试|面接|適性検査|選考).{0,10}(?:邀请|通知|安排|时间|案内|結果|日程)")
    /// 可以退订的，就是发给很多人的。退订的说明多半在最下面
    static func isBulk(_ d: SourceDoc) -> Bool { d.bulk || unsubscribes(d.text) }
    private static func unsubscribes(_ t: String) -> Bool { has(unsubscribe, String(t.prefix(4000)) + "\n" + t.suffix(1500)) }
    /// 协议、隐私政策更新：有生效日期，但不用做什么
    private static let legal = re("(?:服务|用户|使用)协议|隐私(?:政策|条款|声明)|条款(?:更新|变更)|利用規約|プライバシー(?:ポリシー|に関する)|terms of (?:service|use)|privacy (?:policy|notice|statement)|user agreement")
    /// 正文里的推销用语，按出现了几种计数
    private static let adBody: [NSRegularExpression] = [
        "先行抽選|先行発売|一般発売|プレリザーブ|プレイガイド", "チケット情報|お申込はこちら|詳細・申込|ピックアップ|PickUp|新着＆?オススメ", "クーポン|coupon|优惠[券码]|優惠碼|promo code",
        "セール|大促|促销|特价|特惠|\\bsale\\b|\\bdeals?\\b|limited[- ]time", "[0-9.]+ ?折|[0-9]+ ?[%％] ?(?:off|オフ)|半額|立省|割引|discount", "抢购|开抢|秒杀|抢 ?→|囤|今すぐ(?:購入|チェック)|shop now|buy now",
        "为你推荐|為您推薦|猜你喜欢|发现更多|更多精彩|浏览房源|新上房源|新房源|等你回来|おすすめ|オススメ|recommended for you|you (?:may|might) (?:also )?like", "watch now|view (?:this email )?in (?:your )?browser|ブラウザで(?:表示|見る)|sponsored|read more|全文を読む",
    ].map(re)
    private static let url = re("https?://")

    /// 是不是广告、促销、资讯推送类邮件。bulk：邮件头里有 List-Unsubscribe，或 Precedence 为 bulk/list
    public static func isAd(subject: String, from: String, text: String, bulk: Bool) -> Bool {
        let body = String(text.prefix(4000))
        if has(legal, subject) || has(perk, subject) { return true }
        // “抽選でP2,000が当たる！”的正文里也会写“ご当選”，那不是说你中了
        if has(lottery, subject) && !has(strong, subject) { return true }
        if has(strong, subject) || has(strong, body) { return false }
        let sale = has(adSubject, subject), bulk = bulk || unsubscribes(text)
        if bulk && has(digest, subject) && !has(chosen, subject) { return true }
        if !sale && has(personal, subject) { return false }
        var score = adBody.filter { has($0, body) }.count
        let all = NSRange(location: 0, length: (body as NSString).length)
        if adBody.reduce(0, { $0 + $1.numberOfMatches(in: body, range: all) }) >= 4 { score += 1 } // 一封里列了很多条推销
        if url.numberOfMatches(in: body, range: all) >= 5 { score += 1 }
        if bulk { return sale || score > 0 }
        // 没有群发标记时要更多证据
        return sale ? score >= 1 : score >= 2
    }

    // MARK: 标题

    private static let mark = "\u{E000}" // 记住日期在哪里，清理标记之后还能找到
    private static let markdown: [(NSRegularExpression, String)] = [
        ("!?\\[([^\\]]*)\\]\\([^)]*\\)", "$1"), ("^[\\s\u{E000}]*(?:>\\s*)+", ""), ("^\\s*#{1,6}\\s*", ""),
        ("^\\s*(?:[-*+•・]\\s+|[0-9]{1,3}[.)、]\\s+|[①-⑳]\\s*)", ""), ("^\\s*(?:\\[[ xX✓]?\\]|[☐☑✅□■])\\s*", ""),
        ("\\*\\*|__|~~|`|\\*", ""), ("<[^>]{1,40}>|&#?\\w{2,8};", " "), ("\\s+", " "),
    ].map { (re($0.0), $0.1) }
    /// “提 出 期 限”这样为了排版拉开的字，收回来
    private static let spaced = re("(?<![\\p{L}\\p{N}])(?:[\\p{Han}ぁ-んァ-ヶ][ 　]+){2,}[\\p{Han}ぁ-んァ-ヶ](?![\\p{L}\\p{N}])")
    static func tighten(_ s: String) -> String {
        let t = NSMutableString(string: s)
        for m in spaced.matches(in: s, range: NSRange(location: 0, length: t.length)).reversed() { t.replaceCharacters(in: m.range, with: t.substring(with: m.range).filter { !$0.isWhitespace }) }
        return t as String
    }
    private static func clean(_ s: String) -> String { markdown.reduce(tighten(s)) { strip($1.0, $0, $1.1) } }
    private static let sentence = re("[。；;！？!?]+|(?<=[a-z]{3}\\.|[0-9]{4}\\.) (?=(?-i:[A-Z]))")
    /// 日期、时间、星期和“时间：”一类的空标签
    private static let dateish = re("(?:(?:20[0-9]{2}|令和\\s*[0-9０-９]+)\\s*[年/.\\-]\\s*)?[0-9０-９]{1,2}\\s*[月/.\\-]\\s*[0-9０-９]{1,2}\\s*[日号號]?|(?:20[0-9]{2}|令和\\s*[0-9]+)\\s*年(?:度)?|[0-9]{1,2}\\s*月\\s*[0-9]{1,2}\\s*[日号號]|\\b(?:\(DateFinder.monthNames))(?![a-z])\\.? ?[0-9]{1,2}(?:st|nd|rd|th)?(?:,? ?20[0-9]{2})?\\b|\\b[0-9]{1,2} (?:\(DateFinder.monthNames))(?![a-z])(?: 20[0-9]{2})?|[0-9]{1,2}\\s*(?:[:：][0-9]{2}(?: ?[ap]\\.?m\\b\\.?)?|[点點时時](?:[0-9]{1,2}分|半)?)|\\b[0-9]{1,2} ?[ap]\\.?m\\.?|上午|下午|晚上|早上|中午|午前|午後|正午|今天|明天|后天|今日|明日|(?:下下|下|本|这)?(?:周|星期|礼拜)[一二三四五六日天]|[（(][月火水木金土日一二三四五六](?:曜日?)?[）)]|\\b(?:mon|tue|wed|thu|fri|sat|sun)(?:day|sday|nesday|rsday|urday)?\\b")
    private static let labels = re("时间|時間|日期|日時|日 時|\\b(?:date|time|at|on|from|to)\\b")
    private static let nonWord = re("[^\\p{L}\\p{N}]+")
    private static let filler = re("^(?:[\\p{N}\\s\\p{P}\\p{S}]*|[A-Za-z]{0,2}[0-9]+|完成|待办|是|否|无|済|未|done|todo|ok)$")
    private static func meaningful(_ s: String) -> Bool {
        let rest = strip(nonWord, strip(labels, strip(dateish, s, " "), " "))
        return rest.filter { !$0.isNumber }.count >= 2
    }
    private static let edges = CharacterSet.whitespaces.union(CharacterSet(charactersIn: ",，、:：|｜/-–—~〜·.。;；!！?？=→"))

    private static let before = re("^(?:之?前|以前|截止|截至|まで|締切|必着)")
    /// 去掉开头的日期、星期和时间，日历上已经有了。“1月5日前……”这种表示期限的不去
    private static func dropDate(_ s: String) -> String {
        var t = s
        while let m = dateish.firstMatch(in: t, options: .anchored, range: NSRange(location: 0, length: (t as NSString).length)), m.range.length > 0 {
            t = (t as NSString).substring(from: NSMaxRange(m.range)).trimmingCharacters(in: edges)
            if has(before, t) { return s }
        }
        return meaningful(t) ? t : s
    }

    private static let on = re("\\s(?:on|at|from)$"), dangling = re("(?:\\b(?:by|until|till|before|to|is|the)|[于於在到至是为為は前])$")
    /// 日期在句尾时，去掉它和后面的时间。前面要有空格或标点隔开：“改到12月28日”去掉日期就不成话了
    private static func dropTail(_ s: String, _ date: String) -> String? {
        guard let c = s.unicodeScalars.last, edges.contains(c) || "（([【".unicodeScalars.contains(c), strip(nonWord, strip(labels, strip(dateish, date, " "), " ")).isEmpty else { return nil }
        let t = strip(on, strip(year, s.trimmingCharacters(in: edges.union(CharacterSet(charactersIn: "（([【")))).trimmingCharacters(in: edges))
        return meaningful(t) && !has(dangling, t) ? t : nil
    }

    /// 说得出是什么事的词
    private static let act = re("毕业|畢業|卒業|修了|入职|入職|入社|到岗|报到|入学|开学|提交|提出|投稿|截止|期限|締切|面试|面接|考试|試験|发表|発表|答辩|报告|報告|开会|会议|会議|组会|例会|出发|到达|抵达|搬|签约|签字|签证|体检|复诊|看牙|活动|讲座|講演|講義|授業|上课|旅行|生日|婚礼|聚餐|聚会|缴费|房租|还款|续签|预约|予約|deadline|\\bdue\\b|submission|interview|\\bexam|graduat|meeting|start date|onboard|arriv|depart")
    /// 简历、笔记里顺带提到的，不是要去做的事；“入职体检”“毕业典礼”是
    private static let fact = re("毕业|畢業|卒業|修了|入职|入職|入社|到岗|入学|到达|抵达|最早|graduat\\w*|onboard\\w*|start date|\\barriv\\w*"), ceremony = re("典礼|仪式|儀式|[业業社学]式|手续|手続")
    private static let owed = re("^\\s*[-*+]?\\s*\\[ ?\\]|待办|\\btodo\\b|记得|别忘|需要|必须|务必|\\bmust\\b|remember to"), dueWord = re("(?:\\b(?:by|before|until|due)|截止|期限|締切)[:： ]*$")
    /// “3 月 1 日 → 3 月 2 日”：改动的记录，箭头前面的是旧日期
    private static let replaced = re("^[\\s*_]*(?:→|⇒|->|=>)[\\s*_]*(?:[0-9０-９]|令和)")
    /// 文件里的这一行是不是要去做的事：说得出做什么、写着期限或待办，或者整行就是“日期 + 事情”。named：title 出自这一行，不是文件名
    public static func isTodo(_ title: String, line: String, date: NSRange, named: Bool = true) -> Bool {
        if has(fact, title) && !has(act, strip(fact, title)) && !has(ceremony, title) { return false }
        let s = line as NSString, at = min(max(0, date.location), s.length)
        var rest = s.substring(from: at) as NSString
        while let m = [dateish, weekday, gap].lazy.compactMap({ $0.firstMatch(in: rest as String, options: .anchored, range: NSRange(location: 0, length: rest.length)) }).first(where: { $0.range.length > 0 }) { rest = rest.substring(from: NSMaxRange(m.range)) as NSString }
        if has(replaced, rest as String) { return false }
        let lead = named && clean(s.substring(to: at)).trimmingCharacters(in: edges).isEmpty
        return has(act, title) || has(owed, line) || has(before, (rest as String).trimmingCharacters(in: edges)) || has(dueWord, s.substring(to: at)) || lead && title.count <= 20
    }
    /// 只说了要交，没说交什么
    private static let bareDue = re("^(?:提出|提交|申込|申请)?(?:期限|締切日?|截止(?:日期|时间)?|日)$")
    static func isBareDue(_ s: String) -> Bool { has(bareDue, s) }
    private static let clause = re("[，,、；;。！？!?（）()「」『』【】\\[\\]→⇒|｜\\t\\n]+"), weekday = re("^[ 　]*(?:[月火水木金土日]曜日?|(?:周|星期)[一二三四五六日天])")
    /// 日期前面单独写着的年份，或者一段时间的开头：“提出日 令和 9 年”3 月 8 日，“示例大学 2024.10–”2027.09.30
    private static let year = re("(?:20[0-9]{2}|令和\\s*[0-9０-９]+)(?:\\s*[年./\\-]\\s*(?:[0-9]{1,2}\\s*[月./\\-]?\\s*(?:[0-9]{1,2}\\s*日?)?)?)?\\s*[-–—~〜～至到]?\\s*$")
    /// 文件名当标题时，去掉扩展名、开头的编号和结尾的日期
    public static func fileName(_ s: String) -> String {
        let n = (s as NSString).deletingPathExtension, t = strip(re("^[0-9]{1,2}[ _.、\\-]+(?=[^0-9]|20[0-9]{2}[^0-9])|[ _\\-]+20[0-9]{6}$"), n)
        return t.count >= 2 ? t : n
    }
    /// 只取日期旁边那半句，去掉日期：“毕业与入职：预计2027年3月23日毕业”→“预计毕业”。说不出是什么事时返回 nil
    public static func phrase(line: String, date: NSRange) -> String? {
        let s = line as NSString
        guard date.location >= 0, date.location < s.length else { return nil }
        let at = s.rangeOfComposedCharacterSequence(at: date.location).location
        let t = clean(s.substring(to: at) + mark + s.substring(from: at))
        guard let part = strip(clause, t, "\n").components(separatedBy: "\n").first(where: { $0.contains(mark) }), let r = part.range(of: mark) else { return nil }
        var left = String(part[..<r.lowerBound]), right = String(part[r.upperBound...])
        guard let d = dateish.firstMatch(in: right, options: .anchored, range: NSRange(location: 0, length: (right as NSString).length)) else { return nil }
        right = strip(weekday, (right as NSString).substring(from: NSMaxRange(d.range)))
        if has(before, right.trimmingCharacters(in: edges)) { return nil } // “1月5日前”是期限，日期不能去
        // “到岗：最早……入职”：冒号后面自己说得清，就不要前面的
        left = strip(re("[0-9]{1,2}[:：][0-9]{2}"), left, " ")
        if let c = left.lastIndex(where: { $0 == "：" || $0 == ":" }), has(act, String(left[left.index(after: c)...]) + right) { left = String(left[left.index(after: c)...]) }
        left = dropDate(strip(year, left).trimmingCharacters(in: edges)); right = strip(dateish, right, " ").trimmingCharacters(in: edges)
        let latin = left.last.map { $0.isASCII } ?? false || right.first.map { $0.isASCII } ?? false
        let out = left + (left.isEmpty || right.isEmpty || !latin ? "" : " ") + right
        return (2...18).contains(out.count) && has(act, out) && !has(dangling, out) && !has(bareDue, out) ? out : nil
    }

    private static let gap = re("[ 　]*(?:[-–—~〜～至到][ 　]*)?(?=[0-9０-９]{1,2} ?(?:[:：][0-9]{2}|[時时点點]))")
    /// 日期夹在中间时，去掉它和后面的星期、时间：“第3回 1月14日（木）16:00–17:30 講演”→“第3回 講演”。两边要有空格或标点隔开
    private static func dropMiddle(_ a: String, _ b: String) -> String? {
        guard let c = a.unicodeScalars.last, edges.contains(c) else { return nil }
        var t = b as NSString, moved = true
        while moved {
            moved = false
            for r in [dateish, weekday, gap] { if let m = r.firstMatch(in: t as String, options: .anchored, range: NSRange(location: 0, length: t.length)), m.range.length > 0 { t = t.substring(from: NSMaxRange(m.range)) as NSString; moved = true } }
        }
        guard t.length < (b as NSString).length, let f = (t as String).unicodeScalars.first, edges.contains(f) || "）)】]".unicodeScalars.contains(f) else { return nil }
        let left = strip(year, a).trimmingCharacters(in: edges), right = (t as String).trimmingCharacters(in: edges.union(CharacterSet(charactersIn: "）)】]")))
        return meaningful(left) && !strip(nonWord, right).isEmpty && !has(on, left) && !has(dangling, left) && !has(before, right) ? left + " " + right : nil
    }

    /// 从文件里的一行得到适合当日程标题的文字。line 是整行，date 是日期在这一行里的位置（UTF-16）。得不到像样的标题时返回 nil（调用方会改用文件名）
    public static func title(line: String, date: NSRange, limit: Int = 40) -> String? {
        let s = line as NSString
        guard date.location >= 0, date.location < s.length else { return nil }
        let at = s.rangeOfComposedCharacterSequence(at: date.location).location
        var t = s.substring(to: at) + mark + s.substring(from: at)
        var name: String?
        let cells = t.split(whereSeparator: { $0 == "|" || $0 == "｜" || $0 == "\t" }).map { clean(String($0)).trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        if let i = cells.firstIndex(where: { $0.contains(mark) }) {
            t = cells[i]
            name = cells.enumerated().first { j, c in j != i && c.count <= 16 && !has(filler, c) && meaningful(c) }?.element
        } else { t = clean(t) }
        let pieces = strip(sentence, t, "\n").components(separatedBy: "\n")
        guard let piece = pieces.first(where: { $0.contains(mark) }) else { return nil }
        let lead = piece.trimmingCharacters(in: edges).hasPrefix(mark)
        var out = piece.replacingOccurrences(of: mark, with: "").trimmingCharacters(in: edges)
        if lead { out = dropDate(out) }
        else if let r = piece.range(of: mark), case let (a, b) = (String(piece[..<r.lowerBound]), String(piece[r.upperBound...])), let t = dropTail(a, b) ?? dropMiddle(a, b) { out = t }
        if let name, !out.contains(name), !out.isEmpty { out = meaningful(out) ? name + "：" + out : name }
        guard meaningful(out) else { return nil }
        return String(out.prefix(max(0, limit))).trimmingCharacters(in: edges)
    }

    // MARK: 同一件事

    private static let ordinal = re("第\\s*([0-9一二三四五六七八九十]+)\\s*[回次讲講场場節节]")
    private static func key(_ s: String) -> String {
        let h = s.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? s
        return strip(nonWord, strip(labels, strip(dateish, h.lowercased(), " "), " "))
    }
    private static func number(_ s: String) -> String? {
        let h = s.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? s
        return ordinal.firstMatch(in: h, range: NSRange(location: 0, length: (h as NSString).length)).map { (h as NSString).substring(with: $0.range(at: 1)) }
    }
    /// “第３回 講演”→“第3回”
    static func round(_ s: String) -> String? {
        let h = (s.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? s) as NSString
        return ordinal.firstMatch(in: h as String, range: NSRange(location: 0, length: h.length)).map { h.substring(with: $0.range).filter { !$0.isWhitespace } }
    }
    private static func grams(_ s: String) -> Set<String> {
        let c = Array(s)
        return c.count < 2 ? [s] : Set((0..<c.count - 1).map { String(c[$0...$0 + 1]) })
    }

    /// 把新找到的并进列表，返回新增了几条。同一件事只留一条：来源和时间都一样，或者在同一天而且说法相近。
    /// read 是这次读过的来源：它们以前的结果里还没处理的，以这次的为准；已经加入、忽略和来自日历邀请的不动
    public static func merge(_ found: [Candidate], read: Set<String> = [], into list: inout [Candidate]) -> Int {
        let every = list + found
        // 文件改过以后来源的编号也变了，所以文件看路径
        let paths = Set(read.filter { $0.hasPrefix("file|") }.map { $0.split(separator: "|").dropFirst().dropLast(2).joined(separator: "|") })
        list.removeAll { $0.status == .pending && $0.lowConfidence && (read.contains($0.sourceKey) || $0.kind == .file && paths.contains($0.sourceLink)) }
        var added = 0
        for c in found {
            // 同一件事，另一封说定了的：换成说定的那条
            if c.sure == true, let i = list.firstIndex(where: { $0.status == .pending && $0.sure != true && $0.kind == c.kind && $0.isSame(as: c) }) { var n = c; n.id = list[i].id; list[i] = n; continue }
            if list.contains(where: { $0.isSame(as: c) }) { continue }
            // 两条都写了时间但时间不同，就不是同一件事
            let same = !c.lowConfidence ? nil : list.firstIndex { o in
                o.lowConfidence && !(c.inTable && o.sourceLink == c.sourceLink) && Calendar.current.isDate(o.start, inSameDayAs: c.start) && (o.allDay || c.allDay || abs(o.start.timeIntervalSince(c.start)) < 60) && (sameThing(o.title, c.title) || vague(o, c))
            }
            guard let i = same else {
                var c = c
                if c.sure == true, refused(c, list) { c.sure = false; c.hint = "你忽略过这封邮件里的另一条" }
                list.append(c); added += 1; continue
            }
            // 几份笔记提到同一天：留下说得清是什么事的
            if list[i].status == .pending && list[i].kind == .file && c.kind == .file && list[i].allDay == c.allDay && telling(c.title) && !telling(list[i].title) { var n = c; n.id = list[i].id; list[i] = n; continue }
            // 一条写了时间、一条没写：留下有时间的
            if list[i].status == .pending && list[i].allDay && !c.allDay { var n = c; n.id = list[i].id; list[i] = n }
        }
        // 同一时刻已经有一条说得清的，说不清的那条就不用留了
        let clear = list.filter { $0.kind == .file && telling($0.title) }
        let extra = Set(list.filter { w in
            guard w.status == .pending && w.lowConfidence && w.kind == .file && w.sure != true else { return false }
            // 论文封面上的“提出日”：那天已经有要交的了
            if w.allDay && w.title == "截止：" + fileName(w.sourceTitle) { return list.contains { $0.id != w.id && $0.title.hasPrefix("截止：") && Calendar.current.isDate($0.start, inSameDayAs: w.start) } }
            return !telling(w.title) && clear.contains { vague($0, w) && abs($0.start.timeIntervalSince(w.start)) < 60 }
        }.map(\.id))
        list.removeAll { extra.contains($0.id) }
        return max(0, added - extra.count - settle(&list, every))
    }

    /// 邮件不会变，又读出一条新的，只可能是规则改了重新读。同一封里差不多的事你已经不要了，就先问，不自动加
    private static func refused(_ c: Candidate, _ list: [Candidate]) -> Bool {
        c.kind == .mail && list.contains { o in
            guard o.status == .dismissed, o.kind == .mail, o.sourceKey == c.sourceKey else { return false }
            let t = EventKind.parts(c.title).tag
            return t != nil && t == EventKind.parts(o.title).tag || sameThing(o.title, c.title)
        }
    }

    /// 入职的日期会改来改去，以最新的一封信为准。返回去掉了几条
    private static func settle(_ list: inout [Candidate], _ every: [Candidate]) -> Int {
        let all = list.filter { $0.title.hasPrefix("入职") && $0.mail != nil }, n = list.count
        for t in Set(all.map(\.title)) {
            guard let last = all.filter({ $0.title == t }).max(by: { $0.mail!.date < $1.mail!.date }) else { continue }
            list.removeAll { $0.title == t && $0.status == .pending && $0.id != last.id && $0.mail != nil }
            // 日子定下来了，早先那些信里还在商量的别的日子也不用再问
            if last.sure == true {
                let older = Set(every.filter { $0.title == t && $0.mail.map { $0.date < last.mail!.date } == true }.map(\.sourceKey))
                list.removeAll { $0.status == .pending && $0.sure != true && $0.hint == Composer.undecided && older.contains($0.sourceKey) }
            }
            // 已经加进日历的是另一天：不能悄悄再加一条
            if let i = list.firstIndex(where: { $0.id == last.id && $0.status == .pending }), list.contains(where: { $0.title == t && $0.status == .accepted }) { list[i].sure = false; list[i].hint = "和日历里已经有的入职日期不一样" }
        }
        return n - list.count
    }

    /// 新名字只是少了“の提出”这几个字，不算读得更准，日历里的不用改名
    public static func clipped(_ new: String, _ old: String) -> Bool { old.hasPrefix(new) && ["の提出", "提出", "の提交", "提交", "の報告"].contains(String(old.dropFirst(new.count))) }
    static func telling(_ t: String) -> Bool { (t.count <= 18 || t.hasPrefix("截止：")) && has(act, t) && !has(bareDue, t) }
    /// 都是文件里提到的同一天（写了时间的是同一时刻），而且至少有一条说不清是什么事
    private static func vague(_ a: Candidate, _ b: Candidate) -> Bool { a.kind == .file && b.kind == .file && a.allDay == b.allDay && !(telling(a.title) && telling(b.title)) }

    /// 日历里的一条日程，只留比较要用的
    public struct Existing { public var id: String, title: String, notes: String, start: Date, end: Date, allDay: Bool
        /// 只读的：是哪个日历里的
        public var calendar: String
        public init(id: String, title: String, notes: String, start: Date, end: Date, allDay: Bool, calendar: String = "") { self.id = id; self.title = title; self.notes = notes; self.start = start; self.end = end; self.allDay = allDay; self.calendar = calendar } }
    /// none：日历里没有；same：已经有了；moved：同一个航班或车次，但时间不一样；busy：同一时刻有别的安排，说不准是不是同一件
    public enum Match: Equatable { case none, same(String), moved(String), busy(String) }

    private static let handed = re("提出|提交|交|截止|期限|締切|deadline|\\bdue\\b|submi")
    private static let tripWord = re("飞机|航班|机票|飞往|飞去|回国|フライト|搭乗|[0-9]便|便名|flight|fly|→|✈|高铁|火车|新干线|新幹線|电车|train|大巴|バス|\\bbus\\b")
    private static let service = try! NSRegularExpression(pattern: "(?<![A-Za-z0-9])(?:(?:[A-Z]{2}|[A-Z][0-9]|[0-9][A-Z]) ?[0-9]{2,4}|[GDCZTK][0-9]{1,4})(?![0-9])")
    public static func match(_ c: Candidate, in events: [Existing]) -> Match {
        let trip = ["坐飞机", "坐高铁", "坐火车", "坐新干线", "坐电车", "坐大巴"].contains { c.title.hasPrefix($0) }
        // 备注的第一个词是航班号或车次
        let number = trip ? c.notes.split(separator: " ").first.map(String.init).flatMap { $0.count >= 3 && $0.contains(where: \.isNumber) ? $0 : nil } : nil
        var other: String?
        // 同一天的公共假期、节气和你在那天的安排不是一件事：“春分の日”和“春分”，“元旦”和“元旦回家”
        let day = c.allDay ? Holiday.of(c.title, readOnly: false) : nil, land = day == nil ? nil : Holiday.stated(c.title)
        /// 新的写明了是日本的假期，中国那天同名的就不是它
        func abroad(_ e: Existing, _ h: Holiday) -> Bool { let p = Holiday.of(e.title, readOnly: true, calendar: e.calendar)?.place ?? h.place; return land != nil && land != .other && p != .other && land != p }
        for e in events where e.allDay == c.allDay && abs(e.start.timeIntervalSince(c.start)) < 60 {
            if c.allDay {
                let there = Holiday.of(e.title, readOnly: true)
                if day != nil || there != nil { if let day, let there, day.work == there.work, sameThing(day.name, there.name), !abroad(e, there) { return .same(e.id) }; continue }
            }
            if !e.title.isEmpty && (e.title.localizedCaseInsensitiveContains(c.title) || c.title.localizedCaseInsensitiveContains(e.title) || sameThing(e.title, c.title)) { return .same(e.id) }
            if let n = number, (e.title + e.notes).replacingOccurrences(of: " ", with: "").localizedCaseInsensitiveContains(n) { return .same(e.id) }
            if trip && has(tripWord, e.title) { return .same(e.id) }
            // 截止时间和别的安排撞在一起很平常，除非那条说的也是交东西
            if !c.allDay && (!c.title.hasPrefix("截止：") || has(handed, e.title)) { other = e.id }
        }
        if let n = number, let e = events.first(where: { !$0.allDay && abs($0.start.timeIntervalSince(c.start)) < 43200 && ($0.title + $0.notes).replacingOccurrences(of: " ", with: "").localizedCaseInsensitiveContains(n) }) { return .moved(e.id) }
        // 你自己记过的同一趟，例如“飞机回国”，时间只写了大概
        if trip && other == nil { other = events.first { !$0.allDay && abs($0.start.timeIntervalSince(c.start)) < 21600 && has(tripWord, $0.title) && !has(service, $0.title + " " + $0.notes) }?.id }
        return other.map { .busy($0) } ?? .none
    }

    /// 两条结果是不是同一件事。调用前已经确认它们在同一天
    public static func sameThing(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        if let x = number(a), let y = number(b), x != y { return false } // 第3回和第4回不是一件事
        let x = key(a), y = key(b)
        if x.isEmpty || y.isEmpty { return false }
        if x == y { return true }
        let (short, long) = x.count <= y.count ? (x, y) : (y, x)
        if short.count < 2 { return false }
        if long.contains(short) { return true }
        let g = grams(x), h = grams(y), n = Double(g.intersection(h).count)
        // 整体相似，或者短的那条大部分出现在长的里面
        return 2 * n / Double(g.count + h.count) >= 0.45 || (min(g.count, h.count) >= 4 && n / Double(min(g.count, h.count)) >= 0.6)
    }
}
