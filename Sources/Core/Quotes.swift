import Foundation

/// 回信下面引用的旧邮件。别人写的那些，收到时已经读过了，再读一遍只会把过时的时间当成新的；
/// 自己写的那封没有读过（它在“已发送”里），所以留着
public enum Quotes {
    private static func re(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: [.caseInsensitive]) }
    private static func has(_ r: NSRegularExpression, _ s: String) -> Bool { r.firstMatch(in: s, range: NSRange(location: 0, length: s.utf16.count)) != nil }
    private static let forward = re("^\\s*(?:fwd?|转发|轉寄|転送)\\s*[:：]"), reply = re("^\\s*(?:re|回复|回覆|答复|答覆|返信)(?:\\[[0-9]+\\])?\\s*[:：]")
    private static let forwarded = re("forwarded message|转发(?:的)?邮件|轉寄郵件|転送メッセージ")
    private static let from = re("^[\\s>*]*(?:from|发件人|發件人|寄件者|寄件人|差出人|送信者)[*\\s]*[:：]")
    private static let to = re("^[\\s>*]*(?:to|收件人|收件者|宛先)[*\\s]*[:：]")
    private static let field = re("^[\\s>*]*(?:sent|date|to|cc|subject|发送时间|时间|日期|收件人|抄送|主题|發送時間|收件者|主旨|副本|送信日時|日時|宛先|件名)[*\\s]*[:：]")
    private static let topic = re("^[\\s>*]*(?:subject|主题|主旨|件名)[*\\s]*[:：]")
    /// “On Mon, Dec 14, 2026 at 5:05 PM … wrote:”“在 2026年12月14日，17:05，… 写道：”“2026年12月14日(月) 17:05 … <…>:”
    private static let wrote = re("^[\\s>]*(?:on|at)\\b.{8,}\\bwrote\\s*[:：]\\s*$|^[\\s>]*(?:在|于|於)?.{0,6}20[0-9]{2}.{4,}(?:写道|寫道)\\s*[:：]\\s*$|^[\\s>]*20[0-9]{2}.{6,}(?:のメール|書きました|<[^<>\\s]+@[^<>\\s]+>)\\s*[:：]\\s*$")
    private static let divider = re("^[\\s>]*(?:[-—_=*]{3,}[^\\n]{0,40}|[*]?this message was sent from outside.*)$")

    private static func blank(_ s: String) -> Bool { s.allSatisfy { $0.isWhitespace || $0 == ">" } }
    /// start：引用从哪一行开始（包括上面的分隔线）；body：引用的正文从哪一行开始
    private struct Block { var start: Int, body: Int, header: [String], author: String }
    private static func block(_ l: [String]) -> Block? {
        for i in l.indices {
            var b: Block?
            if has(from, l[i]) {
                var last = i, n = 0
                for j in l.indices.dropFirst(i + 1).prefix(14) where !blank(l[j]) {
                    if has(field, l[j]) { n += 1; last = j } else if n >= 2 && !l[j].contains("@") { break } // 收件人很多时会占好几行
                }
                if n >= 2, l[i...last].contains(where: { $0.contains("@") || has(topic, $0) }) { b = Block(start: i, body: last + 1, header: Array(l[i...last]), author: l[i]) }
            } else {
                // 太长时会折成两三行
                for n in 1...3 where i + n <= l.count {
                    let x = l[i..<i + n].map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "> \t")) }.joined(separator: " ")
                    if has(wrote, x) { b = Block(start: i, body: i + n, header: [x], author: x); break }
                }
            }
            guard var b else { continue }
            while b.start > 0, blank(l[b.start - 1]) || has(divider, l[b.start - 1]) { b.start -= 1 }
            return b
        }
        return nil
    }

    /// 只留下这封信自己写的，以及你没有读过的那一段。mine：你的邮箱地址，小写
    public static func latest(_ text: String, subject: String, mine: [String]) -> String {
        let l = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        guard !has(forward, subject), let b = block(l), !has(forwarded, l[..<b.body].joined(separator: "\n")) else { return text }
        func me(_ s: String) -> Bool { let s = s.lowercased(); return mine.contains { !$0.isEmpty && s.contains($0) } }
        // 不是回信，收件人里也没有你：是把别处的通知原样转来的，要看的就在里面
        guard me(b.header.joined()) || has(reply, subject) else { return text }
        /// 你自己写的；或者写明了收件人，但当时还没有你
        let unread = me(b.author) || b.header.contains { has(to, $0) } && !me(b.header.joined())
        var own = Array(l[..<b.start]), old = Array(l[b.body...])
        if old.first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty })?.hasPrefix(">") == true { // 用“>”引用的，中间可能夹着回答
            if unread { old = old.map { $0.hasPrefix(">") ? String($0.dropFirst($0.hasPrefix("> ") ? 2 : 1)) : $0 }.filter { !$0.hasPrefix(">") } } else { own += old.filter { !$0.hasPrefix(">") } }
        }
        if let n = block(old) { old = Array(old[..<n.start]) }
        if unread { own += [""] + old }
        let out = own.joined(separator: "\n")
        return out.filter(\.isLetter).count >= 2 ? out : text // 上面什么都没写，就是把旧邮件转给你看
    }
}
