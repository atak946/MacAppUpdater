import AppUpdaterCore
import SwiftUI

/// Translucent sidebar from the Premium Mac demo: traffic-light strip with the sidebar toggle,
/// three titled groups, accent outline glyphs, and the startup-disk meter with the last check below.
struct GlassSidebar: View {
    let viewModel: UpdatesViewModel
    let formulaeModel: FormulaeModel
    var securityModel: SecurityModel?
    @Binding var selection: SidebarItem?
    /// Collapses the sidebar (button next to the traffic lights).
    var onToggleSidebar: () -> Void = {}

    @Namespace private var selectionNamespace
    @State private var volume: VolumeCapacity?

    /// Room for the traffic lights in the hidden title bar.
    private static let titleBarHeight: CGFloat = 52

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Traffic lights sit on the left of this strip; the sidebar toggle on the right, like the demo.
            HStack {
                Spacer()
                Button(action: onToggleSidebar) { Image(systemName: "sidebar.left") }
                    .buttonStyle(IconButtonStyle())
                    .help("Hide Sidebar (⌃⌘S)")
                    .keyboardShortcut("s", modifiers: [.control, .command])
            }
            .padding(.trailing, 2)
            .frame(height: Self.titleBarHeight)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    row(.overview)
                    section(String(localized: "Library"))
                    // Apps and command line tools, like the Updates page lists them.
                    row(.updates, count: viewModel.pendingUpdates.count + formulaeModel.upgradable.count)
                    row(.allApps, count: viewModel.installedApps.count)
                    row(.commandLineTools, count: formulaeModel.upgradable.count)
                    row(.insights)
                    row(.coverage)
                    row(.history)
                    section(String(localized: "Maintenance"))
                    row(.cleanup)
                    row(.diskUsage)
                    row(.startup)
                    row(.security, count: securityModel?.findings(in: .needsAction).count ?? 0, isAlert: true)
                    section(String(localized: "Monitor"))
                    row(.system)
                    row(.processes)
                }
            }
            .scrollIndicators(.never)
            footer
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 12)
        // Translucent like Finder's sidebar: the desktop shows through, softly blurred.
        .background {
            ZStack {
                VisualEffectBackground(material: .sidebar)
                Theme.Palette.sidebar
            }
            .ignoresSafeArea()
        }
        .overlay(alignment: .trailing) {
            Rectangle().fill(Theme.Palette.sidebarLine).frame(width: 0.5).ignoresSafeArea()
        }
    }

    // MARK: Rows

    private func section(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .tracking(0.11)
            .foregroundStyle(Theme.Palette.textTertiary)
            .padding(.horizontal, 10)
            .padding(.top, 14)
            .padding(.bottom, 4)
    }

    private func row(_ item: SidebarItem, count: Int = 0, isAlert: Bool = false) -> some View {
        SidebarRow(
            item: item,
            count: count,
            isAlert: isAlert,
            isSelected: (selection ?? .overview) == item,
            namespace: selectionNamespace
        ) {
            withAnimation(Theme.Motion.content) { selection = item }
        }
    }

    // MARK: Footer

    /// Demo `.disk-meter`: volume name and free space, a 4 pt usage bar, then the last check.
    private var footer: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let volume {
                HStack {
                    Text(volume.name).fontWeight(.medium).foregroundStyle(Theme.Palette.textPrimary).lineLimit(1)
                    Spacer()
                    Text("\(CleanupFormat.roundedBytes(volume.availableBytes)) free").lineLimit(1).fixedSize()
                }
                .padding(.bottom, 6)
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.Palette.track)
                        Capsule()
                            .fill(volume.usedFraction > 0.9 ? Theme.Palette.danger : Theme.Palette.textSecondary)
                            .frame(width: proxy.size.width * volume.usedFraction)
                    }
                }
                .frame(height: 4)
                .help(String(localized: "\(CleanupFormat.roundedBytes(volume.availableBytes)) of \(CleanupFormat.roundedBytes(volume.totalBytes)) free"))
            }
            HStack(spacing: 6) {
                Circle().fill(statusTint).frame(width: 6, height: 6)
                Text(statusText).lineLimit(1)
            }
            .padding(.top, 10)
        }
        .font(.system(size: 11.5).monospacedDigit())
        .foregroundStyle(Theme.Palette.textSecondary)
        .padding(.horizontal, 10)
        .padding(.top, 10)
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
        .padding(.horizontal, 6)
        .task {
            volume = VolumeCapacity.startupVolume()
        }
    }

    private var statusTint: Color {
        switch viewModel.state {
        case .failed: Theme.Palette.danger
        case .scanning, .checking: Theme.Palette.warning
        default: Theme.Palette.success
        }
    }

    private var statusText: String {
        switch viewModel.state {
        case .failed: String(localized: "Last check failed")
        case .scanning, .checking: String(localized: "Checking for updates…")
        default:
            if let lastChecked = viewModel.lastChecked {
                String(localized: "Checked \(lastChecked.formatted(.relative(presentation: .named)))")
            } else {
                String(localized: "Not checked yet")
            }
        }
    }
}

/// One navigation row (demo `.nav a`): 28 pt, accent glyph, count on the right; the selection
/// fill slides between rows via a matched geometry effect.
private struct SidebarRow: View {
    let item: SidebarItem
    let count: Int
    let isAlert: Bool
    let isSelected: Bool
    let namespace: Namespace.ID
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: item.symbol)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(Theme.Palette.brand)
                    .frame(width: 16, height: 16)
                Text(item.title)
                    .font(.system(size: 13, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if count > 0 { badge }
            }
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background { background }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private var background: some View {
        if isSelected {
            RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous)
                .fill(Theme.Palette.sidebarSelection)
                .matchedGeometryEffect(id: "selection", in: namespace)
        }
    }

    private var badge: some View {
        Text("\(count)")
            .font(.system(size: 12, weight: isAlert ? .semibold : .regular).monospacedDigit())
            .foregroundStyle(isAlert ? Theme.Palette.danger : Theme.Palette.textSecondary)
            .contentTransition(.numericText())
    }
}
