import SwiftUI

/// Banner explaining that some settings are enforced by the organization (MDM profile).
struct ManagedByOrganizationBanner: View {
    var message: String = String(localized: "Some settings are managed by your organization and can't be changed here.")

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Theme.Radius.m, style: .continuous)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "building.2.fill")
                .font(.system(size: 12))
                .foregroundStyle(Theme.Palette.textSecondary)
            VStack(alignment: .leading, spacing: 2) {
                Text("Managed by your organization")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.Palette.textPrimary)
                Text(message)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Theme.Spacing.m)
        .padding(.vertical, 10)
        .background(shape.fill(Theme.Palette.sunken))
        .overlay(shape.strokeBorder(Theme.Palette.hairline, lineWidth: 0.5))
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    ManagedByOrganizationBanner()
        .padding()
        .frame(width: 420)
}
