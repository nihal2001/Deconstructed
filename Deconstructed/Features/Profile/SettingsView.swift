import SwiftUI

/// Preferences, safety, help and the account, kept off the Profile tab because visits are rare.
/// Plain rows on the ground, split by rules; the account sits apart at the end.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmSignOut = false
    @State private var confirmDelete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                group("Reviews") {
                    VisibilityChoices().ruled()
                    NavigationLink(value: Route.rankingSystems) {
                        SettingsRow(title: "Ranking systems", detail: model.defaultSystem?.name ?? "")
                    }
                    .ruled()
                }
                group("People") { people }
                group("Help") {
                    NavigationLink(value: ProfileDestination.legal) {
                        SettingsRow(title: "About and attributions")
                    }
                    .ruled()
                }
                testing
                group("Account") { account }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, Theme.margin)
            .padding(.top, 4)
            .padding(.bottom, Theme.spacing)
            .stickersBelow(.settings)
        }
        .screenBackground()
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.large)
    }

    // MARK: Sections

    /// A small cut-paper head over a run of ruled rows. It is a heading for VoiceOver's rotor.
    private func group<Rows: View>(_ title: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.display(.headline, weight: .bold))
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 24)
                .padding(.bottom, 8)
            RowDivider(inset: 0)
            rows()
        }
    }

    @ViewBuilder
    private var people: some View {
        NavigationLink(value: ProfileDestination.blocked) {
            SettingsRow(title: "Blocked people")
        }
        .ruled()
        if model.isModerator {
            NavigationLink(value: ProfileDestination.moderation) {
                SettingsRow(title: "Moderation queue")
            }
            .ruled()
        }
    }

    @ViewBuilder
    private var testing: some View {
        #if DEBUG
        group("Testing") {
            if model.isDemo { demoToolsLink.ruled() }
            NavigationLink(value: ProfileDestination.usage) {
                SettingsRow(title: "Search usage", detail: "\(model.environment.monitor.todayTotal) today")
            }
            .ruled()
        }
        #else
        if model.isDemo { group("Testing") { demoToolsLink.ruled() } }
        #endif
    }

    private var demoToolsLink: some View {
        let controls = model.environment.demoControls
        return NavigationLink(value: ProfileDestination.demoTools) {
            SettingsRow(title: "Demo tools",
                        detail: controls.simulateQuotaExhausted || controls.simulateOffline ? "On" : "",
                        showsDemoBadge: true)
        }
    }

    private var account: some View {
        VStack(spacing: 0) {
            Button { confirmSignOut = true } label: {
                SettingsRow(title: "Sign out", trailingSymbol: nil)
            }
            .confirmationDialog("Sign out?", isPresented: $confirmSignOut, titleVisibility: .visible) {
                Button("Sign out") { Task { await model.signOut() } }
            }
            .ruled()
            Button(role: .destructive) { confirmDelete = true } label: {
                SettingsRow(title: "Delete account", titleColor: Theme.warning, trailingSymbol: nil)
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
}

private extension View {
    /// A rule under the row, across the full width of the content.
    func ruled() -> some View {
        overlay(alignment: .bottom) { RowDivider(inset: 0) }
    }
}

/// One plain line in a list of settings. Wrap it in a link or a button.
struct SettingsRow: View {
    var title: String
    var detail = ""
    var showsDemoBadge = false
    var titleColor: Color = Theme.ink
    /// A chevron opens a screen and an arrow leaves the app. Nil for a row that does neither.
    var trailingSymbol: String? = "chevron.right"

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.subheadline.weight(.semibold))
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
                    .foregroundStyle(Theme.ink)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 14)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }
}

// MARK: - Default visibility

/// The default visibility, chosen in place: three words, the chosen one circled by the pen ring.
/// The heading opens the page that explains each choice.
private struct VisibilityChoices: View {
    @Environment(AppModel.self) private var model
    /// The choice being saved. The ring only moves once the save succeeds.
    @State private var saving: Visibility?

    var body: some View {
        let current = model.profile?.defaultVisibility ?? .followers
        VStack(alignment: .leading, spacing: 6) {
            NavigationLink(value: ProfileDestination.visibility) {
                HStack(spacing: 10) {
                    Text("Default visibility").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityHint("Explains each choice")
            FlowLayout(spacing: 14, lineSpacing: 4) {
                ForEach(Visibility.allCases) { option in choice(option, isOn: option == current) }
            }
            .disabled(saving != nil)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Default visibility")
            Text(current.detail)
                .font(.footnote)
                .foregroundStyle(Theme.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 6)
        .padding(.bottom, 14)
    }

    private func choice(_ option: Visibility, isOn: Bool) -> some View {
        Button { save(option) } label: {
            HStack(spacing: 6) {
                Text(option.title)
                    .font(.subheadline.weight(isOn ? .bold : .medium))
                    .foregroundStyle(isOn ? Theme.ink : Theme.inkSoft)
                if saving == option { ProgressView().controlSize(.small).accessibilityLabel("Saving") }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .penRing(isOn, inset: EdgeInsets(top: 2, leading: 4, bottom: 2, trailing: 10), stretch: true)
            .animation(Motion.pop, value: isOn)
            .frame(minHeight: 44)
            .padding(.trailing, isOn ? 6 : 0) // room for the loop's tail
            .contentShape(Rectangle())
        }
        .buttonStyle(.squish)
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

struct DefaultVisibilityView: View {
    @Environment(AppModel.self) private var model
    /// The choice being saved. The ring only moves once the save succeeds.
    @State private var saving: Visibility?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.spacing) {
                Text("The starting visibility for new reviews. You can change it on each visit.")
                    .font(.subheadline).foregroundStyle(Theme.inkSoft)
                VStack(spacing: 0) {
                    RowDivider(inset: 0)
                    ForEach(Visibility.allCases) { option in
                        row(option)
                        RowDivider(inset: 0)
                    }
                }
                .disabled(saving != nil)
                Text("Anyone can follow you, and followers can read your followers-only reviews. Remove a follower from the Friends tab at any time.")
                    .font(.footnote).foregroundStyle(Theme.inkSoft)
            }
            .padding(.horizontal, Theme.margin)
            .padding(.vertical, Theme.spacing)
            .stickersBelow(.settings)
        }
        .screenBackground()
        .navigationTitle("Default visibility")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ option: Visibility) -> some View {
        let isOn = option == model.profile?.defaultVisibility
        return Button { save(option) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    // The chosen one is circled by the pen ring.
                    Text(option.title)
                        .font(.display(.headline, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .penRing(isOn, inset: EdgeInsets(top: 2, leading: 4, bottom: 2, trailing: 10), stretch: true)
                        .padding(.leading, -6)
                    Text(option.detail).font(.footnote).foregroundStyle(Theme.inkSoft)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                if saving == option {
                    ProgressView().accessibilityLabel("Saving")
                }
            }
            .padding(.vertical, 14)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(Motion.pop, value: isOn)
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
                .padding(.vertical, 14)
                .overlay(alignment: .top) { RowDivider(inset: 0) }
                .overlay(alignment: .bottom) { RowDivider(inset: 0) }
                Button("Reset demo data") { confirmReset = true }
                    .buttonStyle(SecondaryButtonStyle(tint: Theme.warning))
                    .confirmationDialog("Reset demo data?", isPresented: $confirmReset, titleVisibility: .visible) {
                        AsyncButton("Reset demo data", role: .destructive) { await model.resetDemo() }
                    } message: {
                        Text("This clears everything you've added or changed in the demo, including your profile, and restores the starting restaurants and visits.")
                    }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.vertical, Theme.spacing)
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
                    Label {
                        Text("Demo mode: these are simulated requests. Nothing is sent to Google and nothing is billed.")
                            .foregroundStyle(Theme.ink)
                    } icon: {
                        Image(systemName: "theatermasks").foregroundStyle(Theme.warning)
                    }
                    .font(.footnote)
                }
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle("Today", detail: "\(monitor.todayTotal) of \(monitor.limits.perDay) allowed on this device")
                    ProgressView(value: Double(min(monitor.todayTotal, monitor.limits.perDay)), total: Double(monitor.limits.perDay))
                        .tint(monitor.todayTotal >= monitor.limits.perDay ? Theme.warning : Theme.ink)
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
                        .padding(.vertical, 4)
                        .overlay(alignment: .bottom) { RowDivider(inset: 0).offset(y: 5) }
                    }
                }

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
                .padding(.top, 12)
            }
            .padding(.horizontal, Theme.margin)
            .padding(.vertical, Theme.spacing)
        }
        .screenBackground()
        .navigationTitle("Search usage")
    }
}
#endif
