import AppUpdaterCore
import Foundation

/// The Command Line Tools page's demo states (docs/ideas/ui-redesign/pages/commandlinetools.html),
/// each on its own model so one render doesn't disturb another.
enum DemoFormulaeState: String, CaseIterable {
    case running, idle, loading, uptodate, failed, nobrew
}

/// Formulae and brew output from the demo page.
enum DemoFormulaeFixtures {
    static let formulae: [OutdatedFormula] = [
        formula("git", "2.47.0", "2.47.1"),
        formula("node", "23.1.0", "23.3.0"),
        formula("python@3.13", "3.13.0", "3.13.1"),
        formula("openssl@3", "3.3.2", "3.4.0"),
        formula("gh", "2.62.0", "2.63.1"),
        formula("pnpm", "9.14.2", "9.14.4"),
        formula("ffmpeg", "7.1", "7.1_3", pinned: true),
        formula("postgresql@16", "16.4", "16.6", pinned: true),
    ]

    static let gitLog = [
        "==> Upgrading git",
        "  2.47.0 -> 2.47.1",
        "==> Pouring git--2.47.1.arm64_sequoia.bottle.tar.gz",
        "🍺  /opt/homebrew/Cellar/git/2.47.1: 1,688 files, 54.2MB",
    ]

    static let nodeLog = [
        "==> Fetching downloads for: node",
        "Downloading https://ghcr.io/v2/homebrew/core/node/manifests/23.3.0",
        "Already downloaded: ~/Library/Caches/Homebrew/downloads/7c1f…--node-23.3.0.bottle_manifest.json",
        "Downloading https://ghcr.io/v2/homebrew/core/node/blobs/sha256:4be1e0…",
        "######################################################################## 100.0%",
        "==> Upgrading node",
        "  23.1.0 -> 23.3.0",
        "==> Pouring node--23.3.0.arm64_sequoia.bottle.tar.gz",
    ]

    static let pnpmLog = [
        "==> Upgrading pnpm",
        "  9.14.2 -> 9.14.4",
        "==> Pouring pnpm--9.14.4.all.bottle.tar.gz",
        "Error: Permission denied @ apply2files - /opt/homebrew/lib/node_modules/pnpm/dist",
    ]

    static let pnpmError = "Permission denied @ apply2files — /opt/homebrew/lib/node_modules/pnpm"
    static let checkError = """
        Error: Another active Homebrew update process is already in progress.
        Please wait for it to finish or terminate it to continue.
        """

    private static func formula(_ name: String, _ from: String, _ to: String, pinned: Bool = false) -> OutdatedFormula {
        OutdatedFormula(name: name, installedVersions: [from], currentVersion: to, pinned: pinned)
    }
}

struct DemoFormulaeError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// Plays brew back for the demo: git finishes, node stays in flight, pnpm fails.
struct DemoFormulaeHomebrew: HomebrewFormulaManaging {
    let state: DemoFormulaeState

    var isAvailable: Bool { state != .nobrew }

    func homebrewVersion() async -> String? { state == .nobrew ? nil : "4.4.9" }

    func outdatedFormulae() async throws -> [OutdatedFormula] {
        switch state {
        case .loading:
            try await Task.sleep(for: .seconds(3600))
            return []
        case .uptodate:
            return []
        case .failed:
            throw DemoFormulaeError(message: DemoFormulaeFixtures.checkError)
        case .running, .idle, .nobrew:
            return DemoFormulaeFixtures.formulae
        }
    }

    func upgrade(_ name: String) async throws {
        try await upgrade(name) { _ in }
    }

    func upgrade(_ name: String, onLine: @escaping @Sendable (String) -> Void) async throws {
        switch name {
        case "git":
            DemoFormulaeFixtures.gitLog.forEach(onLine)
        case "node":
            DemoFormulaeFixtures.nodeLog.forEach(onLine)
            try await Task.sleep(for: .seconds(3600))
        case "pnpm":
            DemoFormulaeFixtures.pnpmLog.forEach(onLine)
            throw DemoFormulaeError(message: DemoFormulaeFixtures.pnpmError)
        default:
            try await Task.sleep(for: .seconds(3600))
        }
    }
}

@MainActor
extension DemoStage {
    /// A Command Line Tools model already in `state`, like the demo's state switch.
    func formulaeModel(_ state: DemoFormulaeState) -> FormulaeModel {
        let model = FormulaeModel(homebrew: DemoFormulaeHomebrew(state: state))
        switch state {
        case .running:
            Task {
                await model.refresh()
                let pick = { (name: String) in model.formulae.first { $0.name == name } }
                if let pnpm = pick("pnpm") { await model.upgrade(pnpm) }
                for name in ["git", "node", "python@3.13", "openssl@3"] {
                    if let formula = pick(name) { model.toggleSelection(formula) }
                }
                await model.upgradeSelected()
            }
        case .idle:
            Task {
                await model.refresh()
                for formula in model.formulae where ["gh", "pnpm"].contains(formula.name) {
                    model.toggleSelection(formula)
                }
            }
        case .loading, .uptodate, .failed, .nobrew:
            Task { await model.refresh() }
        }
        return model
    }
}
