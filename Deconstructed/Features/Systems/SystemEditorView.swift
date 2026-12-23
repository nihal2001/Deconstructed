import SwiftUI

/// Create or edit a ranking system.
///
/// - Saving a draft is always allowed, however incomplete.
/// - Activating needs the criteria to total exactly 10 and every score to be described.
/// - Changing a criterion's maximum flags its descriptions for review before publishing.
/// - Publishing changed criteria creates a new version; existing ratings keep theirs.
struct SystemEditorView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// The system being edited, or nil for a brand-new one.
    let system: RankingSystem?
    var onFinish: (RankingSystem) -> Void

    @State private var draft: SystemDraft = .blank
    @State private var original: SystemDraft = .blank
    @State private var didLoad = false
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var confirmClose = false
    /// Kept apart from the ID, so moving to the next criterion swaps the page in place and
    /// closing it doesn't empty it on the way out.
    @State private var showsCriterion = false
    @State private var editingCriterionID: UUID?
    @State private var showsForkDetail = false
    /// Descriptions dropped by lowering a maximum while this form is open, by criterion.
    @State private var removedLevels: [UUID: [Int: ScoreLevel]] = [:]
    /// The draft saved for a new system, or for a copy of a standard one, by the first attempt.
    @State private var created: RankingSystem?
    @FocusState private var focus: Field?

    private enum Field: Hashable {
        case name, summary
    }

    /// Places the form scrolls to.
    private enum Anchor: Hashable {
        case top, name, criteria
    }

    private var issues: [SystemIssue] { SystemValidator.issues(for: draft) }
    private var currentVersion: SystemVersion? { system.flatMap(model.currentVersion(of:)) }
    private var isStandard: Bool { system?.isStandard ?? false }
    private var hasChanges: Bool { draft != original }

    /// What pressing the main button will do, in the user's terms.
    private var publishTitle: String {
        guard let currentVersion, !isStandard else {
            return isStandard ? "Save as my copy" : "Activate system"
        }
        return SystemValidator.requiresNewVersion(draft, comparedTo: currentVersion)
            ? "Publish version \(nextVersionNumber)"
            : "Save changes"
    }

    /// The version that ratings already made will keep, when publishing would create a new one.
    private var replacedVersion: SystemVersion? {
        guard let currentVersion, !isStandard,
              SystemValidator.requiresNewVersion(draft, comparedTo: currentVersion) else { return nil }
        return currentVersion
    }

    private var nextVersionNumber: Int {
        (system.map { model.versions(of: $0.id).map(\.number).max() ?? 0 } ?? 0) + 1
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                form
                    .floatingFooter { footer(proxy) }
                    .onChange(of: errorMessage) { _, message in
                        // The banner is at the top, which may be well out of sight.
                        if message != nil { scroll(to: .top, proxy) }
                    }
            }
            .screenBackground()
            .navigationTitle(system == nil ? "New system" : "Edit system")
            .navigationBarTitleDisplayMode(.large)
            .toolbar { barButtons }
            .navigationDestination(isPresented: $showsCriterion) { [id = editingCriterionID] in
                criterionEditor(id)
            }
            .confirmationDialog("Save your changes as a draft?", isPresented: $confirmClose, titleVisibility: .visible) {
                Button("Save draft") { save(publish: false) }
                Button("Discard changes", role: .destructive) { dismiss() }
                Button("Keep editing", role: .cancel) {}
            }
            .interactiveDismissDisabled(hasChanges || isSaving)
            .onAppear(perform: load)
        }
        .presentationBackgroundGround()
        // Ranking systems live on the Profile's pink paper, wherever the editor is opened from.
        .ground(.profile)
    }

    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if isStandard { forkNotice }
                if let errorMessage { ErrorBanner(message: errorMessage) }
                basics.id(Anchor.name)
                criteriaSection
                versionNote
            }
            .padding(.horizontal, Theme.margin)
            .padding(.vertical, Theme.spacing)
            .id(Anchor.top)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    @ToolbarContentBuilder
    private var barButtons: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") {
                if hasChanges { confirmClose = true } else { dismiss() }
            }
            .disabled(isSaving)
        }
        // Not `.confirmationAction`: iOS 26 fills that with the tint, and the one main button
        // here is the footer's.
        ToolbarItem(placement: .topBarTrailing) {
            Button("Save draft") { save(publish: false) }
                .disabled(isSaving || !hasChanges)
        }
    }

    @ViewBuilder
    private func criterionEditor(_ id: UUID?) -> some View {
        if let index = draft.criteria.firstIndex(where: { $0.id == id }) {
            let next = draft.criteria.indices.contains(index + 1) ? draft.criteria[index + 1] : nil
            CriterionEditorView(
                criterion: $draft.criteria[index], color: Theme.criterionColor(index), slot: index,
                pointsLeft: RankingRules.totalPoints - draft.allocatedPoints,
                nameProblem: duplicateNameMessage(for: draft.criteria[index], in: issues),
                nextTitle: next.map { "Next: \($0.name.isBlank ? "unnamed criterion" : $0.name)" } ?? "Done",
                setMaximum: { [id = draft.criteria[index].id] in setMaximum($0, of: id) }
            ) {
                if let next { edit(next.id) } else { showsCriterion = false }
            }
            // A new identity, so the fields, focus and scroll position start afresh.
            .id(draft.criteria[index].id)
        }
    }

    // MARK: Sections

    private var forkNotice: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Saving makes your own copy", systemImage: "square.on.square")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
            Text(showsForkDetail
                 ? "Saving creates your own copy of \(system?.name ?? "it") and puts the standard one away for you. The standard system itself, and everyone else's ratings, don't change. Ratings you make with your copy are shown on your reviews but aren't part of the standard community average."
                 : "\(system?.name ?? "The standard system") is put away for you. Ratings with your copy don't count toward the community average.")
                .font(.footnote)
                .foregroundStyle(Theme.inkSoft)
            Button {
                withAnimation(reduceMotion ? nil : .snappy) { showsForkDetail.toggle() }
            } label: {
                Text(showsForkDetail ? "Less" : "More")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.tint)
                    .padding(.vertical, 14)
                    .padding(.trailing, 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.squish)
            .padding(.vertical, -14) // a full-height target that doesn't push the text around
            .accessibilityLabel(showsForkDetail ? "Less about your own copy" : "More about your own copy")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 14)
        .overlay(alignment: .bottom) { RowDivider(inset: 0) }
    }

    private var basics: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Name").font(.footnote.weight(.medium)).foregroundStyle(Theme.inkSoft).padding(.leading, 4)
                TextField("e.g. Date Night, Ramen, Brunch", text: $draft.name)
                    .focused($focus, equals: .name)
                    .inputField()
                    .accessibilityLabel("System name")
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Description").font(.footnote.weight(.medium)).foregroundStyle(Theme.inkSoft).padding(.leading, 4)
                TextField("What kind of place is this for, and what does it reward?", text: $draft.summary, axis: .vertical)
                    .lineLimit(2...5)
                    .focused($focus, equals: .summary)
                    .inputField()
                    .accessibilityLabel("System description")
            }
        }
    }

    /// The running total, pinned at the foot of the form beside the main button, so it stays in
    /// view while the maximums above change it.
    private var pointsSummary: some View {
        let allocated = draft.allocatedPoints
        let isBalanced = allocated == RankingRules.totalPoints
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let dish = Dish.key(cuisine: nil, name: draft.name)
        return Group {
            if focus != nil || isLarge {
                // While typing, or at the largest sizes, one line leaves the form room.
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: isBalanced ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .foregroundStyle(isBalanced ? Theme.positive : Theme.warning)
                    Text("\(allocated) of \(RankingRules.totalPoints) points · \(pointsStatus)")
                        .foregroundStyle(Theme.ink)
                        .contentTransition(.numericText())
                }
                .font(.display(.headline, weight: .bold))
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                fullSummary(allocated: allocated, isBalanced: isBalanced, dish: dish)
            }
        }
        .animation(reduceMotion ? nil : .snappy, value: allocated)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenPoints)
    }

    private func fullSummary(allocated: Int, isBalanced: Bool, dish: String?) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) { totalNumber(allocated); totalUnit }
                    VStack(alignment: .leading, spacing: 0) { totalNumber(allocated); totalUnit }
                }
                Label {
                    Text(pointsStatus).foregroundStyle(Theme.ink)
                } icon: {
                    Image(systemName: isBalanced ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .foregroundStyle(isBalanced ? Theme.positive : Theme.warning)
                }
                .font(.subheadline.weight(.semibold))
                if !draft.criteria.isEmpty {
                    AllocationTally(criteria: draft.criteria)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // A system named for a dish ("Ramen") gets that dish beside its total.
            if let dish {
                DishArt(key: dish)
                    .frame(width: 88, height: 88)
                    .padding(.trailing, -8)
            }
        }
    }

    private func totalNumber(_ allocated: Int) -> some View {
        Text("\(allocated)")
            .font(.display(size: 44, weight: .heavy, relativeTo: .largeTitle).monospacedDigit())
            .foregroundStyle(Theme.ink)
            .contentTransition(.numericText())
    }

    private var totalUnit: some View {
        Text("of \(RankingRules.totalPoints) points")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.inkSoft)
    }

    private var pointsStatus: String {
        let left = RankingRules.totalPoints - draft.allocatedPoints
        return left == 0 ? "Balanced" : left > 0 ? "\(left) left" : "\(-left) over"
    }

    private var spokenPoints: String {
        let split = draft.criteria.map {
            "\($0.name.isBlank ? "Unnamed criterion" : $0.name) \($0.maxPoints) point\($0.maxPoints == 1 ? "" : "s")"
        }
        let total = "\(draft.allocatedPoints) of \(RankingRules.totalPoints) points, \(pointsStatus)"
        return ([total] + split).joined(separator: ", ")
    }

    private var criteriaSection: some View {
        let issues = issues
        return VStack(alignment: .leading, spacing: 12) {
            SectionTitle("Criteria").id(Anchor.criteria)
            // Flat rows on the ground, split by rules.
            VStack(spacing: 0) {
                RowDivider(inset: 0)
                ForEach(Array(draft.criteria.enumerated()), id: \.element.id) { index, criterion in
                    CriterionEditRow(
                        criterion: criterion, color: Theme.criterionColor(index), slot: index,
                        problem: problem(for: criterion, in: issues),
                        canMoveUp: index > 0, canMoveDown: index < draft.criteria.count - 1,
                        onOpen: { edit(criterion.id) },
                        onSetMaximum: { setMaximum($0, of: criterion.id) },
                        onMove: { move(index, by: $0) },
                        onRemove: { withAnimation(.snappy) { draft.criteria.removeAll { $0.id == criterion.id } } })
                    RowDivider(inset: 0)
                }
                addRow
            }
        }
    }

    private var addRow: some View {
        Button(action: addCriterion) {
            Label("Add criterion", systemImage: "plus")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// The first thing to fix on a criterion. A shared name comes first, so both rows say so.
    private func problem(for criterion: Criterion, in issues: [SystemIssue]) -> String? {
        duplicateNameMessage(for: criterion, in: issues)
            ?? issues.first { $0.criterionID == criterion.id }.map(rowMessage(for:))
    }

    /// The issue names the criteria rather than identifying them, so this matches on the name.
    private func duplicateNameMessage(for criterion: Criterion, in issues: [SystemIssue]) -> String? {
        issues.first { issue in
            guard case .duplicateCriterionName(let name) = issue else { return false }
            return hasName(criterion, name)
        }?.message
    }

    private func hasName(_ criterion: Criterion, _ name: String) -> Bool {
        criterion.name.trimmed.lowercased() == name.lowercased()
    }

    private func rowMessage(for issue: SystemIssue) -> String {
        switch issue {
        case .needsReview: "Maximum changed. Review the score descriptions."
        case .missingDescriptions(_, _, let points): "Missing description for \(points.map(String.init).joined(separator: ", "))."
        case .criterionMissingName: "Needs a name."
        default: issue.message
        }
    }

    @ViewBuilder
    private var versionNote: some View {
        if let replacedVersion {
            Label("Publishing creates version \(nextVersionNumber) for future ratings. Ratings already made keep version \(replacedVersion.number), with its criteria and descriptions, and are not recalculated. You can re-rate a visit with the new version whenever you choose.",
                  systemImage: "clock.arrow.circlepath")
                .font(.footnote)
                .foregroundStyle(Theme.inkSoft)
        }
    }

    private func footer(_ proxy: ScrollViewProxy) -> some View {
        let issues = issues
        return VStack(alignment: .leading, spacing: 10) {
            // A firm line where the form ends and the total begins.
            Rectangle().fill(Theme.ink).frame(height: 1).accessibilityHidden(true)
            pointsSummary
            // Out of the way while typing, so it never covers the field.
            if focus == nil {
                if let issue = issues.first {
                    nextIssue(issue, count: issues.count, proxy)
                } else if let replacedVersion {
                    Text("Ratings already made keep version \(replacedVersion.number).")
                        .font(.caption)
                        .foregroundStyle(Theme.inkSoft)
                }
            }
            Button(isSaving ? "Saving…" : publishTitle) { save(publish: true) }
                .buttonStyle(.primary)
                // An untouched copy of a standard system would only take it out of community averages.
                .disabled(isSaving || !issues.isEmpty || (isStandard && !hasChanges))
                .accessibilityHint(issues.first?.message ?? "")
        }
        .padding(.horizontal, Theme.margin)
        .padding(.vertical, 10)
    }

    /// How much is left before this can be published, opening the first thing to fix. In plain
    /// ink, because a new system starts with several and none of them is a mistake.
    private func nextIssue(_ issue: SystemIssue, count: Int, _ proxy: ScrollViewProxy) -> some View {
        Button {
            resolve(issue, proxy)
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(count) left to fix").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                    Text(issue.message).font(.footnote).foregroundStyle(Theme.inkSoft).lineLimit(2)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.inkSoft)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.squish)
        .accessibilityHint("Goes to what needs fixing")
    }

    // MARK: Actions

    private func load() {
        guard !didLoad else { return }
        didLoad = true
        if let system {
            draft = system.editableDraft(currentVersion: currentVersion)
            original = draft
        }
    }

    private func edit(_ id: UUID) {
        focus = nil
        editingCriterionID = id
        showsCriterion = true
    }

    private func resolve(_ issue: SystemIssue, _ proxy: ScrollViewProxy) {
        switch issue {
        case .missingName:
            scroll(to: .name, proxy)
            focus = .name
        case .noCriteria, .allocation:
            scroll(to: .criteria, proxy)
        case .duplicateCriterionName(let name):
            if let second = draft.criteria.filter({ hasName($0, name) }).dropFirst().first { edit(second.id) }
        case .criterionMissingName(let id, _), .invalidMaximum(let id, _),
             .missingDescriptions(let id, _, _), .needsReview(let id, _):
            edit(id)
        }
    }

    private func scroll(to anchor: Anchor, _ proxy: ScrollViewProxy) {
        withAnimation(reduceMotion ? nil : .snappy) { proxy.scrollTo(anchor, anchor: .top) }
    }

    private func addCriterion() {
        let remaining = max(1, RankingRules.totalPoints - draft.allocatedPoints)
        let criterion = Criterion.blank(maxPoints: min(remaining, 2))
        withAnimation(.snappy) { draft.criteria.append(criterion) }
        edit(criterion.id)
    }

    private func setMaximum(_ points: Int, of id: UUID) {
        guard let index = draft.criteria.firstIndex(where: { $0.id == id }) else { return }
        draft.criteria[index].setMaxPoints(points, restoring: &removedLevels[id, default: [:]])
    }

    private func move(_ index: Int, by offset: Int) {
        let target = index + offset
        guard draft.criteria.indices.contains(target) else { return }
        withAnimation(.snappy) { draft.criteria.swapAt(index, target) }
    }

    private func save(publish: Bool) {
        guard !isSaving else { return }
        isSaving = true
        errorMessage = nil
        Task {
            defer { isSaving = false }
            do {
                let saved: RankingSystem
                if publish {
                    if created == nil, system?.isStandard ?? true {
                        created = try await model.saveSystemDraft(draft, for: system)
                    }
                    saved = try await model.publishSystem(draft, for: system, into: created)
                    let number = model.currentVersion(of: saved)?.number ?? 1
                    model.toast = isStandard
                        ? "Saved your copy of \(saved.name)"
                        : number > 1 ? "\(saved.name) is now on version \(number)" : "\(saved.name) is ready to use"
                } else {
                    saved = try await model.saveSystemDraft(draft, for: created ?? system)
                    model.toast = "Draft saved"
                }
                onFinish(saved)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

/// The system's ten points as one tally strip: each criterion's marks in its colour, then any
/// points not yet given out, faint, so the strip always shows all ten.
private struct AllocationTally: View {
    var criteria: [Criterion]

    var body: some View {
        let left = RankingRules.totalPoints - criteria.reduce(0) { $0 + max($1.maxPoints, 0) }
        FlowLayout(spacing: TallyMetrics.groupGap, lineSpacing: 4) {
            ForEach(Array(criteria.enumerated()), id: \.element.id) { index, criterion in
                TallyRow(points: criterion.maxPoints, max: max(criterion.maxPoints, 0),
                         color: Theme.criterionColor(index), slot: index)
            }
            if left > 0 {
                TallyRow(points: 0, max: left, color: .clear, slot: criteria.count)
            }
        }
        .accessibilityHidden(true)
    }
}
