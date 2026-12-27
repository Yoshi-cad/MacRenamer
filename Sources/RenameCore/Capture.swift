import Foundation
import ImageIO

/// 写真の撮影日時。
public enum Capture: Equatable, Sendable {
    case notLoaded
    case none            // 記録がない(写真ではない場合も含む)
    case notDownloaded   // クラウド上にだけある。読むとダウンロードが始まるため読まない
    case date(Date)      // カメラの時計の時刻を UTC とみなした値。表示も UTC で行う

    public var date: Date? { if case .date(let d) = self { return d } else { return nil } }
}

public enum CaptureReader {
    public static func read(_ url: URL) -> Capture {
        var st = stat()
        guard lstat(url.path, &st) == 0, st.st_mode & S_IFMT == S_IFREG else { return .none }
        if st.st_flags & UInt32(SF_DATALESS) != 0 { return .notDownloaded }
        guard let src = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let props = CGImageSourceCopyPropertiesAtIndex(src, CGImageSourceGetPrimaryImageIndex(src), nil) as? [CFString: Any],
              let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] else { return .none }
        for (key, sub) in [(kCGImagePropertyExifDateTimeOriginal, kCGImagePropertyExifSubsecTimeOriginal),
                           (kCGImagePropertyExifDateTimeDigitized, kCGImagePropertyExifSubsecTimeDigitized)] {
            if let s = exif[key] as? String, let d = parse(s, subsec: exif[sub] as? String) { return .date(d) }
        }
        return .none
    }

    /// "2026:12:27 10:30:00" を読む。連写の順番が分かるよう、秒未満の値も加える。
    static func parse(_ s: String, subsec: String?) -> Date? {
        let n = s.split(whereSeparator: { !$0.isASCII || !$0.isNumber }).compactMap { Int($0) }
        guard n.count >= 6, n[0] > 0, (1...12).contains(n[1]), (1...31).contains(n[2]) else { return nil }
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        guard let d = cal.date(from: DateComponents(year: n[0], month: n[1], day: n[2], hour: n[3], minute: n[4], second: n[5])) else { return nil }
        let digits = (subsec ?? "").trimmingCharacters(in: .whitespaces)
        let fraction = !digits.isEmpty && digits.allSatisfy { $0.isASCII && $0.isNumber } ? Double("0." + digits) ?? 0 : 0
        return d.addingTimeInterval(fraction)
    }

    /// まとめて読む。cache にあり、サイズと更新日時が同じものは読み直さない。
    public static func fill(_ items: [FileItem], cache: [String: FileItem]) -> [FileItem] {
        var out = items
        let todo = items.indices.filter { i in
            if let c = cache[items[i].id], c.capture != .notLoaded, c.capture != .notDownloaded,
               c.modified == items[i].modified, c.size == items[i].size { out[i].capture = c.capture; return false }
            return true
        }
        var found = [Capture](repeating: .none, count: todo.count)
        found.withUnsafeMutableBufferPointer { b in
            nonisolated(unsafe) let b = b
            DispatchQueue.concurrentPerform(iterations: todo.count) { k in
                autoreleasepool { b[k] = read(items[todo[k]].url) }
            }
        }
        for (k, i) in todo.enumerated() { out[i].capture = found[k] }
        return out
    }
}
