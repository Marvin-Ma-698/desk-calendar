import Foundation
import Security

/// 密码、授权码和 API key 只存在系统钥匙串里。全部放进同一个条目：app 更新后系统会要求重新确认，这样只问一次。
public enum Keychain {
    public nonisolated(unsafe) static var service = "local.deskcalendar.app" // 自测时换成别的名字
    private static let lock = NSLock()
    private nonisolated(unsafe) static var cache: [String: String]?
    private nonisolated(unsafe) static var refused: Date?
    private static var item: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "secrets"]
    }

    /// 读不出来（例如用户点了“拒绝”）时抛出错误，绝不当成空的，否则下次保存会覆盖掉已有内容
    private static func load() throws -> [String: String] {
        if let cache { return cache }
        // 一次扫描会读好几次，刚被拒绝过就不要接着弹窗
        if let refused, Date().timeIntervalSince(refused) < 60 { throw AppError(L("没有读取钥匙串的权限")) }
        var q = item; q[kSecReturnData as String] = true
        var r: CFTypeRef?
        let st = SecItemCopyMatching(q as CFDictionary, &r)
        if st == errSecItemNotFound { cache = [:]; return [:] }
        guard st == errSecSuccess, let d = r as? Data, let v = try? JSONDecoder().decode([String: String].self, from: d) else {
            refused = Date(); throw AppError(L("无法读取钥匙串（错误 \(st)）"))
        }
        cache = v; return v
    }
    private static func store(_ v: [String: String]) throws {
        let d = [kSecValueData as String: try JSONEncoder().encode(v)]
        var st = SecItemUpdate(item as CFDictionary, d as CFDictionary)
        if st == errSecItemNotFound { st = SecItemAdd(item.merging(d) { $1 } as CFDictionary, nil) }
        guard st == errSecSuccess else { throw AppError(L("无法写入钥匙串（错误 \(st)）")) }
        cache = v
    }

    /// 全部内容；没有权限时抛出错误
    public static func all() throws -> [String: String] { try lock.withLock { try load() } }
    public static func get(_ name: String) -> String? { lock.withLock { try? load()[name] } }
    public static func set(_ name: String, _ value: String?) throws { try lock.withLock { var v = try load(); v[name] = value; try store(v) } }
    /// 别的进程改过钥匙串之后，重新读一次
    public static func reload() { lock.withLock { cache = nil; refused = nil } }
}
