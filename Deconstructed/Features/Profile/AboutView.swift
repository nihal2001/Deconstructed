import GoogleMaps
import SwiftUI

struct LegalView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                links
                listings
                rules
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle("Your content")
                    paragraph("Scores, notes, dishes, photos and ranking systems are yours. They are stored separately from provider listings and are removed when you delete them or your account.")
                }
                appDetails
            }
            .buttonStyle(.plain)
            .padding(.horizontal, Theme.margin)
            .padding(.vertical, Theme.spacing)
        }
        .screenBackground()
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.large)
    }

    // MARK: Sections

    private var links: some View {
        VStack(spacing: 0) {
            RowDivider(inset: 0)
            webRow("Privacy Policy", url: AppLinks.privacy)
            RowDivider(inset: 0)
            webRow("Terms of Use", url: AppLinks.terms)
            RowDivider(inset: 0)
            webRow("Help and support", url: AppLinks.support)
            RowDivider(inset: 0)
        }
    }

    private var listings: some View {
        VStack(alignment: .leading, spacing: 0) {
            textBlock("Restaurant listings") {
                paragraph(model.isDemo
                    ? "This build is running in demo mode. Every restaurant listing and person is fictional and none comes from Google."
                    : "Restaurant names, addresses and locations are provided by Google Maps and shown under the Google Maps Platform terms. Only the place ID is stored with your account; listing details are fetched when needed and not kept.")
            }
            if !model.isDemo {
                RowDivider(inset: 0)
                webRow("Google Maps/Google Earth Additional Terms of Service",
                       url: URL(string: "https://maps.google.com/help/terms_maps.html")!)
                RowDivider(inset: 0)
                webRow("Google Privacy Policy", url: URL(string: "https://policies.google.com/privacy")!)
                RowDivider(inset: 0)
            }
        }
    }

    private var rules: some View {
        VStack(alignment: .leading, spacing: 0) {
            textBlock("Community rules") {
                paragraph(CommunityRules.summary)
                paragraph(CommunityRules.enforcement)
            }
            RowDivider(inset: 0)
            if let email = model.environment.config.contactEmail, let url = URL(string: "mailto:\(email)") {
                Link(destination: url) {
                    SettingsRow(title: "Contact moderation", detail: email, trailingSymbol: "arrow.up.right")
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens your mail app")
            } else {
                webRow("Contact moderation", url: AppLinks.support)
            }
            RowDivider(inset: 0)
        }
    }

    private var appDetails: some View {
        VStack(spacing: 0) {
            RowDivider(inset: 0)
            if !model.isDemo {
                NavigationLink(value: ProfileDestination.licences) {
                    SettingsRow(title: "Open source licences")
                }
                .buttonStyle(.plain)
                RowDivider(inset: 0)
            }
            SettingsRow(title: "Version", detail: Self.version, trailingSymbol: nil)
                .textSelection(.enabled)
                .accessibilityElement(children: .combine)
            RowDivider(inset: 0)
        }
    }

    /// "1.0 (12)", to quote when asking for help.
    private static var version: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "Unknown"
        return (info?["CFBundleVersion"] as? String).map { "\(version) (\($0))" } ?? version
    }

    // MARK: Pieces

    private func webRow(_ title: String, url: URL) -> some View {
        Link(destination: url) {
            SettingsRow(title: title, trailingSymbol: "arrow.up.right")
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens in your browser")
    }

    /// A heading and text above the rows that belong to it.
    private func textBlock<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title)
            content()
        }
        .padding(.bottom, 14)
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
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Theme.margin)
                .padding(.vertical, Theme.spacing)
        }
        .screenBackground()
        .navigationTitle("Open source licences")
        .navigationBarTitleDisplayMode(.inline)
    }
}
