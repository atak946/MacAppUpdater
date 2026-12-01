import AppUpdaterCore
import os
import SwiftUI

/// `.preview`: what mapping the typed repository will do, or why it can't be used.
struct GitHubMappingPreview: View {
    let input: String
    let normalized: String?
    let installedVersion: String
    let isSuggested: Bool
    let error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let normalized {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle").font(.system(size: 12)).foregroundStyle(Theme.Palette.textSecondary)
                    Text(normalized).fontWeight(.semibold)
                    if isSuggested {
                        Text(verbatim: "· " + String(localized: "Suggested for this app"))
                            .foregroundStyle(Theme.Palette.textTertiary)
                    }
                }
                okLine(String(localized: "Releases newer than the installed \(installedVersion) will show up in Updates"))
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "info.circle").font(.system(size: 12)).foregroundStyle(Theme.Palette.textSecondary)
                    Text(input.isEmpty
                         ? String(localized: "Type the repository the app is released from.")
                         : String(localized: "Use the form owner/repo, e.g. rxhanson/Rectangle."))
                        .foregroundStyle(input.isEmpty ? Theme.Palette.textSecondary : Theme.Palette.danger)
                }
            }
            if let error {
                Text(error).foregroundStyle(Theme.Palette.danger).padding(.top, 6)
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(Theme.Palette.textPrimary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.Palette.hairlineStrong, lineWidth: 0.5))
    }

    private func okLine(_ text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
            Text(text)
        }
        .fontWeight(.medium)
        .foregroundStyle(Theme.Palette.success)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
        .overlay(alignment: .top) { Rectangle().fill(Theme.Palette.hairline).frame(height: 0.5) }
        .padding(.top, 9)
    }
}

/// Token state: "Saved in Keychain · Change…", or an inline field to add or replace it.
struct GitHubMappingTokenRow: View {
    let tokenStore: any TokenStoring

    @State private var hasToken = false
    @State private var isEditing = false
    @State private var input = ""
    @State private var status: String?

    private let logger = Logger(subsystem: "com.macappupdater", category: "GitHubToken")

    var body: some View {
        Group {
            if isEditing {
                HStack(spacing: 6) {
                    SecureField(String(localized: "Personal access token"), text: $input)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(save)
                    Button("Save", action: save)
                        .buttonStyle(.secondary)
                        .controlSize(.small)
                        .disabled(KeychainTokenStore.sanitized(input) == nil)
                }
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "key")
                        .font(.system(size: 12))
                        .foregroundStyle(hasToken ? Theme.Palette.success : Theme.Palette.textTertiary)
                    Text(status ?? (hasToken ? String(localized: "Saved in Keychain") : String(localized: "No token")))
                    DemoLinkButton(title: hasToken ? String(localized: "Change…") : String(localized: "Add…")) {
                        isEditing = true
                    }
                    .padding(.leading, 4)
                }
                .font(.system(size: 12))
                .foregroundStyle(Theme.Palette.textSecondary)
            }
        }
        .onAppear(perform: refresh)
    }

    private func refresh() {
        do {
            hasToken = try tokenStore.readToken() != nil
        } catch {
            logger.error("Reading the GitHub token failed: \(error.localizedDescription, privacy: .public)")
            status = error.localizedDescription
        }
    }

    private func save() {
        do {
            try tokenStore.saveToken(input)
            status = nil
        } catch {
            logger.error("Saving the GitHub token failed: \(error.localizedDescription, privacy: .public)")
            status = error.localizedDescription
        }
        input = ""
        isEditing = false
        refresh()
    }
}
