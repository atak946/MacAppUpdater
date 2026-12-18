import Foundation

/// `.aiModels`: downloaded local AI models, one item per model. Never selected by default.
extension CleanupCategoryScanner {
    /// Hugging Face cache folder prefixes and the label each kind is shown with.
    private static let huggingFaceKinds: [(prefix: String, label: String)] = [
        ("models--", "Hugging Face"),
        ("datasets--", "Hugging Face dataset"),
    ]

    func aiModels() throws -> [CleanupItem] {
        try huggingFaceModels() + ollamaModels() + lmStudioModels()
    }

    // MARK: Hugging Face

    /// `~/.cache/huggingface/hub/models--<org>--<name>` becomes "Hugging Face — org/name".
    private func huggingFaceModels() throws -> [CleanupItem] {
        let hub = locations.url(CleanupLocations.huggingFaceHub)
        return try inspector.children(of: hub).filter(inspector.isDirectory).compactMap { folder in
            try Task.checkCancellation()
            guard let name = Self.huggingFaceDisplayName(folder.lastPathComponent) else { return nil }
            return try makeItem(folder, category: .aiModels, displayName: name)
        }
    }

    /// "models--org--name" → "Hugging Face — org/name"; nil for other folders (`blobs`, lock files...).
    static func huggingFaceDisplayName(_ folderName: String) -> String? {
        guard let kind = huggingFaceKinds.first(where: { folderName.hasPrefix($0.prefix) }) else { return nil }
        let repository = folderName.dropFirst(kind.prefix.count).replacingOccurrences(of: "--", with: "/")
        guard !repository.isEmpty else { return nil }
        return "\(kind.label) — \(repository)"
    }

    // MARK: Ollama

    /// Ollama shares blobs between models, so the whole store is one item.
    private func ollamaModels() throws -> [CleanupItem] {
        let store = locations.url(CleanupLocations.ollamaModels)
        guard inspector.isDirectory(store),
              let item = try makeItem(store, category: .aiModels, displayName: "Ollama — all models") else { return [] }
        return [item]
    }

    // MARK: LM Studio

    /// `<models>/<publisher>/<model>` becomes "LM Studio — publisher/model".
    private func lmStudioModels() throws -> [CleanupItem] {
        try CleanupLocations.lmStudioModels.flatMap { relativePath -> [CleanupItem] in
            let root = locations.url(relativePath)
            // The legacy folder is often a symlink to the current one; skip it to avoid double reporting.
            guard !inspector.isSymbolicLink(root), !inspector.isSymbolicLink(root.deletingLastPathComponent()) else {
                return []
            }
            return try inspector.children(of: root).filter(inspector.isDirectory).flatMap { publisher -> [CleanupItem] in
                try inspector.children(of: publisher).filter(inspector.isDirectory).compactMap { model -> CleanupItem? in
                    try Task.checkCancellation()
                    let name = "LM Studio — \(publisher.lastPathComponent)/\(model.lastPathComponent)"
                    return try makeItem(model, category: .aiModels, displayName: name)
                }
            }
        }
    }
}
