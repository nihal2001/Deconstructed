import GoogleMaps
import SwiftUI

struct LegalView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.spacing) {
                links
                listings
                rules
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle("Your content")
                    paragraph("Scores, notes, dishes, photos and ranking systems are yours. They are stored separately from provider listings and are removed when you delete them or your account.")
                }
                .card()
                appDetails
            }
            .padding(Theme.spacing)
        }
        .screenBackground()
        .navigationTitle("About")
    }

    // MARK: Sections

    private var links: some View {
        VStack(spacing: 0) {
            webRow("Privacy Policy", symbol: "lock.shield", url: AppLinks.privacy)
            RowDivider(inset: SettingsRow.textInset)
            webRow("Terms of Use", symbol: "doc.text", url: AppLinks.terms)
            RowDivider(inset: SettingsRow.textInset)
            webRow("Help and support", symbol: "questionmark.circle", url: AppLinks.support)
        }
        .card(padding: 4)
    }

    private var listings: some View {
        VStack(alignment: .leading, spacing: 0) {
            textBlock("Restaurant listings") {
                paragraph(model.isDemo
                    ? "This build is running in demo mode. Every restaurant listing and person is fictional and none comes from Google."
                    : "Restaurant names, addresses and locations are provided by Google Maps and shown under the Google Maps Platform terms. Only the place ID is stored with your account; listing details are fetched when needed and not kept.")
            }
            if !model.isDemo {
                RowDivider(inset: 12)
                webRow("Google Maps/Google Earth Additional Terms of Service", symbol: "doc.text",
                       url: URL(string: "https://maps.google.com/help/terms_maps.html")!)
                RowDivider(inset: SettingsRow.textInset)
                webRow("Google Privacy Policy", symbol: "lock.shield", url: URL(string: "https://policies.google.com/privacy")!)
            }
        }
        .card(padding: 4)
    }

    private var rules: some View {
        VStack(alignment: .leading, spacing: 0) {
            textBlock("Community rules") {
                paragraph(CommunityRules.summary)
                paragraph(CommunityRules.enforcement)
            }
            RowDivider(inset: 12)
            if let email = model.environment.config.contactEmail, let url = URL(string: "mailto:\(email)") {
                Link(destination: url) {
                    SettingsRow(symbol: "envelope", title: "Contact moderation", detail: email, trailingSymbol: "arrow.up.right")
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens your mail app")
            } else {
                webRow("Contact moderation", symbol: "envelope", url: AppLinks.support)
            }
        }
        .card(padding: 4)
    }

    private var appDetails: some View {
        VStack(spacing: 0) {
            if !model.isDemo {
                NavigationLink(value: ProfileDestination.licences) {
                    SettingsRow(symbol: "doc.plaintext", title: "Open source licences")
                }
                .buttonStyle(.plain)
                RowDivider(inset: SettingsRow.textInset)
            }
            SettingsRow(symbol: "info.circle", title: "Version", detail: Self.version, trailingSymbol: nil)
                .textSelection(.enabled)
                .accessibilityElement(children: .combine)
        }
        .card(padding: 4)
    }

    /// "1.0 (12)", to quote when asking for help.
    private static var version: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "Unknown"
        return (info?["CFBundleVersion"] as? String).map { "\(version) (\($0))" } ?? version
    }

    // MARK: Pieces

    private func webRow(_ title: String, symbol: String, url: URL) -> some View {
        Link(destination: url) {
            SettingsRow(symbol: symbol, title: title, trailingSymbol: "arrow.up.right")
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens in your browser")
    }

    /// Text above rows in the same card, lined up with them.
    private func textBlock<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title)
            content()
        }
        .padding(12)
    }

    private func paragraph(_ text: String) -> some View {
        Text(text).font(.subheadline).foregroundStyle(Theme.inkSoft)
    }
}

/// The licences the Google Maps SDK requires the app to show.
struct LicencesView: View {
    var body: some View {
        ScrollView {
            Text(GMSServices.openSourceLicenseInfo())
                .font(.caption2.monospaced())
                .foregroundStyle(Theme.inkSoft)
                .card()
                .padding(Theme.spacing)
        }
        .screenBackground()
        .navigationTitle("Open source licences")
        .navigationBarTitleDisplayMode(.inline)
    }
}
