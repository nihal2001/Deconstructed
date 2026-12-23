import SwiftUI

/// Preferences, safety, help and the account, kept off the Profile tab because visits are rare.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmSignOut = false
    @State private var confirmDelete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                reviews
                people
                group("Help") {
                    NavigationLink(value: ProfileDestination.legal) {
                        SettingsRow(symbol: "doc.text", title: "About and attributions")
                    }
                }
                testing
                account
            }
            .padding(Theme.spacing)
        }
        .screenBackground()
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Sections

    private var reviews: some View {
        let visibility = model.profile?.defaultVisibility ?? .followers
        return group("Reviews") {
            NavigationLink(value: ProfileDestination.visibility) {
                SettingsRow(symbol: visibility.symbol, title: "Default visibility", detail: visibility.title)
            }
            RowDivider(inset: SettingsRow.textInset)
            NavigationLink(value: Route.rankingSystems) {
                SettingsRow(symbol: "slider.horizontal.3", title: "Ranking systems", detail: model.defaultSystem?.name ?? "")
            }
        }
    }

    private var people: some View {
        group("People") {
            NavigationLink(value: ProfileDestination.blocked) {
                SettingsRow(symbol: "hand.raised", title: "Blocked people")
            }
            if model.isModerator {
                RowDivider(inset: SettingsRow.textInset)
                NavigationLink(value: ProfileDestination.moderation) {
                    SettingsRow(symbol: "flag", title: "Moderation queue")
                }
            }
        }
    }

    @ViewBuilder
    private var testing: some View {
        #if DEBUG
        group("Testing") {
            if model.isDemo {
                demoToolsLink
                RowDivider(inset: SettingsRow.textInset)
            }
            NavigationLink(value: ProfileDestination.usage) {
                SettingsRow(symbol: "gauge.with.dots.needle.33percent", title: "Search usage",
                            detail: "\(model.environment.monitor.todayTotal) today")
            }
        }
        #else
        if model.isDemo { group("Testing") { demoToolsLink } }
        #endif
    }

    private var demoToolsLink: some View {
        let controls = model.environment.demoControls
        return NavigationLink(value: ProfileDestination.demoTools) {
            SettingsRow(symbol: "theatermasks", title: "Demo tools",
                        detail: controls.simulateQuotaExhausted || controls.simulateOffline ? "On" : "",
                        showsDemoBadge: true)
        }
    }

    private var account: some View {
        group("Account") {
            Button { confirmSignOut = true } label: {
                SettingsRow(symbol: "rectangle.portrait.and.arrow.right", title: "Sign out",
                            tint: Theme.ink, trailingSymbol: nil)
            }
            .confirmationDialog("Sign out?", isPresented: $confirmSignOut, titleVisibility: .visible) {
                Button("Sign out") { Task { await model.signOut() } }
            }
            RowDivider(inset: SettingsRow.textInset)
            Button(role: .destructive) { confirmDelete = true } label: {
                SettingsRow(symbol: "trash", title: "Delete account",
                            tint: Theme.warning, titleColor: Theme.warning, trailingSymbol: nil)
            }
            .confirmationDialog("Delete your account?", isPresented: $confirmDelete, titleVisibility: .visible) {
                AsyncButton("Delete account and all my data", role: .destructive) {
                    try await model.deleteAccount()
                }
            } message: {
                Text("This permanently removes your profile, visits, ratings, photos, saved places, custom ranking systems and follows. It can't be undone. You'll be asked to confirm with Apple.")
            }
        }
    }

    /// A titled card of rows.
    private func group<Rows: View>(_ title: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title)
            VStack(spacing: 0) { rows() }
                .buttonStyle(.plain)
                .card(padding: 4)
        }
    }
}

/// One line in a card of rows. Wrap it in a link or a button.
struct SettingsRow: View {
    /// Where the title starts, for lining dividers up with it.
    static let textInset: CGFloat = 54

    var symbol: String
    var title: String
    var detail = ""
    var showsDemoBadge = false
    var tint: Color = Theme.tint
    var titleColor: Color = Theme.ink
    /// A chevron opens a screen and an arrow leaves the app. Nil for a row that does neither.
    var trailingSymbol: String? = "chevron.right"

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
                .accessibilityHidden(true)
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(titleColor)
                .multilineTextAlignment(.leading)
            if showsDemoBadge { DemoBadge(label: "Demo only") }
            Spacer(minLength: 4)
            if !detail.isEmpty {
                Text(detail).font(.subheadline).foregroundStyle(Theme.inkSoft).multilineTextAlignment(.trailing)
            }
            if let trailingSymbol {
                Image(systemName: trailingSymbol)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.inkSoft)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }
}

// MARK: - Default visibility

struct DefaultVisibilityView: View {
    @Environment(AppModel.self) private var model
    /// The choice being saved. The checkmark only moves once the save succeeds.
    @State private var saving: Visibility?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.spacing) {
                Text("The starting visibility for new reviews. You can change it on each visit.")
                    .font(.subheadline).foregroundStyle(Theme.inkSoft)
                RowPanel(Visibility.allCases, dividerInset: 50, row: row)
                    .disabled(saving != nil)
                Text("Anyone can follow you, and followers can read your followers-only reviews. Remove a follower from the Friends tab at any time.")
                    .font(.footnote).foregroundStyle(Theme.inkSoft)
            }
            .padding(Theme.spacing)
        }
        .screenBackground()
        .navigationTitle("Default visibility")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ option: Visibility) -> some View {
        let isOn = option == model.profile?.defaultVisibility
        return Button { save(option) } label: {
            HStack(spacing: 12) {
                Image(systemName: option.symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.tint)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(option.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                    Text(option.detail).font(.footnote).foregroundStyle(Theme.inkSoft)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                if saving == option {
                    ProgressView().accessibilityLabel("Saving")
                } else if isOn {
                    Image(systemName: "checkmark")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.tint)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }

    private func save(_ option: Visibility) {
        guard saving == nil, option != model.profile?.defaultVisibility else { return }
        saving = option
        Task {
            defer { saving = nil }
            do {
                try await model.updateProfile { $0.defaultVisibility = option }
            } catch {
                model.toast = error.localizedDescription
            }
        }
    }
}

// MARK: - Testing

struct DemoToolsView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmReset = false

    var body: some View {
        @Bindable var controls = model.environment.demoControls
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.spacing) {
                VStack(alignment: .leading, spacing: 12) {
                    Toggle("Simulate search quota exhausted", isOn: $controls.simulateQuotaExhausted)
                    Toggle("Simulate no network", isOn: $controls.simulateOffline)
                    Text("Use these to see how search, saving and logging behave when things fail.")
                        .font(.caption).foregroundStyle(Theme.inkSoft)
                }
                .font(.subheadline)
                .tint(Theme.tint)
                .card()
                Button("Reset demo data") { confirmReset = true }
                    .buttonStyle(SecondaryButtonStyle(tint: Theme.warning))
                    .confirmationDialog("Reset demo data?", isPresented: $confirmReset, titleVisibility: .visible) {
                        AsyncButton("Reset demo data", role: .destructive) { await model.resetDemo() }
                    } message: {
                        Text("This clears everything you've added or changed in the demo, including your profile, and restores the starting restaurants and visits.")
                    }
            }
            .padding(Theme.spacing)
        }
        .screenBackground()
        .navigationTitle("Demo tools")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#if DEBUG
/// Request monitoring: what this device has asked the places provider for today, and the
/// local caps that stop a bug or a runaway loop from running up a bill. Developers only.
struct UsageView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let monitor = model.environment.monitor
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.spacing) {
                if model.isDemo {
                    Label("Demo mode: these are simulated requests. Nothing is sent to Google and nothing is billed.", systemImage: "theatermasks")
                        .font(.footnote).foregroundStyle(Theme.warning)
                }
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle("Today", detail: "\(monitor.todayTotal) of \(monitor.limits.perDay) allowed on this device")
                    ProgressView(value: Double(min(monitor.todayTotal, monitor.limits.perDay)), total: Double(monitor.limits.perDay))
                        .tint(monitor.todayTotal >= monitor.limits.perDay ? Theme.warning : Theme.positive)
                    ForEach(PlacesRequestKind.allCases) { kind in
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(kind.title).font(.subheadline.weight(.medium)).foregroundStyle(Theme.ink)
                                Text(kind.sku).font(.caption).foregroundStyle(Theme.inkSoft)
                            }
                            Spacer()
                            Text("\(monitor.todayCounts[kind] ?? 0)").font(.subheadline.monospacedDigit()).foregroundStyle(Theme.ink)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .card()

                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle("Limits")
                    LabeledRow(symbol: "timer", text: "\(monitor.limits.perMinute) requests per minute")
                    LabeledRow(symbol: "calendar", text: "\(monitor.limits.perDay) requests per day")
                    LabeledRow(symbol: "hand.raised", text: "\(monitor.blockedToday) blocked today")
                    if let error = monitor.lastProviderError {
                        LabeledRow(symbol: "exclamationmark.triangle", text: "Last provider error: \(error)")
                    }
                    Text("Set in Config/App.xcconfig. These are a safety net on the device; real spending limits belong in Google Cloud quotas.")
                        .font(.caption).foregroundStyle(Theme.inkSoft)
                }
                .card()
            }
            .padding(Theme.spacing)
        }
        .screenBackground()
        .navigationTitle("Search usage")
    }
}
#endif
