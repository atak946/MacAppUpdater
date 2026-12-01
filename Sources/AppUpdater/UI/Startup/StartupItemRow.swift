import AppKit
import MaintenanceCore
import SwiftUI

/// Demo `.st-head, .srow` grid: 32 | name | 26 | 104 | 118 | 34, gap 12, 14 pt side padding.
enum StartupListMetrics {
    static let icon: CGFloat = 32
    static let reveal: CGFloat = 26
    static let kind: CGFloat = 104
    static let signer: CGFloat = 118
    static let toggle: CGFloat = 34
    static let gap: CGFloat = 12
    static let rowHorizontal: CGFloat = 14
    static let rowHeight: CGFloat = 52
    /// `.srow + .srow::before { left: 58px }`.
    static let dividerInset: CGFloat = 58
}

/// `.srow`: icon, name over trigger and label, reveal button on hover, kind, signer and the switch.
struct StartupItemRow: View {
    let item: StartupItem
    let icon: NSImage?
    let isPending: Bool
    let isSelected: Bool
    let showsSeparator: Bool
    let onSelect: () -> Void
    let onToggle: (Bool) -> Void
    let onReveal: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: StartupListMetrics.gap) {
            StartupItemIcon(item: item, icon: icon, size: StartupListMetrics.icon)
                .opacity(item.isEnabled ? 1 : 0.55)
            nameColumn.frame(maxWidth: .infinity, alignment: .leading)
            HoverIconButton(symbol: "arrow.up.forward.square", help: String(localized: "Reveal in Finder"), action: onReveal)
                .opacity(isHovered || isSelected ? 1 : 0)
                .frame(width: StartupListMetrics.reveal)
            kindLabel.frame(width: StartupListMetrics.kind, alignment: .leading)
            StartupSignerPill(item: item).frame(width: StartupListMetrics.signer, alignment: .leading)
            toggle.frame(width: StartupListMetrics.toggle, alignment: .trailing)
        }
        .padding(.horizontal, StartupListMetrics.rowHorizontal)
        .frame(height: StartupListMetrics.rowHeight)
        .background(background)
        .overlay(alignment: .top) {
            if showsSeparator && !isHovered && !isSelected { DemoRowSeparator(leading: StartupListMetrics.dividerInset) }
        }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture(perform: onSelect)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var background: Color {
        if isSelected { return Theme.Palette.selectionFill }
        return isHovered ? Theme.Palette.hoverFill : .clear
    }

    private var nameColumn: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(item.displayName)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(item.isEnabled ? Theme.Palette.textPrimary : Theme.Palette.textSecondary)
                .lineLimit(1)
            subtitle.lineLimit(1).truncationMode(.tail)
        }
        .help(item.executableURL?.path ?? String(localized: "No executable"))
    }

    @ViewBuilder
    private var subtitle: some View {
        if item.isMissingExecutable {
            HStack(spacing: 5) {
                Image(systemName: "questionmark.circle").font(.system(size: 10.5, weight: .medium))
                Text(missingText)
            }
            .font(.system(size: 11.5))
            .foregroundStyle(Theme.Palette.warning)
        } else {
            (Text(verbatim: "\(item.triggerDescription) · ")
                + Text(verbatim: item.label).font(.system(size: 11, design: .monospaced)))
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.Palette.textSecondary)
        }
    }

    private var missingText: String {
        if let app = item.appName { return String(localized: "\(app) was removed · executable missing") }
        return String(localized: "Executable missing")
    }

    private var kindLabel: some View {
        HStack(spacing: 4) {
            Text(item.kind.title)
            if item.requiresAdmin && !item.isAppleItem {
                Image(systemName: "lock")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .help(String(localized: "Changing it needs your administrator password."))
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(Theme.Palette.textSecondary)
        .lineLimit(1)
    }

    @ViewBuilder
    private var toggle: some View {
        if isPending {
            StartupSpinner().help(String(localized: "Waiting for launchctl…"))
        } else {
            GlassToggle(isOn: item.isEnabled, isLocked: !item.isControllable, onChange: onToggle)
                .help(toggleHelp)
        }
    }

    private var toggleHelp: String {
        if item.isAppleItem { return String(localized: "Part of macOS — shown read-only.") }
        if item.requiresAdmin {
            return String(localized: "System daemon — macOS asks for your administrator password to change it.")
        }
        return item.isEnabled ? String(localized: "Disable at login") : String(localized: "Enable at login")
    }
}

// MARK: - Icon

/// App icon when the job belongs to an app, else `.glyph` (a package, or gears for macOS jobs).
struct StartupItemIcon: View {
    let item: StartupItem
    let icon: NSImage?
    let size: CGFloat
    var tint: Color = Theme.Palette.textSecondary

    var body: some View {
        if let icon {
            Image(nsImage: icon).resizable().interpolation(.high).frame(width: size, height: size)
        } else {
            DemoGlyph(symbol: item.glyphSymbol, size: size, tint: tint).accessibilityHidden(true)
        }
    }
}

// MARK: - Column header

/// `.st-head`: 30 pt, the sorted column in the primary label colour with a small chevron.
struct StartupColumnHeader: View {
    let sort: StartupSort

    var body: some View {
        HStack(spacing: StartupListMetrics.gap) {
            Color.clear.frame(width: StartupListMetrics.icon, height: 1)
            title(String(localized: "Name"), isSorted: sort == .name)
                .frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: StartupListMetrics.reveal, height: 1)
            title(String(localized: "Kind"), isSorted: sort == .kind)
                .frame(width: StartupListMetrics.kind, alignment: .leading)
            Text("Signed by").frame(width: StartupListMetrics.signer, alignment: .leading)
            Text("On").frame(width: StartupListMetrics.toggle, alignment: .trailing)
        }
        .font(.system(size: 11.5, weight: .medium))
        .foregroundStyle(Theme.Palette.textSecondary)
        .lineLimit(1)
        .padding(.horizontal, StartupListMetrics.rowHorizontal)
        .frame(height: 30)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func title(_ text: String, isSorted: Bool) -> some View {
        if isSorted {
            HStack(spacing: 3) {
                Text(text)
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
            }
            .foregroundStyle(Theme.Palette.textPrimary)
        } else {
            Text(text)
        }
    }
}

// MARK: - Toggle

/// Demo `.toggle`: 26 × 15 switch, accent when on, translucent graphite when off; dims when locked.
struct GlassToggle: View {
    let isOn: Bool
    var isLocked = false
    let onChange: (Bool) -> Void

    private static let size = CGSize(width: 26, height: 15)
    private static let offTrack = Color(red: 127 / 255, green: 127 / 255, blue: 135 / 255).opacity(0.32)

    var body: some View {
        Button { onChange(!isOn) } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule().fill(isOn ? Theme.Palette.brand : Self.offTrack)
                Circle()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.3), radius: 0.75, y: 0.5)
                    .frame(width: 12, height: 12)
                    .padding(1.5)
            }
            .frame(width: Self.size.width, height: Self.size.height)
            .animation(Theme.Motion.press, value: isOn)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(isLocked)
        .opacity(isLocked ? 0.4 : 1)
        .accessibilityLabel(Text("Enabled"))
        .accessibilityValue(Text(isOn ? LocalizedStringKey("On") : LocalizedStringKey("Off")))
    }
}

/// `.spin`: 14 pt ring with an accent arc while launchctl works.
struct StartupSpinner: View {
    @State private var isSpinning = false

    var body: some View {
        ZStack {
            Circle().strokeBorder(Theme.Palette.hairlineStrong, lineWidth: 1.75)
            Circle()
                .trim(from: 0, to: 0.25)
                .stroke(Theme.Palette.brand, style: StrokeStyle(lineWidth: 1.75, lineCap: .round))
                .padding(0.875)
                .rotationEffect(.degrees(isSpinning ? 360 : 0))
        }
        .frame(width: 14, height: 14)
        .padding(.trailing, 6)
        .onAppear {
            withAnimation(.linear(duration: 0.8).repeatForever(autoreverses: false)) { isSpinning = true }
        }
    }
}

// MARK: - Icon button

/// Demo `.ico-btn`: 26 × 24 borderless icon button with a hover fill.
struct HoverIconButton: View {
    let symbol: String
    let help: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12.5, weight: .regular))
                .foregroundStyle(isHovered ? Theme.Palette.textPrimary : Theme.Palette.textSecondary)
                .frame(width: 26, height: 24)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(isHovered ? Theme.Palette.hoverFill : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(help)
        .accessibilityLabel(Text(help))
    }
}
