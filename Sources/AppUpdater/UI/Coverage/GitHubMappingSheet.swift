import AppKit
import AppUpdaterCore
import os
import SwiftUI

/// Everything `GitHubMappingsView` needs, handed from the composition root to the main window.
struct GitHubMappingDependencies {
    let store: GitHubRepositoryStore
    let tokenStore: any TokenStoring
    let onMappingsChange: (GitHubRepositoryMappings) -> Void
}

/// Coverage › "Map to GitHub…" (demo `#map-sheet`): app, repository, a preview of the result,
/// the token state and "Manage all mappings…" for the full Settings list.
struct GitHubMappingSheet: View {
    let app: InstalledApp
    let installedApps: [InstalledApp]
    let dependencies: GitHubMappingDependencies

    @Environment(\.dismiss) private var dismiss
    @State private var repository = ""
    @State private var saveError: String?
    @State private var isManagingAll = false
    @FocusState private var isRepositoryFocused: Bool

    private let logger = Logger(subsystem: "com.macappupdater", category: "GitHubMappingSheet")
    private static let labelWidth: CGFloat = 92

    var body: some View {
        Group {
            if isManagingAll {
                allMappings
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    fields.padding(EdgeInsets(top: 4, leading: 20, bottom: 16, trailing: 20))
                    footer
                }
                .frame(width: 520)
            }
        }
        .background(Theme.Palette.surface)
        .onAppear(perform: prefill)
    }

    // MARK: Sections

    private var header: some View {
        HStack(spacing: 12) {
            CoverageAppIcon(image: NSWorkspace.shared.icon(forFile: app.url.path), size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text("Map \(app.name) to GitHub")
                    .font(.system(size: 15, weight: .semibold))
                    .tracking(-0.15)
                Text("Its releases are then checked like any other update source.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.Palette.textSecondary)
            }
        }
        .padding(EdgeInsets(top: 18, leading: 20, bottom: 14, trailing: 20))
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: 10) {
            field(String(localized: "App")) {
                inputBox(isFocused: false) {
                    CoverageAppIcon(image: NSWorkspace.shared.icon(forFile: app.url.path), size: 16)
                    Text(app.name)
                    Spacer(minLength: 6)
                    Text(app.bundleIdentifier)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Theme.Palette.textTertiary)
                        .lineLimit(1)
                }
            }
            field(String(localized: "Repository")) {
                inputBox(isFocused: isRepositoryFocused) {
                    Image(systemName: "chevron.left.forwardslash.chevron.right")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.Palette.textTertiary)
                    TextField(String(localized: "owner/repo"), text: $repository)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5, design: .monospaced))
                        .focused($isRepositoryFocused)
                        .onSubmit(map)
                }
            }
            GitHubMappingPreview(
                input: repository, normalized: normalized, installedVersion: app.shortVersion,
                isSuggested: normalized != nil && normalized == GitHubRepositoryMappings.suggestion(for: app.bundleIdentifier),
                error: saveError
            )
            .padding(.leading, Self.labelWidth + 12)
            .padding(.bottom, 2)
            field(String(localized: "Token")) { GitHubMappingTokenRow(tokenStore: dependencies.tokenStore) }
            HStack(spacing: 6) {
                Image(systemName: "info.circle").font(.system(size: 11))
                Text("A token raises GitHub’s limit from 60 to 5,000 checks an hour.")
            }
            .font(.system(size: 11.5))
            .foregroundStyle(Theme.Palette.textTertiary)
            .padding(.leading, Self.labelWidth + 12)
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Button("Manage all mappings…") { isManagingAll = true }
                .buttonStyle(.plainText)
                .controlSize(.small)
            Spacer(minLength: 0)
            Button("Cancel") { dismiss() }
                .buttonStyle(.secondary)
                .keyboardShortcut(.cancelAction)
            Button("Map Repository", action: map)
                .buttonStyle(.primary)
                .keyboardShortcut(.defaultAction)
                .disabled(normalized == nil)
        }
        .padding(EdgeInsets(top: 12, leading: 20, bottom: 14, trailing: 20))
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }

    private var allMappings: some View {
        VStack(spacing: 0) {
            GitHubMappingsView(
                store: dependencies.store,
                tokenStore: dependencies.tokenStore,
                installedApps: installedApps,
                onMappingsChange: dependencies.onMappingsChange,
                initialBundleID: app.bundleIdentifier
            )
            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(.primary)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(EdgeInsets(top: 12, leading: 20, bottom: 14, trailing: 20))
            .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
        }
        .frame(width: 540, height: 480)
    }

    // MARK: Pieces

    private func field<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 12) {
            Text(label)
                .foregroundStyle(Theme.Palette.textSecondary)
                .frame(width: Self.labelWidth, alignment: .trailing)
            content().frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.system(size: 12.5))
    }

    /// `.input` / `.input.focus`.
    private func inputBox<Content: View>(isFocused: Bool, @ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        return HStack(spacing: 6) { content() }
            .foregroundStyle(Theme.Palette.textPrimary)
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(shape.fill(Theme.Palette.control))
            .overlay(shape.strokeBorder(isFocused ? Theme.Palette.brand : Theme.Palette.controlLine, lineWidth: 0.5))
            .background(shape.stroke(isFocused ? Theme.Palette.focusRing : .clear, lineWidth: 6))
    }

    // MARK: Actions

    private var normalized: String? { GitHubRepositoryMappings.normalizedRepository(repository) }

    private func prefill() {
        let mappings = dependencies.store.load()
        repository = mappings.repository(for: app.bundleIdentifier)
            ?? GitHubRepositoryMappings.suggestion(for: app.bundleIdentifier) ?? ""
        isRepositoryFocused = true
    }

    private func map() {
        guard normalized != nil else { return }
        do {
            let updated = try dependencies.store.load().adding(repository: repository, for: app.bundleIdentifier)
            try dependencies.store.save(updated)
            dependencies.onMappingsChange(updated)
            dismiss()
        } catch {
            logger.error("Saving the GitHub mapping failed: \(error.localizedDescription, privacy: .public)")
            saveError = error.localizedDescription
        }
    }
}
