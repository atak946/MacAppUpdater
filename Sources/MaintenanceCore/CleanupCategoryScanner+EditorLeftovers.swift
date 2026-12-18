import Foundation

/// `.editorLeftovers`: superseded VS Code-family extension versions and data of older JetBrains IDE versions.
extension CleanupCategoryScanner {
    /// VS Code-family extension folders (relative to home) and the editor each belongs to.
    private static let vscodeExtensionFolders: [(path: String, editor: String)] = [
        (".vscode/extensions", "VS Code"),
        (".vscode-insiders/extensions", "VS Code Insiders"),
        (".vscode-oss/extensions", "VSCodium"),
        (".cursor/extensions", "Cursor"),
        (".windsurf/extensions", "Windsurf"),
    ]

    /// Folders holding one subfolder per JetBrains IDE version, and how each kind is labelled.
    private static let jetBrainsRoots: [(path: String, kind: String)] = [
        ("Library/Application Support/JetBrains", "settings"),
        ("Library/Caches/JetBrains", "caches"),
        ("Library/Logs/JetBrains", "logs"),
    ]

    /// Android Studio keeps its versioned folders under `Google`, next to unrelated Google data.
    private static let androidStudioRoots: [(path: String, kind: String)] = [
        ("Library/Application Support/Google", "settings"),
        ("Library/Caches/Google", "caches"),
        ("Library/Logs/Google", "logs"),
    ]
    private static let androidStudioProductPrefix = "AndroidStudio"

    /// One versioned IDE folder found under a JetBrains or Google root.
    private struct IDEFolder {
        let url: URL
        let folder: JetBrainsProductFolder
        let kind: String
    }

    func editorLeftovers() throws -> [CleanupItem] {
        try vscodeExtensionLeftovers() + jetBrainsLeftovers()
    }

    // MARK: VS Code family

    private func vscodeExtensionLeftovers() throws -> [CleanupItem] {
        try Self.vscodeExtensionFolders.flatMap { entry in
            try staleExtensions(in: locations.url(entry.path), editor: entry.editor)
        }
    }

    /// Older versions of each extension plus folders VS Code marked obsolete; never an active folder.
    private func staleExtensions(in directory: URL, editor: String) throws -> [CleanupItem] {
        let folders = inspector.children(of: directory).filter(inspector.isDirectory)
        guard !folders.isEmpty else { return [] }
        let active = VSCodeExtensionManifest.activeFolderNames(in: directory) ?? []
        let obsolete = VSCodeExtensionManifest.obsoleteFolderNames(in: directory)
        let parsed = folders.compactMap { VSCodeExtensionFolder(folderName: $0.lastPathComponent) }
        let newest = Dictionary(parsed.map { ($0.identifier, $0.version) }, uniquingKeysWith: { max($0, $1) })
        return try folders.compactMap { url in
            try Task.checkCancellation()
            let name = url.lastPathComponent
            guard !active.contains(name) else { return nil }
            let parsedFolder = VSCodeExtensionFolder(folderName: name)
            let isSuperseded = parsedFolder.map { folder in
                newest[folder.identifier].map { folder.version < $0 } ?? false
            } ?? false
            guard isSuperseded || obsolete.contains(name) else { return nil }
            let label = parsedFolder.map { "\($0.displayIdentifier) \($0.version)" } ?? name
            return try makeItem(url, category: .editorLeftovers, displayName: "\(editor) — \(label)")
        }
    }

    // MARK: JetBrains

    /// Every versioned folder of a product except those of its newest version (across settings, caches and logs).
    private func jetBrainsLeftovers() throws -> [CleanupItem] {
        let jetBrains = try ideFolders(roots: Self.jetBrainsRoots, including: { _ in true })
        let androidStudio = try ideFolders(
            roots: Self.androidStudioRoots,
            including: { $0.product.hasPrefix(Self.androidStudioProductPrefix) }
        )
        let folders = jetBrains + androidStudio
        let newest = Dictionary(
            folders.map { ($0.folder.product, $0.folder.version) }, uniquingKeysWith: { max($0, $1) }
        )
        return try folders.compactMap { entry in
            try Task.checkCancellation()
            guard let latest = newest[entry.folder.product], entry.folder.version < latest else { return nil }
            let name = "\(entry.folder.product) \(entry.folder.version) (\(entry.kind))"
            return try makeItem(entry.url, category: .editorLeftovers, displayName: name)
        }
    }

    private func ideFolders(
        roots: [(path: String, kind: String)],
        including isIncluded: (JetBrainsProductFolder) -> Bool
    ) throws -> [IDEFolder] {
        try roots.flatMap { root in
            try inspector.children(of: locations.url(root.path)).filter(inspector.isDirectory).compactMap { url in
                try Task.checkCancellation()
                guard let folder = JetBrainsProductFolder(folderName: url.lastPathComponent),
                      isIncluded(folder) else { return nil }
                return IDEFolder(url: url, folder: folder, kind: root.kind)
            }
        }
    }
}
