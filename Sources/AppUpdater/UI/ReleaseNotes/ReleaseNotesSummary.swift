import AppUpdaterCore
import Foundation

/// The first few points of a release, as short plain-text lines for the hover preview:
/// list items when the notes have them, otherwise their first paragraphs.
enum ReleaseNotesSummary {
    static let defaultLimit = 3
    private static let maxLength = 180

    static func highlights(from content: ReleaseNotesContent, limit: Int = defaultLimit) -> [String] {
        let lines: [String]
        switch content {
        case .html(let html, _): lines = htmlLines(html)
        case .markdown(let markdown): lines = markdownLines(markdown)
        case .plainText(let text): lines = textLines(text)
        case .empty: lines = []
        }
        return Array(lines.prefix(limit)).map(shorten)
    }

    // MARK: Markdown and text

    private static func markdownLines(_ markdown: String) -> [String] {
        let rows = markdown.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
        let items = rows.compactMap(listItem).map(stripMarkdown).filter { !$0.isEmpty }
        if !items.isEmpty { return items }
        return rows.filter { !$0.isEmpty && !$0.hasPrefix("#") }.map(stripMarkdown).filter { !$0.isEmpty }
    }

    private static func textLines(_ text: String) -> [String] {
        let rows = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
        let items = rows.compactMap(listItem)
        return items.isEmpty ? rows.filter { !$0.isEmpty } : items
    }

    /// "- Foo", "* Foo", "+ Foo", "• Foo" or "1. Foo" → "Foo".
    private static func listItem(_ row: String) -> String? {
        for marker in ["- ", "* ", "+ ", "• "] where row.hasPrefix(marker) {
            return String(row.dropFirst(marker.count)).trimmingCharacters(in: .whitespaces)
        }
        guard let dot = row.firstIndex(of: "."), row[..<dot].allSatisfy(\.isNumber), !row[..<dot].isEmpty else { return nil }
        return String(row[row.index(after: dot)...]).trimmingCharacters(in: .whitespaces)
    }

    /// Drops emphasis, inline code ticks and link targets: "[Foo](url)" → "Foo".
    private static func stripMarkdown(_ line: String) -> String {
        var text = line.replacingOccurrences(of: #"\[([^\]]*)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
        text = text.replacingOccurrences(of: #"[*_`]+"#, with: "", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespaces)
    }

    // MARK: HTML

    private static func htmlLines(_ html: String) -> [String] {
        let items = matches(of: #"(?is)<li[^>]*>(.*?)</li>"#, in: html).map(plainText).filter { !$0.isEmpty }
        if !items.isEmpty { return items }
        let paragraphs = matches(of: #"(?is)<p[^>]*>(.*?)</p>"#, in: html).map(plainText).filter { !$0.isEmpty }
        if !paragraphs.isEmpty { return paragraphs }
        return plainText(html).components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    private static func matches(of pattern: String, in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            Range(match.range(at: 1), in: text).map { String(text[$0]) }
        }
    }

    private static func plainText(_ html: String) -> String {
        var text = html.replacingOccurrences(of: #"(?is)<(script|style)[^>]*>.*?</\1>"#, with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: #"(?i)<br\s*/?>|</(p|div|h\d)>"#, with: "\n", options: .regularExpression)
        text = text.replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
        let entities = ["&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&apos;": "'", "&nbsp;": " "]
        for (entity, value) in entities { text = text.replacingOccurrences(of: entity, with: value) }
        return text.replacingOccurrences(of: #"[ \t]+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func shorten(_ line: String) -> String {
        guard line.count > maxLength else { return line }
        return String(line.prefix(maxLength - 1)).trimmingCharacters(in: .whitespaces) + "…"
    }
}
