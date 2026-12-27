import SwiftUI
import RenameCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    func application(_ app: NSApplication, open urls: [URL]) { MainActor.assumeIsolated { AppModel.shared.add(urls) } }
    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }
    func applicationDidBecomeActive(_ n: Notification) { MainActor.assumeIsolated { AppModel.shared.reload() } }
    func applicationShouldTerminate(_ s: NSApplication) -> NSApplication.TerminateReply {
        MainActor.assumeIsolated { AppModel.shared.busy == nil ? .terminateNow : .terminateCancel }
    }
}

@main
struct MacRenamerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var model = AppModel.shared

    var body: some Scene {
        Window("MacRenamer", id: "main") {
            ContentView(model: model).frame(minWidth: 860, minHeight: 560)
        }
        .defaultSize(width: 1040, height: 660)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button(L("ファイル・フォルダーを追加…", "Add Files or Folders…")) { model.choose() }.keyboardShortcut("o").disabled(model.busy != nil)
                Button(L("リストを空にする", "Clear List")) { model.clear() }.disabled(!model.hasSources || model.busy != nil)
                Divider()
                Button(L("直前の名前変更を元に戻す", "Undo Last Rename")) { model.undo() }.keyboardShortcut("z", modifiers: [.command, .option])
                    .disabled(model.history.isEmpty || model.busy != nil)
            }
        }
    }
}

extension SortKey {
    var label: String {
        switch self {
        case .name: return L("名前", "Name")
        case .captured: return L("撮影日時", "Date Taken")
        case .modified: return L("更新日時", "Date Modified")
        case .created: return L("作成日時", "Date Created")
        case .size: return L("サイズ", "Size")
        case .kind: return L("拡張子", "Extension")
        case .manual: return L("手動(ドラッグ)", "Manual (drag)")
        }
    }
}

struct ContentView: View {
    @ObservedObject var model: AppModel
    @State private var dropping = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                RulePanel(model: model).frame(width: 290).disabled(model.busy != nil)
                Divider()
                VStack(spacing: 0) {
                    if model.hasSources { listHeader; Divider(); PreviewTable(model: model) }
                    else if let n = model.lastCount { DoneView(model: model, count: n) }
                    else { EmptyListView(model: model) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            footer
        }
        .overlay { if dropping { RoundedRectangle(cornerRadius: 8).stroke(Color.accentColor, lineWidth: 4).padding(2).allowsHitTesting(false) } }
        .overlay {
            if let b = model.busy {
                HStack { ProgressView().controlSize(.small); Text(b) }.padding(16).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter(\.isFileURL)
            model.add(files); return !files.isEmpty
        } isTargeted: { dropping = $0 }
        .alert(L("名前を変更できませんでした", "The items could not be renamed"), isPresented: Binding(get: { model.alert != nil }, set: { if !$0 { model.alert = nil } })) {
            Button("OK") {}
        } message: { Text(model.alert ?? "") }
    }

    private var listHeader: some View {
        HStack(spacing: 10) {
            Picker(L("並び順", "Sort by"), selection: $model.sortKey) {
                ForEach(SortKey.allCases, id: \.self) { Text($0.label).tag($0) }
            }.fixedSize()
            Picker("", selection: $model.ascending) {
                Text(L("昇順", "Ascending")).tag(true); Text(L("降順", "Descending")).tag(false)
            }.pickerStyle(.segmented).labelsHidden().fixedSize().disabled(model.sortKey == .manual)
            if model.hasFolderSource {
                Picker(L("フォルダー", "Rename"), selection: $model.folderMode) {
                    Text(L("中のファイル", "Files inside")).tag(FolderMode.files)
                    Text(L("サブフォルダーの中も", "Including subfolders")).tag(FolderMode.recursive)
                    Text(L("フォルダー自体の名前", "Folder names")).tag(FolderMode.itself)
                }.fixedSize()
            }
            Spacer()
            Button(L("追加…", "Add…")) { model.choose() }
            Button(L("空にする", "Clear")) { model.clear() }.help(L("リストを空にします。ファイルは消えません", "Clears the list. Files are not deleted"))
        }
        .padding(10).disabled(model.busy != nil)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if !model.history.isEmpty, model.lastCount == nil {
                Button(L("直前の名前変更を元に戻す", "Undo Last Rename")) { model.undo() }.disabled(model.busy != nil)
            }
            Spacer()
            if model.withoutCapture > 0, model.busy == nil {
                Label(L("撮影日時がない \(model.withoutCapture) 個は最後に並べています", "\(model.withoutCapture) without a capture date listed last"), systemImage: "info.circle").foregroundStyle(.orange)
            }
            status
            Button { model.rename() } label: {
                Text(model.readyCount > 0 ? L("\(model.readyCount) 個の名前を変更", "Rename \(counted(model.readyCount, "Item"))") : L("名前を変更", "Rename")).frame(minWidth: 130)
            }
            .buttonStyle(.borderedProminent).controlSize(.large)
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(!model.canRename)
        }
        .padding(12)
    }

    @ViewBuilder private var status: some View {
        let p = model.problems
        if let first = p.first {
            Label(L("\(p.count) 個に問題があります: \(first)", "\(counted(p.count, "problem")): \(first)"), systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
        } else if model.hasSources, model.busy == nil {
            if model.rows.isEmpty { Text(L("対象のファイルがありません", "There are no files to rename")).foregroundStyle(.secondary) }
            else if model.readyCount == 0 { Text(L("\(model.rows.count) 個 ・ 左で変更内容を決めてください", "\(counted(model.rows.count, "item")) ・ Choose the changes on the left")).foregroundStyle(.secondary) }
            else if model.readyCount < model.rows.count { Text(L("\(model.rows.count) 個のうち \(model.rows.count - model.readyCount) 個は変更なし", "\(model.rows.count - model.readyCount) of \(counted(model.rows.count, "item")) unchanged")).foregroundStyle(.secondary) }
        }
    }
}

struct EmptyListView: View {
    let model: AppModel
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "square.and.arrow.down.on.square").font(.system(size: 46)).foregroundStyle(.secondary)
            Text(L("ここにファイルやフォルダーをドロップ", "Drop files or folders here")).font(.title2)
            Button(L("ファイル・フォルダーを選ぶ…", "Choose Files or Folders…")) { model.choose() }.controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
    }
}

struct DoneView: View {
    let model: AppModel
    let count: Int
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 46)).foregroundStyle(.green)
            Text(L("\(count) 個の名前を変更しました", "\(counted(count, "item")) renamed")).font(.title2)
            HStack {
                Button(L("元に戻す", "Undo")) { model.undo() }
                Button(L("Finder で表示", "Show in Finder")) { model.revealLast() }
                Button(L("同じファイルを続けて変更", "Rename the Same Files Again")) { model.continueWithSame() }
            }.controlSize(.large)
            Text(L("次のファイルやフォルダーは、ここにドロップできます", "Drop more files or folders here")).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
    }
}

struct RulePanel: View {
    @ObservedObject var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                section(L("名前", "Name")) {
                    Picker("", selection: $model.rule.base) {
                        Text(L("元の名前を残す", "Keep original name")).tag(RenameRule.Base.keep)
                        Text(L("新しい名前", "New name")).tag(RenameRule.Base.replace)
                    }.pickerStyle(.segmented).labelsHidden()
                    .onChange(of: model.rule.base) { b in
                        // 全部同じ名前にはできないので、連番も付ける
                        if b == .replace, model.rows.count > 1 { model.rule.numbering = true }
                    }
                    if model.rule.base == .replace {
                        row(L("新しい名前", "New name")) { TextField(L("例: 現場写真", "e.g. Site photo"), text: $model.rule.newBase) }
                    } else {
                        row(L("この文字を", "Find")) { TextField(L("置き換えない", "Keep as is"), text: $model.rule.find) }
                        row(L("これに置換", "Replace")) { TextField(L("空なら削除", "Empty to remove"), text: $model.rule.replacement).disabled(model.rule.find.isEmpty) }
                    }
                }
                section(L("文字の追加", "Add text")) {
                    row(L("先頭に", "At start")) { TextField(L("なし", "None"), text: $model.rule.prefix) }
                    row(L("末尾に", "At end")) { TextField(L("なし", "None"), text: $model.rule.suffix) }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Toggle(L("連番を付ける", "Add numbers"), isOn: $model.rule.numbering).font(.headline)
                    if model.rule.numbering {
                        row(L("位置", "Position")) {
                            Picker("", selection: $model.rule.position) {
                                Text(L("名前の前", "Before name")).tag(RenameRule.Position.head); Text(L("名前の後", "After name")).tag(RenameRule.Position.tail)
                            }.pickerStyle(.segmented).labelsHidden()
                        }
                        row(L("開始番号", "Start at")) { NumberField(value: $model.rule.start, range: 0...99_999_999) }
                        row(L("桁数", "Digits")) { NumberField(value: $model.rule.digits, range: 1...8) }
                        if let d = model.widenedDigits { note(L("件数に合わせて \(d) 桁にしています", "Widened to \(d) digits for this many items")) }
                        row(L("区切り文字", "Separator")) { TextField(L("なし", "None"), text: $model.rule.separator) }
                        if model.folderCount > 1 || model.rule.restartPerFolder {
                            Toggle(L("フォルダーごとに番号を振り直す", "Restart numbers in each folder"), isOn: $model.rule.restartPerFolder)
                        }
                    }
                }
                HStack {
                    note(L("拡張子は変わりません", "Extensions are not changed"))
                    Spacer()
                    Button(L("設定をリセット", "Reset")) { model.resetRule() }.disabled(model.rule == RenameRule())
                }
            }
            .textFieldStyle(.roundedBorder).padding(16)
        }
    }

    private func section<C: View>(_ t: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) { Text(t).font(.headline); c() }
    }
    private func row<C: View>(_ t: String, @ViewBuilder _ c: () -> C) -> some View {
        HStack { Text(t).frame(width: 78, alignment: .leading); c().accessibilityLabel(t) }
    }
    private func note(_ s: String) -> some View { Text(s).font(.callout).foregroundStyle(.secondary) }
}

/// 入力した時点で一覧に反映される数字欄。全角数字も受け付ける。
struct NumberField: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 4) {
            TextField("", text: $text).focused($focused).frame(width: 80)
            Stepper("", value: $value, in: range).labelsHidden()
            Spacer(minLength: 0)
        }
        .onAppear { text = String(value) }
        .onChange(of: text) { t in
            let digits = String((t.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? t).filter { $0.isASCII && $0.isNumber }.prefix(9))
            if let n = Int(digits) { value = min(max(n, range.lowerBound), range.upperBound) }
        }
        .onChange(of: value) { v in if Int(text) != v { text = String(v) } }
        .onChange(of: focused) { f in if !f { text = String(value) } }
    }
}
