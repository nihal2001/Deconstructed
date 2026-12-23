import SwiftUI

/// One position in the Log a visit progress row.
struct StepSegment: Identifiable {
    var id: Int
    /// Read by VoiceOver: "Food, 4 of 5".
    var spoken: String
    /// What a slide that isn't a criterion is called, and the symbol that stands in for the
    /// word when there are too many steps to fit it.
    var word = ""
    var symbol = "circle"
    /// Set for a criterion: its colour, and the points chosen so far.
    var color: Color?
    var points: Int?
}

/// Where the user is in Log a visit: the step's title and caption, the running total, back and
/// forward arrows, and a segment per step to jump with. The slides don't repeat any of it.
struct StepProgressHeader: View {
    var title: String
    var caption: String
    var segments: [StepSegment]
    var current: Int
    /// Nil hides the total, so it never reads 0 before anything is scored.
    var total: Int?
    var go: (Int) -> Void

    /// Past this many steps the segments are too narrow for words.
    private static let wordLimit = 8

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 0) {
                arrow("chevron.left", label: "Previous step", to: current - 1)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(.display(.title3))
                        .foregroundStyle(Theme.ink)
                        .minimumScaleFactor(0.75)
                        .accessibilityAddTraits(.isHeader)
                    Text(caption)
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(Theme.inkSoft)
                }
                .lineLimit(1)
                Spacer(minLength: 8)
                if let total { runningTotal(total) }
                arrow("chevron.right", label: "Next step", to: current + 1)
            }
            .padding(.horizontal, 4)
            .frame(minHeight: 44)

            segmentRow.padding(.horizontal, Theme.spacing)
        }
        // The slides scale with Dynamic Type; the header stays short so they have the room.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    /// Hidden rather than greyed at either end, so the title never shifts.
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

    private func runningTotal(_ total: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text("\(total)")
                .font(.display(.title3, weight: .bold).monospacedDigit())
                .foregroundStyle(Theme.ink)
                .contentTransition(.numericText())
            Text("/\(RankingRules.totalPoints)")
                .font(.display(.subheadline))
                .foregroundStyle(Theme.inkSoft)
        }
        .fixedSize()
        .animation(Motion.pop, value: total)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Running total \(total) out of \(RankingRules.totalPoints)")
    }

    private var segmentRow: some View {
        HStack(spacing: 4) {
            ForEach(segments) { segment in
                Button { go(segment.id) } label: { capsule(segment) }
                    .buttonStyle(.squish)
                    .accessibilityLabel("\(segment.spoken), step \(segment.id + 1) of \(segments.count)")
                    .accessibilityAddTraits(segment.id == current ? [.isSelected] : [])
            }
        }
        // A 20pt capsule in a 44pt target that only takes 28pt of the layout.
        .padding(.vertical, -8)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .animation(Motion.pop, value: current)
    }

    private func capsule(_ segment: StepSegment) -> some View {
        let isCurrent = segment.id == current
        // An unscored step keeps its criterion's colour, drawn thicker while it's the one open.
        let unscoredColor = segment.points == nil ? segment.color : nil
        let outline = unscoredColor ?? (isCurrent ? Theme.ink : .clear)
        return segmentText(segment)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 3)
            .frame(maxWidth: .infinity)
            .frame(height: 20)
            .background(segmentFill(segment), in: Capsule())
            .overlay { Capsule().strokeBorder(outline, lineWidth: isCurrent ? 3 : 1) }
            .frame(height: 44)
            .contentShape(Rectangle())
    }

    private func segmentFill(_ segment: StepSegment) -> Color {
        guard let color = segment.color else { return Theme.fill }
        return segment.points == nil ? color.opacity(segment.id == current ? 0.18 : 0) : color
    }

    @ViewBuilder
    private func segmentText(_ segment: StepSegment) -> some View {
        if let color = segment.color {
            Text(segment.points.map(String.init) ?? "")
                .font(.caption2.weight(.bold).monospacedDigit())
                .foregroundStyle(Theme.text(on: color))
        } else if segments.count > Self.wordLimit {
            Image(systemName: segment.symbol).font(.caption2.weight(.semibold)).foregroundStyle(Theme.ink)
        } else {
            Text(segment.word).font(.caption2.weight(.semibold)).foregroundStyle(Theme.ink)
        }
    }
}

/// One criterion: every selectable score with its label and what it means, best first. Nothing
/// is selected until the user chooses. It shows the roomiest layout that fits the screen with
/// every description in full, and scrolls only when text is too large for any of them.
struct CriterionScorePicker: View {
    var criterion: Criterion
    var color: Color
    @Binding var selection: Int?
    var onPick: () -> Void = {}

    /// Rubrics with more levels than this switch to a grid of numbers, with the chosen
    /// level's description below, so the page still fits on a small phone.
    private static let rowLimit = 6

    var body: some View {
        Group {
            if levels.count > Self.rowLimit {
                ViewThatFits(in: .vertical) {
                    VStack(alignment: .leading, spacing: 12) {
                        guidance
                        numberGrid
                    }
                    numberGrid
                }
            } else {
                // No line limits in here: a cut-off description would count as fitting.
                ViewThatFits(in: .vertical) {
                    VStack(alignment: .leading, spacing: 10) {
                        guidance
                        rows(.roomy)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        guidance
                        rows(.compact)
                    }
                    rows(.compact)
                    rows(.tight)
                    tiles(detailFont: .footnote)
                    tiles(detailFont: .caption2)
                    // Only at large text sizes. Choosing by description is the point of a rubric,
                    // so here the slide scrolls rather than hide what the scores mean.
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            guidance
                            rows(.roomy)
                        }
                        .padding(.bottom, Theme.spacing)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    // Highest first, so the best outcome reads at the top like a rubric sheet.
    private var levels: [ScoreLevel] { criterion.levels.sorted { $0.points > $1.points } }

    private func pick(_ level: ScoreLevel) {
        withAnimation(.snappy(duration: 0.2)) { selection = level.points }
        onPick()
    }

    @ViewBuilder
    private var guidance: some View {
        if !criterion.guidance.isBlank {
            Text(criterion.guidance)
                .font(.subheadline)
                .foregroundStyle(Theme.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func rows(_ density: ScoreChoiceRow.Density) -> some View {
        VStack(spacing: density.gap) {
            ForEach(levels) { level in
                ScoreChoiceRow(level: level, maxPoints: criterion.maxPoints, color: color,
                               isSelected: selection == level.points, density: density) { pick(level) }
            }
        }
    }

    /// Two columns, best first, reading left to right. For a small phone, where the rows don't fit.
    private func tiles(detailFont: Font) -> some View {
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            ForEach(Array(stride(from: 0, to: levels.count, by: 2)), id: \.self) { start in
                GridRow {
                    ForEach(levels[start..<min(start + 2, levels.count)]) { level in
                        ScoreChoiceTile(level: level, maxPoints: criterion.maxPoints, color: color,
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
        let shape = RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous)
        return Button { pick(level) } label: {
            Text("\(level.points)")
                .font(.display(.title3, weight: .bold).monospacedDigit())
                .foregroundStyle(isSelected ? Theme.text(on: color) : Theme.ink)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background { Gloss(shape: shape, strength: 0.45) }
                .background(isSelected ? color : Theme.plate, in: shape)
                .overlay { shape.strokeBorder(isSelected ? .white.opacity(0.6) : Theme.hairline, lineWidth: 1) }
                .shadow(color: color.opacity(isSelected ? 0.4 : 0), radius: 10, y: 5)
                .scaleEffect(isSelected ? 1.08 : 1)
                .animation(Motion.pop, value: isSelected)
        }
        .buttonStyle(.squish)
        .sensoryFeedback(.selection, trigger: isSelected)
        .accessibilityLabel("\(level.points) of \(criterion.maxPoints), \(level.displayLabel)")
        .accessibilityValue(level.detail)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

/// One selectable score as a full-width row: its points, its label and what it means.
struct ScoreChoiceRow: View {
    /// How tightly the rows pack. Each step down trades space, then a little type size.
    enum Density {
        case roomy, compact, tight

        var gap: CGFloat { self == .roomy ? 8 : 5 }
        var padding: CGFloat { self == .roomy ? 10 : 5 }
        var circle: CGFloat { self == .roomy ? 36 : 30 }
        var minHeight: CGFloat { self == .roomy ? 52 : 44 }
        var detailFont: Font { self == .tight ? .caption : .footnote }
    }

    var level: ScoreLevel
    var maxPoints: Int
    var color: Color
    var isSelected: Bool
    var density: Density = .roomy
    var select: () -> Void

    var body: some View {
        Button(action: select) {
            HStack(spacing: density == .roomy ? 12 : 10) {
                PointsCircle(points: level.points, color: color, isSelected: isSelected, size: density.circle)
                VStack(alignment: .leading, spacing: density == .roomy ? 2 : 0) {
                    labelLine
                    if !level.detail.isBlank {
                        Text(level.detail).font(density.detailFont).foregroundStyle(Theme.inkSoft)
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, density == .roomy ? 12 : 10)
            .padding(.vertical, density.padding)
            .frame(maxWidth: .infinity, minHeight: density.minHeight, alignment: .leading)
            .modifier(ChoicePlate(color: color, isSelected: isSelected))
        }
        .buttonStyle(.squish)
        .modifier(ChoiceSpeech(level: level, maxPoints: maxPoints, isSelected: isSelected))
    }

    /// The check sits beside the label, where it takes no width from the description, and is
    /// always laid out so nothing moves when it appears.
    private var labelLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(level.displayLabel).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
            Spacer(minLength: 0)
            Image(systemName: "checkmark.circle.fill")
                .font(.subheadline)
                .foregroundStyle(Theme.ink)
                .opacity(isSelected ? 1 : 0)
        }
    }
}

/// One selectable score as a tile in the two-column grid used where rows don't fit.
struct ScoreChoiceTile: View {
    var level: ScoreLevel
    var maxPoints: Int
    var color: Color
    var isSelected: Bool
    var detailFont: Font = .footnote
    var select: () -> Void

    var body: some View {
        Button(action: select) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    PointsCircle(points: level.points, color: color, isSelected: isSelected, size: 30)
                    Text(level.displayLabel)
                        .font(.subheadline.weight(.semibold))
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
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .modifier(ChoicePlate(color: color, isSelected: isSelected))
        }
        .buttonStyle(.squish)
        .modifier(ChoiceSpeech(level: level, maxPoints: maxPoints, isSelected: isSelected))
    }
}

/// A level's points in a circle, filled with the criterion's colour once chosen.
private struct PointsCircle: View {
    var points: Int
    var color: Color
    var isSelected: Bool
    var size: CGFloat

    var body: some View {
        Text("\(points)")
            .font(.display(.headline, weight: .bold).monospacedDigit())
            .foregroundStyle(isSelected ? Theme.text(on: color) : Theme.ink)
            .frame(minWidth: size, minHeight: size)
            .background { Gloss(shape: Circle(), strength: isSelected ? 0.45 : 0) }
            .background(isSelected ? color : color.opacity(0.14), in: Circle())
            .scaleEffect(isSelected ? 1.1 : 1)
            .animation(Motion.pop, value: isSelected)
    }
}

/// The glass behind a level: tinted, outlined and glowing in the criterion's colour when chosen.
private struct ChoicePlate: ViewModifier {
    var color: Color
    var isSelected: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous)
        content
            .background { Gloss(shape: shape, strength: 0.45) }
            .background(isSelected ? color.opacity(0.14) : Theme.plate, in: shape)
            .overlay { shape.strokeBorder(isSelected ? color : Theme.hairline, lineWidth: isSelected ? 2 : 1) }
            .shadow(color: color.opacity(isSelected ? 0.28 : 0), radius: 12, y: 6)
            .animation(Motion.pop, value: isSelected)
            .contentShape(shape)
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
