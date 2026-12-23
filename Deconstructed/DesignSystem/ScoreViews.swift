import SwiftUI

// The rubric is the product, so these views are used everywhere a score appears. Scores are tallies:
// one hand-cut mark per point (see Tally.swift). They are
// all driven by a `SystemVersion`; nothing here knows about any particular ranking system.

/// A whole score as a tally strip: every criterion's marks in its colour, grouped, with missed
/// points kept faint in their places, so the strip's length is the system and its colour is
/// the score. Wraps onto a second line when a big system doesn't fit.
struct ScoreBar: View {
    var version: SystemVersion
    var scores: [UUID: Int]
    /// Kept for callers; tally marks are one fixed size everywhere.
    var height: CGFloat = 12

    var body: some View {
        FlowLayout(spacing: TallyMetrics.groupGap, lineSpacing: 4) {
            ForEach(Array(version.criteria.enumerated()), id: \.element.id) { index, criterion in
                TallyRow(points: scores[criterion.id], max: max(criterion.maxPoints, 0),
                         color: Theme.criterionColor(index), slot: index)
            }
        }
        .animation(Motion.pop, value: scores)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ScoreText.spoken(version: version, scores: scores))
    }
}

/// The total, set big in Bricolage with "/10" beside it. (It was once a ring; the name stays
/// for its callers.) `diameter` sets the size of the number.
struct ScoreRing: View {
    var version: SystemVersion
    var scores: [UUID: Int]
    var total: Int?
    var diameter: CGFloat = 72

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(total.map(String.init) ?? "–")
                .font(.display(size: diameter * 0.78, weight: .heavy, relativeTo: .largeTitle))
                .foregroundStyle(Theme.ink)
                .contentTransition(.numericText())
                .minimumScaleFactor(0.6)
            Text("/\(RankingRules.totalPoints)")
                .font(.system(size: max(13, diameter * 0.22), weight: .medium))
                .foregroundStyle(Theme.inkSoft)
        }
        .lineLimit(1)
        .animation(.snappy, value: total)
        .accessibilityHidden(true) // the badge beside it carries the spoken score
    }
}

enum ScoreText {
    static func spoken(version: SystemVersion, scores: [UUID: Int]) -> String {
        version.criteria.map { criterion in
            if let score = scores[criterion.id] {
                "\(criterion.name) \(score) of \(criterion.maxPoints)"
            } else {
                "\(criterion.name) not scored"
            }
        }.joined(separator: ", ")
    }
}

/// “8/10 · Fast Casual”. The system name always travels with the number.
struct ScoreBadge: View {
    enum Size {
        case compact, regular, large
    }

    var total: Int?
    var systemName: String
    var size: Size = .regular
    var isCustom = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(total.map(String.init) ?? "–")
                .font(.display(numberStyle, weight: .heavy))
                .foregroundStyle(Theme.ink)
                .contentTransition(.numericText())
            Text("/\(RankingRules.totalPoints)")
                .font(.display(denominatorStyle, weight: .regular))
                .foregroundStyle(Theme.inkSoft)
            Text(" · \(systemName)")
                .font(labelFont)
                .foregroundStyle(Theme.inkSoft)
                .lineLimit(1)
            if isCustom {
                Text("  custom")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.saved)
            }
        }
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(total.map(String.init) ?? "No score") out of \(RankingRules.totalPoints), \(systemName) system\(isCustom ? ", custom" : "")")
    }

    private var numberStyle: Font.TextStyle {
        switch size {
        case .compact: .headline
        case .regular: .title2
        case .large: .largeTitle
        }
    }

    private var denominatorStyle: Font.TextStyle {
        switch size {
        case .compact: .subheadline
        case .regular: .headline
        case .large: .title2
        }
    }

    private var labelFont: Font {
        size == .compact ? .footnote.weight(.medium) : .subheadline.weight(.medium)
    }
}

/// Criterion-by-criterion explanation of a score: points, the label chosen and what it means.
struct BreakdownList: View {
    var version: SystemVersion
    var scores: [UUID: Int]
    var showsDescriptions = true

    var body: some View {
        VStack(alignment: .leading, spacing: showsDescriptions ? 14 : 8) {
            ForEach(Array(version.criteria.enumerated()), id: \.element.id) { index, criterion in
                BreakdownRow(criterion: criterion, score: scores[criterion.id],
                             color: Theme.criterionColor(index), showsDescription: showsDescriptions, slot: index)
            }
        }
    }
}

struct BreakdownRow: View {
    var criterion: Criterion
    var score: Int?
    var color: Color
    var showsDescription = true
    /// The criterion's place in its system, so its marks keep their shape.
    var slot: Int = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 10) {
                    Text(criterion.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                        .frame(minWidth: 96, alignment: .leading)
                    TallyRow(points: score, max: criterion.maxPoints, color: color, slot: slot)
                    levelLabel
                    Spacer(minLength: 8)
                    points
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(criterion.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                        levelLabel
                        Spacer(minLength: 8)
                        points
                    }
                    TallyRow(points: score, max: criterion.maxPoints, color: color, slot: slot)
                }
            }
            if showsDescription {
                Text(score.flatMap(criterion.level(for:))?.detail ?? "Not scored yet.")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    @ViewBuilder private var levelLabel: some View {
        if let level = score.flatMap(criterion.level(for:)), !level.label.isBlank {
            Text(level.label).font(.subheadline).foregroundStyle(Theme.inkSoft).lineLimit(1)
        }
    }

    private var points: some View {
        Text(score.map(String.init) ?? "–")
            .font(.display(.title3, weight: .bold))
            .foregroundStyle(score == nil ? Theme.inkSoft : Theme.ink)
    }

    private var spoken: String {
        guard let score else { return "\(criterion.name), not scored, out of \(criterion.maxPoints)" }
        let level = criterion.level(for: score)
        return "\(criterion.name), \(score) out of \(criterion.maxPoints). \(level?.displayLabel ?? ""). \(showsDescription ? level?.detail ?? "" : "")"
    }
}

/// A score with its name beside it: the ring holds the total, so nothing next to it repeats
/// the number. Use this wherever there is room for a ring, and `ScoreBadge` where there isn't.
struct ScoreHeader: View {
    var version: SystemVersion
    var scores: [UUID: Int]
    var total: Int?
    var systemName: String
    var isCustom = false
    /// Adds "v2" when the version matters.
    var showsVersion = false
    /// One more line, such as the date of the visit.
    var caption: String?
    var diameter: CGFloat = 72

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            ScoreRing(version: version, scores: scores, total: total, diameter: diameter)
            VStack(alignment: .leading, spacing: 3) {
                FlowLayout(spacing: 6) {
                    Text(systemName).font(.display(.headline)).foregroundStyle(Theme.ink)
                    if isCustom { Tag(text: "Custom", tone: .saved) }
                    if showsVersion { Tag(text: "v\(version.number)") }
                }
                Text(status).font(.footnote).foregroundStyle(Theme.inkSoft)
                if let caption { Text(caption).font(.footnote).foregroundStyle(Theme.inkSoft) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var status: String {
        total == nil
            ? "\(RatingEngine.answeredCount(scores: scores, version: version)) of \(version.criteria.count) criteria scored"
            : "out of \(RankingRules.totalPoints)"
    }

    private var spoken: String {
        let score = total.map { "\($0) out of \(RankingRules.totalPoints)" } ?? "No score yet, \(status)"
        return [score, "\(systemName) system", isCustom ? "custom" : nil,
                showsVersion ? "version \(version.number)" : nil, caption].compactMap { $0 }.joined(separator: ", ")
    }
}

/// A full, self-explaining rating resolved from a revision: the ring with the total and the
/// system's name, then each criterion. The total is printed once.
struct RatingSummary: View {
    @Environment(AppModel.self) private var model
    var revision: RatingRevision
    var size: ScoreBadge.Size = .regular
    var showsDescriptions = true
    /// False leaves only the header, for a page that shows the breakdown separately.
    var showsBreakdown = true
    var caption: String?

    var body: some View {
        let isCustom = model.systems[revision.systemID].map { !$0.isStandard } ?? false
        VStack(alignment: .leading, spacing: 14) {
            if let version = model.versions[revision.versionID] {
                if size == .compact {
                    ScoreBadge(total: revision.total, systemName: model.systemName(revision.systemID), size: size, isCustom: isCustom)
                    ScoreBar(version: version, scores: revision.scores)
                } else {
                    ScoreHeader(version: version, scores: revision.scores, total: revision.total,
                                systemName: model.systemName(revision.systemID), isCustom: isCustom,
                                showsVersion: version.number > 1 || !isCurrent(version), caption: caption,
                                diameter: size == .large ? 88 : 66)
                }
                if showsBreakdown {
                    BreakdownList(version: version, scores: revision.scores, showsDescriptions: showsDescriptions)
                }
            } else {
                ScoreBadge(total: revision.total, systemName: model.systemName(revision.systemID), size: size, isCustom: isCustom)
                Text("The criteria for this rating aren't available.")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
            }
        }
    }

    private func isCurrent(_ version: SystemVersion) -> Bool {
        model.systems[version.systemID]?.currentVersionID == version.id
    }
}

/// Community average for one standard system version. Visually distinct from personal
/// scores: outlined, labelled "Community", and never mixed with other rubrics.
struct CommunityScoreCard: View {
    var score: CommunityScore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(score.formattedAverage)
                    .font(.display(.title, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Text("/\(RankingRules.totalPoints)")
                    .font(.display(.headline, weight: .regular))
                    .foregroundStyle(Theme.inkSoft)
                Spacer()
                if score.isLimited {
                    Tag(text: "Limited ratings", symbol: "person.badge.clock", tone: .warning)
                }
            }
            Text("\(score.systemName) · version \(score.versionNumber) · \(score.userCount) \(score.userCount == 1 ? "person" : "people")")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.inkSoft)

            VStack(spacing: 8) {
                ForEach(Array(score.criterionAverages.enumerated()), id: \.element.id) { index, item in
                    HStack(spacing: 10) {
                        Text(item.criterion.name)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(Theme.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        TallyRow(points: Int(min(item.average, Double(item.criterion.maxPoints)).rounded()),
                                 max: item.criterion.maxPoints, color: Theme.criterionColor(index), slot: index)
                        Text("\(item.average.formatted(.number.precision(.fractionLength(1))))/\(item.criterion.maxPoints)")
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(Theme.inkSoft)
                            .frame(minWidth: 48, alignment: .trailing)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(item.criterion.name) average \(item.average.formatted(.number.precision(.fractionLength(1)))) out of \(item.criterion.maxPoints)")
                }
            }
        }
        .padding(Theme.spacing)
        .frame(maxWidth: .infinity, alignment: .leading)
        // A sunk well, so it never reads as your own score.
        .background(Theme.fill, in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Community score, \(score.systemName) version \(score.versionNumber): \(score.formattedAverage) out of 10 from \(score.userCount) \(score.userCount == 1 ? "person" : "people")\(score.isLimited ? ". Limited ratings." : "")")
    }
}

/// "Food 5 · Service 2 · Value 2 · Atmosphere 1": the system's ten points as one tally strip,
/// every mark filled in its criterion's colour, with the names below.
struct AllocationStrip: View {
    var criteria: [Criterion]
    /// Turn off only where the names and points are printed right beside the strip.
    var showsLegend = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FlowLayout(spacing: TallyMetrics.groupGap, lineSpacing: 4) {
                ForEach(Array(criteria.enumerated()), id: \.element.id) { index, criterion in
                    TallyRow(points: criterion.maxPoints, max: max(criterion.maxPoints, 0),
                             color: Theme.criterionColor(index), slot: index)
                }
            }
            .accessibilityHidden(true)

            if showsLegend {
                // Each name keeps a mark in its colour, so the strip's groups can be told apart by
                // more than colour and order.
                FlowLayout(spacing: 12, lineSpacing: 4) {
                    ForEach(Array(criteria.enumerated()), id: \.element.id) { index, criterion in
                        HStack(spacing: 5) {
                            TallyMark(seed: index * 31)
                                .fill(Theme.criterionColor(index))
                                .frame(width: 6, height: 13)
                            Text("\(criterion.name.isBlank ? "Unnamed" : criterion.name) \(criterion.maxPoints)")
                                .font(.footnote)
                                .foregroundStyle(Theme.inkSoft)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Criteria: " + criteria.map { "\($0.name) \($0.maxPoints) points" }.joined(separator: ", "))
    }
}

/// Wraps children onto as many lines as needed, so chips survive large Dynamic Type sizes.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    /// The gap between lines, when it should differ from the gap between items.
    var lineSpacing: CGFloat?

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width ?? .infinity, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, origin) in zip(subviews, arrange(width: bounds.width, subviews: subviews).origins) {
            subview.place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
                          proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (size: CGSize, origins: [CGPoint]) {
        var origins: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
            // A point of slack: the width handed back at placement is rounded to the pixel, which
            // could otherwise wrap a last item that was measured as fitting.
            if x > 0, x + size.width > width + 1 {
                x = 0
                y += rowHeight + (lineSpacing ?? spacing)
                rowHeight = 0
            }
            origins.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return (CGSize(width: widest, height: y + rowHeight), origins)
    }
}
