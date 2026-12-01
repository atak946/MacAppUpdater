import AppKit
import AppUpdaterCore
import SwiftUI

/// Sheet with everything known about one app (opened from Insights, History, Coverage…): the same
/// content as the Applications inspector, with Show in Finder, Uninstall… and Done below.
struct AppDetailView: View {
    let app: InstalledApp
    let viewModel: UpdatesViewModel

    @Environment(\.dismiss) private var dismiss
    @State private var details: AppDetails?
    @State private var isUninstalling = false
    @State private var isConfirmingRevert = false
    @State private var didRemoveApp = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    AppInspectorBody(app: app, viewModel: viewModel, details: details, onRevert: { isConfirmingRevert = true })
                }
                .padding(EdgeInsets(top: 24, leading: 24, bottom: 16, trailing: 24))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            footer
        }
        .frame(width: 380, height: 720)
        .background(Theme.Palette.surface)
        .environment(\.isOnBackdrop, false)
        .task(id: app.id) {
            details = await viewModel.details(for: app)
        }
        .sheet(isPresented: $isUninstalling, onDismiss: { if didRemoveApp { dismiss() } }) {
            uninstallSheet
        }
        .revertConfirmation(appName: app.name, isPresented: $isConfirmingRevert) {
            Task { await viewModel.revertToPreviousVersion(app) }
        }
        .actionErrorAlert(viewModel)
    }

    private var uninstallSheet: UninstallSheet {
        var sheet = makeUninstallSheet(for: app, viewModel: viewModel) { report in
            didRemoveApp = report.removedAppBundle
        }
        sheet.checkRunning = { [app, viewModel] in await viewModel.isAppOpen(app) }
        return sheet
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Button { viewModel.revealInFinder(app) } label: {
                Label("Show in Finder", systemImage: "arrow.up.forward.square")
            }
            .buttonStyle(.secondary)
            if viewModel.canUninstall(app) {
                Button { isUninstalling = true } label: {
                    Label("Uninstall…", systemImage: "trash")
                }
                .buttonStyle(.secondary(tint: Theme.Palette.danger))
            }
            Spacer(minLength: 8)
            Button("Done") { dismiss() }
                .buttonStyle(.primary)
                .keyboardShortcut(.cancelAction)
        }
        .controlSize(.small)
        .labelStyle(AppButtonLabelStyle())
        .padding(EdgeInsets(top: 12, leading: 20, bottom: 14, trailing: 20))
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
    }
}

// MARK: - Hero icon

/// The app's real icon at hero size with a soft drop shadow; `tint` is kept for call sites
/// but no longer paints a halo (Premium Mac: no blooms).
struct HeroAppIcon: View {
    let image: NSImage
    var tint: Color = Theme.Palette.brand
    var size: CGFloat = 72

    var body: some View {
        Image(nsImage: image)
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
            .accessibilityHidden(true)
    }
}

// MARK: - Sheet chrome

extension View {
    /// Root of a sheet: paints its own static backdrop (the presenter's environment says it is
    /// already on one) and forces the dark glass appearance.
    func sheetBackdrop() -> some View {
        pageBackground()
            .environment(\.isOnBackdrop, false)
    }

    /// Flat footer bar with a hairline on top, for a sheet's action row.
    func glassSheetFooter() -> some View {
        background(Theme.Palette.surface)
            .overlay(alignment: .top) { GlassDivider() }
    }

    /// Borderless menu dressed as a flat secondary button (no system accent color).
    func glassMenuStyle() -> some View {
        modifier(GlassMenuModifier())
    }
}

private struct GlassMenuModifier: ViewModifier {
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous) }

    func body(content: Content) -> some View {
        content
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .tint(Theme.Palette.textPrimary)
            .foregroundStyle(Theme.Palette.textPrimary)
            .font(.system(size: 11.5, weight: .medium))
            .fixedSize()
            .padding(.horizontal, 9)
            .padding(.vertical, 3.5)
            .background(shape.fill(Theme.Palette.control))
            .overlay(shape.fill(isHovered ? Theme.Palette.hoverFill : Color.clear))
            .overlay(shape.strokeBorder(Theme.Palette.controlLine, lineWidth: 0.5))
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(shape)
            .onHover { isHovered = $0 }
            .animation(Theme.Motion.hover, value: isHovered)
    }
}

// MARK: - Icon tint

extension NSImage {
    /// Alpha-weighted average color of the image, lifted so it reads as a glow on the dark
    /// backdrop. Nil for transparent or near-grey images.
    var dominantTint: Color? {
        let side = 12
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: side * 4, bitsPerPixel: 32
        ), let context = NSGraphicsContext(bitmapImageRep: rep), let data = rep.bitmapData else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.imageInterpolation = .high
        draw(in: NSRect(x: 0, y: 0, width: side, height: side), from: .zero, operation: .copy, fraction: 1)
        context.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()

        var red = 0.0, green = 0.0, blue = 0.0, weight = 0.0
        for index in 0..<(side * side) {
            let offset = index * 4
            // Premultiplied RGBA: summing the channels already weights by alpha.
            red += Double(data[offset])
            green += Double(data[offset + 1])
            blue += Double(data[offset + 2])
            weight += Double(data[offset + 3])
        }
        guard weight > 0 else { return nil }
        let average = NSColor(deviceRed: red / weight, green: green / weight, blue: blue / weight, alpha: 1)
        guard average.saturationComponent > 0.12 else { return nil }
        return Color(nsColor: NSColor(
            deviceHue: average.hueComponent,
            saturation: max(average.saturationComponent, 0.5),
            brightness: max(average.brightnessComponent, 0.85),
            alpha: 1
        ))
    }
}
