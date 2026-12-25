import dnssd
import Foundation

/// 查一个域名的收信服务器，用来认出学校或公司的邮箱是哪家提供的。只查域名，不会带上完整地址。
public enum MX {
    private final class Query: @unchecked Sendable { var hosts: [String] = []; var ref: DNSServiceRef?; var done: (([String]) -> Void)? }

    public static func lookup(_ domain: String, timeout: Double = 4) async -> [String] {
        let q = DispatchQueue(label: "mx"), box = Query()
        return await withCheckedContinuation { k in
            q.async {
                func finish(_ b: Query) { b.done?(b.hosts); b.done = nil; if let r = b.ref { DNSServiceRefDeallocate(r); b.ref = nil } }
                box.done = { k.resume(returning: $0) }
                let reply: DNSServiceQueryRecordReply = { _, flags, _, err, _, _, _, len, data, _, ctx in
                    let b = Unmanaged<Query>.fromOpaque(ctx!).takeUnretainedValue()
                    if err == kDNSServiceErr_NoError, let data, let h = MX.host([UInt8](UnsafeRawBufferPointer(start: data, count: Int(len)))) { b.hosts.append(h) }
                    if flags & kDNSServiceFlagsMoreComing == 0 { b.done?(b.hosts); b.done = nil }
                }
                let e = DNSServiceQueryRecord(&box.ref, kDNSServiceFlagsReturnIntermediates | kDNSServiceFlagsTimeout, 0, domain, UInt16(kDNSServiceType_MX), UInt16(kDNSServiceClass_IN),
                                              reply, Unmanaged.passUnretained(box).toOpaque())
                guard e == kDNSServiceErr_NoError, let r = box.ref else { finish(box); return }
                DNSServiceSetDispatchQueue(r, q)
                // box 要活到查询结束；超时后也在这里收尾
                q.asyncAfter(deadline: .now() + timeout) { finish(box) }
            }
        }
    }

    /// 记录内容：2 字节优先级，然后是一段一段的域名，每段前面是长度
    public static func host(_ d: [UInt8]) -> String? {
        var parts: [String] = [], i = 2
        while i < d.count, d[i] > 0 {
            let n = Int(d[i]); guard n < 64, i + n < d.count else { return nil }
            parts.append(String(decoding: d[(i + 1)...(i + n)], as: UTF8.self)); i += n + 1
        }
        return parts.isEmpty ? nil : parts.joined(separator: ".").lowercased()
    }
}

extension MailAccount.Provider {
    /// 按地址认出是哪家的邮箱；学校或公司的域名认不出来，返回 nil
    public static func of(_ email: String) -> Self? {
        switch email.split(separator: "@").last?.lowercased() ?? "" {
        case "gmail.com", "googlemail.com": .gmail
        case "qq.com", "vip.qq.com", "foxmail.com": .qq
        case "163.com": .netease163
        case "126.com": .netease126
        case "outlook.com", "outlook.jp", "outlook.cn", "hotmail.com", "hotmail.co.jp", "live.com", "live.jp", "live.cn", "msn.com": .outlook
        default: nil
        }
    }

    /// 按收信服务器认出学校或公司的邮箱由谁提供
    public static func hosted(by mx: [String]) -> (provider: Self, host: String, name: String)? {
        for h in mx {
            if h.hasSuffix(".google.com") || h.hasSuffix(".googlemail.com") { return (.gmail, Self.gmail.host, "Google") }
            if h.hasSuffix(".outlook.com") || h.hasSuffix(".outlook.cn") { return (.outlook, "", "Microsoft 365") }
            if h.hasSuffix(".qq.com") { return (.custom, "imap.exmail.qq.com", L("腾讯企业邮箱")) }
            if h.hasSuffix(".netease.com") { return (.custom, "imap.qiye.163.com", L("网易企业邮箱")) }
        }
        return nil
    }
}

extension ScanConfig {
    /// 加入一个邮箱。同一个地址再次连接时沿用原来的编号，读过的邮件不会重读。返回实际保存的账号
    public mutating func connect(_ a: MailAccount) -> MailAccount {
        var a = a
        if let i = accounts.firstIndex(where: { $0.email.lowercased() == a.email.lowercased() }) { a.id = accounts[i].id; accounts[i] = a } else { accounts.append(a) }
        forwards?.removeAll { $0.id == a.email.lowercased() } // 能直接读了，就不用再看转发
        return a
    }
    /// 记下设好了自动转发的邮箱。同一个地址只留最新的一条
    public mutating func addForward(_ email: String, to: String) {
        let f = Forward(email: email, to: to)
        forwards = (forwards ?? []).filter { $0.id != f.id } + [f]
    }
}
