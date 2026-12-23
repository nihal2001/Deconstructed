import SwiftUI

/// Points down, and turns over when what it belongs to is open.
struct DisclosureChevron: View {
    var isOpen: Bool

    var body: some View {
        Image(systemName: "chevron.down")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.inkSoft)
            .rotationEffect(.degrees(isOpen ? 180 : 0))
            .accessibilityHidden(true)
    }
}

/// The closed state of a panel that opens in place: a title, what is inside, and a chevron.
struct DisclosureRow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var title: String
    var detail: String
    @Binding var isOpen: Bool

    var body: some View {
        Button {
            withAnimation(reduceMotion ? nil : Motion.pop) { isOpen.toggle() }
        } label: {
            HStack(spacing: 10) {
                Text(title).font(.display(.headline, weight: .bold)).foregroundStyle(Theme.ink)
                Spacer(minLength: 8)
                Text(detail).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.inkSoft)
                DisclosureChevron(isOpen: isOpen)
            }
            .padding(.vertical, 10)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
    }
}

struct MissingDescriptionLabel: View {
    var body: some View {
        Label {
            Text("Needs a description").foregroundStyle(Theme.ink)
        } icon: {
            Image(systemName: "exclamationmark.circle").foregroundStyle(Theme.warning)
        }
        .font(.footnote)
    }
}

/// The number a score level is for, on a small paper disc.
struct PointsTile: View {
    var points: Int
    var size: CGFloat
    var fill: Color
    var textColor: Color

    var body: some View {
        Text("\(points)")
            .font(.display(.subheadline, weight: .heavy).monospacedDigit())
            .foregroundStyle(textColor)
            .frame(minWidth: size, minHeight: size)
            .background(fill, in: Circle())
            .accessibilityLabel("\(points) point\(points == 1 ? "" : "s")")
    }
}

// MARK: - Reading

/// Every criterion as a short row that opens in place to show what each score means. Several
/// can be open at once, so they can be compared.
struct CriterionMeanings: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var criteria: [Criterion]
    @State private var openCriteria: Set<UUID> = []

    private var allOpen: Bool { criteria.allSatisfy { openCriteria.contains($0.id) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if criteria.isEmpty {
                SectionTitle("What each score means")
                Text("No criteria yet.").font(.subheadline).foregroundStyle(Theme.inkSoft)
            } else {
                SectionTitle("What each score means", actionTitle: allOpen ? "Hide all" : "Show all", action: toggleAll)
                // Flat rows on the ground, split by rules.
                VStack(spacing: 0) {
                    RowDivider(inset: 0)
                    ForEach(Array(criteria.enumerated()), id: \.element.id) { index, criterion in
                        CriterionMeaningRow(criterion: criterion, color: Theme.criterionColor(index), slot: index,
                                            isOpen: openCriteria.contains(criterion.id)) {
                            toggle(criterion.id)
                        }
                        RowDivider(inset: 0)
                    }
                }
            }
        }
    }

    private func toggle(_ id: UUID) {
        withAnimation(reduceMotion ? nil : Motion.pop) {
            if openCriteria.contains(id) { openCriteria.remove(id) } else { openCriteria.insert(id) }
        }
    }

    private func toggleAll() {
        withAnimation(reduceMotion ? nil : Motion.pop) {
            openCriteria = allOpen ? [] : Set(criteria.map(\.id))
        }
    }
}

private struct CriterionMeaningRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var criterion: Criterion
    var color: Color
    /// The criterion's place in its system, so its marks keep their shape.
    var slot: Int
    var isOpen: Bool
    var onToggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onToggle) { header }
                .buttonStyle(.plain)
                .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
            if isOpen {
                levels.transition(.opacity)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                Text(criterion.name.isBlank ? "Unnamed criterion" : criterion.name)
                    .font(.display(.title3, weight: .bold))
                    .foregroundStyle(criterion.name.isBlank ? Theme.inkSoft : Theme.ink)
                // Its share of the ten points, in its own colour.
                TallyRow(points: criterion.maxPoints, max: criterion.maxPoints, color: color, slot: slot)
                if dynamicTypeSize.isAccessibilitySize { points }
                if !criterion.guidance.isBlank {
                    Text(criterion.guidance)
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSoft)
                        .lineLimit(isOpen ? nil : 1)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !dynamicTypeSize.isAccessibilitySize { points.fixedSize() }
            DisclosureChevron(isOpen: isOpen)
        }
        .padding(.vertical, 14)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }

    private var points: some View {
        Text("\(criterion.maxPoints) point\(criterion.maxPoints == 1 ? "" : "s")")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.inkSoft)
    }

    private var levels: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(criterion.levels.sorted { $0.points > $1.points }) { level in
                HStack(alignment: .top, spacing: 10) {
                    PointsTile(points: level.points, size: 30, fill: Theme.fill, textColor: Theme.ink)
                    VStack(alignment: .leading, spacing: 1) {
                        if !level.label.isBlank {
                            Text(level.label).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                        }
                        if level.detail.isBlank {
                            MissingDescriptionLabel()
                        } else {
                            Text(level.detail).font(.footnote).foregroundStyle(Theme.inkSoft)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 16)
    }
}

// MARK: - Editing

/// Minus, the number, plus. VoiceOver reads it as one adjustable control.
struct PointsControl: View {
    /// The criterion's name, for VoiceOver.
    var name: String
    var points: Int
    var onChange: (Int) -> Void

    var body: some View {
        HStack(spacing: 6) {
            button("minus", by: -1)
            Text("\(points)")
                .font(.display(.title2, weight: .heavy).monospacedDigit())
                .foregroundStyle(Theme.ink)
                .contentTransition(.numericText())
                .frame(minWidth: 30)
            button("plus", by: 1)
        }
        .fixedSize()
        .sensoryFeedback(.selection, trigger: points)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name.isBlank ? "Unnamed criterion" : name) maximum")
        .accessibilityValue("\(points) point\(points == 1 ? "" : "s")")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: change(by: 1)
            case .decrement: change(by: -1)
            @unknown default: break
            }
        }
    }

    private func button(_ symbol: String, by offset: Int) -> some View {
        let allowed = isAllowed(points + offset)
        // A round button sunk into the ground; faint when it can't go further.
        return Button { change(by: offset) } label: {
            Image(systemName: symbol)
                .font(.body.weight(.bold))
                .foregroundStyle(allowed ? Theme.ink : Theme.ink.opacity(0.3))
                .frame(width: 44, height: 44)
                .background(Theme.fill.opacity(allowed ? 1 : 0.5), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.squish)
        .disabled(!allowed)
    }

    /// Going over 10 in the whole system is fine for a moment: one criterion often has to go up
    /// before another comes down.
    private func isAllowed(_ value: Int) -> Bool { (1...RankingRules.totalPoints).contains(value) }

    private func change(by offset: Int) {
        guard isAllowed(points + offset) else { return }
        withAnimation(.snappy) { onChange(points + offset) }
    }
}

/// One criterion in the system editor: open it, change its maximum, move it or remove it.
struct CriterionEditRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var criterion: Criterion
    var color: Color
    /// The criterion's place in its system, so its marks keep their shape.
    var slot: Int
    /// The first thing that stops this criterion from being published.
    var problem: String?
    var canMoveUp: Bool
    var canMoveDown: Bool
    var onOpen: () -> Void
    var onSetMaximum: (Int) -> Void
    var onMove: (Int) -> Void
    var onRemove: () -> Void

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    openButton
                    HStack {
                        control
                        Spacer(minLength: 0)
                        moreMenu
                    }
                }
            } else {
                HStack(spacing: 4) {
                    openButton
                    control
                    moreMenu
                }
            }
        }
        .padding(.trailing, -10) // the menu's 44pt target brings its own space
        .padding(.vertical, 10)
        .frame(minHeight: 64)
    }

    private var openButton: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(criterion.name.isBlank ? "Unnamed criterion" : criterion.name)
                        .font(.display(.headline, weight: .bold))
                        .foregroundStyle(criterion.name.isBlank ? Theme.inkSoft : Theme.ink)
                        .lineLimit(2)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.inkSoft)
                        .accessibilityHidden(true)
                }
                // One mark per point it is given: none at all for a criterion given nothing.
                TallyRow(points: criterion.maxPoints, max: criterion.maxPoints, color: color, slot: slot)
                status
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu { arrangeItems }
        .accessibilityHint("Edit name and score descriptions")
    }

    @ViewBuilder
    private var status: some View {
        if let problem {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Image(systemName: "exclamationmark.circle").foregroundStyle(Theme.warning).accessibilityHidden(true)
                Text(problem).foregroundStyle(Theme.ink)
            }
            .font(.footnote)
        } else {
            Text("All scores described").font(.footnote).foregroundStyle(Theme.inkSoft)
        }
    }

    private var control: some View {
        PointsControl(name: criterion.name, points: criterion.maxPoints, onChange: onSetMaximum)
    }

    private var moreMenu: some View {
        Menu {
            arrangeItems
        } label: {
            Image(systemName: "ellipsis")
                .font(.headline)
                .foregroundStyle(Theme.ink)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Reorder or remove \(criterion.name.isBlank ? "criterion" : criterion.name)")
    }

    @ViewBuilder
    private var arrangeItems: some View {
        Button("Move up", systemImage: "arrow.up") { onMove(-1) }.disabled(!canMoveUp)
        Button("Move down", systemImage: "arrow.down") { onMove(1) }.disabled(!canMoveDown)
        Button("Remove criterion", systemImage: "trash", role: .destructive, action: onRemove)
    }
}
