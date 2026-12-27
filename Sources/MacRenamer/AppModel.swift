import AppKit
import RenameCore

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    @Published var rule = RenameRule() { didSet { if rule != oldValue { resort() } } }
    @Published var sortKey: SortKey { didSet { UserDefaults.standard.set(sortKey.rawValue, forKey: "sortKey"); sortKeyChanged() } }
    @Published var ascending: Bool { didSet { UserDefaults.standard.set(ascending, forKey: "ascending"); resort() } }
    @Published var folderMode: FolderMode = .files { didSet { if folderMode != oldValue { excluded = []; reload() } } }

    @Published private(set) var rows: [PlanRow] = []
    @Published private(set) var busy: String?
    @Published private(set) var lastCount: Int?      // 直前に変更した件数(完了画面用)
    @Published private(set) var history: [Record] = []
    @Published var alert: String?

    struct Record { var batch: RenameBatch; var sources: [URL]; var excluded: Set<String>; var order: [String]; var rule: RenameRule; var folderMode: FolderMode }

    private var sources: [URL] = []
    private var excluded: Set<String> = []
    private var items: [FileItem] = []
    private var listing: [String: Set<String>] = [:]
    private var generation = 0

    init() {
        let d = UserDefaults.standard
        sortKey = SortKey(rawValue: d.string(forKey: "sortKey") ?? "") ?? .name
        ascending = d.object(forKey: "ascending") as? Bool ?? true
        if sortKey == .manual { sortKey = .name }
    }

    // MARK: 状態
    var readyCount: Int { rows.lazy.filter { $0.status == .ready }.count }
    var problems: [String] { rows.compactMap { if case .problem(let p) = $0.status { return p } else { return nil } } }
    var canRename: Bool { busy == nil && readyCount > 0 && problems.isEmpty }
    var hasSources: Bool { !sources.isEmpty }
    var hasFolderSource: Bool { sources.contains { Self.isPlainFolder($0) } }
    var folderCount: Int { Set(rows.map(\.item.directory)).count }
    var widenedDigits: Int? {
        let d = rule.effectiveDigits(count: rows.count)
        return rule.numbering && !rule.restartPerFolder && d > rule.digits ? d : nil
    }

    var withoutCapture: Int { sortKey == .captured ? rows.lazy.filter { $0.item.capture.date == nil }.count : 0 }

    private func sortKeyChanged() {
        // 撮影日時は読むのに時間がかかるので、選ばれたときに初めて読む
        if sortKey == .captured, items.contains(where: { $0.capture == .notLoaded }) { reload(showBusy: true) } else { resort() }
    }

    private static func isPlainFolder(_ u: URL) -> Bool {
        let v = try? u.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
        return v?.isDirectory == true && v?.isPackage != true
    }

    // MARK: 一覧の操作
    func add(_ urls: [URL]) {
        guard busy == nil, !urls.isEmpty else { return }
        let new = urls.map(\.standardizedFileURL)
        if sources.isEmpty { excluded = []; folderMode = .files }
        lastCount = nil
        // 一度外したものも、追加し直したら一覧に戻す
        excluded = excluded.filter { p in !new.contains { p == $0.path || p.hasPrefix($0.path + "/") } }
        for u in new where !sources.contains(where: { $0.path == u.path }) { sources.append(u) }
        reload(showBusy: true)
    }

    func choose() {
        let p = NSOpenPanel()
        p.canChooseFiles = true; p.canChooseDirectories = true; p.allowsMultipleSelection = true
        p.prompt = L("追加", "Add"); p.message = L("名前を変更するファイルまたはフォルダーを選んでください", "Choose the files or folders to rename")
        if p.runModal() == .OK { add(p.urls) }
    }

    func remove(_ ids: Set<String>) {
        guard busy == nil, !ids.isEmpty else { return }
        excluded.formUnion(ids)
        items.removeAll { ids.contains($0.id) }
        if items.isEmpty { clear() } else { resort() }
    }

    func clear() {
        guard busy == nil else { return }
        generation += 1
        sources = []; excluded = []; items = []; listing = [:]; lastCount = nil
        if sortKey == .manual { sortKey = .name }
        resort()
    }

    /// ドラッグでの並べ替え。並び順は「手動」に切り替わる。
    func move(_ ids: Set<String>, before index: Int) {
        guard busy == nil else { return }
        let cur = rows.map(\.item)
        items = cur[..<index].filter { !ids.contains($0.id) } + cur.filter { ids.contains($0.id) } + cur[index...].filter { !ids.contains($0.id) }
        if sortKey == .manual { resort() } else { sortKey = .manual }
    }

    func resetRule() { rule = RenameRule() }

    /// ディスクの状態を読み直す。並びは今の一覧の順を引き継ぐ。
    func reload(showBusy: Bool = false) {
        guard busy == nil, !sources.isEmpty else { return }
        generation += 1
        let gen = generation, src = sources, mode = folderMode, ex = excluded
        let order = rows.map(\.id)
        let cache: [String: FileItem]? = sortKey == .captured ? Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }) : nil
        if showBusy { busy = L("読み込んでいます…", "Loading…") }
        Task {
            let (found, list) = await Task.detached(priority: .userInitiated) { () -> ([FileItem], [String: Set<String>]) in
                var f = Scanner.expand(src, mode: mode).filter { !ex.contains($0.id) }
                if let cache { f = CaptureReader.fill(f, cache: cache) }
                return (f, Scanner.listing(for: f))
            }.value
            guard gen == generation else { return }
            if showBusy { busy = nil }
            let rank = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
            items = found.enumerated().sorted {
                (rank[$0.element.id] ?? Int.max, $0.offset) < (rank[$1.element.id] ?? Int.max, $1.offset)
            }.map(\.element)
            listing = list
            resort()
        }
    }

    private func resort() {
        let sorted = sortItems(items, by: sortKey, ascending: ascending, groupByFolder: rule.numbering && rule.restartPerFolder)
        let new = makePlan(sorted, rule: rule, listing: listing)
        if new != rows { rows = new }
    }

    // MARK: 実行
    func rename() {
        guard canRename else { return }
        generation += 1
        let plan = rows
        let before = (sources, excluded, rows.map(\.id), rule, folderMode)
        busy = L("名前を変更しています…", "Renaming…")
        Task {
            let r = await Task.detached(priority: .userInitiated) { Result { try Renamer.execute(plan) } }.value
            busy = nil
            switch r {
            case .success(let batch):
                history.append(Record(batch: batch, sources: before.0, excluded: before.1, order: before.2, rule: before.3, folderMode: before.4))
                clear()   // 同じ変更を二重にかけないよう、一覧は空にする
                lastCount = batch.count
            case .failure(let e):
                alert = e.localizedDescription
                reload()
            }
        }
    }

    func undo() {
        guard busy == nil, let rec = history.last else { return }
        generation += 1
        busy = L("元に戻しています…", "Undoing…")
        Task {
            let r = await Task.detached(priority: .userInitiated) { Result { try Renamer.undo(rec.batch) } }.value
            busy = nil
            switch r {
            case .success:
                history.removeLast()
                lastCount = nil
                if sources.isEmpty {
                    folderMode = rec.folderMode   // sources が空のうちに戻す(変更すると読み直しが走るため)
                    sources = rec.sources; excluded = rec.excluded; rule = rec.rule
                }
                reload(showBusy: true)
            case .failure(let e):
                alert = L("元に戻せませんでした。\n", "The rename could not be undone.\n") + e.localizedDescription
                reload()
            }
        }
    }

    private var lastPaths: [URL] {
        guard let r = history.last else { return [] }
        return r.order.compactMap { r.batch.finalPaths[$0] }.map { URL(fileURLWithPath: $0) }
    }
    func continueWithSame() {
        let u = lastPaths
        resetRule()
        let wasItself = u.contains { Self.isPlainFolder($0) }
        add(u)
        if wasItself { busy = nil; folderMode = .itself }
    }
    func revealLast() { NSWorkspace.shared.activateFileViewerSelecting(Array(lastPaths.prefix(200))) }
}
