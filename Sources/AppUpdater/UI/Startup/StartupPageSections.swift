import MaintenanceCore
import SwiftUI

// The Startup Items page above and around the table (docs/ideas/ui-redesign/pages/startup.html).

/// `.page-head`: "11 items start automatically, 10 enabled. 1 is unsigned and 1 points to an app that was removed."
struct StartupHead: View {
    let model: StartupModel

    var body: some View {
        DemoPageHead(title: String(localized: "Startup Items"), summary: summary)
    }

    private var summary: Text {
        if model.isReading { return Text("Reading startup items…") }
        let items = model.visibleItems
        if items.isEmpty { return Text("Programs launchd starts at login, on a schedule or in the background.") }
        let enabled = items.filter(\.isEnabled).count
        let unsigned = items.filter(\.isUnsigned).count
        let missing = items.filter { $0.isMissingExecutable && !$0.isAppleItem }.count
        var text = Text("\(items.count) items").foregroundStyle(Theme.Palette.textPrimary).fontWeight(.medium)
            + Text(" start automatically, \(enabled) enabled. ")
        if unsigned > 0 {
            let clause = unsigned == 1 ? Text("1 is unsigned") : Text("\(unsigned) are unsigned")
            text = text + clause.foregroundStyle(Theme.Palette.danger).fontWeight(.medium)
        } else {
            text = text + Text("All have a developer signature")
        }
        if missing > 0 {
            text = text + (missing == 1
                ? Text(" and 1 points to an app that was removed")
                : Text(" and \(missing) point to apps that were removed"))
        }
        return text + Text(verbatim: ".")
    }
}

/// `.banner`: the last failed change with launchctl's own message under it.
struct StartupErrorBanner: View {
    let failure: StartupActionFailure
    let onDismiss: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous)
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.Palette.danger)
                .frame(width: 16)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(failure.title).font(.system(size: 12.5, weight: .medium)).foregroundStyle(Theme.Palette.textPrimary)
                Text(failure.detail)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .lineLimit(2)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button("Dismiss", action: onDismiss).buttonStyle(.secondary).controlSize(.small)
        }
        .padding(EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 12))
        .background(shape.fill(Theme.Palette.dangerFill))
        .overlay(shape.strokeBorder(Theme.Palette.dangerLine, lineWidth: 0.5))
        .padding(.horizontal, 20)
        .padding(.bottom, 10)
    }
}

/// `.callout.suc`: the unsigned job nobody vouches for, with Review and Disable.
struct StartupUnsignedCallout: View {
    let item: StartupItem
    let onReview: () -> Void
    let onDisable: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous)
        HStack(spacing: 14) {
            DemoGlyph(symbol: item.glyphSymbol, size: 40, tint: Theme.Palette.danger)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 5) {
                    Image(systemName: "exclamationmark.shield").font(.system(size: 11, weight: .semibold))
                    Text("Runs without a developer signature")
                }
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Theme.Palette.danger)
                .padding(.bottom, 2)
                Text("\(item.displayName) starts at login and nobody vouches for it")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Theme.Palette.textPrimary)
                Text(verbatim: item.label)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .truncationMode(.tail)
                Text("Check that you recognize it before leaving it enabled.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .padding(.top, 3)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                Button("Review", action: onReview).buttonStyle(.secondary)
                Button("Disable", action: onDisable).buttonStyle(.primary)
            }
            .fixedSize()
        }
        .padding(EdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 16))
        .background(shape.fill(Theme.Palette.dangerFill))
        .overlay(shape.strokeBorder(Theme.Palette.dangerLine, lineWidth: 0.5))
        .contentShape(shape)
        .onTapGesture(perform: onReview)
        .padding(.horizontal, 20)
        .padding(.bottom, 6)
    }
}

/// `.filters`: segmented filter with counts, "Show Apple items" switch and the sort menu.
struct StartupFilterBar: View {
    let model: StartupModel
    let content: StartupPageContent
    @Binding var filter: StartupFilter
    @Binding var sort: StartupSort

    var body: some View {
        HStack(spacing: 10) {
            DemoSegmented(items: segments, selection: $filter)
                .disabled(model.isReading)
                .opacity(model.isReading ? 0.45 : 1)
            Spacer(minLength: 0)
            HStack(spacing: 7) {
                Text("Show Apple items").font(.system(size: 12)).foregroundStyle(Theme.Palette.textSecondary)
                GlassToggle(isOn: model.showsAppleItems) { model.showsAppleItems = $0 }
                    .accessibilityLabel(Text("Show Apple items"))
            }
            .fixedSize()
            .help(String(localized: "Apple’s own jobs are listed read-only."))
            sortMenu
        }
        .padding(EdgeInsets(top: 16, leading: 20, bottom: 8, trailing: 20))
    }

    private var segments: [DemoSegmented<StartupFilter>.Item] {
        StartupFilter.allCases.map { option -> DemoSegmented<StartupFilter>.Item in
            let count = model.isReading ? nil : content.count(for: option)
            let isWarning = option == .unsigned && (count ?? 0) > 0
            return .init(option: option, title: option.title, count: count, countTint: isWarning ? Theme.Palette.danger : nil)
        }
    }

    private var sortMenu: some View {
        Menu {
            Picker("Sort by", selection: $sort) {
                ForEach(StartupSort.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.inline)
        } label: {
            Label(sort.title, systemImage: "arrow.up.arrow.down")
        }
        .menuStyle(.button)
        .buttonStyle(.secondary)
        .controlSize(.small)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(String(localized: "Sort by"))
    }
}

/// `.sec-h` + login items card: legacy "Open at Login" apps and the way to System Settings.
struct StartupLoginItemsSection: View {
    let model: StartupModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DemoSectionHead(title: String(localized: "Login Items & background apps"), count: model.loginItems?.count)
            StartupLoginItemsCard(model: model)
        }
        .padding(EdgeInsets(top: 18, leading: 20, bottom: 0, trailing: 20))
    }
}
