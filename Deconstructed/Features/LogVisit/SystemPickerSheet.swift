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
                VStack(alignment: .leading, spacing: 12) {
                    if clearsScores {
                        Text("Switching clears the scores you've entered.")
                            .font(.footnote)
                            .foregroundStyle(Theme.inkSoft)
                    }
                    if !standard.isEmpty {
                        SectionTitle("Standard", detail: "Public ratings count toward community scores.")
                        ForEach(standard) { option($0) }
                    }
                    SectionTitle("Yours", detail: "Scores stay yours and don't join community scores.")
                    ForEach(custom) { option($0) }
                    if custom.isEmpty {
                        Button("Create your own system") { showEditor = true }
                            .buttonStyle(.secondary)
                    }
                }
                .padding(.horizontal, Theme.spacing)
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
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(system.name).font(.display(.title3)).foregroundStyle(Theme.ink)
                if showsKind { SystemKindTag(system: system) }
                if model.defaultSystem?.id == system.id { Tag(text: "Default", symbol: "star.fill", tone: .accent) }
                Spacer(minLength: 0)
                if isSelected {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.tint).font(.title3)
                        .accessibilityHidden(true)
                }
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
        .card()
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                    .strokeBorder(Theme.tint, lineWidth: 2)
            }
        }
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
