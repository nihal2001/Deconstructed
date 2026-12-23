import SwiftUI

/// Choose the rubric for a rating, grouped by whether its scores can join community averages.
/// Each option shows its name, what it is for and how its ten points are split, so the choice
/// is informed before any scoring happens.
struct SystemPickerSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var selectedSystemID: UUID?
    /// True when scores have been entered that another system can't keep.
    var clearsScores = false
    var onSelect: (RankingSystem) -> Void

    @State private var showEditor = false
    /// Nil until the sheet is dragged, so the opening height can follow the number of systems.
    @State private var detent: PresentationDetent?

    private var standard: [RankingSystem] { model.selectableSystems.filter(\.isStandard) }
    private var custom: [RankingSystem] { model.selectableSystems.filter { !$0.isStandard } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if clearsScores {
                        Text("Switching clears the scores you've entered.")
                            .font(.footnote)
                            .foregroundStyle(Theme.inkSoft)
                    }
                    if !standard.isEmpty {
                        SectionTitle("Standard", detail: "Public ratings count toward community scores.")
                        options(standard)
                    }
                    SectionTitle("Yours", detail: "Scores stay yours and don't join community scores.")
                    options(custom)
                    if custom.isEmpty {
                        Button("Create your own system") { showEditor = true }
                            .buttonStyle(.secondary)
                    }
                }
                .padding(.horizontal, Theme.margin)
                .padding(.bottom, Theme.spacing)
            }
            .partialSheetBackground()
            .navigationTitle("Ranking system")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button { showEditor = true } label: {
                        Label("New", systemImage: "plus").labelStyle(.titleAndIcon)
                    }
                    .accessibilityLabel("New ranking system")
                }
            }
            .sheet(isPresented: $showEditor) {
                SystemEditorView(system: nil) { created in
                    // A newly activated system is selected straight away.
                    if created.isSelectableForNewRatings {
                        onSelect(created)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large], selection: Binding(
            get: { detent ?? (model.selectableSystems.count > 3 ? .large : .medium) },
            set: { detent = $0 }))
        // A choice about this visit, so it sits on the visit's lilac, never on glass.
        .ground(.place)
    }

    /// Flat rows on the paper, ruled apart.
    private func options(_ systems: [RankingSystem]) -> some View {
        VStack(spacing: 0) {
            ForEach(systems) { system in
                if system.id != systems.first?.id { RowDivider(inset: 0) }
                option(system)
            }
        }
    }

    private func option(_ system: RankingSystem) -> some View {
        Button {
            onSelect(system)
            dismiss()
        } label: {
            SystemOptionCard(system: system, isSelected: system.id == selectedSystemID, showsKind: false)
                .lineLimit(2) // long summaries are cut short here so systems can be compared
        }
        .buttonStyle(.squish)
        .accessibilityValue(system.isStandard ? "Standard system" : "Custom system")
        .accessibilityAddTraits(system.id == selectedSystemID ? .isSelected : [])
    }
}

struct SystemOptionCard: View {
    @Environment(AppModel.self) private var model
    var system: RankingSystem
    var isSelected = false
    /// False where the section heading already says whether the system is standard or custom.
    var showsKind = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                // The chosen system's name is circled by the pen ring.
                Text(system.name)
                    .font(.display(.title3, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .penRing(isSelected, inset: EdgeInsets(top: 4, leading: 10, bottom: 4, trailing: 16), stretch: true)
                if showsKind { SystemKindTag(system: system) }
                if model.defaultSystem?.id == system.id { Tag(text: "Default", symbol: "star.fill", tone: .accent) }
                Spacer(minLength: 0)
            }
            if !system.summary.isBlank {
                Text(system.summary)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                    .multilineTextAlignment(.leading)
            }
            if let version = model.currentVersion(of: system) {
                AllocationStrip(criteria: version.criteria)
            }
        }
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .animation(Motion.pop, value: isSelected)
    }
}

/// Says whether ratings with this system can join community averages.
struct SystemKindTag: View {
    var system: RankingSystem

    var body: some View {
        if system.isStandard {
            Tag(text: "Standard", tone: .positive)
                .accessibilityLabel("Standard system. Public ratings count toward community scores.")
        } else {
            Tag(text: "Custom", tone: .saved)
                .accessibilityLabel("Custom system. Ratings are yours alone and don't join community scores.")
        }
    }
}
