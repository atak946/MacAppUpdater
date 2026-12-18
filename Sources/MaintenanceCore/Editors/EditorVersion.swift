import Foundation

/// A dotted numeric version such as `1.2.3` or `2023.2`, compared component by component.
struct EditorVersion: Sendable, Comparable, CustomStringConvertible {
    let components: [Int]

    /// Nil unless `text` is one or more dot-separated runs of ASCII digits.
    init?(_ text: some StringProtocol) {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        let numbers = parts.compactMap { part -> Int? in
            guard !part.isEmpty, part.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
            return Int(part)
        }
        guard !parts.isEmpty, numbers.count == parts.count else { return nil }
        components = numbers
    }

    var description: String { components.map(String.init).joined(separator: ".") }

    /// Missing trailing components count as zero, so `1.2` equals `1.2.0`.
    static func < (lhs: EditorVersion, rhs: EditorVersion) -> Bool {
        compare(lhs, rhs) < 0
    }

    static func == (lhs: EditorVersion, rhs: EditorVersion) -> Bool {
        compare(lhs, rhs) == 0
    }

    private static func compare(_ lhs: EditorVersion, _ rhs: EditorVersion) -> Int {
        let count = max(lhs.components.count, rhs.components.count)
        for index in 0..<count {
            let left = index < lhs.components.count ? lhs.components[index] : 0
            let right = index < rhs.components.count ? rhs.components[index] : 0
            if left != right { return left < right ? -1 : 1 }
        }
        return 0
    }
}
