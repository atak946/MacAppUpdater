import AppUpdaterCore
import SwiftUI

/// What the toast says and the rules to restore when Undo is pressed.
struct CoverageToastMessage: Identifiable, Equatable {
    let id = UUID()
    let message: String
    /// Exclusion rules from before the change; nil hides Undo.
    let previousRules: ExclusionRules?

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
}

/// Demo `.toast`: a glass capsule at the bottom with a green check, the message and "Undo ⌘Z".
/// It hides itself after five seconds.
struct CoverageToast: View {
    let toast: CoverageToastMessage
    let onUndo: (ExclusionRules) -> Void
    let onDismiss: () -> Void

    private static let lifetime: Duration = .seconds(5)

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.Palette.success)
            Text(verbatim: toast.message)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.Palette.textPrimary)
                .lineLimit(1)
            if let rules = toast.previousRules {
                Button {
                    onUndo(rules)
                } label: {
                    HStack(spacing: 6) {
                        Text("Undo")
                        Kbd(keys: "⌘Z")
                    }
                }
                .buttonStyle(.secondary)
                .controlSize(.small)
                .keyboardShortcut("z", modifiers: .command)
            }
        }
        .padding(EdgeInsets(top: 5, leading: 12, bottom: 5, trailing: toast.previousRules == nil ? 12 : 5))
        .frame(minHeight: 34)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .background(Theme.Palette.glass, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.Palette.hairlineStrong, lineWidth: 0.5))
        .shadow(color: .black.opacity(0.16), radius: 18, y: 12)
        .shadow(color: .black.opacity(0.06), radius: 3, y: 2)
        .padding(.bottom, 18)
        .task(id: toast.id) {
            try? await Task.sleep(for: Self.lifetime)
            guard !Task.isCancelled else { return }
            onDismiss()
        }
        .accessibilityElement(children: .contain)
    }
}
