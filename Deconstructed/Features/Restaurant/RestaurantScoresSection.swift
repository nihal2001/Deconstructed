import SwiftUI

/// Your score beside the community's, then the criteria behind them as tally rows split by
/// rules. Criteria are compared row by row only when both scores use the same system version.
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
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle("Scores")
                .padding(.bottom, 12)
            if let visit, let revision = visit.activeRevision {
                scored(visit, revision)
            } else {
                unscored
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Scores")
        .sheet(isPresented: $showsInfo) { CommunityScoresInfo() }
    }

    // MARK: You have scored it

    @ViewBuilder
    private func scored(_ visit: Visit, _ revision: RatingRevision) -> some View {
        let matching = community?.first { $0.versionID == revision.versionID }
        tiles(visit, revision, bucket: matching ?? community?.first)
            .padding(.bottom, 14)
        if let communityError, community == nil {
            ErrorBanner(message: communityError, retry: retry)
                .padding(.bottom, 14)
        }
        if let matching {
            CriteriaComparison(scores: revision.scores, community: matching)
            let others = (community ?? []).filter { $0.id != matching.id }
            if !others.isEmpty {
                label("Community, other systems")
                    .padding(.top, 24)
                    .padding(.bottom, 10)
                communityBlocks(others)
            }
        } else {
            let others = community ?? []
            if !others.isEmpty {
                note("These use different criteria, so compare them with care.")
                    .padding(.bottom, 10)
            }
            if let version = model.version(revision.versionID) {
                YourCriteria(version: version, scores: revision.scores)
            }
            if !others.isEmpty {
                label("Community")
                    .padding(.top, 24)
                    .padding(.bottom, 10)
                communityBlocks(others)
            }
        }
    }

    private func tiles(_ visit: Visit, _ revision: RatingRevision, bucket: CommunityScore?) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 18)) : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
        return layout {
            NavigationLink(value: Route.visit(visit, author: nil)) {
                YourScoreTile(visit: visit, revision: revision)
            }
            .buttonStyle(.squish)
            CommunityScoreTile(bucket: bucket, isLoading: community == nil && communityError == nil,
                               failed: community == nil && communityError != nil, info: infoButton)
        }
    }

    // MARK: You haven't

    @ViewBuilder
    private var unscored: some View {
        HStack(spacing: 0) {
            label("Community")
            infoButton
        }
        .padding(.bottom, 6)
        if let community {
            if let largest = community.first {
                CommunityBlock(score: largest)
                note("Log a visit to see your score beside this.")
                    .padding(.top, 12)
                if community.count > 1 {
                    communityBlocks(Array(community.dropFirst()))
                        .padding(.top, 20)
                }
            } else {
                Text("No public ratings with a standard system yet.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSoft)
            }
        } else if let communityError {
            ErrorBanner(message: communityError, retry: retry)
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 72)
                .accessibilityLabel("Loading community scores")
        }
    }

    private func communityBlocks(_ scores: [CommunityScore]) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            ForEach(scores) { CommunityBlock(score: $0) }
        }
    }

    // MARK: Pieces

    private var infoButton: some View {
        Button {
            showsInfo = true
        } label: {
            Image(systemName: "info.circle")
                .font(.subheadline)
                .foregroundStyle(Theme.inkSoft)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.squish)
        .accessibilityLabel("How community scores work")
        // A full-size target that doesn't push the line around.
        .padding(.vertical, -14)
        .padding(.leading, -10)
    }

    private func label(_ text: String) -> some View {
        Text(text).font(.subheadline).foregroundStyle(Theme.inkSoft).accessibilityAddTraits(.isHeader)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
    }
}

/// A total set big in Bricolage with a small "/10", for the two numbers at the top of the
/// scores: yours and the community's.
private struct BigTotal: View {
    var text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(text)
                .font(.display(size: 58, relativeTo: .largeTitle))
                .foregroundStyle(Theme.ink)
                .contentTransition(.numericText())
            Text("/\(RankingRules.totalPoints)")
                .font(.system(.callout, weight: .medium))
                .foregroundStyle(Theme.inkSoft)
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .accessibilityHidden(true)
    }
}

/// Your latest rating in half the page's width, flat on the ground. The whole tile opens the
/// visit, which is the only way there when you have been once, so it keeps its chevron.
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
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text("You").font(.subheadline).foregroundStyle(Theme.inkSoft)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Theme.inkSoft)
            }
            BigTotal(text: revision.total.map(String.init) ?? "–")
            Text(visit.visitedOn.visitFormatted)
                .font(.footnote)
                .foregroundStyle(Theme.inkSoft)
            FlowLayout(spacing: 6, lineSpacing: 4) {
                Text(model.systemName(revision.systemID)).font(.footnote.weight(.semibold)).foregroundStyle(Theme.ink)
                if isCustom { Tag(text: "Custom", tone: .saved) }
                if showsVersion, let version { Tag(text: "v\(version.number)") }
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .topLeading)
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

/// The community's average beside yours, labelled so it can't pass for your own.
private struct CommunityScoreTile<Info: View>: View {
    var bucket: CommunityScore?
    var isLoading: Bool
    var failed: Bool
    var info: Info

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 0) {
                Text("Community").font(.subheadline).foregroundStyle(Theme.inkSoft)
                info
            }
            if let bucket {
                average(bucket)
            } else if isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
                    .accessibilityLabel("Loading community scores")
            } else {
                Text(failed ? "Couldn't load" : "No public ratings with a standard system yet")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSoft)
                    .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func average(_ bucket: CommunityScore) -> some View {
        let people = "\(bucket.userCount) \(bucket.userCount == 1 ? "person" : "people")"
        return VStack(alignment: .leading, spacing: 4) {
            BigTotal(text: bucket.formattedAverage)
            Text(people).font(.footnote).foregroundStyle(Theme.inkSoft)
            Text("\(bucket.systemName) v\(bucket.versionNumber)").font(.footnote.weight(.semibold)).foregroundStyle(Theme.ink)
            if bucket.isLimited {
                Tag(text: "Limited ratings", symbol: "person.badge.clock", tone: .warning)
                    .padding(.top, 2)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Community average \(bucket.formattedAverage) out of \(RankingRules.totalPoints), \(bucket.systemName) version \(bucket.versionNumber), \(people)\(bucket.isLimited ? ". Limited ratings." : "")")
    }
}

/// Your points as a tally for each criterion, with the community's average for it alongside.
/// The rows come from the community's own version, so only pass scores given under that version.
private struct CriteriaComparison: View {
    var scores: [UUID: Int]
    var community: CommunityScore

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(community.criterionAverages.enumerated()), id: \.element.id) { index, item in
                RowDivider(inset: 0)
                row(item, index: index)
            }
            RowDivider(inset: 0)
        }
    }

    private func row(_ item: CriterionAverage, index: Int) -> some View {
        let score = scores[item.criterion.id]
        let average = item.average.formatted(.number.precision(.fractionLength(1)))
        let tally = TallyRow(points: score, max: item.criterion.maxPoints, color: Theme.criterionColor(index), slot: index)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                name(item).frame(minWidth: 96, alignment: .leading)
                tally
                labels(item, score: score, average: average)
                Spacer(minLength: 8)
                points(score)
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    name(item)
                    Spacer(minLength: 8)
                    points(score)
                }
                labels(item, score: score, average: average)
                tally
            }
        }
        .padding(.vertical, 12)
        .frame(minHeight: 50)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(item, score: score, average: average))
    }

    private func name(_ item: CriterionAverage) -> some View {
        Text(item.criterion.name).font(.subheadline.weight(.bold)).foregroundStyle(Theme.ink)
    }

    private func labels(_ item: CriterionAverage, score: Int?, average: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            if let level = score.flatMap(item.criterion.level(for:)), !level.label.isBlank {
                Text(level.label).font(.subheadline).foregroundStyle(Theme.inkSoft)
            }
            Text("Community \(average)").font(.caption).foregroundStyle(Theme.inkSoft).monospacedDigit()
        }
        .lineLimit(1)
    }

    private func points(_ score: Int?) -> some View {
        Text(score.map(String.init) ?? "–")
            .font(.display(.title3))
            .foregroundStyle(score == nil ? Theme.inkSoft : Theme.ink)
            .monospacedDigit()
    }

    private func spoken(_ item: CriterionAverage, score: Int?, average: String) -> String {
        let level = score.flatMap(item.criterion.level(for:)).map { ", \($0.displayLabel)" } ?? ""
        let yours = score.map { "you \($0) out of \(item.criterion.maxPoints)\(level)" } ?? "you didn't score this"
        return "\(item.criterion.name): \(yours). Community average \(average)."
    }
}

/// Your criteria alone, when there's no community score on the same version to set them beside.
private struct YourCriteria: View {
    var version: SystemVersion
    var scores: [UUID: Int]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(version.criteria.enumerated()), id: \.element.id) { index, criterion in
                RowDivider(inset: 0)
                BreakdownRow(criterion: criterion, score: scores[criterion.id], color: Theme.criterionColor(index),
                             showsDescription: false, slot: index)
                    .padding(.vertical, 12)
                    .frame(minHeight: 50)
            }
            RowDivider(inset: 0)
        }
    }
}

/// A community average for one standard system version, flat on the ground: its number, who
/// it comes from, then each criterion's average as a tally split by rules.
private struct CommunityBlock: View {
    var score: CommunityScore

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(score.formattedAverage)
                    .font(.display(.title))
                    .foregroundStyle(Theme.ink)
                Text("/\(RankingRules.totalPoints)")
                    .font(.system(.subheadline, weight: .medium))
                    .foregroundStyle(Theme.inkSoft)
                Spacer(minLength: 8)
                if score.isLimited {
                    Tag(text: "Limited ratings", symbol: "person.badge.clock", tone: .warning)
                }
            }
            .monospacedDigit()
            Text("\(score.systemName) · version \(score.versionNumber) · \(score.userCount) \(score.userCount == 1 ? "person" : "people")")
                .font(.footnote)
                .foregroundStyle(Theme.inkSoft)
                .padding(.bottom, 6)

            VStack(spacing: 0) {
                ForEach(Array(score.criterionAverages.enumerated()), id: \.element.id) { index, item in
                    RowDivider(inset: 0)
                    row(item, index: index)
                }
                RowDivider(inset: 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Community score, \(score.systemName) version \(score.versionNumber): \(score.formattedAverage) out of 10 from \(score.userCount) \(score.userCount == 1 ? "person" : "people")\(score.isLimited ? ". Limited ratings." : "")")
    }

    private func row(_ item: CriterionAverage, index: Int) -> some View {
        let average = item.average.formatted(.number.precision(.fractionLength(1)))
        let name = Text(item.criterion.name).font(.subheadline.weight(.bold)).foregroundStyle(Theme.ink)
        let tally = TallyRow(points: Int(min(item.average, Double(item.criterion.maxPoints)).rounded()),
                             max: item.criterion.maxPoints, color: Theme.criterionColor(index), slot: index)
        let number = Text("\(average)/\(item.criterion.maxPoints)")
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(Theme.inkSoft)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                name.frame(minWidth: 96, alignment: .leading)
                tally
                Spacer(minLength: 8)
                number
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    name
                    Spacer(minLength: 8)
                    number
                }
                tally
            }
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.criterion.name) average \(average) out of \(item.criterion.maxPoints)")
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
                .padding(.horizontal, Theme.margin)
                .padding(.vertical, Theme.spacing)
            }
            .partialSheetBackground()
            .navigationTitle("How community scores work")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                        .tint(Theme.ink)
                }
            }
        }
        .ground(.place)
        .presentationDetents([.medium, .large])
    }
}
