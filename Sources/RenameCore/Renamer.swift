import Foundation

public struct Move: Equatable, Sendable { public var from: String; public var to: String }

/// 1 回分の名前の変更。元に戻すときは moves を逆順にたどる。
public struct RenameBatch: Equatable, Sendable {
    public var moves: [Move]
    public var count: Int
    /// 変更前のパス → 変更後のパス(一覧に出ていた項目すべて)
    public var finalPaths: [String: String]
}

public struct RenameError: LocalizedError {
    public var path: String
    public var reason: String
    public var stranded: [Move] = []
    public var errorDescription: String? {
        let name = (path as NSString).lastPathComponent
        var s = L("「\(name)」の名前を変更できませんでした。\n\(reason)\n\n", "“\(name)” could not be renamed.\n\(reason)\n\n")
        if stranded.isEmpty {
            s += L("途中まで変更した分はすべて元の名前に戻しました。", "All files renamed before the error have their original names again.")
        } else {
            s += L("次のファイルは元の名前に戻せませんでした。\n", "The original names of these files could not be restored.\n") + stranded.prefix(10).map { L("\($0.to)\n　(元の名前: \(($0.from as NSString).lastPathComponent))", "\($0.to)\n　(original name: \(($0.from as NSString).lastPathComponent))") }.joined(separator: "\n")
            if stranded.count > 10 { s += L("\nほか \(stranded.count - 10) 個", "\nand \(stranded.count - 10) more") }
        }
        return s
    }
}

public enum Renamer {
    /// 計画どおりに名前を変更する。既存のファイルは決して上書きせず、途中で失敗したら全部元に戻す。
    public static func execute(_ rows: [PlanRow]) throws -> RenameBatch {
        let ready = rows.filter { $0.status == .ready }
        let moves = order(ready)
        try run(moves)

        // フォルダー自体の名前も変えた場合、中の項目のパスは親の新しい名前に合わせて読み替える
        let map = Dictionary(uniqueKeysWithValues: ready.map { ($0.item.url.path, $0.newName) })
        func final(_ path: String) -> String {
            if path == "/" || path.isEmpty { return "/" }
            let p = path as NSString
            return (final(p.deletingLastPathComponent) as NSString).appendingPathComponent(map[path] ?? p.lastPathComponent)
        }
        return RenameBatch(moves: moves, count: ready.count,
                           finalPaths: Dictionary(uniqueKeysWithValues: rows.map { ($0.item.url.path, final($0.item.url.path)) }))
    }

    public static func undo(_ batch: RenameBatch) throws {
        try run(batch.moves.reversed().map { Move(from: $0.to, to: $0.from) })
    }

    /// 変更先が空いているものから順に並べる。入れ替えなど循環する場合だけ一時的な名前を挟む。
    static func order(_ rows: [PlanRow]) -> [Move] {
        var out: [Move] = []
        // 深い場所から先に変更し、親フォルダーの名前が変わってもパスがずれないようにする
        let groups = Dictionary(grouping: rows, by: \.item.directory)
            .sorted { ($0.key.split(separator: "/").count, $0.key) > ($1.key.split(separator: "/").count, $1.key) }
        for (_, group) in groups {
            let byOld = Dictionary(group.map { (nameKey($0.item.name), $0) }, uniquingKeysWith: { a, _ in a })
            var done = Set<String>()
            for start in group where !done.contains(start.id) {
                // start → その変更先を今使っている項目 → … とたどる
                var chain: [PlanRow] = [], inChain = Set<String>()
                var cur: PlanRow? = start
                while let c = cur, !done.contains(c.id), inChain.insert(c.id).inserted {
                    chain.append(c)
                    cur = byOld[nameKey(c.newName)]
                }
                let cyclic = cur.map { inChain.contains($0.id) } ?? false
                var parked: Move?
                if cyclic, let last = chain.last {
                    let tmp = last.item.url.deletingLastPathComponent().appendingPathComponent(".macrenamer-\(UUID().uuidString)").path
                    out.append(Move(from: last.item.url.path, to: tmp))
                    parked = Move(from: tmp, to: last.newURL.path)
                    done.insert(last.id)
                    chain.removeLast()
                }
                for c in chain.reversed() {
                    out.append(Move(from: c.item.url.path, to: c.newURL.path))
                    done.insert(c.id)
                }
                if let parked { out.append(parked) }
            }
        }
        return out
    }

    static func run(_ moves: [Move]) throws {
        var done: [Move] = []
        for m in moves {
            let e = rename(m.from, m.to)
            if e == 0 { done.append(m); continue }
            var stranded: [Move] = []
            for d in done.reversed() where rename(d.to, d.from) != 0 { stranded.append(d) }
            throw RenameError(path: m.from, reason: message(e), stranded: stranded)
        }
    }

    /// 上書きしない rename。戻り値は errno(成功は 0)。
    static func rename(_ from: String, _ to: String) -> Int32 {
        if renamex_np(from, to, UInt32(RENAME_EXCL)) == 0 { return 0 }
        let e = errno
        guard e == ENOTSUP || e == EINVAL else { return e }
        // 上書き禁止の指定に対応していないドライブでは、先に有無を確かめる
        var st = stat()
        if lstat(to, &st) == 0 { return EEXIST }
        if errno != ENOENT { return errno }
        return Darwin.rename(from, to) == 0 ? 0 : errno
    }

    static func message(_ e: Int32) -> String {
        switch e {
        case EEXIST: return L("同じ名前のファイルがすでにあります。", "A file with the same name already exists.")
        case ENOENT: return L("ファイルが見つかりません。移動または削除された可能性があります。", "The file was not found. It may have been moved or deleted.")
        case EACCES, EPERM: return L("変更する権限がないか、ファイルがロックされています。", "You do not have permission to change it, or the file is locked.")
        case EROFS: return L("このドライブは読み取り専用です。", "This drive is read-only.")
        case ENAMETOOLONG: return L("名前が長すぎます。", "The name is too long.")
        default: return String(cString: strerror(e))
        }
    }
}
