import XCTest
import ImageIO
@testable import RenameCore

final class CoreTests: XCTestCase {
    var dir: URL!
    override func setUpWithError() throws {
        dir = URL(fileURLWithPath: NSTemporaryDirectory()).standardizedFileURL.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: dir) }

    /// 中身に元の名前を書いておき、取り違えや上書きを検出する。
    func make(_ names: String...) throws {
        for n in names {
            let u = dir.appendingPathComponent(n)
            try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
            try n.write(to: u, atomically: false, encoding: .utf8)
        }
    }
    func read(_ n: String) -> String? { try? String(contentsOf: dir.appendingPathComponent(n), encoding: .utf8) }
    func names(_ sub: String = "") -> [String] { try! FileManager.default.contentsOfDirectory(atPath: dir.appendingPathComponent(sub).path).sorted() }
    func plan(_ rule: RenameRule, mode: FolderMode = .files, key: SortKey = .name, asc: Bool = true) -> [PlanRow] {
        let i = sortItems(Scanner.expand([dir], mode: mode), by: key, ascending: asc, groupByFolder: rule.restartPerFolder)
        return makePlan(i, rule: rule, listing: Scanner.listing(for: i))
    }
    func numbered(_ base: String) -> RenameRule {
        var r = RenameRule(); r.base = .replace; r.newBase = base; r.numbering = true; return r
    }

    func testDefaultRuleChangesNothing() throws {
        try make("a.txt", "b.txt")
        XCTAssertTrue(plan(RenameRule()).allSatisfy { $0.status == .unchanged })
    }

    func testNumberingNaturalOrderAndUndo() throws {
        try make("IMG10.jpg", "IMG2.jpg", "IMG1.JPG")
        let b = try Renamer.execute(plan(numbered("旅行")))
        XCTAssertEqual(names(), ["旅行_001.JPG", "旅行_002.jpg", "旅行_003.jpg"])
        XCTAssertEqual(read("旅行_003.jpg"), "IMG10.jpg")
        try Renamer.undo(b)
        XCTAssertEqual(names(), ["IMG1.JPG", "IMG10.jpg", "IMG2.jpg"])
        XCTAssertEqual(read("IMG10.jpg"), "IMG10.jpg")
    }

    func testNameParts() {
        let f = FileItem(url: URL(fileURLWithPath: "/x/図.pdf"))
        var r = RenameRule(); r.prefix = "A-"; r.suffix = "済"
        XCTAssertEqual(r.newName(for: f, offset: 0, digits: 3), "A-図済.pdf")
        r.numbering = true
        XCTAssertEqual(r.newName(for: f, offset: 0, digits: 3), "A-図済_001.pdf")
        r.position = .head
        XCTAssertEqual(r.newName(for: f, offset: 4, digits: 3), "A-005_図済.pdf")
        XCTAssertEqual(numbered("").newName(for: f, offset: 0, digits: 2), "01.pdf")
        XCTAssertEqual(FileItem(url: URL(fileURLWithPath: "/x/a.tar.gz")).stem, "a")
        XCTAssertEqual(FileItem(url: URL(fileURLWithPath: "/x/v1.2"), isFolder: true).ext, "")
    }

    func testReplaceMatchesDecomposedJapanese() {
        let f = FileItem(url: URL(fileURLWithPath: "/x/" + "ガイド.txt".decomposedStringWithCanonicalMapping))
        var r = RenameRule(); r.find = "ガイド"; r.replacement = "手引き"
        XCTAssertEqual(r.newName(for: f, offset: 0, digits: 3), "手引き.txt")
    }

    func testDigitsWiden() { var r = RenameRule(); r.digits = 2; r.start = 95; XCTAssertEqual(r.effectiveDigits(count: 10), 3) }

    func testShiftChainAndReversal() throws {
        try make("p_001.txt", "p_002.txt", "p_003.txt", "p_004.txt")
        var r = numbered("p"); r.start = 2
        var b = try Renamer.execute(plan(r))
        XCTAssertEqual(read("p_005.txt"), "p_004.txt"); XCTAssertEqual(read("p_002.txt"), "p_001.txt")
        try Renamer.undo(b)
        b = try Renamer.execute(plan(numbered("p"), asc: false))
        XCTAssertEqual(["p_001.txt", "p_002.txt", "p_003.txt", "p_004.txt"].map(read), ["p_004.txt", "p_003.txt", "p_002.txt", "p_001.txt"])
        XCTAssertEqual(names().count, 4)
        try Renamer.undo(b)
        XCTAssertEqual(read("p_001.txt"), "p_001.txt")
    }

    func testCaseOnlyChange() throws {
        try make("abc.txt")
        var r = RenameRule(); r.find = "abc"; r.replacement = "ABC"
        _ = try Renamer.execute(plan(r))
        XCTAssertEqual(names(), ["ABC.txt"])
    }

    func testProblems() throws {
        try make("a.txt", "b.txt")
        func first(_ f: (inout RenameRule) -> Void) -> PlanRow.Status { var r = RenameRule(); f(&r); return plan(r)[0].status }
        XCTAssertEqual(first { $0.base = .replace; $0.newBase = "x" }, .problem(L("変更後の名前が重複しています", "New name is used more than once")))
        XCTAssertEqual(first { $0.base = .replace }, .problem(L("名前が空になります", "Name would be empty")))
        XCTAssertEqual(first { $0.prefix = "1/2" }, .problem(L("「/」と「:」は使えません", "“/” and “:” cannot be used")))
        XCTAssertEqual(first { $0.prefix = "." }, .problem(L("先頭が「.」だとファイルが見えなくなります", "A leading “.” would hide the file")))
        XCTAssertEqual(first { $0.prefix = String(repeating: "あ", count: 90) }, .problem(L("名前が長すぎます", "Name is too long")))
        XCTAssertEqual(first { $0.find = "a"; $0.replacement = "B" }, .problem(L("同じ名前がすでにあります", "Name already exists")))
    }

    func testNeverOverwritesAndRollsBack() throws {
        try make("a.txt", "b.txt", "c.txt")
        var r = RenameRule(); r.prefix = "x"
        let p = plan(r)
        try make("xc.txt") // 確認のあとに別のファイルが作られた場合
        XCTAssertThrowsError(try Renamer.execute(p))
        XCTAssertEqual(names(), ["a.txt", "b.txt", "c.txt", "xc.txt"])
        XCTAssertEqual(read("xc.txt"), "xc.txt"); XCTAssertEqual(read("c.txt"), "c.txt")
    }

    func testSubfoldersRestart() throws {
        try make("one/a.txt", "one/b.txt", "two/c.txt", "two/.hidden", "top.txt")
        XCTAssertEqual(plan(RenameRule()).map(\.item.name), ["top.txt"])
        var r = numbered("n"); r.restartPerFolder = true
        _ = try Renamer.execute(plan(r, mode: .recursive))
        XCTAssertEqual(names("one"), ["n_001.txt", "n_002.txt"])
        XCTAssertEqual(names("two"), [".hidden", "n_001.txt"])
    }

    func testNestedFoldersThemselves() throws {
        try make("A/B/f.txt")
        let a = dir.appendingPathComponent("A"), b = a.appendingPathComponent("B")
        let items = Scanner.expand([a, b], mode: .itself)
        var r = RenameRule(); r.prefix = "z"
        let batch = try Renamer.execute(makePlan(items, rule: r, listing: Scanner.listing(for: items)))
        XCTAssertEqual(read("zA/zB/f.txt"), "A/B/f.txt")
        XCTAssertEqual(batch.finalPaths[b.path], dir.appendingPathComponent("zA/zB").path)
        try Renamer.undo(batch)
        XCTAssertEqual(read("A/B/f.txt"), "A/B/f.txt")
    }

    func testSortKeys() {
        func f(_ n: String, _ t: Double, _ s: Int64) -> FileItem { FileItem(url: URL(fileURLWithPath: "/x/" + n), created: Date(timeIntervalSince1970: -t), modified: Date(timeIntervalSince1970: t), size: s) }
        let i = [f("b.txt", 1, 9), f("a.zip", 3, 5), f("c.jpg", 2, 7)]
        func s(_ k: SortKey, _ asc: Bool = true) -> String { sortItems(i, by: k, ascending: asc).map { String($0.name.first!) }.joined() }
        XCTAssertEqual([s(.name), s(.name, false), s(.modified), s(.created), s(.size), s(.kind), s(.manual)], ["abc", "cba", "bca", "acb", "acb", "cba", "bac"])
    }

    func photo(_ n: String, _ date: String?, sub: String? = nil, type: String = "public.jpeg") {
        let ctx = CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let d = CGImageDestinationCreateWithURL(dir.appendingPathComponent(n) as CFURL, type as CFString, 1, nil)!
        var exif: [CFString: Any] = [:]
        if let date { exif[kCGImagePropertyExifDateTimeOriginal] = date }
        if let sub { exif[kCGImagePropertyExifSubsecTimeOriginal] = sub }
        CGImageDestinationAddImage(d, ctx.makeImage()!, [kCGImagePropertyExifDictionary: exif] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(d))
    }

    func testCaptureOrder() throws {
        photo("a.jpg", "2026:05:03 10:00:00")
        photo("b.jpg", "2024:01:01 09:00:00", sub: "80")
        photo("c.jpg", "2024:01:01 09:00:00", sub: "05")
        photo("d.heic", "2025:01:01 00:00:00", type: "public.heic")
        photo("y.jpg", nil)
        try make("x.txt")
        let i = CaptureReader.fill(Scanner.expand([dir], mode: .files), cache: [:])
        func s(_ asc: Bool) -> String { sortItems(i, by: .captured, ascending: asc).map(\.stem).joined() }
        XCTAssertEqual(s(true), "cbdaxy")
        XCTAssertEqual(s(false), "adbcxy")
        // 変わっていなければ読み直さず、更新されたら読み直す
        var fake = i[0]; fake.capture = .date(.distantFuture)
        XCTAssertEqual(CaptureReader.fill([i[0]], cache: [fake.id: fake])[0].capture, fake.capture)
        fake.size += 1
        XCTAssertEqual(CaptureReader.fill([i[0]], cache: [fake.id: fake])[0].capture, i[0].capture)
        XCTAssertNil(CaptureReader.parse("0000:00:00 00:00:00", subsec: nil))
        XCTAssertNil(CaptureReader.parse("", subsec: nil))
    }

    func testLargeBatch() throws {
        for i in 0..<3000 { FileManager.default.createFile(atPath: dir.appendingPathComponent("p_\(i).txt").path, contents: nil) }
        let t = Date()
        let b = try Renamer.execute(plan(numbered("p"), asc: false))
        try Renamer.undo(b)
        XCTAssertEqual(names().count, 3000)
        XCTAssertLessThan(Date().timeIntervalSince(t), 20)
    }
}
