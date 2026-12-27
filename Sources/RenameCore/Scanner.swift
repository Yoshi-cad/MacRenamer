import Foundation

public enum Scanner {
    static let keys: Set<URLResourceKey> = [.isDirectoryKey, .isPackageKey, .isSymbolicLinkKey, .creationDateKey, .contentModificationDateKey, .fileSizeKey]

    static func item(_ url: URL) -> FileItem? {
        var url = url
        url.removeAllCachedResourceValues()
        guard let v = try? url.resourceValues(forKeys: keys) else { return nil }
        let folder = v.isDirectory == true && v.isPackage != true && v.isSymbolicLink != true
        return FileItem(url: url, isFolder: folder, created: v.creationDate ?? .distantPast,
                        modified: v.contentModificationDate ?? .distantPast, size: Int64(v.fileSize ?? 0))
    }

    /// 追加されたファイル・フォルダーを、名前を変更する対象の一覧にする。隠しファイルは含めない。
    public static func expand(_ sources: [URL], mode: FolderMode) -> [FileItem] {
        var out: [FileItem] = [], seen = Set<String>()
        func add(_ i: FileItem) { if seen.insert(i.id).inserted { out.append(i) } }
        for s in sources {
            guard let i = item(URL(fileURLWithPath: s.standardizedFileURL.path)) else { continue }
            if !i.isFolder || mode == .itself {
                if i.url.path != "/" { add(i) }
                continue
            }
            var stack = [i.url]
            while let dir = stack.popLast() {
                let names = ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).sorted()
                var subs: [URL] = []
                for n in names where !n.hasPrefix(".") {
                    let u = dir.appendingPathComponent(n)
                    if (try? u.resourceValues(forKeys: [.isHiddenKey]))?.isHidden == true { continue }
                    guard let c = item(u) else { continue }
                    if c.isFolder { if mode == .recursive { subs.append(c.url) } } else { add(c) }
                }
                stack.append(contentsOf: subs.reversed())
            }
        }
        return out
    }

    /// 各フォルダーに今ある名前(隠しファイルを含む)。重複の確認に使う。
    public static func listing(for items: [FileItem]) -> [String: Set<String>] {
        var out: [String: Set<String>] = [:]
        for d in Set(items.map(\.directory)) {
            out[d] = Set(((try? FileManager.default.contentsOfDirectory(atPath: d)) ?? []).map(nameKey))
        }
        return out
    }
}

/// 大文字・小文字や濁点の表し方だけが違う名前を、同じ名前とみなすためのキー。
public func nameKey(_ s: String) -> String { s.lowercased().precomposedStringWithCanonicalMapping }
