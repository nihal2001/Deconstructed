import SwiftUI

/// Edit one criterion: its name, its maximum and what every selectable score means.
struct CriterionEditorView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Binding var criterion: Criterion
    var color: Color
    /// The criterion's place in its system, so its marks keep their shape.
    var slot: Int
    /// Unallocated points in the whole system, for guidance only.
    var pointsLeft: Int
    /// Set when another criterion has the same name.
    var nameProblem: String?
    /// Where the button at the end goes: "Next: Service", or "Done" after the last criterion.
    var nextTitle: String
    var setMaximum: (Int) -> Void
    var onNext: () -> Void

    private enum Field: Hashable {
        case name, guidance, label(Int), detail(Int)
    }

    @FocusState private var focus: Field?

    private var missing: [Int] {
        criterion.levels.filter(\.detail.isBlank).map(\.points)
    }

    /// Highest first, as on the system's page. The levels themselves are stored ascending.
    private var scores: [Int] {
        criterion.levels.map(\.points).sorted(by: >)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                basics
                SectionTitle("What each score means", detail: "People choose one of these when rating, so be specific.")
                if criterion.needsLevelReview { reviewNotice }
                levels
                Button(nextTitle, action: onNext).buttonStyle(.primary)
            }
            .padding(.horizontal, Theme.margin)
            .padding(.vertical, Theme.spacing)
        }
        .scrollDismissesKeyboard(.interactively)
        .screenBackground()
        .navigationTitle(criterion.name.isBlank ? "Criterion" : criterion.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { keyboardBar }
        .ground(.profile)
    }

    // MARK: Name and maximum

    private var basics: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Criterion name").font(.footnote.weight(.medium)).foregroundStyle(Theme.inkSoft).padding(.leading, 4)
                TextField("e.g. Food, Service, Broth", text: $criterion.name)
                    .focused($focus, equals: .name)
                    .inputField()
                    .accessibilityLabel("Criterion name")
                if let nameProblem {
                    Label {
                        Text(nameProblem).foregroundStyle(Theme.ink)
                    } icon: {
                        Image(systemName: "exclamationmark.circle").foregroundStyle(Theme.warning)
                    }
                    .font(.footnote)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("What it covers").font(.footnote.weight(.medium)).foregroundStyle(Theme.inkSoft).padding(.leading, 4)
                TextField("A sentence on what to judge", text: $criterion.guidance, axis: .vertical)
                    .lineLimit(2...4)
                    .focused($focus, equals: .guidance)
                    .inputField()
                    .accessibilityLabel("What it covers")
            }
            maximum
        }
    }

    private var maximum: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            VStack(alignment: .leading, spacing: 4) {
                Text("Maximum points").font(.display(.headline, weight: .bold)).foregroundStyle(Theme.ink)
                TallyRow(points: criterion.maxPoints, max: criterion.maxPoints, color: color, slot: slot)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    if pointsLeft != 0 {
                        Image(systemName: "exclamationmark.circle")
                            .foregroundStyle(Theme.warning)
                            .accessibilityHidden(true)
                    }
                    Text(pointsLeft == 0 ? "All \(RankingRules.totalPoints) points are given out"
                         : pointsLeft > 0 ? "\(pointsLeft) left in this system"
                         : "\(-pointsLeft) over")
                        .foregroundStyle(pointsLeft == 0 ? Theme.inkSoft : Theme.ink)
                }
                .font(.footnote)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            PointsControl(name: criterion.name, points: criterion.maxPoints, onChange: setMaximum)
        }
        .padding(.vertical, 12)
        .overlay(alignment: .top) { RowDivider(inset: 0) }
        .overlay(alignment: .bottom) { RowDivider(inset: 0) }
    }

    // MARK: Scores

    private var reviewNotice: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label {
                Text("The maximum changed").foregroundStyle(Theme.ink)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning)
            }
            .font(.subheadline.weight(.semibold))
            Text("A score of 2 means something different out of \(criterion.maxPoints) than it did before. Read through each description below and adjust it, then confirm.")
                .font(.footnote)
                .foregroundStyle(Theme.ink)
            Button("I've reviewed these descriptions") {
                withAnimation(.snappy) { criterion.needsLevelReview = false }
            }
            .buttonStyle(.secondary)
            .disabled(!missing.isEmpty)
            if !missing.isEmpty {
                Text("Describe every score first.").font(.caption).foregroundStyle(Theme.inkSoft)
            }
        }
        // Flat on the ground, held between warning-coloured rules rather than washed.
        .padding(.vertical, 14)
        .overlay(alignment: .top) { Rectangle().fill(Theme.warning).frame(height: 2).accessibilityHidden(true) }
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.warning).frame(height: 2).accessibilityHidden(true) }
    }

    private var levels: some View {
        VStack(spacing: 0) {
            RowDivider(inset: 0)
            ForEach(scores, id: \.self) { points in
                levelRow(points)
                RowDivider(inset: 0)
            }
        }
    }

    private func levelRow(_ points: Int) -> some View {
        let level = binding(for: points)
        let spoken = "\(points) point\(points == 1 ? "" : "s")"
        return HStack(alignment: .top, spacing: 12) {
            PointsTile(points: points, size: 36, fill: color, textColor: Theme.text(on: color))
            VStack(alignment: .leading, spacing: 6) {
                TextField("Short label (optional)", text: level.label)
                    .font(.subheadline.weight(.semibold))
                    .focused($focus, equals: .label(points))
                    .frame(minHeight: 36)
                    .accessibilityLabel("Label for \(spoken)")
                TextField("What earns \(points) out of \(criterion.maxPoints)", text: level.detail, axis: .vertical)
                    .font(.subheadline)
                    .lineLimit(2...5)
                    .focused($focus, equals: .detail(points))
                    .accessibilityLabel("Description for \(spoken)")
                if level.wrappedValue.detail.isBlank { MissingDescriptionLabel() }
            }
            .foregroundStyle(Theme.ink)
        }
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        // The fields have no box, so the whole row stands in for one.
        .onTapGesture { focus = .detail(points) }
    }

    private func binding(for points: Int) -> Binding<ScoreLevel> {
        Binding(get: {
            criterion.level(for: points) ?? ScoreLevel(points: points, label: "", detail: "")
        }, set: { newValue in
            // The score may have gone if the maximum was lowered while its field had focus.
            guard let index = criterion.levels.firstIndex(where: { $0.points == points }) else { return }
            criterion.levels[index] = newValue
        })
    }

    // MARK: Keyboard

    @ToolbarContentBuilder
    private var keyboardBar: some ToolbarContent {
        ToolbarItemGroup(placement: .keyboard) {
            Button("Previous") { focus = previousField }
                .disabled(previousField == nil)
                .accessibilityLabel("Previous description")
            Button("Next") { focus = nextField }
                .disabled(nextField == nil)
                .accessibilityLabel("Next description")
            Spacer()
            Button("Done") { focus = nil }
        }
    }

    /// The description above the one being edited, which is for the next score up.
    private var previousField: Field? {
        switch focus {
        case .label(let points), .detail(let points): field(for: points + 1)
        case .name, .guidance, nil: nil
        }
    }

    private var nextField: Field? {
        switch focus {
        case .label(let points): .detail(points)
        case .detail(let points): field(for: points - 1)
        case .name, .guidance, nil: scores.first.map { .detail($0) }
        }
    }

    private func field(for points: Int) -> Field? {
        scores.contains(points) ? .detail(points) : nil
    }
}
