import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

/// 截图和照片：缩到够看清字的大小，认出里面的文字。全部在本机完成
public enum Pictures {
    public struct Line: Equatable, Sendable { public var text: String, height: Double; public init(text: String, height: Double) { self.text = text; self.height = height } }

    /// 缩小并转成 JPEG。很长的滚动截图切成几张，不然缩小以后看不清
    public static func prepare(_ data: Data, long: Int = 2200) -> [Data] {
        guard let s = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary), let p = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any],
              let w = p[kCGImagePropertyPixelWidth] as? Int, let h = p[kCGImagePropertyPixelHeight] as? Int, w > 0, h > 0 else { return [] }
        // 短的一边至少留 1100 点
        let big = max(w, h), small = min(w, h), k = min(1, max(Double(long) / Double(big), 1100 / Double(small)))
        guard let i = CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: Int(Double(big) * k)] as CFDictionary) else { return [] }
        guard i.height > long * 5 / 4 else { return [jpeg(i)].compactMap { $0 } }
        let step = long - 160 // 上下重叠一点，免得把一行字切成两半
        return stride(from: 0, to: max(1, i.height - 160), by: step).prefix(6).compactMap { y in i.cropping(to: CGRect(x: 0, y: y, width: i.width, height: min(long, i.height - y))).flatMap(jpeg) }
    }
    /// 对话里显示的小图
    public static func small(_ data: Data, _ side: Int = 240) -> Data? {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap { CGImageSourceCreateThumbnailAtIndex($0, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: side] as CFDictionary) }.flatMap(jpeg)
    }
    static func jpeg(_ i: CGImage) -> Data? {
        let d = NSMutableData(); guard let o = CGImageDestinationCreateWithData(d, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(o, i, [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
        return CGImageDestinationFinalize(o) ? d as Data : nil
    }

    /// 一张写着几个字的小图
    static func sample() -> Data? {
        guard let c = CGContext(data: nil, width: 360, height: 80, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        c.setFillColor(CGColor(gray: 1, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 360, height: 80)); c.textPosition = CGPoint(x: 20, y: 28)
        CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: "明天 10:30 example", attributes: [NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("PingFangSC-Regular" as CFString, 30, nil)])), c)
        return c.makeImage().flatMap(jpeg)
    }

    #if DEBUG
    /// 自测用
    public static func example() -> Data { sample()! }
    #endif

    /// 图里的文字，从上到下。同一行里分开的几块（表格）合成一行
    public static func lines(_ pictures: [Data]) -> [Line] {
        var out: [Line] = []
        for d in pictures {
            let r = VNRecognizeTextRequest(); r.recognitionLevel = .accurate; r.recognitionLanguages = ["zh-Hans", "ja-JP", "en-US", "zh-Hant"]; r.automaticallyDetectsLanguage = true; r.usesLanguageCorrection = true
            guard (try? VNImageRequestHandler(data: d).perform([r])) != nil else { continue }
            struct Piece { let box: CGRect, text: String }
            var rows: [[Piece]] = []
            for o in (r.results ?? []).sorted(by: { $0.boundingBox.midY > $1.boundingBox.midY }) {
                guard let t = o.topCandidates(1).first?.string else { continue }
                let p = Piece(box: o.boundingBox, text: t)
                if let l = rows.last?.last?.box, abs(l.midY - p.box.midY) < min(l.height, p.box.height) * 0.45 { rows[rows.count - 1].append(p) } else { rows.append([p]) }
            }
            for l in rows {
                let l = l.sorted { $0.box.minX < $1.box.minX }, x = Line(text: l.map(\.text).joined(separator: "  "), height: Double(l.map(\.box.height).max() ?? 0))
                if !out.suffix(12).contains(where: { $0.text == x.text }) { out.append(x) } // 两张重叠的地方只算一次
            }
        }
        return out
    }
}
