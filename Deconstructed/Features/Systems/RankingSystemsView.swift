import SwiftUI

/// The ranking system manager: the default first, circled, then everything else as flat rows.
struct RankingSystemsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showNewEditor = false
    @State private var editing: RankingSystem?
    @State private var archiving: RankingSystem?
    @State private var confirmArchive = false
    @State private var isWorking = false
    @State private var showsArchived = false
    @State private var showsExplanation = false

    private var otherSystems: [RankingSystem] {
        let defaultID = model.defaultSystem?.id
        return model.selectableSystems.filter { $0.id != defaultID }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.spacing) {
                systems
                drafts
                archived
                explanation
            }
            .padding(.horizontal, Theme.margin)
            .padding(.vertical, Theme.spacing)
            .stickersBelow(.systems)
        }
        .screenBackground()
        .navigationTitle("Ranking systems")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add ranking system", systemImage: "plus") { showNewEditor = true }
            }
        }
        .sheet(isPresented: $showNewEditor) {
            SystemEditorView(system: nil) { _ in }
        }
        .sheet(item: $editing) { system in
            SystemEditorView(system: system) { _ in }
        }
        .archiveConfirmation(for: archiving, isPresented: $confirmArchive)
        // Ranking systems sit on the Profile's paper, wherever they are opened from.
        .ground(.profile)
    }

    // MARK: Sections

    /// The default first, circled, then every other usable system, as flat rows split by rules.
    @ViewBuilder
    private var systems: some View {
        if let system = model.defaultSystem {
            VStack(alignment: .leading, spacing: 0) {
                RowDivider(inset: 0)
                NavigationLink(value: Route.system(system.id)) {
                    SystemRow(system: system, isDefault: true)
                }
                .buttonStyle(.squish)
                RowDivider(inset: 0)
                if !otherSystems.isEmpty {
                    Text("Also available")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.inkSoft)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, 14)
                        .padding(.bottom, 2)
                    ForEach(otherSystems) { system in
                        row(system)
                        RowDivider(inset: 0)
                    }
                }
            }
            addButton.padding(.top, 8)
        } else {
            EmptyState(symbol: "slider.horizontal.3", title: "No system to rate with",
                       message: "Add a ranking system, or finish or restore one below.",
                       actionTitle: "Add ranking system") { showNewEditor = true }
        }
    }

    /// A dark pill as wide as its words, under the list it adds to.
    private var addButton: some View {
        // As wide as its words, unless they are wider than the screen: then it wraps.
        ViewThatFits(in: .horizontal) {
            addButtonBody.fixedSize()
            addButtonBody.multilineTextAlignment(.center)
        }
    }

    private var addButtonBody: some View {
        Button {
            showNewEditor = true
        } label: {
            Label("Add ranking system", systemImage: "plus")
        }
        .buttonStyle(.primary)
    }

    @ViewBuilder
    private var drafts: some View {
        if !model.draftSystems.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle("Drafts", detail: "Not usable until every criterion and description is complete")
                VStack(spacing: 0) {
                    RowDivider(inset: 0)
                    ForEach(model.draftSystems) { system in
                        row(system)
                        RowDivider(inset: 0)
                    }
                }
            }
            .padding(.top, 8)
        }
    }

    @ViewBuilder
    private var archived: some View {
        let systems = model.archivedSystems
        if !systems.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                DisclosureRow(title: "Archived", detail: "\(systems.count)", isOpen: $showsArchived)
                if showsArchived {
                    Text("Kept so past ratings stay readable. Can't be chosen for new ratings.")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSoft)
                        .padding(.bottom, 12)
                    ForEach(systems) { system in
                        RowDivider(inset: 0)
                        NavigationLink(value: Route.system(system.id)) { SystemRow(system: system) }
                            .buttonStyle(.plain)
                    }
                }
                RowDivider(inset: 0)
            }
            .padding(.top, 8)
        }
    }

    private var explanation: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                withAnimation(reduceMotion ? nil : Motion.pop) { showsExplanation.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Text("How ranking systems work")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .underline()
                    DisclosureChevron(isOpen: showsExplanation)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.squish)
            .accessibilityValue(showsExplanation ? "Expanded" : "Collapsed")
            if showsExplanation {
                VStack(alignment: .leading, spacing: 10) {
                    Text("A ranking system splits 10 points across criteria and says what each score means. Pick the one that suits the place you're rating.")
                    Text("Standard systems are shared by everyone, which is what makes community averages possible. Editing one gives you a personal copy; the original, and everyone else's ratings, are untouched.")
                }
                .font(.footnote)
                .foregroundStyle(Theme.inkSoft)
                .transition(.opacity)
            }
        }
    }

    private func row(_ system: RankingSystem) -> some View {
        NavigationLink(value: Route.system(system.id)) { SystemRow(system: system) }
            .buttonStyle(.plain)
            .contextMenu {
                SystemMenuItems(system: system, isWorking: $isWorking, editing: $editing, onArchive: {
                    archiving = system
                    confirmArchive = true
                })
            }
    }
}

/// "Default", circled by the pen ring: the system new ratings start with.
struct DefaultMark: View {
    var body: some View {
        Text("Default")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .penRing(true, inset: EdgeInsets(top: 2, leading: 4, bottom: 2, trailing: 10), stretch: true)
            .padding(.trailing, 8) // room for the loop's tail
            .fixedSize()
            .accessibilityLabel("Your default")
    }
}

/// Says whether a system is standard or custom, in plain words on the ground.
struct KeyPanelKindTag: View {
    var system: RankingSystem

    var body: some View {
        Tag(text: system.isStandard ? "Standard" : "Custom")
            .accessibilityLabel(system.isStandard
                ? "Standard system. Public ratings count toward community scores."
                : "Custom system. Ratings are yours alone and don't join community scores.")
    }
}

/// A system in a list: its name, what kind it is and how its points are split.
private struct SystemRow: View {
    @Environment(AppModel.self) private var model
    var system: RankingSystem
    var isDefault = false

    private var criteria: [Criterion] {
        model.currentVersion(of: system)?.criteria ?? system.draft?.criteria ?? []
    }

    private var summary: String {
        if let version = model.currentVersion(of: system) { return version.allocationSummary }
        return "\(system.draft?.allocatedPoints ?? 0) of \(RankingRules.totalPoints) points"
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                FlowLayout(spacing: 10, lineSpacing: 6) {
                    Text(system.name)
                        .font(.display(.title2, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    if isDefault { DefaultMark() }
                    if system.isDraftOnly {
                        Tag(text: "Draft", symbol: "pencil", tone: .warning)
                    } else {
                        SystemKindTag(system: system)
                    }
                    if system.hasUnpublishedEdits {
                        Tag(text: "Unpublished edits", symbol: "pencil", tone: .warning)
                    }
                }
                Text(summary).font(.subheadline).foregroundStyle(Theme.inkSoft)
                if !criteria.isEmpty {
                    // The line above already says this in words.
                    AllocationStrip(criteria: criteria, showsLegend: false).accessibilityHidden(true)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 18)
        .contentShape(Rectangle())
    }
}

extension RankingSystem {
    /// Already in use, with edits waiting to be published as a new version.
    var hasUnpublishedEdits: Bool { draft != nil && !isDraftOnly && !isStandard }
}
