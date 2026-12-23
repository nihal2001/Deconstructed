import SwiftUI

/// Screens that are only reached from the Profile tab. All are registered at its root.
enum ProfileDestination: Hashable {
    case settings, visibility, demoTools, blocked, moderation, legal, licences
    case scored(systemID: UUID, versionID: UUID, total: Int)
    #if DEBUG
    case usage
    #endif
}

/// Your record: who you are, your places and how you score. Everything else is in Settings.
struct ProfileView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showEdit = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let profile = model.profile { header(profile) }
                    places
                    ScoreSpreadCard()
                }
                .padding(Theme.spacing)
            }
            .screenBackground()
            .navigationTitle("Profile")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink(value: ProfileDestination.settings) {
                        Label("Settings", systemImage: "gearshape")
                    }
                }
            }
            .appRoutes()
            .navigationDestination(for: ProfileDestination.self, destination: screen)
            .sheet(isPresented: $showEdit) {
                if let profile = model.profile { EditProfileSheet(profile: profile) }
            }
        }
    }

    @ViewBuilder
    private func screen(_ destination: ProfileDestination) -> some View {
        switch destination {
        case .settings: SettingsView()
        case .visibility: DefaultVisibilityView()
        case .demoTools: DemoToolsView()
        case .blocked: BlockedPeopleView()
        case .moderation: ModerationQueueView()
        case .legal: LegalView()
        case .licences: LicencesView()
        case .scored(let systemID, let versionID, let total):
            ScoredListView(systemID: systemID, versionID: versionID, total: total)
        #if DEBUG
        case .usage: UsageView()
        #endif
        }
    }

    // MARK: Sections

    private func header(_ profile: UserProfile) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14)) : AnyLayout(HStackLayout(spacing: 14))
        return layout {
            Avatar(profile: profile, size: 64)
            VStack(alignment: .leading, spacing: 2) {
                Text(profile.displayName).font(.display(.title2, weight: .bold)).foregroundStyle(Theme.ink)
                Text("@\(profile.username)").font(.subheadline).foregroundStyle(Theme.inkSoft)
            }
            .lineLimit(2)
            .frame(maxWidth: .infinity, alignment: .leading)
            editButton
        }
        .hero()
    }

    /// Solid white, because the interactive cobalt can't be read on the key panel.
    private var editButton: some View {
        Button {
            showEdit = true
        } label: {
            Text("Edit")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.tint)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(.white, in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.squish)
        .fixedSize()
        .accessibilityLabel("Edit profile")
    }

    private var places: some View {
        let visited = model.visitedRestaurantIDs.count
        let ratings = model.visits.filter(\.isCompleted).count
        let saved = model.saved.count
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            NavigationLink(value: Route.visited) {
                PlaceTile(value: visited, label: "Visited", caption: "\(ratings) rating\(ratings == 1 ? "" : "s")",
                          symbol: "checkmark.circle.fill", tint: Theme.positive)
            }
            NavigationLink(value: Route.saved) {
                PlaceTile(value: saved, label: "Want to try", caption: "Saved places",
                          symbol: "bookmark.fill", tint: Theme.saved)
            }
        }
        .buttonStyle(.squish)
        .fixedSize(horizontal: false, vertical: true) // both tiles as tall as the taller one
    }
}

/// A count that opens the list it counts.
private struct PlaceTile: View {
    var value: Int
    var label: String
    var caption: String
    var symbol: String
    var tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: symbol).font(.subheadline).foregroundStyle(tint)
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.inkSoft)
            }
            Text("\(value)")
                .font(.display(.title, weight: .heavy).monospacedDigit())
                .foregroundStyle(Theme.ink)
                .contentTransition(.numericText())
            Text(label).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
            Text(caption).font(.caption).foregroundStyle(Theme.inkSoft)
        }
        .multilineTextAlignment(.leading)
        .frame(maxHeight: .infinity, alignment: .top)
        .card(padding: 14)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label), \(value) restaurant\(value == 1 ? "" : "s"), \(caption)")
    }
}

// MARK: - Score spread

/// How many restaurants sit at each score, for one system's current version. Each bar opens
/// the restaurants behind it.
private struct ScoreSpreadCard: View {
    @Environment(AppModel.self) private var model
    @State private var chosenSystemID: UUID?

    private var options: [RankingSystem] { model.mySystems.filter { model.hasRatings($0) } }

    private var system: RankingSystem? {
        options.first { $0.id == chosenSystemID } ?? options.first { $0.id == model.defaultSystem?.id } ?? options.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                SectionTitle("Your scores")
                if options.count > 1 { systemMenu }
            }
            if let system, let versionID = system.currentVersionID {
                spread(of: system, versionID: versionID)
            } else {
                note("Rate a few places and the spread of your scores appears here.")
            }
        }
        .card()
    }

    private var systemMenu: some View {
        Picker("System", selection: Binding(get: { system?.id }, set: { chosenSystemID = $0 })) {
            ForEach(options) { Text($0.name).tag(UUID?.some($0.id)) }
        }
        .pickerStyle(.menu)
        .fixedSize()
    }

    @ViewBuilder
    private func spread(of system: RankingSystem, versionID: UUID) -> some View {
        let buckets = RankingEngine.distribution(of: model.ranked(scope: .version(systemID: system.id, versionID: versionID)))
        let count = buckets.reduce(0, +)
        if count == 0 {
            // The ratings that put this system in the menu are drafts or used an older version.
            note("No finished \(system.name) scores on the current version yet. Rankings lists any from earlier versions.")
        } else {
            ScoreChart(buckets: buckets, systemID: system.id, versionID: versionID)
            Text("Your latest \(system.name) score for \(count) restaurant\(count == 1 ? "" : "s"), current version. Tap a bar to see \(count == 1 ? "it" : "them"). Other systems are counted separately.")
                .font(.caption).foregroundStyle(Theme.inkSoft)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.subheadline).foregroundStyle(Theme.inkSoft)
    }
}

private struct ScoreChart: View {
    private static let barHeight: CGFloat = 96

    /// How many restaurants have each total, from 0 to 10.
    var buckets: [Int]
    var systemID: UUID
    var versionID: UUID

    var body: some View {
        // No gaps between columns, so each tap target is as wide as it can be.
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(Array(buckets.enumerated()), id: \.offset) { total, count in
                if count > 0 {
                    NavigationLink(value: ProfileDestination.scored(systemID: systemID, versionID: versionID, total: total)) {
                        column(total: total, count: count)
                    }
                    .buttonStyle(.squish)
                    .accessibilityHint("Shows \(count == 1 ? "this restaurant" : "these restaurants")")
                } else {
                    column(total: total, count: 0)
                }
            }
        }
        // Eleven columns can't grow past the width of the card.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func column(total: Int, count: Int) -> some View {
        VStack(spacing: 4) {
            Spacer(minLength: 0)
            if count > 0 {
                Text("\(count)").font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle(Theme.ink)
            }
            bar(total: total, count: count).padding(.horizontal, 3)
            Text("\(total)").font(.caption.monospacedDigit()).foregroundStyle(Theme.inkSoft)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity)
        .frame(minHeight: 148)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(total) out of 10, \(count == 0 ? "no" : "\(count)") restaurant\(count == 1 ? "" : "s")")
    }

    @ViewBuilder
    private func bar(total: Int, count: Int) -> some View {
        if count > 0 {
            let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
            shape.fill(color(for: total))
                .overlay { Gloss(shape: shape, strength: 0.4) }
                .frame(height: max(16, Self.barHeight * CGFloat(count) / CGFloat(max(buckets.max() ?? 1, 1))))
        } else {
            Capsule().fill(Theme.fill).frame(height: 3)
        }
    }

    /// One colour per score band. The score under the bar says the same thing.
    private func color(for total: Int) -> Color {
        switch total {
        case 9...: Theme.coral
        case 7...: Theme.cobalt
        case 4...: Theme.violet
        default: Theme.hairline
        }
    }
}
