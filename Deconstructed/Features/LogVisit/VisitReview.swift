import SwiftUI

/// The last check before submitting, on the aubergine total sheet: the total set big with the
/// place's dish beside it, each criterion as a tally with the level chosen, and what else is
/// attached. Every row that can be changed is a button that opens its slide.
///
/// It never scrolls, so it comes in densities for `ViewThatFits` to choose from.
struct VisitReviewCard: View {
    enum Density {
        /// One row per item.
        case roomy
        /// A smaller total, with the notes and the date sharing a line.
        case compact
        /// Criteria in two columns without their tallies or labels, for a small phone or a long rubric.
        case columns
    }

    /// Nil when there is no system yet, which leaves only the notes and the date.
    var version: SystemVersion?
    var scores: [UUID: Int]
    var systemName: String
    var isCustom = false
    var showsVersion = false
    /// The rating being kept, if any. It still shows its total when its criteria can't be loaded.
    var keptRating: RatingRevision?
    /// "Notes · 2 dishes · 3 photos", or empty.
    var attachments: String
    var visitedOn: Date
    /// The place's own dish, drawn in full colour beside the total. Nil draws none.
    var dishKey: String?
    var density: Density = .roomy
    /// Nil when the rating is being kept, so its rows are only for reading.
    var editCriterion: ((Int) -> Void)?
    var editNotes: () -> Void
    var editVisit: () -> Void

    /// The widest criterion name, so the tallies line up in a column.
    @State private var nameColumn: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let version {
                scoreHeader(version)
                    .padding(.bottom, density == .roomy ? 10 : 6)
                RowDivider(inset: 0)
                criteriaRows(version)
            } else if let keptRating {
                RatingSummary(revision: keptRating, showsDescriptions: false)
                    .padding(.bottom, 8)
            } else {
                Text("Choose a ranking system to score this visit.")
                    .font(.subheadline).foregroundStyle(Theme.inkSoft)
                    .padding(.bottom, 8)
            }
            RowDivider(inset: 0)
            otherRows
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Total

    private func scoreHeader(_ version: SystemVersion) -> some View {
        let total = RatingEngine.completedTotal(scores: scores, version: version)
        let isRoomy = density == .roomy
        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                ScoreRing(version: version, scores: scores, total: total, diameter: isRoomy ? 112 : 70)
                FlowLayout(spacing: 6) {
                    Text(systemName).font(.display(.headline, weight: .bold)).foregroundStyle(Theme.ink)
                    if isCustom { Tag(text: "Custom", tone: .saved) }
                    if showsVersion { Tag(text: "v\(version.number)") }
                }
                if total == nil {
                    Text(status(version)).font(.footnote).foregroundStyle(Theme.inkSoft)
                }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if let dishKey {
                DishArt(key: dishKey)
                    .frame(width: isRoomy ? 116 : 76, height: isRoomy ? 116 : 76)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(version, total: total))
    }

    private func status(_ version: SystemVersion) -> String {
        "\(RatingEngine.answeredCount(scores: scores, version: version)) of \(version.criteria.count) criteria scored"
    }

    private func spoken(_ version: SystemVersion, total: Int?) -> String {
        let score = total.map { "\($0) out of \(RankingRules.totalPoints)" } ?? "No score yet, \(status(version))"
        return [score, "\(systemName) system", isCustom ? "custom" : nil,
                showsVersion ? "version \(version.number)" : nil].compactMap { $0 }.joined(separator: ", ")
    }

    // MARK: Criteria

    @ViewBuilder
    private func criteriaRows(_ version: SystemVersion) -> some View {
        if density == .columns {
            Grid(horizontalSpacing: 18, verticalSpacing: 0) {
                ForEach(Array(stride(from: 0, to: version.criteria.count, by: 2)), id: \.self) { start in
                    GridRow {
                        ForEach(start..<min(start + 2, version.criteria.count), id: \.self) { index in
                            criterionRow(version.criteria[index], at: index, version: version)
                        }
                    }
                }
            }
        } else {
            VStack(spacing: 0) {
                ForEach(Array(version.criteria.enumerated()), id: \.element.id) { index, criterion in
                    if index > 0 { RowDivider(inset: 0) }
                    criterionRow(criterion, at: index, version: version)
                }
            }
            .background(alignment: .topLeading) { nameMeasure(version) }
        }
    }

    /// Every name at its natural width, unseen, to size the name column.
    private func nameMeasure(_ version: SystemVersion) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(version.criteria) { criterion in
                Text(criterion.name).font(ReviewCriterionRow.nameFont).fixedSize()
            }
        }
        .hidden()
        .accessibilityHidden(true)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { nameColumn = $0 }
    }

    @ViewBuilder
    private func criterionRow(_ criterion: Criterion, at index: Int, version: SystemVersion) -> some View {
        let widest = version.criteria.map(\.maxPoints).max() ?? 0
        let tallyColumn = TallyMetrics.width(max: widest)
        let row = ReviewCriterionRow(criterion: criterion, score: scores[criterion.id], index: index,
                                     isCompact: density == .columns,
                                     nameColumn: nameColumn > 0 ? min(ceil(nameColumn), 120) : nil,
                                     tallyColumn: tallyColumn <= 100 ? tallyColumn : nil,
                                     showsChevron: editCriterion != nil && density != .columns)
        if let editCriterion {
            Button { editCriterion(index) } label: { row }
                .buttonStyle(.squish)
                .accessibilityHint(scores[criterion.id] == nil ? "Scores it" : "Changes this score")
        } else {
            row
        }
    }

    // MARK: Notes and date

    @ViewBuilder
    private var otherRows: some View {
        let notes = attachments.isEmpty ? "Add notes or photos" : attachments
        if density == .roomy {
            VStack(spacing: 0) {
                linkRow(notes, symbol: "square.and.pencil", hint: "Opens notes and photos", action: editNotes)
                RowDivider(inset: 0)
                linkRow("Visited \(visitedOn.visitFormatted)", symbol: "calendar", hint: "Opens the date and system",
                        action: editVisit)
            }
        } else {
            HStack(spacing: 12) {
                linkRow(notes, symbol: "square.and.pencil", hint: "Opens notes and photos", action: editNotes)
                linkRow(visitedOn.visitFormatted, symbol: "calendar", hint: "Opens the date and system", action: editVisit)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
    }

    private func linkRow(_ text: String, symbol: String, hint: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol).foregroundStyle(Theme.inkSoft).frame(minWidth: 20)
                Text(text).fontWeight(.semibold).foregroundStyle(Theme.ink).lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.inkSoft)
            }
            .font(.subheadline)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.squish)
        .accessibilityHint(hint)
    }
}

/// One criterion in the review: its name, its tally in the criterion's colour, the level chosen
/// and the points. In two columns, a single mark in its colour stands in for the tally.
private struct ReviewCriterionRow: View {
    static let nameFont: Font = .subheadline.weight(.bold)

    var criterion: Criterion
    var score: Int?
    var index: Int
    var isCompact: Bool
    var nameColumn: CGFloat?
    var tallyColumn: CGFloat?
    var showsChevron: Bool

    var body: some View {
        HStack(spacing: 10) {
            if isCompact {
                TallyMark(seed: index * 31)
                    .fill(Theme.criterionColor(index))
                    .frame(width: 7, height: 16)
                    .accessibilityHidden(true)
                name.layoutPriority(1)
            } else {
                name.frame(width: nameColumn, alignment: .leading)
                TallyRow(points: score, max: criterion.maxPoints, color: Theme.criterionColor(index), slot: index)
                    .frame(width: tallyColumn, alignment: .leading)
                levelText
            }
            Spacer(minLength: 4)
            Text(score.map(String.init) ?? "–")
                .font(.display(.title3, weight: .bold).monospacedDigit())
                .foregroundStyle(Theme.ink)
                .fixedSize()
            if showsChevron {
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.inkSoft)
            }
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var name: some View {
        Text(criterion.name)
            .font(Self.nameFont)
            .foregroundStyle(Theme.ink)
            .lineLimit(isCompact ? 1 : 2)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// The level chosen, softer. "Not scored" stands out in ink with a warning mark, since
    /// coloured words are hard to read on the sheets.
    @ViewBuilder
    private var levelText: some View {
        if score == nil {
            HStack(spacing: 4) {
                Image(systemName: "exclamationmark.circle.fill").imageScale(.small)
                    .foregroundStyle(Theme.warning)
                    .accessibilityHidden(true)
                Text(level).fontWeight(.semibold).foregroundStyle(Theme.ink)
            }
            .font(.subheadline)
            .lineLimit(1)
        } else {
            Text(level)
                .font(.subheadline)
                .foregroundStyle(Theme.inkSoft)
                .lineLimit(1)
        }
    }

    private var level: String {
        score.map { criterion.level(for: $0)?.label ?? "" } ?? "Not scored"
    }

    private var spoken: String {
        guard let score else { return "\(criterion.name), not scored, out of \(criterion.maxPoints)" }
        return "\(criterion.name), \(score) out of \(criterion.maxPoints), \(criterion.level(for: score)?.displayLabel ?? "")"
    }
}

/// Who will be able to read the visit and what that means, right above the button that shares
/// it. A flat row on the sheet, ruled off above; opens a menu to change it.
struct AudienceMenu: View {
    @Binding var visibility: Visibility
    var isCompact = false

    var body: some View {
        VStack(spacing: 0) {
            RowDivider(inset: 0)
            Menu {
                Picker("Shared with", selection: $visibility) {
                    ForEach(Visibility.allCases) { option in
                        Label(option.title, systemImage: option.symbol).tag(option)
                    }
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: visibility.symbol).font(.headline).foregroundStyle(Theme.ink).frame(minWidth: 24)
                    VStack(alignment: .leading, spacing: isCompact ? 0 : 2) {
                        Text("Shared with: \(visibility.title)")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                        Text(visibility.detail)
                            .font(isCompact ? .caption : .footnote).foregroundStyle(Theme.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.footnote.weight(.semibold)).foregroundStyle(Theme.inkSoft)
                }
                .padding(.vertical, isCompact ? 4 : 8)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Shared with \(visibility.title)")
            .accessibilityValue(visibility.detail)
        }
    }
}
