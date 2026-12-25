import AppKit
import PDFKit

public enum FileSource {
    static let types: Set<String> = ["pdf", "docx", "doc", "rtf", "xlsx", "txt", "md", "ics"]
    static let skipDirs: Set<String> = ["node_modules", "venv", "site-packages", "__pycache__", "build", "dist", "Pods", "vendor", "target"]

    /// 只列出最近改动过的文档；跳过隐藏目录、程序包和代码依赖。
    public static func list(_ folders: [String], since: Date) -> (files: [(url: URL, modified: Date, size: Int)], unreadable: [String]) {
        var out: [(URL, Date, Int)] = [], bad: [String] = [], seen = Set<String>()
        let keys: [URLResourceKey] = [.isRegularFileKey, .isDirectoryKey, .contentModificationDateKey, .fileSizeKey]
        for f in folders {
            let root = URL(fileURLWithPath: f)
            guard (try? FileManager.default.contentsOfDirectory(atPath: f)) != nil,
                  let en = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { bad.append(f); continue }
            for case let u as URL in en {
                guard let v = try? u.resourceValues(forKeys: Set(keys)) else { continue }
                if v.isDirectory == true { if skipDirs.contains(u.lastPathComponent) { en.skipDescendants() }; continue }
                guard v.isRegularFile == true, types.contains(u.pathExtension.lowercased()), !u.lastPathComponent.hasPrefix("~$"),
                      let m = v.contentModificationDate, m >= since, let size = v.fileSize, size > 0, size < 30_000_000 else { continue }
                // 内容只在云端、没下载到本机的文件（iCloud 等）跳过，不去触发下载
                var st = stat()
                if lstat(u.path, &st) == 0, st.st_flags & UInt32(SF_DATALESS) != 0 { continue }
                if seen.insert(u.path).inserted { out.append((u, m, size)) }
            }
        }
        return (out.sorted { $0.1 > $1.1 }, bad)
    }

    public static func load(_ u: URL, modified: Date, key: String) -> SourceDoc? {
        var text = "", ics: [ICSEvent] = []
        switch u.pathExtension.lowercased() {
        case "pdf":
            guard let d = PDFDocument(url: u) else { return nil }
            for i in 0..<min(d.pageCount, 40) { text += (d.page(at: i)?.string ?? "") + "\n" }
        case "docx", "doc", "rtf":
            // 系统自带的解析器，不会启动 Word
            let t: NSAttributedString.DocumentType = ["docx": .officeOpenXML, "doc": .docFormat, "rtf": .rtf][u.pathExtension.lowercased()]!
            guard let d = try? Data(contentsOf: u), let a = try? NSAttributedString(data: d, options: [.documentType: t], documentAttributes: nil) else { return nil }
            text = a.string
        case "xlsx":
            guard !Sheets.isCopy(u.lastPathComponent), let t = Sheets.text(u) else { return nil }
            text = t
        default:
            guard let d = try? Data(contentsOf: u), d.count < 2_000_000 else { return nil }
            text = String(data: d, encoding: .utf8) ?? MIME.string(d, "gb18030")
            if u.pathExtension.lowercased() == "ics" { ics = ICS.parse(text); text = "" }
        }
        return SourceDoc(key: key, kind: .file, title: u.lastPathComponent, date: modified, text: text, link: u.path, ics: ics)
    }
}
