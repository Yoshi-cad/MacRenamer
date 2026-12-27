import SwiftUI
import RenameCore

/// 変更前 → 変更後の一覧。ドラッグでの並べ替えとファイルのドロップを受け付ける。
struct PreviewTable: NSViewRepresentable {
    @ObservedObject var model: AppModel

    func makeCoordinator() -> Coordinator { Coordinator(model) }

    func makeNSView(context: Context) -> NSScrollView {
        let t = Table()
        t.owner = context.coordinator
        for (id, title, w, min) in [("no", L("順番", "No."), 44, 36), ("old", L("現在の名前", "Current Name"), 230, 100), ("new", L("変更後の名前", "New Name"), 270, 100), ("value", "", 130, 80), ("dir", L("場所", "Location"), 130, 60)] as [(String, String, CGFloat, CGFloat)] {
            let c = NSTableColumn(identifier: .init(id))
            c.title = title; c.width = w; c.minWidth = min
            if id == "no" { c.maxWidth = 50 }
            t.addTableColumn(c)
        }
        t.usesAlternatingRowBackgroundColors = true
        t.allowsMultipleSelection = true
        t.allowsColumnReordering = false
        t.rowHeight = 24
        t.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        t.dataSource = context.coordinator; t.delegate = context.coordinator
        t.registerForDraggedTypes([.fileURL, Coordinator.rowType])
        t.setDraggingSourceOperationMask(.move, forLocal: true)
        t.setDraggingSourceOperationMask([], forLocal: false)
        let m = NSMenu()
        m.addItem(withTitle: L("リストから外す(ファイルは消えません)", "Remove from List (files are not deleted)"), action: #selector(Coordinator.removeRows), keyEquivalent: "").target = context.coordinator
        m.addItem(withTitle: L("Finder で表示", "Show in Finder"), action: #selector(Coordinator.reveal), keyEquivalent: "").target = context.coordinator
        t.menu = m
        context.coordinator.table = t
        let s = NSScrollView()
        s.documentView = t; s.hasVerticalScroller = true; s.hasHorizontalScroller = true; s.autohidesScrollers = true
        return s
    }

    func updateNSView(_ v: NSScrollView, context: Context) { context.coordinator.update() }

    final class Table: NSTableView {
        weak var owner: Coordinator?
        override func keyDown(with e: NSEvent) {
            if e.keyCode == 51 || e.keyCode == 117 { owner?.removeRows() } else { super.keyDown(with: e) }
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
        static let rowType = NSPasteboard.PasteboardType("jp.local.macrenamer.row")
        let model: AppModel
        weak var table: NSTableView?
        private var rows: [PlanRow] = []
        private var key: SortKey?
        private static let date: DateFormatter = { let f = DateFormatter(); f.dateFormat = "yyyy/MM/dd HH:mm:ss"; return f }()

        private static let captureDate: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy/MM/dd HH:mm:ss"; return f }()

        init(_ m: AppModel) { model = m }

        func update() {
            guard let table, rows != model.rows || key != model.sortKey else { return }
            let selected = Set(table.selectedRowIndexes.filter { $0 < rows.count }.map { rows[$0].id })
            rows = model.rows; key = model.sortKey
            if let c = table.tableColumn(withIdentifier: .init("value")) {
                switch model.sortKey {
                case .captured: c.title = L("撮影日時", "Date Taken"); c.isHidden = false
                case .modified: c.title = L("更新日時", "Date Modified"); c.isHidden = false
                case .created: c.title = L("作成日時", "Date Created"); c.isHidden = false
                case .size: c.title = L("サイズ", "Size"); c.isHidden = false
                default: c.isHidden = true
                }
            }
            table.reloadData()
            table.sizeToFit()
            table.selectRowIndexes(IndexSet(rows.indices.filter { selected.contains(rows[$0].id) }), byExtendingSelection: false)
        }

        func numberOfRows(in t: NSTableView) -> Int { rows.count }

        func tableView(_ t: NSTableView, viewFor c: NSTableColumn?, row: Int) -> NSView? {
            guard let c, row < rows.count else { return nil }
            let r = rows[row], id = c.identifier
            let cell = t.makeView(withIdentifier: id, owner: nil) as? NSTableCellView ?? Self.makeCell(id)
            let f = cell.textField!
            f.textColor = .labelColor; f.font = .systemFont(ofSize: 13); cell.toolTip = nil
            switch id.rawValue {
            case "no": f.stringValue = "\(row + 1)"; f.textColor = .secondaryLabelColor
            case "old":
                f.stringValue = r.item.name; cell.toolTip = r.item.url.path
                cell.imageView?.image = NSWorkspace.shared.icon(forFile: r.item.url.path)
            case "new":
                switch r.status {
                case .unchanged: f.stringValue = L("変更なし", "No change"); f.textColor = .tertiaryLabelColor
                case .ready: f.stringValue = r.newName; f.font = .systemFont(ofSize: 13, weight: .semibold); f.textColor = .controlAccentColor
                case .problem(let p): f.stringValue = "⚠️ \(p): \(r.newName)"; f.textColor = .systemRed
                }
                cell.toolTip = f.stringValue
            case "value":
                switch model.sortKey {
                case .captured:
                    switch r.item.capture {
                    case .date(let d): f.stringValue = Self.captureDate.string(from: d)
                    case .notDownloaded: f.stringValue = L("未ダウンロード", "Not downloaded")
                    case .none, .notLoaded: f.stringValue = L("なし", "None")
                    }
                case .modified: f.stringValue = Self.date.string(from: r.item.modified)
                case .created: f.stringValue = Self.date.string(from: r.item.created)
                case .size: f.stringValue = r.item.isFolder ? "—" : ByteCountFormatter.string(fromByteCount: r.item.size, countStyle: .file)
                default: f.stringValue = ""
                }
                f.textColor = .secondaryLabelColor
            default:
                f.stringValue = (r.item.directory as NSString).lastPathComponent
                f.textColor = .secondaryLabelColor; cell.toolTip = r.item.directory
            }
            return cell
        }

        private static func makeCell(_ id: NSUserInterfaceItemIdentifier) -> NSTableCellView {
            let cell = NSTableCellView(); cell.identifier = id
            let f = NSTextField(labelWithString: "")
            f.lineBreakMode = .byTruncatingMiddle
            f.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            f.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(f); cell.textField = f
            var lead = cell.leadingAnchor
            if id.rawValue == "old" {
                let i = NSImageView(); i.translatesAutoresizingMaskIntoConstraints = false
                cell.addSubview(i); cell.imageView = i
                NSLayoutConstraint.activate([i.leadingAnchor.constraint(equalTo: cell.leadingAnchor), i.widthAnchor.constraint(equalToConstant: 18),
                                             i.heightAnchor.constraint(equalToConstant: 18), i.centerYAnchor.constraint(equalTo: cell.centerYAnchor)])
                lead = i.trailingAnchor
            }
            NSLayoutConstraint.activate([f.leadingAnchor.constraint(equalTo: lead, constant: id.rawValue == "old" ? 5 : 0),
                                         f.trailingAnchor.constraint(equalTo: cell.trailingAnchor), f.centerYAnchor.constraint(equalTo: cell.centerYAnchor)])
            return cell
        }

        // MARK: ドラッグ
        func tableView(_ t: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? {
            let p = NSPasteboardItem(); p.setString(rows[row].id, forType: Self.rowType); return p
        }
        func tableView(_ t: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int, proposedDropOperation op: NSTableView.DropOperation) -> NSDragOperation {
            guard model.busy == nil else { return [] }
            if info.draggingSource as? NSTableView === t {
                t.setDropRow(row, dropOperation: .above)
                return .move
            }
            t.setDropRow(-1, dropOperation: .on)
            return .copy
        }
        func tableView(_ t: NSTableView, acceptDrop info: NSDraggingInfo, row: Int, dropOperation: NSTableView.DropOperation) -> Bool {
            let pb = info.draggingPasteboard
            if info.draggingSource as? NSTableView === t {
                model.move(Set((pb.pasteboardItems ?? []).compactMap { $0.string(forType: Self.rowType) }), before: min(max(row, 0), rows.count))
                return true
            }
            let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
            model.add(urls)
            return !urls.isEmpty
        }

        // MARK: メニュー
        private var targets: Set<String> {
            guard let table else { return [] }
            let c = table.clickedRow
            let set = c >= 0 && !table.selectedRowIndexes.contains(c) ? IndexSet(integer: c) : table.selectedRowIndexes
            return Set(set.filter { $0 < rows.count }.map { rows[$0].id })
        }
        @objc func removeRows() { model.remove(targets) }
        @objc func reveal() { NSWorkspace.shared.activateFileViewerSelecting(targets.map { URL(fileURLWithPath: $0) }) }
    }
}
