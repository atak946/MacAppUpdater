import SwiftUI

/// The README screenshots: which real view each one draws, and at what size.
@MainActor
enum ScreenshotPlan {
    struct Shot {
        let name: String
        /// Points; nil sizes the view to fit (the menu bar panel).
        let size: CGSize?
        /// Points the page is scrolled down first, for sections below the fold; clamped to the end.
        var scrollOffset: CGFloat = 0
        /// Drawn inside a real titled window (traffic lights, rounded corners), like the demo's window.
        var hasWindowChrome = false
        let content: @MainActor (DemoStage) -> AnyView
    }

    /// The demo window (docs/ideas/ui-redesign: `.window { width: 1200px; height: 800px }`).
    static let windowSize = CGSize(width: 1200, height: 800)
    static let scale: CGFloat = 2

    static var shots: [Shot] {
        [
            page("hero", .overview),
            page("overview-lower", .overview, scrollOffset: .greatestFiniteMagnitude),
            page("updates", .updates),
            Shot(name: "menubar", size: nil) { stage in
                AnyView(MenuBarView(viewModel: stage.menuBarViewModel, monitorModel: stage.monitorModel))
            },
            page("system", .system),
            page("system-lower", .system, scrollOffset: .greatestFiniteMagnitude),
            page("processes", .processes),
            page("cleanup", .cleanup),
        ] + DemoCleanupState.allCases.map(cleanupShot) + [
            page("diskusage", .diskUsage),
            insightsShot(.report),
            insightsShot(.clear),
            insightsShot(.report, name: "insights-lower", scrollOffset: .greatestFiniteMagnitude),
            coverageShot("coverage", .coverage),
            coverageShot("coverage-lists", .coverage, scrollOffset: .greatestFiniteMagnitude),
            coverageShot("coverage-excluded", .excluded),
            page("security", .security),
            page("security-lower", .security, scrollOffset: .greatestFiniteMagnitude),
        ] + DemoFormulaeState.allCases.map(formulaeShot) + [
            page("allapps", .allApps),
            Shot(name: "uninstall", size: CGSize(width: 540, height: 690)) { stage in
                DemoApplicationsFixtures.uninstallSheet(stage: stage)
            },
            Shot(name: "missing", size: CGSize(width: 600, height: 560)) { _ in
                DemoApplicationsFixtures.missingAppsSheet()
            },
            page("history", .history),
            page("startup", .startup),
            page("source-sparkle", .source(.sparkle)),
        ]
    }

    private static func cleanupShot(_ state: DemoCleanupState) -> Shot {
        window("cleanup-\(state.rawValue)", .cleanup, cleanup: { $0.cleanupModel(state) }, decorate: { view, _ in
            AnyView(view.environment(\.cleanupStartsConfirming, state == .confirm))
        })
    }

    private static func formulaeShot(_ state: DemoFormulaeState) -> Shot {
        window("commandlinetools-\(state.rawValue)", .commandLineTools, formulae: { $0.formulaeModel(state) })
    }

    private static func insightsShot(
        _ state: DemoInsightsFixtures.State, name: String? = nil, scrollOffset: CGFloat = 0
    ) -> Shot {
        window(name ?? "insights-\(state.rawValue)", .insights, scrollOffset: scrollOffset, decorate: { view, stage in
            if let report = stage.viewModel.insights {
                DemoInsightsFixtures.seedDismissals(state, report: report, in: stage.environment.defaults)
            }
            return AnyView(view)
        })
    }

    private static func coverageShot(_ name: String, _ item: SidebarItem, scrollOffset: CGFloat = 0) -> Shot {
        window(name, item, scrollOffset: scrollOffset, decorate: { view, _ in
            AnyView(view.environment(\.coverageDemoData, DemoCoverageFixtures.data()))
        })
    }

    private static func page(_ name: String, _ item: SidebarItem, scrollOffset: CGFloat = 0) -> Shot {
        window(name, item, scrollOffset: scrollOffset)
    }

    /// The main window on `item`, with the stage's models; `cleanup`/`formulae` swap in a state's own model.
    private static func window(
        _ name: String, _ item: SidebarItem, scrollOffset: CGFloat = 0,
        cleanup: @escaping @MainActor (DemoStage) -> CleanupModel = { $0.cleanupModel },
        formulae: @escaping @MainActor (DemoStage) -> FormulaeModel = { $0.formulaeModel },
        decorate: @escaping @MainActor (AnyView, DemoStage) -> AnyView = { view, _ in view }
    ) -> Shot {
        Shot(name: name, size: windowSize, scrollOffset: scrollOffset, hasWindowChrome: true) { stage in
            let view = AnyView(MainWindowView(
                viewModel: stage.viewModel,
                formulaeModel: formulae(stage),
                cleanupModel: cleanup(stage),
                startupModel: stage.startupModel,
                diskUsageModel: stage.diskUsageModel,
                securityModel: stage.securityModel,
                monitorModel: stage.monitorModel,
                migrationModel: stage.migrationModel,
                initialSelection: item
            )
            .defaultAppStorage(stage.environment.defaults))
            return decorate(view, stage)
        }
    }
}
