import Foundation

/// A versioned JetBrains IDE folder name such as `IntelliJIdea2023.2` or `AndroidStudio2026.1.3`.
struct JetBrainsProductFolder: Sendable, Equatable {
    /// The letters before the version, e.g. `IntelliJIdea`, `PyCharmCE`, `AndroidStudio`.
    let product: String
    let version: EditorVersion

    /// JetBrains versions start with a four-digit year.
    private static let yearDigits = 4

    /// Nil unless the name is letters followed by `YYYY.N[.N...]`.
    init?(folderName: String) {
        guard let versionStart = folderName.firstIndex(where: { $0.isASCII && $0.isNumber }),
              versionStart > folderName.startIndex else { return nil }
        let prefix = folderName[..<versionStart]
        let versionText = folderName[versionStart...]
        guard prefix.allSatisfy({ $0.isASCII && $0.isLetter }),
              let version = EditorVersion(versionText),
              version.components.count >= 2,
              versionText.prefix(while: { $0 != "." }).count == Self.yearDigits else { return nil }
        product = String(prefix)
        self.version = version
    }
}
