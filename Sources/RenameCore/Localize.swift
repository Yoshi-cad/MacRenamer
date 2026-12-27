import Foundation

/// 日本語で表示するか。macOS の言語(システム設定でアプリごとに選んだ言語を含む)に従い、日本語以外では英語にする。
public let isJapanese: Bool = {
    #if DEBUG
    if let l = ProcessInfo.processInfo.environment["APP_LANG"] { return l == "ja" }
    #endif
    if Bundle.main.localizations.contains("ja") { return Bundle.main.preferredLocalizations.first == "ja" }
    return Locale.preferredLanguages.first?.hasPrefix("ja") ?? false
}()

/// 画面に出す文言。日本語と英語を並べて書く。
public func L(_ ja: @autoclosure () -> String, _ en: @autoclosure () -> String) -> String { isJapanese ? ja() : en() }

/// 英語の「1 item」「2 items」
public func counted(_ n: Int, _ noun: String) -> String { "\(n) \(noun)\(n == 1 ? "" : "s")" }
