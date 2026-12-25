import Foundation

/// 界面用哪种语言。代码里直接写中文：L("还有 \(n) 个")；英文按中文原文到 English 里查，查不到就显示中文
public enum Language: String, CaseIterable, Codable, Sendable {
    case zh, en
    /// 正在用的。每个进程一启动就设好
    public static var now = Language.zh
    /// saved 是设置里选的 "zh" 或 "en"。没选过就跟着系统：系统是中文用中文，别的都用英文
    public static func pick(_ saved: String?, system: [String] = Locale.preferredLanguages) -> Language {
        saved.flatMap(Language.init(rawValue:)) ?? (system.first?.lowercased().hasPrefix("zh") == true ? .zh : .en)
    }
    private static let china = Locale(identifier: "zh_CN"), america = Locale(identifier: "en_US")
    public var locale: Locale { self == .zh ? Self.china : Self.america }
    /// 农历：自己在设置里选过就照那个；没选过，中文界面显示，英文界面不显示
    public static func lunar(_ chosen: Bool?) -> Bool { chosen ?? (now == .zh) }
}

/// 用现在的语言说这句话
public func L(_ s: Said) -> String { s.text(.now) }
/// 按中文、英文分开写的一小段，例如日期的格式
public func L(_ zh: String, en: String) -> String { Language.now == .zh ? zh : en }
/// 几句话接成一段：英文的两句之间空一格，中文直接相连
public func sentences(_ s: String...) -> String { s.filter { !$0.isEmpty }.joined(separator: L("", en: " ")) }

/// 一句话。key 是中文原文，中间变化的部分写成 %1、%2；parts 是这几处现在的内容
public struct Said: ExpressibleByStringInterpolation, Sendable {
    public let key: String, parts: [String]
    public init(_ key: String, _ parts: [String] = []) { self.key = key; self.parts = parts }
    public init(stringLiteral v: String) { key = v; parts = [] }
    public init(stringInterpolation i: Interpolation) { key = i.key; parts = i.parts }
    public struct Interpolation: StringInterpolationProtocol {
        var key = "", parts: [String] = []
        public init(literalCapacity: Int, interpolationCount: Int) { key.reserveCapacity(literalCapacity + 2 * interpolationCount) }
        public mutating func appendLiteral(_ s: String) { key += s }
        public mutating func appendInterpolation<T>(_ x: T) { parts.append(String(describing: x)); key += "%\(parts.count)" }
    }

    /// 汉字、假名和全角标点
    public static let chinese = "[\\u3000-\\u30ff\\u3400-\\u9fff\\uff00-\\uffef]"
    /// 没有英文的句子，测试用
    public private(set) static var missing: Set<String> = []
    public func text(_ l: Language) -> String {
        guard l == .en else { return Self.fill(key, parts) }
        if let t = English.all[key] { return Self.fill(t, parts, plural: true) }
        #if DEBUG
        if key.range(of: Self.chinese, options: .regularExpression) != nil { Self.missing.insert(key) }
        #endif
        return Self.fill(key, parts)
    }
    /// 把 %1、%2 换成内容。英文里 {1|message|messages} 按第 1 处的数字选单数或复数
    static func fill(_ t: String, _ parts: [String], plural: Bool = false) -> String {
        if parts.isEmpty { return t }
        var out = "", i = t.startIndex
        func digit(_ i: String.Index) -> Int? { i < t.endIndex ? t[i].wholeNumberValue.flatMap { (1...parts.count).contains($0) && t[i].isASCII ? $0 : nil } : nil }
        while i < t.endIndex {
            let c = t[i], next = t.index(after: i)
            if c == "%", let n = digit(next) { out += parts[n - 1]; i = t.index(after: next); continue }
            if plural, c == "{", let n = digit(next), let end = t[next...].firstIndex(of: "}") {
                let w = t[next..<end].split(separator: "|", omittingEmptySubsequences: false)
                if w.count == 3 { out += fill(String(w[parts[n - 1] == "1" ? 1 : 2]), parts); i = t.index(after: end); continue }
            }
            out.append(c); i = next
        }
        return out
    }
}
