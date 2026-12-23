import SwiftUI

/// A friend's completed visit. The person, the visit and Save are three separate targets.
struct FeedCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var item: FeedItem

    var body: some View {
        let place = loadedPlace
        let hasStatus = place.map { model.hasCompletedVisit(placeID: $0.placeID) || model.isSaved(placeID: $0.placeID) } ?? false
        VStack(alignment: .leading, spacing: 10) {
            authorRow
            NavigationLink(value: Route.visit(item.visit, author: item.author)) {
                VisitScoreBlock(visit: item.visit, leavesRoomForSave: place != nil && !hasStatus)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if let place, hasStatus {
                PlaceStatusTags(placeID: place.placeID, owner: "You")
                    .padding(.trailing, VisitScoreBlock.saveRoom)
                    .frame(minHeight: 44)
            }
        }
        // Over the card's last row rather than inside the link. One button in both layouts, so
        // it keeps its state and bounces when saving adds the status row.
        .overlay(alignment: .bottomTrailing) {
            if let place { SaveButton(place: place) }
        }
        .card(padding: 14)
        .animation(Motion.pop, value: hasStatus)
    }

    /// Nil until there is more than a coordinate to show, so nothing unnamed can be saved.
    private var loadedPlace: Place? {
        model.place(for: item.visit.restaurantID).flatMap { $0.name == nil ? nil : $0 }
    }

    private var authorRow: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            NavigationLink(value: Route.user(item.author)) {
                HStack(spacing: 8) {
                    Avatar(profile: item.author, size: 28)
                    Text(item.author.displayName)
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                    if model.isDemo { DemoBadge(label: "Demo profile, not a real person") }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens profile")
            HStack(spacing: 5) {
                if item.visit.visibility == .followers { FollowersOnlySymbol() }
                Text(item.visit.visitedOn.visitFormatted)
            }
            .font(.caption)
            .foregroundStyle(Theme.inkSoft)
            .fixedSize()
        }
    }
}

private struct FollowersOnlySymbol: View {
    var body: some View {
        Image(systemName: Visibility.followers.symbol).accessibilityLabel("Shared with followers")
    }
}

/// A place, its score once, and what made up the score, on as few lines as possible. The
/// levels behind each number are one tap away on the visit.
struct VisitScoreBlock: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .caption) private var systemNameWidth: CGFloat = 120
    var visit: Visit
    /// Adds the day and who it is shared with, for lists that don't say so elsewhere.
    var showsDate = false
    /// Keeps the trailing end of the last lines clear for a Save button laid over them.
    var leavesRoomForSave = false

    /// A 44pt button and the gap beside it.
    static let saveRoom: CGFloat = 52

    private var place: Place? { model.place(for: visit.restaurantID) }
    private var revision: RatingRevision? { visit.activeRevision }
    private var version: SystemVersion? { revision.flatMap { model.versions[$0.versionID] } }
    private var isLargeText: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            headline
            if let revision, let version {
                ScoreBar(version: version, scores: revision.scores, height: 8)
            }
            VStack(alignment: .leading, spacing: 10) {
                criteria
                footnotes
            }
            .padding(.trailing, leavesRoomForSave ? Self.saveRoom : 0)
            .frame(maxWidth: .infinity, minHeight: leavesRoomForSave ? 44 : nil, alignment: .leading)
        }
        .multilineTextAlignment(.leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .task(id: model.placeReloadToken) { await model.ensurePlace(for: visit.restaurantID) }
    }

    // MARK: Place and score

    private var headline: some View {
        let layout = isLargeText
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(model.displayName(for: visit.restaurantID))
                        .font(.display(.headline))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(isLargeText ? nil : 2)
                        .redacted(reason: model.isLoadingName(of: visit.restaurantID) ? .placeholder : [])
                    if place?.isDemo == true { DemoBadge() }
                }
                subtitle
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let revision { score(revision) }
        }
    }

    @ViewBuilder
    private var subtitle: some View {
        let parts = [showsDate ? shortDate : nil, place?.subtitle].compactMap { $0 }.filter { !$0.isEmpty }
        if !parts.isEmpty {
            HStack(spacing: 5) {
                if showsDate, visit.visibility == .followers { FollowersOnlySymbol().imageScale(.small) }
                Text(parts.joined(separator: " · ")).lineLimit(isLargeText ? nil : 1)
            }
            .font(.footnote)
            .foregroundStyle(Theme.inkSoft)
        }
    }

    private func score(_ revision: RatingRevision) -> some View {
        VStack(alignment: isLargeText ? .leading : .trailing, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(revision.total.map(String.init) ?? "–")
                    .font(.display(.title2, weight: .heavy))
                    .foregroundStyle(Theme.ink)
                Text("/\(RankingRules.totalPoints)").font(.subheadline).foregroundStyle(Theme.inkSoft)
            }
            .monospacedDigit()
            .fixedSize()
            CappedWidth(limit: isLargeText ? .infinity : systemNameWidth) {
                // On its own line, so "custom" and the version never cut the name short.
                VStack(alignment: isLargeText ? .leading : .trailing, spacing: 0) {
                    Text(model.systemName(revision.systemID)).lineLimit(1)
                    if !systemSuffix.isEmpty { Text(systemSuffix) }
                }
                .font(.caption)
                .foregroundStyle(Theme.inkSoft)
            }
        }
    }

    // MARK: What made up the score

    @ViewBuilder
    private var criteria: some View {
        if let revision, let version {
            FlowLayout(spacing: 10, lineSpacing: 4) {
                ForEach(Array(version.criteria.enumerated()), id: \.element.id) { index, criterion in
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Circle().fill(Theme.criterionColor(index)).frame(width: 8, height: 8)
                        Text(criterion.name).foregroundStyle(Theme.inkSoft)
                        Text("\(revision.scores[criterion.id].map(String.init) ?? "–")/\(criterion.maxPoints)")
                            .fontWeight(.semibold)
                            .monospacedDigit()
                            .foregroundStyle(Theme.ink)
                            .fixedSize()
                    }
                    .font(.caption)
                }
            }
        } else {
            Text("The criteria for this rating aren't available.").font(.footnote).foregroundStyle(Theme.inkSoft)
        }
    }

    @ViewBuilder
    private var footnotes: some View {
        if !visit.notes.isBlank {
            Text(visit.notes).font(.subheadline).foregroundStyle(Theme.inkSoft).lineLimit(2)
        }
        if let attribution { Text(attribution).font(.caption).foregroundStyle(Theme.inkSoft) }
    }

    // MARK: Text

    private var shortDate: String { visit.visitedOn.formatted(.dateTime.day().month(.abbreviated)) }

    private var attribution: String? {
        place?.thirdPartyAttribution.flatMap { $0.isBlank ? nil : $0 }
    }

    private var isCustom: Bool {
        revision.flatMap { model.systems[$0.systemID] }.map { !$0.isStandard } ?? false
    }

    /// The version's number, when it isn't simply the first and current one.
    private var notableVersion: Int? {
        guard let version else { return nil }
        let isCurrent = model.systems[version.systemID]?.currentVersionID == version.id
        return version.number > 1 || !isCurrent ? version.number : nil
    }

    private var systemSuffix: String {
        [isCustom ? "custom" : nil, notableVersion.map { "v\($0)" }].compactMap { $0 }.joined(separator: " · ")
    }

    private var spoken: String {
        var parts = [model.displayName(for: visit.restaurantID)]
        if place?.isDemo == true { parts.append("demo data, not a real restaurant") }
        if let subtitle = place?.subtitle, !subtitle.isEmpty { parts.append(subtitle) }
        if showsDate {
            parts.append(shortDate)
            if visit.visibility == .followers { parts.append("shared with followers") }
        }
        var sentences = [parts.joined(separator: ", ")]
        if let revision {
            let score = revision.total.map { "\($0) out of \(RankingRules.totalPoints)" } ?? "No score"
            sentences.append([score, "\(model.systemName(revision.systemID)) system", isCustom ? "custom" : nil,
                              notableVersion.map { "version \($0)" }].compactMap { $0 }.joined(separator: ", "))
            sentences.append(version.map { ScoreText.spoken(version: $0, scores: revision.scores) }
                ?? "The criteria for this rating aren't available")
        }
        if !visit.notes.isBlank { sentences.append(visit.notes) }
        if let attribution { sentences.append(attribution) }
        return sentences.joined(separator: ". ")
    }
}

/// As wide as its content, up to a limit. A `frame(maxWidth:)` would always take the full limit
/// and leave the restaurant's name less room.
private struct CappedWidth: Layout {
    var limit: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else { return .zero }
        let width = min(limit, proposal.width ?? .infinity)
        let ideal = content.sizeThatFits(.unspecified)
        return ideal.width <= width ? ideal : content.sizeThatFits(ProposedViewSize(width: width, height: nil))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}
