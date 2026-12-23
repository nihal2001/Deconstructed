import SwiftUI

/// One position in the Log a visit progress row.
struct StepSegment: Identifiable {
    var id: Int
    /// Read by VoiceOver: "Food, 4 of 5".
    var spoken: String
    /// The word printed under the step's points or symbol: a criterion's name, or "Visit",
    /// "Notes" and "Review" for the other steps.
    var word = ""
    var symbol = "circle"
    /// Set for a criterion: the points chosen so far.
    var isCriterion = false
    var points: Int?
}

/// Where the user is in Log a visit: a row of steps, each criterion showing its chosen points
/// (or "–") with its name below, the open step circled by the pen ring, and back and forward
/// arrows at either end. Every step is a button that jumps to it.
struct StepProgressHeader: View {
    var segments: [StepSegment]
    var current: Int
    var go: (Int) -> Void

    @Environment(\.ground) private var ground

    /// Past this many criteria the words no longer fit under the steps.
    private static let wordLimit = 4

    private var showsWords: Bool {
        segments.filter(\.isCriterion).count <= Self.wordLimit
    }

    var body: some View {
        HStack(spacing: 0) {
            arrow("chevron.left", label: "Previous step", to: current - 1)
            // Every column shares the width and is tappable edge to edge, so there are no dead
            // gaps between the steps.
            HStack(alignment: .top, spacing: 0) {
                ForEach(segments) { segment in
                    Button { go(segment.id) } label: { column(segment) }
                        .buttonStyle(.squish)
                        .accessibilityLabel("\(segment.spoken), step \(segment.id + 1) of \(segments.count)")
                        .accessibilityAddTraits(segment.id == current ? [.isSelected] : [])
                }
            }
            arrow("chevron.right", label: "Next step", to: current + 1)
        }
        // A navigation strip: it stays short so the slides keep their room at large text sizes.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .animation(Motion.pop, value: current)
    }

    /// Hidden rather than greyed at either end, so the row never shifts.
    private func arrow(_ symbol: String, label: String, to index: Int) -> some View {
        let isAvailable = segments.indices.contains(index)
        return Button { go(index) } label: {
            Image(systemName: symbol)
                .font(.headline)
                .foregroundStyle(Theme.ink)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.squish)
        .opacity(isAvailable ? 1 : 0)
        .disabled(!isAvailable)
        .accessibilityHidden(!isAvailable)
        .accessibilityLabel(label)
    }

    private func column(_ segment: StepSegment) -> some View {
        let isCurrent = segment.id == current
        return VStack(spacing: 1) {
            glyph(segment)
                .foregroundStyle(Theme.ink)
                .frame(width: 34, height: 34)
                .penRing(isCurrent, stain: ground.isDark ? ground.tone : Theme.pale,
                         inset: EdgeInsets(top: 3, leading: 3, bottom: 3, trailing: 3))
            if showsWords, !segment.word.isEmpty {
                Text(segment.word)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    // A name of several words may take two lines; one word shrinks rather
                    // than break in the middle.
                    .lineLimit(segment.word.contains(" ") ? 2 : 1)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.6)
                    // The strip allows larger sizes for its numbers and symbols than its
                    // narrow columns have room for in words.
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .top)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func glyph(_ segment: StepSegment) -> some View {
        if segment.isCriterion {
            Text(segment.points.map(String.init) ?? "–")
                .font(.display(.title3, weight: .bold).monospacedDigit())
                .contentTransition(.numericText())
        } else {
            Image(systemName: segment.symbol).font(.subheadline.weight(.semibold))
        }
    }
}

/// The running total, "6/10", shown once something is scored.
struct RunningTotalLabel: View {
    var total: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text("\(total)")
                .font(.display(.title3, weight: .bold).monospacedDigit())
                .foregroundStyle(Theme.ink)
                .contentTransition(.numericText())
            Text("/\(RankingRules.totalPoints)")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.inkSoft)
        }
        .fixedSize()
        .animation(Motion.pop, value: total)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Running total \(total) out of \(RankingRules.totalPoints)")
    }
}

/// One criterion on its own sheet: its name and guidance, then every selectable score with its
/// label and what it means, best first. Nothing is selected until the user chooses; the chosen
/// score's number is circled by the pen ring. It shows the roomiest layout that fits the screen
/// with every description in full, and scrolls only when text is too large for any of them.
struct CriterionScorePicker: View {
    var criterion: Criterion
    /// "1 of 4 · up to 5 points", shown under the name in the roomier layouts and always read
    /// with it.
    var caption: String
    @Binding var selection: Int?
    var onPick: () -> Void = {}

    /// Rubrics with more levels than this switch to a grid of numbers, with the chosen
    /// level's description below, so the page still fits on a small phone.
    private static let rowLimit = 6

    /// The widest level label, so the labels line up in a column like a rubric sheet.
    @State private var labelColumn: CGFloat = 0
    @State private var width: CGFloat = 0

    var body: some View {
        Group {
            if levels.count > Self.rowLimit {
                ViewThatFits(in: .vertical) {
                    VStack(alignment: .leading, spacing: 10) {
                        heading(showsGuidance: true)
                        numberGrid
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        heading(showsGuidance: false)
                        numberGrid
                    }
                }
            } else {
                // No line limits in here: a cut-off description would count as fitting.
                ViewThatFits(in: .vertical) {
                    if let column = threeColumn {
                        VStack(alignment: .leading, spacing: 8) {
                            heading(showsGuidance: true)
                            rows(.roomy, labelColumn: column)
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        heading(showsGuidance: true)
                        rows(.roomy)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        heading(showsGuidance: true)
                        rows(.compact)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        heading(showsGuidance: true, showsCaption: false)
                        rows(.compact)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        heading(showsGuidance: false)
                        rows(.compact)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        heading(showsGuidance: false)
                        rows(.tight)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        heading(showsGuidance: false)
                        tiles(detailFont: .footnote)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        heading(showsGuidance: false)
                        tiles(detailFont: .caption2)
                    }
                    // Only at large text sizes. Choosing by description is the point of a rubric,
                    // so here the slide scrolls rather than hide what the scores mean.
                    ScrollView {
                        VStack(alignment: .leading, spacing: 8) {
                            heading(showsGuidance: true)
                            rows(.roomy)
                        }
                        .padding(.bottom, Theme.spacing)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(alignment: .topLeading) { labelMeasure }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    // Highest first, so the best outcome reads at the top like a rubric sheet.
    private var levels: [ScoreLevel] { criterion.levels.sorted { $0.points > $1.points } }

    /// Labels in their own column only while that leaves the descriptions most of the width.
    private var threeColumn: CGFloat? {
        guard labelColumn > 0, width > 0 else { return nil }
        return labelColumn <= (width - PointsMark.width - 24) * 0.4 ? ceil(labelColumn) : nil
    }

    /// Every label at its natural width, unseen, to size the label column.
    private var labelMeasure: some View {
        ZStack(alignment: .topLeading) {
            ForEach(levels) { level in
                Text(level.displayLabel).font(ScoreChoiceRow.labelFont).fixedSize()
            }
        }
        .hidden()
        .accessibilityHidden(true)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { labelColumn = $0 }
    }

    private func pick(_ level: ScoreLevel) {
        withAnimation(.snappy(duration: 0.2)) { selection = level.points }
        onPick()
    }

    /// The criterion's name, big, over its step caption, with its guidance beside it when it
    /// is short enough and below it when not, over a rule. The tighter layouts leave out the
    /// caption and the guidance; VoiceOver hears the caption with the name either way.
    private func heading(showsGuidance: Bool, showsCaption: Bool? = nil) -> some View {
        let showsCaption = showsCaption ?? showsGuidance
        return VStack(alignment: .leading, spacing: 8) {
            if showsGuidance, !criterion.guidance.isBlank {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        titleBlock(showsCaption: showsCaption)
                        guidance.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        titleBlock(showsCaption: showsCaption)
                        guidance.fixedSize(horizontal: false, vertical: true)
                    }
                }
            } else {
                titleBlock(showsCaption: showsCaption)
            }
            RowDivider(inset: 0)
        }
    }

    private func titleBlock(showsCaption: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            title
            if showsCaption, !caption.isEmpty {
                Text(caption)
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSoft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityHidden(true) // the title already speaks it
            }
        }
    }

    private var title: some View {
        Text(criterion.name)
            .font(.display(.title))
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .accessibilityLabel("\(criterion.name), \(caption)")
            .accessibilityAddTraits(.isHeader)
    }

    private var guidance: some View {
        Text(criterion.guidance)
            .font(.subheadline)
            .foregroundStyle(Theme.inkSoft)
    }

    private func rows(_ density: ScoreChoiceRow.Density, labelColumn: CGFloat? = nil) -> some View {
        VStack(spacing: density.gap) {
            ForEach(levels) { level in
                ScoreChoiceRow(level: level, maxPoints: criterion.maxPoints, isSelected: selection == level.points,
                               density: density, labelColumn: labelColumn) { pick(level) }
            }
        }
    }

    /// Two columns, best first, reading left to right. For a small phone, where the rows don't fit.
    private func tiles(detailFont: Font) -> some View {
        Grid(horizontalSpacing: 14, verticalSpacing: 6) {
            ForEach(Array(stride(from: 0, to: levels.count, by: 2)), id: \.self) { start in
                GridRow(alignment: .top) {
                    ForEach(levels[start..<min(start + 2, levels.count)]) { level in
                        ScoreChoiceTile(level: level, maxPoints: criterion.maxPoints,
                                        isSelected: selection == level.points, detailFont: detailFont) { pick(level) }
                    }
                }
            }
        }
        // Tiles stretch to match their neighbour, not to fill the slide.
        .fixedSize(horizontal: false, vertical: true)
    }

    private var numberGrid: some View {
        VStack(alignment: .leading, spacing: 12) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 48), spacing: 8)], spacing: 8) {
                ForEach(levels.reversed()) { level in numberCell(level) }
            }
            VStack(alignment: .leading, spacing: 3) {
                if let chosen = selection.flatMap(criterion.level(for:)) {
                    Text("\(chosen.points) · \(chosen.displayLabel)")
                        .font(.headline).foregroundStyle(Theme.ink)
                    Text(chosen.detail).font(.subheadline).foregroundStyle(Theme.inkSoft)
                } else {
                    Text("Pick a score to see what it means.")
                        .font(.subheadline).foregroundStyle(Theme.inkSoft)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .topLeading)
            .accessibilityHidden(true) // each number already speaks its label and description
        }
    }

    private func numberCell(_ level: ScoreLevel) -> some View {
        let isSelected = selection == level.points
        return Button { pick(level) } label: {
            PointsMark(points: level.points, isSelected: isSelected)
                .frame(maxWidth: .infinity, minHeight: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.squish)
        .sensoryFeedback(.selection, trigger: isSelected)
        .accessibilityLabel("\(level.points) of \(criterion.maxPoints), \(level.displayLabel)")
        .accessibilityValue(level.detail)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

/// One selectable score as a full-width row lying on the sheet: its points, its label in bold
/// and what it means, softer. With a label column the three sit side by side like a rubric;
/// without one the description goes under the label.
struct ScoreChoiceRow: View {
    /// How tightly the rows pack. Each step down trades space, then a little type size.
    enum Density {
        case roomy, compact, tight

        var gap: CGFloat { self == .roomy ? 4 : 0 }
        var padding: CGFloat { self == .roomy ? 6 : self == .compact ? 3 : 1 }
        var mark: CGFloat { self == .roomy ? PointsMark.width : 30 }
        var detailFont: Font { self == .tight ? .caption : .footnote }
    }

    static let labelFont: Font = .subheadline.weight(.bold)

    var level: ScoreLevel
    var maxPoints: Int
    var isSelected: Bool
    var density: Density = .roomy
    /// The width of the label column, or nil to put the description under the label.
    var labelColumn: CGFloat?
    var select: () -> Void

    var body: some View {
        Button(action: select) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                PointsMark(points: level.points, isSelected: isSelected, size: density.mark)
                if let labelColumn {
                    label.frame(width: labelColumn, alignment: .leading)
                    detail
                } else {
                    VStack(alignment: .leading, spacing: density == .roomy ? 1 : 0) {
                        label
                        detail
                    }
                }
                Spacer(minLength: 0)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, density.padding)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.squish)
        .modifier(ChoiceSpeech(level: level, maxPoints: maxPoints, isSelected: isSelected))
    }

    private var label: some View {
        Text(level.displayLabel).font(Self.labelFont).foregroundStyle(Theme.ink)
    }

    @ViewBuilder
    private var detail: some View {
        if !level.detail.isBlank {
            Text(level.detail).font(density.detailFont).foregroundStyle(Theme.inkSoft)
        }
    }
}

/// One selectable score in the two-column layout used where rows don't fit.
struct ScoreChoiceTile: View {
    var level: ScoreLevel
    var maxPoints: Int
    var isSelected: Bool
    var detailFont: Font = .footnote
    var select: () -> Void

    var body: some View {
        Button(action: select) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    PointsMark(points: level.points, isSelected: isSelected, size: 30)
                    Text(level.displayLabel)
                        .font(ScoreChoiceRow.labelFont)
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                Text(level.detail)
                    .font(detailFont)
                    .foregroundStyle(Theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.squish)
        .modifier(ChoiceSpeech(level: level, maxPoints: maxPoints, isSelected: isSelected))
    }
}

/// A level's points, set in Bricolage on the sheet and circled by the pen ring once chosen.
private struct PointsMark: View {
    static let width: CGFloat = 36

    var points: Int
    var isSelected: Bool
    var size: CGFloat = PointsMark.width

    @Environment(\.ground) private var ground

    var body: some View {
        Text("\(points)")
            .font(.display(.title3, weight: .bold).monospacedDigit())
            .foregroundStyle(Theme.ink)
            .frame(width: size, height: size)
            // A pale wash on a light sheet; on a dark one the wash is a shade of the sheet,
            // so the pale number keeps its contrast.
            .penRing(isSelected, stain: ground.isDark ? ground.tone : Theme.pale,
                     inset: EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))
            .animation(Motion.pop, value: isSelected)
    }
}

private struct ChoiceSpeech: ViewModifier {
    var level: ScoreLevel
    var maxPoints: Int
    var isSelected: Bool

    func body(content: Content) -> some View {
        content
            .sensoryFeedback(.selection, trigger: isSelected)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(level.points) of \(maxPoints), \(level.displayLabel)")
            .accessibilityValue(level.detail)
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}
