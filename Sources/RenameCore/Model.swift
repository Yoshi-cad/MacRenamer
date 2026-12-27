import Foundation

/// 名前を変更する対象(ファイル、またはフォルダー自体)。
public struct FileItem: Identifiable, Equatable, Sendable {
    public var url: URL
    public var isFolder: Bool
    public var created: Date
    public var modified: Date
    public var size: Int64
    public var capture: Capture = .notLoaded

    public init(url: URL, isFolder: Bool = false, created: Date = .distantPast, modified: Date = .distantPast, size: Int64 = 0) {
        self.url = url; self.isFolder = isFolder; self.created = created; self.modified = modified; self.size = size
    }

    public var id: String { url.path }
    public var name: String { url.lastPathComponent }
    public var directory: String { url.deletingLastPathComponent().path }

    /// 拡張子(「.」を含む)。フォルダーには拡張子がないものとして扱う。
    public var ext: String {
        if isFolder { return "" }
        let e = (name as NSString).pathExtension
        if e.isEmpty { return "" }
        let stem = (name as NSString).deletingPathExtension
        if (stem as NSString).pathExtension.lowercased() == "tar" { return String(stem.suffix(4)) + "." + e }
        return "." + e
    }
    public var stem: String { String(name.dropLast(ext.count)) }
}

public enum SortKey: String, CaseIterable, Sendable {
    case name, captured, modified, created, size, kind, manual
}

public enum FolderMode: String, CaseIterable, Sendable {
    case files      // フォルダー直下のファイル
    case recursive  // サブフォルダーの中のファイルも
    case itself     // フォルダー自体の名前
}

public struct RenameRule: Equatable, Sendable {
    public enum Base: Sendable { case keep, replace }
    public enum Position: Sendable { case head, tail }

    public var base: Base = .keep
    public var newBase = ""
    public var find = ""
    public var replacement = ""
    public var prefix = ""
    public var suffix = ""
    public var numbering = false
    public var position: Position = .tail
    public var start = 1
    public var digits = 3
    public var separator = "_"
    public var restartPerFolder = false

    public init() {}

    /// 実際の桁数。件数が多くて足りないときは自動で広げ、名前順が崩れないようにする。
    public func effectiveDigits(count: Int) -> Int {
        max(digits, String(start + max(count, 1) - 1).count)
    }

    public func newName(for item: FileItem, offset: Int, digits: Int) -> String {
        var body: String
        switch base {
        case .keep:
            body = find.isEmpty ? item.stem : item.stem.replacingOccurrences(of: find, with: replacement)
        case .replace:
            body = newBase
        }
        guard numbering else { return prefix + body + suffix + item.ext }
        let n = String(start + offset)
        let number = String(repeating: "0", count: max(0, digits - n.count)) + n
        switch position {
        case .head:
            body += suffix
            return prefix + number + (body.isEmpty ? "" : separator) + body + item.ext
        case .tail:
            body = prefix + body + suffix
            return body + (body.isEmpty ? "" : separator) + number + item.ext
        }
    }
}

public func sortItems(_ items: [FileItem], by key: SortKey, ascending: Bool, groupByFolder: Bool = false) -> [FileItem] {
    func order(_ a: FileItem, _ b: FileItem) -> ComparisonResult {
        switch key {
        case .name: return a.name.localizedStandardCompare(b.name)
        case .modified: return a.modified.compare(b.modified)
        case .created: return a.created.compare(b.created)
        case .size: return a.size == b.size ? .orderedSame : (a.size < b.size ? .orderedAscending : .orderedDescending)
        case .kind: return a.ext.localizedStandardCompare(b.ext)
        case .captured: return (a.capture.date ?? .distantPast).compare(b.capture.date ?? .distantPast)
        case .manual: return .orderedSame
        }
    }
    return items.enumerated().sorted { x, y in
        let a = x.element, b = y.element
        if groupByFolder, a.directory != b.directory {
            let r = a.directory.localizedStandardCompare(b.directory)
            return r == .orderedSame ? a.directory < b.directory : r == .orderedAscending
        }
        if key == .manual { return x.offset < y.offset }
        // 撮影日時がないものは、昇順でも降順でも最後に置く
        if key == .captured, (a.capture.date == nil) != (b.capture.date == nil) { return a.capture.date != nil }
        let r = order(a, b)
        if r != .orderedSame { return (r == .orderedAscending) == ascending }
        // 同じ値のときは名前順、それも同じなら場所の順
        let n = a.name.localizedStandardCompare(b.name)
        if n != .orderedSame { return n == .orderedAscending }
        return a.id < b.id
    }.map(\.element)
}
