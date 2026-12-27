import Foundation

public struct PlanRow: Identifiable, Equatable, Sendable {
    public enum Status: Equatable, Sendable { case unchanged, ready, problem(String) }
    public var item: FileItem
    public var newName: String
    public var status: Status
    public var id: String { item.id }
    public var newURL: URL { item.url.deletingLastPathComponent().appendingPathComponent(newName) }
}

/// 並び順どおりの items から、変更後の名前と問題の有無を求める。ファイルには触らない。
public func makePlan(_ items: [FileItem], rule: RenameRule, listing: [String: Set<String>]) -> [PlanRow] {
    var perFolder: [String: Int] = [:]
    for i in items { perFolder[i.directory, default: 0] += 1 }
    let maxCount = rule.restartPerFolder ? (perFolder.values.max() ?? 0) : items.count
    let digits = rule.effectiveDigits(count: maxCount)

    var next: [String: Int] = [:]
    var rows = items.enumerated().map { index, item -> PlanRow in
        var offset = index
        if rule.restartPerFolder { offset = next[item.directory, default: 0]; next[item.directory] = offset + 1 }
        let name = rule.newName(for: item, offset: offset, digits: digits)
        if name == item.name { return PlanRow(item: item, newName: name, status: .unchanged) }
        if let p = nameProblem(name, original: item) { return PlanRow(item: item, newName: name, status: .problem(p)) }
        return PlanRow(item: item, newName: name, status: .ready)
    }

    var moving: [String: Set<String>] = [:]    // 名前が変わって空く名前
    var targets: [String: [String: Int]] = [:] // 変更後の名前の数
    for r in rows where r.status == .ready {
        moving[r.item.directory, default: []].insert(nameKey(r.item.name))
        targets[r.item.directory, default: [:]][nameKey(r.newName), default: 0] += 1
    }
    for i in rows.indices where rows[i].status == .ready {
        let d = rows[i].item.directory, k = nameKey(rows[i].newName)
        if targets[d]![k]! > 1 {
            rows[i].status = .problem("変更後の名前が重複しています")
        } else if listing[d]?.contains(k) == true, !moving[d]!.contains(k) {
            rows[i].status = .problem("同じ名前がすでにあります")
        }
    }
    return rows
}

func nameProblem(_ name: String, original: FileItem) -> String? {
    let stem = name.dropLast(original.ext.count)
    if stem.trimmingCharacters(in: .whitespaces).isEmpty { return "名前が空になります" }
    if name.contains("/") || (name.contains(":") && !original.name.contains(":")) { return "「/」と「:」は使えません" }
    if name.unicodeScalars.contains(where: { $0.value < 32 || $0.value == 127 }) && !original.name.unicodeScalars.contains(where: { $0.value < 32 || $0.value == 127 }) { return "改行などの制御文字は使えません" }
    if name.hasPrefix("."), !original.name.hasPrefix(".") { return "先頭が「.」だとファイルが見えなくなります" }
    if name.utf8.count > 255 { return "名前が長すぎます" }
    return nil
}
