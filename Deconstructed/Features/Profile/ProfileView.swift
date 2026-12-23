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
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let profile = model.profile { header(profile) }
                    RowDivider(inset: 0).padding(.top, 22)
                    places.padding(.vertical, 18)
                    RowDivider(inset: 0)
                    ScoreSpreadCard().padding(.vertical, 18)
                    RowDivider(inset: 0)
                    links
                }
                .padding(.horizontal, Theme.margin)
                .padding(.bottom, Theme.spacing)
                .background(alignment: .topTrailing) {
                    // Across from the avatar, and no taller, so a long name below stays clear.
                    if !typeSize.isAccessibilitySize {
                        HStack(alignment: .bottom, spacing: 6) {
                            Sticker(key: "tacos", size: 76, angle: -14)
                            Sticker(key: "yellowtail", size: 102, angle: 10)
                        }
                        .padding(.trailing, 22)
                    }
                }
                .background(alignment: .topTrailing) { PaperShapes() }
                .stickersBelow(.profile)
            }
            .screenBackground()
            // The name leads the page, so the bar carries only the settings button.
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // Hidden from sight only: VoiceOver still lands on the "Profile" heading.
                ToolbarItem(placement: .principal) {
                    Color.clear
                        .frame(width: 120, height: 30)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Profile")
                        .accessibilityAddTraits(.isHeader)
                }
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink(value: ProfileDestination.settings) {
                        Label("Settings", systemImage: "gearshape")
                    }
                }
            }
            .appRoutes()
            .navigationDestination(for: ProfileDestination.self) { screen($0).clearsFloatingBar() }
            .onChange(of: model.tabToReset, initial: true) { _, tab in
                guard tab == .profile else { return }
                path = NavigationPath()
                model.tabToReset = nil
            }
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

    /// A big avatar, the name set large, then the handle with Edit beside it.
    private func header(_ profile: UserProfile) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Avatar(profile: profile, size: typeSize.isAccessibilitySize ? 72 : 88)
            Text(profile.displayName)
                .font(.display(.largeTitle))
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 16) { handle(profile); editButton }
                VStack(alignment: .leading, spacing: 0) { handle(profile); editButton }
            }
        }
        .padding(.top, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func handle(_ profile: UserProfile) -> some View {
        Text("@\(profile.username)").font(.subheadline).foregroundStyle(Theme.inkSoft)
    }

    /// A text button, underlined like a link: ink, never blue.
    private var editButton: some View {
        Button {
            showEdit = true
        } label: {
            Text("Edit")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .underline(true, color: Theme.ink)
                .padding(.vertical, 12)
                .padding(.horizontal, 4)
                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.squish)
        .padding(.vertical, -12) // a full-height target that doesn't push the line apart
        .fixedSize()
        .accessibilityLabel("Edit profile")
    }

    private var places: some View {
        let visited = model.visitedRestaurantIDs.count
        let ratings = model.visits.filter(\.isCompleted).count
        let saved = model.saved.count
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 18)) : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
        return layout {
            NavigationLink(value: Route.visited) {
                PlaceTile(value: visited, label: "Visited", caption: "\(ratings) rating\(ratings == 1 ? "" : "s")")
            }
            NavigationLink(value: Route.saved) {
                PlaceTile(value: saved, label: "Want to try", caption: "Saved places")
            }
        }
        .buttonStyle(.squish)
    }

    /// Plain rows to the rest of your record.
    private var links: some View {
        NavigationLink(value: Route.rankingSystems) {
            HStack(spacing: 10) {
                Text("Ranking systems").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                Spacer(minLength: 8)
                Text("\(model.selectableSystems.count)").font(.subheadline).foregroundStyle(Theme.inkSoft)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 56)
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Ranking systems, \(model.selectableSystems.count) to rate with")
        }
        .buttonStyle(.plain)
    }
}

/// Big quiet paper shapes behind the top of the page, one shade off the ground. They sit to
/// the side of the text and never take space of their own.
private struct PaperShapes: View {
    @Environment(\.ground) private var ground

    var body: some View {
        ZStack(alignment: .topLeading) {
            Circle().fill(ground.tone).frame(width: 200, height: 200)
            Circle()
                .fill(ground.tone)
                .brightness(-0.04)
                .frame(width: 92, height: 92)
                .offset(x: 18, y: 120)
        }
        .frame(width: 200, height: 220, alignment: .topLeading)
        .offset(x: 90, y: 80)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A count that opens the list it counts: a big number with its name and a chevron under it.
private struct PlaceTile: View {
    var value: Int
    var label: String
    var caption: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(value)")
                .font(.display(size: 44, weight: .heavy, relativeTo: .largeTitle).monospacedDigit())
                .foregroundStyle(Theme.ink)
                .contentTransition(.numericText())
            HStack(spacing: 4) {
                Text(label).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Theme.ink)
            }
            Text(caption).font(.caption).foregroundStyle(Theme.inkSoft)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label), \(value) restaurant\(value == 1 ? "" : "s"), \(caption)")
    }
}

// MARK: - Score spread

/// How many restaurants sit at each score, for one system's current version. Each column opens
/// the restaurants behind it.
private struct ScoreSpreadCard: View {
    @Environment(AppModel.self) private var model
    @State private var chosenSystemID: UUID?

    private var options: [RankingSystem] { model.mySystems.filter { model.hasRatings($0) } }

    private var system: RankingSystem? {
        options.first { $0.id == chosenSystemID } ?? options.first { $0.id == model.defaultSystem?.id } ?? options.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Your scores")
                    .font(.display(.title2))
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if options.count > 1 { systemMenu }
            }
            if let system, let versionID = system.currentVersionID {
                spread(of: system, versionID: versionID)
            } else {
                note("Rate a few places and the spread of your scores appears here.")
            }
        }
    }

    /// The system's name with a chevron, in ink: a menu, not a blue picker.
    private var systemMenu: some View {
        Menu {
            Picker("System", selection: Binding(get: { system?.id }, set: { chosenSystemID = $0 })) {
                ForEach(options) { Text($0.name).tag(UUID?.some($0.id)) }
            }
        } label: {
            HStack(spacing: 4) {
                Text(system?.name ?? "System").lineLimit(1)
                Image(systemName: "chevron.down").font(.caption.weight(.bold))
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.ink)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .fixedSize()
        .accessibilityLabel("System: \(system?.name ?? "none")")
    }

    @ViewBuilder
    private func spread(of system: RankingSystem, versionID: UUID) -> some View {
        let buckets = RankingEngine.distribution(of: model.ranked(scope: .version(systemID: system.id, versionID: versionID)))
        let count = buckets.reduce(0, +)
        if count == 0 {
            // The ratings that put this system in the menu are drafts or used an older version.
            note("No finished \(system.name) scores on the current version yet. The Scores tab lists any from earlier versions.")
        } else {
            ScoreChart(buckets: buckets, systemID: system.id, versionID: versionID)
            Text("Your latest \(system.name) score for \(count) restaurant\(count == 1 ? "" : "s"), current version. Tap a score to see \(count == 1 ? "it" : "them"). Other systems are counted separately.")
                .font(.caption).foregroundStyle(Theme.inkSoft)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.subheadline).foregroundStyle(Theme.inkSoft)
    }
}

/// One dark paper disc per restaurant, stacked over its score. When a column is too tall for
/// the space, the discs shrink; past that, the column shows its count above the stack.
private struct ScoreChart: View {
    private static let stackHeight: CGFloat = 104
    private static let gap: CGFloat = 4

    /// How many restaurants have each total, from 0 to 10.
    var buckets: [Int]
    var systemID: UUID
    var versionID: UUID

    /// One size for every disc in the chart, so columns compare.
    private var disc: CGFloat {
        let tallest = CGFloat(max(buckets.max() ?? 1, 1))
        return min(20, max(8, (Self.stackHeight + Self.gap) / tallest - Self.gap))
    }

    private var maxDiscs: Int { Int((Self.stackHeight + Self.gap) / (disc + Self.gap) + 0.001) }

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
        // Eleven columns can't grow past the width of the screen.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func column(total: Int, count: Int) -> some View {
        let shown = min(count, maxDiscs)
        return VStack(spacing: 6) {
            Spacer(minLength: 0)
            if shown < count {
                Text("\(count)").font(.caption.weight(.bold).monospacedDigit()).foregroundStyle(Theme.ink)
            }
            VStack(spacing: Self.gap) {
                ForEach(0..<shown, id: \.self) { _ in
                    Circle().fill(Theme.ink).frame(width: disc, height: disc)
                }
            }
            Capsule().fill(Theme.hairline).frame(width: 22, height: 3)
            Text("\(total)").font(.caption.monospacedDigit()).foregroundStyle(Theme.inkSoft)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity)
        .frame(minHeight: 96) // grows with the tallest stack
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(total) out of 10, \(count == 0 ? "no" : "\(count)") restaurant\(count == 1 ? "" : "s")")
    }
}
