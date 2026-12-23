import SwiftUI

/// The last check before submitting: the total, each criterion with the level chosen, and what
/// else is attached. Every row that can be changed is a button that opens its slide.
///
/// It never scrolls, so it comes in densities for `ViewThatFits` to choose from.
struct VisitReviewCard: View {
    enum Density {
        /// One row per item.
        case roomy
        /// A smaller ring, with the notes and the date sharing a line.
        case compact
        /// Criteria in two columns without their labels, for a small phone or a long rubric.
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
    var density: Density = .roomy
    /// Nil when the rating is being kept, so its rows are only for reading.
    var editCriterion: ((Int) -> Void)?
    var editNotes: () -> Void
    var editVisit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: density == .roomy ? 8 : 4) {
            if let version {
                ScoreHeader(version: version, scores: scores,
                            total: RatingEngine.completedTotal(scores: scores, version: version),
                            systemName: systemName, isCustom: isCustom, showsVersion: showsVersion,
                            diameter: density == .roomy ? 72 : 54)
                criteriaRows(version)
            } else if let keptRating {
                RatingSummary(revision: keptRating, showsDescriptions: false)
            } else {
                Text("Choose a ranking system to score this visit.")
                    .font(.subheadline).foregroundStyle(Theme.inkSoft)
            }
            RowDivider(inset: 0)
            otherRows
        }
        .card(padding: density == .roomy ? 14 : 10)
    }

    @ViewBuilder
    private func criteriaRows(_ version: SystemVersion) -> some View {
        if density == .columns {
            Grid(horizontalSpacing: 14, verticalSpacing: 0) {
                ForEach(Array(stride(from: 0, to: version.criteria.count, by: 2)), id: \.self) { start in
                    GridRow {
                        ForEach(start..<min(start + 2, version.criteria.count), id: \.self) { index in
                            criterionRow(version.criteria[index], at: index)
                        }
                    }
                }
            }
        } else {
            VStack(spacing: 0) {
                ForEach(Array(version.criteria.enumerated()), id: \.element.id) { index, criterion in
                    criterionRow(criterion, at: index)
                }
            }
        }
    }

    @ViewBuilder
    private func criterionRow(_ criterion: Criterion, at index: Int) -> some View {
        let row = ReviewCriterionRow(criterion: criterion, score: scores[criterion.id],
                                     color: Theme.criterionColor(index), showsLevel: density != .columns,
                                     showsChevron: editCriterion != nil && density != .columns)
        if let editCriterion {
            Button { editCriterion(index) } label: { row }
                .buttonStyle(.squish)
                .accessibilityHint(scores[criterion.id] == nil ? "Scores it" : "Changes this score")
        } else {
            row
        }
    }

    @ViewBuilder
    private var otherRows: some View {
        let notes = attachments.isEmpty ? "Add notes or photos" : attachments
        if density == .roomy {
            VStack(spacing: 0) {
                linkRow(notes, symbol: "square.and.pencil", hint: "Opens notes and photos", action: editNotes)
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
                Text(text).foregroundStyle(Theme.ink).lineLimit(1)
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

/// One criterion in the review: its colour and name, the level chosen, and the points.
private struct ReviewCriterionRow: View {
    var criterion: Criterion
    var score: Int?
    var color: Color
    var showsLevel: Bool
    var showsChevron: Bool

    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 10, height: 10)
            Text(criterion.name)
                .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                .layoutPriority(1)
            if showsLevel {
                Text(level).font(.subheadline).foregroundStyle(score == nil ? Theme.warning : Theme.inkSoft)
            }
            Spacer(minLength: 4)
            Text("\(score.map(String.init) ?? "–")/\(criterion.maxPoints)")
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(score == nil ? Theme.warning : Theme.ink)
                .fixedSize()
            if showsChevron {
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.inkSoft)
            }
        }
        .lineLimit(1)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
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
/// it. Opens a menu to change it.
struct AudienceMenu: View {
    @Binding var visibility: Visibility
    var isCompact = false

    var body: some View {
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
            .padding(.horizontal, 14)
            .padding(.vertical, isCompact ? 6 : 10)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(Theme.plate, in: shape)
            .overlay { shape.strokeBorder(Theme.hairline, lineWidth: 1) }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Shared with \(visibility.title)")
        .accessibilityValue(visibility.detail)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous)
    }
}
