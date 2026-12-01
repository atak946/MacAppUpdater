import AppKit
import SwiftUI

/// The popover shown from the menu bar item.
struct MenuBarView: View {
    let viewModel: UpdatesViewModel
    /// Live CPU / memory / network strip; nil hides it.
    var monitorModel: MonitorModel?

    @Environment(\.openWindow) private var openWindow

    private let width: CGFloat = 340
    private let maxListHeight: CGFloat = 380

    var body: some View {
        VStack(spacing: Theme.Spacing.m) {
            header
            content
                .frame(maxWidth: .infinity)
                .surface(.raised, radius: Theme.Radius.l)
            if let monitorModel {
                MenuBarMonitorStrip(model: monitorModel)
            }
            footer
        }
        .padding(Theme.Spacing.m)
        .padding(.top, Theme.Spacing.xs)
        .frame(width: width)
        .background { AppBackdrop(isAnimated: false).ignoresSafeArea() }
        .environment(\.isOnBackdrop, true)
        .environment(\.colorScheme, .dark)
        .task {
            if viewModel.state == .idle { await viewModel.refresh() }
        }
    }

    // MARK: Header

    private var pendingCount: Int { viewModel.pendingUpdates.count }

    /// Panel title and one status line; the count lives in the sentence, not in a badge.
    private var header: some View {
        HStack(alignment: .center, spacing: Theme.Spacing.s) {
            VStack(alignment: .leading, spacing: 1) {
                Text(headline)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .contentTransition(.numericText())
                    .accessibilityAddTraits(.isHeader)
                statusLine
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .contentTransition(.opacity)
            }
            Spacer(minLength: 0)
            RefreshButton(isBusy: viewModel.isBusy) {
                Task { await viewModel.refresh() }
            }
        }
        .padding(.horizontal, Theme.Spacing.xs)
        .animation(Theme.Motion.content, value: pendingCount)
    }

    /// Matches the list below: "Up to date" with nothing pending, a count otherwise.
    private var headline: String {
        switch pendingCount {
        case 0: String(localized: "Up to date")
        case 1: String(localized: "Update available")
        default: String(localized: "\(pendingCount) updates available")
        }
    }

    @ViewBuilder
    private var statusLine: some View {
        switch viewModel.state {
        case .scanning: Text("Scanning applications…")
        case .checking: Text("Checking for updates…")
        default:
            if let lastChecked = viewModel.lastChecked {
                Text("Checked \(lastChecked, format: .relative(presentation: .named))")
            } else {
                Text("Not checked yet")
            }
        }
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .idle, .scanning, .checking:
            if viewModel.updates.isEmpty {
                PlaceholderView(symbol: nil, tint: Theme.Palette.textSecondary, title: String(localized: "Looking for updates"), message: nil)
            } else {
                updateList
            }
        case .failed(let message):
            PlaceholderView(
                symbol: "exclamationmark.triangle",
                tint: Theme.Palette.warning,
                title: String(localized: "Couldn't check for updates"),
                message: message
            )
        case .loaded:
            if viewModel.updates.isEmpty {
                PlaceholderView(
                    symbol: "checkmark.circle",
                    tint: Theme.Palette.success,
                    title: String(localized: "Everything is up to date"),
                    message: String(localized: "We'll keep checking in the background.")
                )
            } else {
                updateList
            }
        }
    }

    /// Rows separated by hairlines that start after the icon, like the Updates page cards.
    private var updateList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(Array(viewModel.updates.enumerated()), id: \.element.id) { index, update in
                    if index > 0 {
                        GlassDivider(leadingInset: rowDividerInset)
                    }
                    UpdateRowView(update: update, viewModel: viewModel)
                }
            }
            .padding(Theme.Spacing.xs)
        }
        .scrollIndicators(.automatic)
        .frame(maxHeight: maxListHeight)
        .fixedSize(horizontal: false, vertical: true)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous))
    }

    /// Row padding + 40pt icon + spacing of the card row layout.
    private var rowDividerInset: CGFloat { Theme.Spacing.s + 40 + Theme.Spacing.m }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: Theme.Spacing.xs) {
            SettingsLink {
                Image(systemName: "gearshape")
            }
            .buttonStyle(IconButtonStyle())
            .help("Settings")

            Button {
                NSApp.terminate(nil)
            } label: {
                Image(systemName: "power")
            }
            .buttonStyle(IconButtonStyle())
            .help("Quit App Updater")

            // Icon only: next to "Update All" a titled button doesn't fit the panel in longer languages.
            Button {
                openWindow(id: "main")
                NSApp.activate()
            } label: {
                Image(systemName: "macwindow")
            }
            .buttonStyle(IconButtonStyle())
            .help("Open the main window")
            .accessibilityLabel("Open App Updater")

            Spacer(minLength: Theme.Spacing.s)

            if !viewModel.installableUpdates.isEmpty {
                Button {
                    Task { await viewModel.installAll() }
                } label: {
                    Text("Update All")
                }
                .buttonStyle(.primary)
                .fixedSize()
                .keyboardShortcut(.defaultAction)
                .transition(.opacity)
            }
        }
        .animation(Theme.Motion.content, value: viewModel.installableUpdates.isEmpty)
    }
}

// MARK: - Supporting views

/// Compact empty / loading / error state sized for the popover: a quiet glyph, title and message.
private struct PlaceholderView: View {
    let symbol: String?
    let tint: Color
    let title: String
    let message: String?

    var body: some View {
        VStack(spacing: Theme.Spacing.s) {
            Group {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 22, weight: .regular))
                        .foregroundStyle(tint)
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            .frame(height: 28)
            .accessibilityHidden(true)
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.Palette.textPrimary)
                .multilineTextAlignment(.center)
            if let message {
                Text(message)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(4)
            }
        }
        .padding(.horizontal, Theme.Spacing.xl)
        .padding(.vertical, Theme.Spacing.xl)
        .frame(maxWidth: .infinity)
    }
}

/// Refresh glyph, swapped for a small spinner while a check runs.
private struct RefreshButton: View {
    let isBusy: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            if isBusy {
                ProgressView().controlSize(.small).scaleEffect(0.8)
            } else {
                Image(systemName: "arrow.clockwise")
            }
        }
        .buttonStyle(IconButtonStyle())
        .disabled(isBusy)
        .help("Check for updates")
        .accessibilityLabel("Check for updates")
        .keyboardShortcut("r")
    }
}

/// Borderless toolbar-style icon button: secondary glyph, flat neutral fill on hover and press.
struct IconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        IconButtonBody(configuration: configuration)
    }

    private struct IconButtonBody: View {
        let configuration: ButtonStyleConfiguration
        @State private var isHovered = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(foreground)
                .frame(width: 30, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous)
                        .fill(fill)
                )
                .animation(Theme.Motion.hover, value: isHovered)
                .onHover { isHovered = $0 }
                .contentShape(Rectangle())
        }

        private var foreground: Color {
            guard isEnabled else { return Theme.Palette.textSecondary.opacity(0.35) }
            return isHovered || configuration.isPressed ? Theme.Palette.textPrimary : Theme.Palette.textSecondary
        }

        private var fill: Color {
            guard isEnabled else { return .clear }
            if configuration.isPressed { return Theme.Palette.pressedFill }
            return isHovered ? Theme.Palette.hoverFill : .clear
        }
    }
}
