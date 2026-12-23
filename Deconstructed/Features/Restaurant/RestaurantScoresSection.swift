import SwiftUI

/// Your score beside the community's, then the criteria behind them. Criteria are compared row
/// by row only when both scores use the same system version.
struct RestaurantScoresSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Your latest completed visit, if there is one.
    var visit: Visit?
    /// Nil until it has loaded.
    var community: [CommunityScore]?
    var communityError: String?
    var retry: () -> Void

    @State private var showsInfo = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            title
            if let visit, let revision = visit.activeRevision {
                scored(visit, revision)
            } else {
                unscored
            }
        }
        .sheet(isPresented: $showsInfo) { CommunityScoresInfo() }
    }

    private var title: some View {
        HStack(spacing: 4) {
            SectionTitle("Scores")
            Button {
                showsInfo = true
            } label: {
                Image(systemName: "info.circle")
                    .font(.body)
                    .foregroundStyle(Theme.tint)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.squish)
            .accessibilityLabel("How community scores work")
            // A full-size target that doesn't push the title around.
            .padding(.vertical, -10)
            .padding(.top, 8)
        }
    }

    // MARK: You have scored it

    @ViewBuilder
    private func scored(_ visit: Visit, _ revision: RatingRevision) -> some View {
        let matching = community?.first { $0.versionID == revision.versionID }
        tiles(visit, revision, bucket: matching ?? community?.first)
        if let communityError, community == nil {
            ErrorBanner(message: communityError, retry: retry)
        }
        if let matching {
            CriteriaComparison(scores: revision.scores, community: matching)
            let others = (community ?? []).filter { $0.id != matching.id }
            if !others.isEmpty {
                label("Community, other systems")
                ForEach(others) { CommunityScoreCard(score: $0) }
            }
        } else {
            let others = community ?? []
            if !others.isEmpty {
                note("These use different criteria, so compare them with care.")
            }
            if let version = model.version(revision.versionID) {
                VStack(alignment: .leading, spacing: 12) {
                    label("You")
                    BreakdownList(version: version, scores: revision.scores, showsDescriptions: false)
                }
                .card()
            }
            if !others.isEmpty {
                label("Community")
                ForEach(others) { CommunityScoreCard(score: $0) }
            }
        }
    }

    private func tiles(_ visit: Visit, _ revision: RatingRevision, bucket: CommunityScore?) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            NavigationLink(value: Route.visit(visit, author: nil)) {
                YourScoreTile(visit: visit, revision: revision)
            }
            .buttonStyle(.squish)
            CommunityScoreTile(bucket: bucket, isLoading: community == nil && communityError == nil,
                               failed: community == nil && communityError != nil)
        }
        // Both tiles take the height of the taller one.
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: You haven't

    @ViewBuilder
    private var unscored: some View {
        if let community {
            if let largest = community.first {
                label("Community")
                CommunityScoreCard(score: largest)
                note("Log a visit to see your score beside this.")
                ForEach(community.dropFirst()) { CommunityScoreCard(score: $0) }
            } else {
                Text("No public ratings with a standard system yet.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSoft)
                    .card()
            }
        } else if let communityError {
            ErrorBanner(message: communityError, retry: retry)
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 72)
                .sunkWell()
                .accessibilityLabel("Loading community scores")
        }
    }

    private func label(_ text: String) -> some View {
        Text(text).font(.dataKey).foregroundStyle(Theme.inkSoft).accessibilityAddTraits(.isHeader)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(Theme.inkSoft)
    }
}

/// Your latest rating in half the page's width. The whole tile opens the visit, which is the
/// only way there when you have been once, so it keeps its chevron.
private struct YourScoreTile: View {
    @Environment(AppModel.self) private var model
    var visit: Visit
    var revision: RatingRevision

    private var version: SystemVersion? { model.version(revision.versionID) }
    private var system: RankingSystem? { model.systems[revision.systemID] }
    private var isCustom: Bool { system.map { !$0.isStandard } ?? false }
    private var showsVersion: Bool {
        guard let version else { return false }
        return version.number > 1 || system?.currentVersionID != version.id
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("You").font(.dataKey).foregroundStyle(Theme.inkSoft)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.inkSoft)
            }
            if let version {
                ScoreRing(version: version, scores: revision.scores, total: revision.total, diameter: 72)
                FlowLayout(spacing: 6) {
                    Text(model.systemName(revision.systemID)).font(.display(.headline)).foregroundStyle(Theme.ink)
                    if isCustom { Tag(text: "Custom", tone: .saved) }
                    if showsVersion { Tag(text: "v\(version.number)") }
                }
            } else {
                ScoreBadge(total: revision.total, systemName: model.systemName(revision.systemID), isCustom: isCustom)
            }
            Text("Visited \(visit.visitedOn.visitFormatted)")
                .font(.footnote)
                .foregroundStyle(Theme.inkSoft)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card(padding: 14)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityHint("Opens your visit")
    }

    private var spoken: String {
        var parts = ["Your score: \(revision.total.map(String.init) ?? "–") out of \(RankingRules.totalPoints)",
                     "\(model.systemName(revision.systemID)) system"]
        if isCustom { parts.append("custom") }
        if showsVersion, let version { parts.append("version \(version.number)") }
        parts.append("visited \(visit.visitedOn.visitFormatted)")
        return parts.joined(separator: ", ")
    }
}

/// The community's average beside yours: a sunk well, never glass, so it can't pass for your own.
private struct CommunityScoreTile: View {
    var bucket: CommunityScore?
    var isLoading: Bool
    var failed: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Community").font(.dataKey).foregroundStyle(Theme.inkSoft)
            if let bucket {
                average(bucket)
            } else if isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 72)
                    .accessibilityLabel("Loading community scores")
            } else {
                Text(failed ? "Couldn't load" : "No public ratings with a standard system yet")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .sunkWell(padding: 14)
    }

    private func average(_ bucket: CommunityScore) -> some View {
        let people = "\(bucket.userCount) \(bucket.userCount == 1 ? "person" : "people")"
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(bucket.formattedAverage)
                    .font(.display(.largeTitle, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Text("/\(RankingRules.totalPoints)")
                    .font(.display(.headline, weight: .regular))
                    .foregroundStyle(Theme.inkSoft)
            }
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(minHeight: 72) // lines up with the ring in your tile
            Text("\(bucket.systemName) v\(bucket.versionNumber)").font(.display(.headline)).foregroundStyle(Theme.ink)
            Text(people).font(.footnote).foregroundStyle(Theme.inkSoft)
            if bucket.isLimited {
                Tag(text: "Limited ratings", symbol: "person.badge.clock", tone: .warning)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Average \(bucket.formattedAverage) out of \(RankingRules.totalPoints), \(bucket.systemName) version \(bucket.versionNumber), \(people)\(bucket.isLimited ? ". Limited ratings." : "")")
    }
}

/// Your points beside the community's average for each criterion. The rows come from the
/// community's own version, so only pass scores given under that version.
private struct CriteriaComparison: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var yourWidth: CGFloat = 40
    @ScaledMetric(relativeTo: .subheadline) private var communityWidth: CGFloat = 80
    var scores: [UUID: Int]
    var community: CommunityScore

    var body: some View {
        VStack(spacing: 12) {
            // Three columns don't fit at the largest sizes, so each number carries its own label.
            if !typeSize.isAccessibilitySize { header }
            ForEach(Array(community.criterionAverages.enumerated()), id: \.element.id) { index, item in
                row(item, color: Theme.criterionColor(index))
            }
        }
        .card()
    }

    private var header: some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            Text("You").frame(width: yourWidth, alignment: .trailing)
            Text("Community").frame(width: communityWidth, alignment: .trailing)
        }
        .font(.dataKey)
        .foregroundStyle(Theme.inkSoft)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .accessibilityHidden(true) // every row says whose number is whose
    }

    private func row(_ item: CriterionAverage, color: Color) -> some View {
        let score = scores[item.criterion.id]
        let yours = "\(score.map(String.init) ?? "–")/\(item.criterion.maxPoints)"
        let average = item.average.formatted(.number.precision(.fractionLength(1)))
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle().fill(color).frame(width: 9, height: 9)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.criterion.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                if let level = score.flatMap(item.criterion.level(for:)), !level.label.isBlank {
                    Text(level.label).font(.footnote).foregroundStyle(Theme.inkSoft)
                }
                if typeSize.isAccessibilitySize {
                    Text("You \(yours)").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                    Text("Community \(average)").font(.subheadline).foregroundStyle(Theme.inkSoft)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !typeSize.isAccessibilitySize {
                Text(yours)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: yourWidth, alignment: .trailing)
                Text(average)
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSoft)
                    .frame(width: communityWidth, alignment: .trailing)
            }
        }
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(item, score: score, average: average))
    }

    private func spoken(_ item: CriterionAverage, score: Int?, average: String) -> String {
        let level = score.flatMap(item.criterion.level(for:)).map { ", \($0.displayLabel)" } ?? ""
        let yours = score.map { "you \($0) out of \(item.criterion.maxPoints)\(level)" } ?? "you didn't score this"
        return "\(item.criterion.name): \(yours). Community average \(average)."
    }
}

/// What a community number is made of, for anyone who asks.
private struct CommunityScoresInfo: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Averages of public ratings, including yours if it is public. Each person counts once per system version, through their latest visit.")
                    Text("Systems and versions are averaged separately because they measure different things. Custom systems appear on individual reviews only.")
                }
                .font(.body)
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Theme.spacing)
            }
            .partialSheetBackground()
            .navigationTitle("How community scores work")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

private extension View {
    /// The quiet surface `CommunityScoreCard` uses, for community content in other shapes.
    func sunkWell(padding: CGFloat = Theme.spacing) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
        return self.padding(padding)
            .background(Theme.fill.opacity(0.7), in: shape)
            .overlay { shape.strokeBorder(Theme.rule, lineWidth: 1) }
    }
}
