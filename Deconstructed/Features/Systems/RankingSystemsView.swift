import SwiftUI

/// The ranking system manager: the default in the key panel, everything else as short rows.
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
                defaultPanel
                others
                drafts
                archived
                explanation
            }
            .padding(Theme.spacing)
        }
        .screenBackground()
        .navigationTitle("Ranking Systems")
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
    }

    // MARK: Sections

    @ViewBuilder
    private var defaultPanel: some View {
        if let system = model.defaultSystem {
            NavigationLink(value: Route.system(system.id)) {
                DefaultSystemPanel(system: system, criteria: model.currentVersion(of: system)?.criteria ?? [])
            }
            .buttonStyle(.squish)
        } else {
            EmptyState(symbol: "slider.horizontal.3", title: "No system to rate with",
                       message: "Add a ranking system, or finish or restore one below.",
                       actionTitle: "Add ranking system") { showNewEditor = true }
        }
    }

    @ViewBuilder
    private var others: some View {
        if !otherSystems.isEmpty {
            SectionTitle("Also available")
            RowPanel(otherSystems) { system in row(system) }
        } else if model.draftSystems.isEmpty, model.defaultSystem != nil {
            Button {
                showNewEditor = true
            } label: {
                Label("Add ranking system", systemImage: "plus")
            }
            .buttonStyle(.secondary(tint: Theme.tint))
        }
    }

    @ViewBuilder
    private var drafts: some View {
        if !model.draftSystems.isEmpty {
            SectionTitle("Drafts", detail: "Not usable until every criterion and description is complete")
            RowPanel(model.draftSystems) { system in row(system) }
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
                        .padding(.horizontal, 16)
                        .padding(.bottom, 12)
                    ForEach(systems) { system in
                        RowDivider()
                        NavigationLink(value: Route.system(system.id)) { SystemRow(system: system) }
                            .buttonStyle(.plain)
                    }
                }
            }
            .card(padding: 0)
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
                        .foregroundStyle(Theme.tint)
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

/// The system new ratings start with. Says nothing about what it is for: that is one tap away.
private struct DefaultSystemPanel: View {
    var system: RankingSystem
    var criteria: [Criterion]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Your default").font(.dataKey).foregroundStyle(Theme.inkSoft)
                    FlowLayout(spacing: 8) {
                        Text(system.name)
                            .font(.display(.title2, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .multilineTextAlignment(.leading)
                        KeyPanelKindTag(system: system)
                        if system.hasUnpublishedEdits { Tag(text: "Unpublished edits", symbol: "pencil") }
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.inkSoft)
                    .accessibilityHidden(true)
            }
            AllocationStrip(criteria: criteria)
        }
        .hero()
    }
}

/// `SystemKindTag` for the key panel, where its coloured text would be too dark to read.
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
                FlowLayout(spacing: 8, lineSpacing: 4) {
                    Text(system.name).font(.display(.headline)).foregroundStyle(Theme.ink)
                    if system.isDraftOnly {
                        Tag(text: "Draft", symbol: "pencil", tone: .warning)
                    } else {
                        SystemKindTag(system: system)
                    }
                    if system.hasUnpublishedEdits {
                        Tag(text: "Unpublished edits", symbol: "pencil", tone: .warning)
                    }
                }
                Text(summary).font(.footnote).foregroundStyle(Theme.inkSoft)
                if !criteria.isEmpty {
                    // The line above already says this in words.
                    AllocationStrip(criteria: criteria, showsLegend: false).accessibilityHidden(true)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.inkSoft)
                .accessibilityHidden(true)
        }
        .padding(14)
        .contentShape(Rectangle())
    }
}

extension RankingSystem {
    /// Already in use, with edits waiting to be published as a new version.
    var hasUnpublishedEdits: Bool { draft != nil && !isDraftOnly && !isStandard }
}
