import Foundation

/// 编辑器（VS Code 和同一家族的）现在开着的一个窗口
public struct EditorWindow: Equatable, Hashable {
    /// 窗口里开的是哪个文件夹，或哪个工作区文件。再打开同一个，编辑器会切到这个窗口，不会新开
    public var target: URL
    public var folders: [String]
    /// 工作区文件的名字。开的是文件夹、或者工作区还没有存成文件时，用第一个文件夹的名字
    public var name: String
    public init(target: URL, folders: [String], name: String) { self.target = target; self.folders = folders; self.name = name }
}

/// 编辑器会记下自己开着哪些窗口、每个窗口里是哪些文件夹。只读这些名字，不读文件的内容
public enum Editors {
    static var support = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
    private static func store(named n: String) -> URL? {
        let f = support.appendingPathComponent(n + "/User/globalStorage/storage.json")
        return FileManager.default.fileExists(atPath: f.path) ? f : nil
    }
    /// app 是编辑器的位置。它自己的说明里写着资料放在哪个文件夹
    public static func store(_ app: URL) -> URL? {
        guard let d = try? Data(contentsOf: app.appendingPathComponent("Contents/Resources/app/product.json")), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return nil }
        return (o["nameShort"] as? String).flatMap(store(named:))
    }
    private static let lock = NSLock()
    private static var kept: [URL: (at: Date, list: [EditorWindow])] = [:]
    /// 这台电脑上各个编辑器开着的窗口。文件没有变，就用上次读到的
    public static func all() -> [EditorWindow] {
        ["Code", "Cursor", "Windsurf", "VSCodium", "Code - Insiders", "Antigravity", "Trae", "Kiro"].compactMap(store(named:)).flatMap { f -> [EditorWindow] in
            lock.lock(); defer { lock.unlock() }
            let at = (try? FileManager.default.attributesOfItem(atPath: f.path))?[.modificationDate] as? Date ?? .distantPast
            if let k = kept[f], k.at == at { return k.list }
            let l = windows(f); kept[f] = (at, l); return l
        }
    }

    public static func windows(_ store: URL) -> [EditorWindow] {
        guard let d = try? Data(contentsOf: store), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let s = o["windowsState"] as? [String: Any] else { return [] }
        // 刚用过的那个窗口在两处都有
        let all = [s["lastActiveWindow"] as? [String: Any]].compactMap { $0 } + (s["openedWindows"] as? [[String: Any]] ?? [])
        var out: [EditorWindow] = []
        for w in all { if let x = window(w), !out.contains(where: { $0.target == x.target }) { out.append(x) } }
        return out
    }
    private static func window(_ w: [String: Any]) -> EditorWindow? {
        if let f = (w["folder"] ?? w["folderUri"]) as? String { return local(f).map { EditorWindow(target: $0, folders: [$0.path], name: $0.lastPathComponent) } }
        guard let i = w["workspaceIdentifier"] as? [String: Any], let f = (i["configURIPath"] as? String).flatMap(local), let l = folders(f), !l.isEmpty else { return nil }
        // 没有存成文件的工作区，名字都叫 workspace.json
        return EditorWindow(target: f, folders: l, name: f.pathExtension == "code-workspace" ? f.deletingPathExtension().lastPathComponent : (l[0] as NSString).lastPathComponent)
    }
    /// 工作区文件里列的文件夹。这种文件里可以写注释、多写逗号
    static func folders(_ f: URL) -> [String]? {
        guard let d = try? Data(contentsOf: f), let o = try? JSONSerialization.jsonObject(with: d, options: .json5Allowed) as? [String: Any], let l = o["folders"] as? [[String: Any]] else { return nil }
        return l.compactMap { x in
            if let p = x["path"] as? String { return URL(fileURLWithPath: p, relativeTo: f.deletingLastPathComponent()).standardizedFileURL.path }
            return (x["uri"] as? String).flatMap(local)?.path
        }
    }
    /// 远程的不算
    private static func local(_ s: String) -> URL? { URL(string: s).flatMap { $0.isFileURL ? URL(fileURLWithPath: $0.path).standardizedFileURL : nil } }

    /// 这个文件夹在哪个窗口里：最好是排在第一个的，其次是窗口里有的，再其次是在窗口的某个文件夹里面
    public static func find(_ folder: String, _ all: [EditorWindow]) -> EditorWindow? {
        func plain(_ p: String) -> String { URL(fileURLWithPath: p).standardizedFileURL.path.precomposedStringWithCanonicalMapping.lowercased() }
        let x = plain(folder), l = all.map { ($0, $0.folders.map(plain)) }
        if let w = l.first(where: { $0.1.first == x }) ?? l.first(where: { $0.1.contains(x) }) { return w.0 }
        func depth(_ f: [String]) -> Int { f.filter { x.hasPrefix($0 + "/") }.map(\.count).max() ?? 0 }
        return l.max { depth($0.1) < depth($1.1) }.flatMap { depth($0.1) > 0 ? $0.0 : nil }
    }
}
