import SwiftUI

/// One ranking system: what it weighs, what each score means, and the next thing to do with it.
struct SystemDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var systemID: UUID

    @State private var editing: RankingSystem?
    @State private var confirmDelete = false
    @State private var confirmArchive = false
    @State private var isWorking = false

    /// The key panel has one button at most. Everything else is in the navigation bar.
    private enum MainAction {
        case restore, continueEditing, useAsDefault
    }

    private func mainAction(for system: RankingSystem) -> MainAction? {
        if model.isArchived(system) { return .restore }
        if system.isDraftOnly || system.hasUnpublishedEdits { return .continueEditing }
        return model.defaultSystem?.id == system.id ? nil : .useAsDefault
    }

    var body: some View {
        ScrollView {
            if let system = model.systems[systemID] {
                content(system)
                    .padding(.horizontal, Theme.margin)
                    .padding(.vertical, Theme.spacing)
                    .stickersBelow(.systems)
            } else {
                EmptyState(symbol: "questionmark.circle", title: "System not found", message: "It may have been deleted.")
            }
        }
        .screenBackground()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let system = model.systems[systemID] { barButtons(system) }
        }
        .sheet(item: $editing) { system in
            SystemEditorView(system: system) { _ in }
        }
        // Ranking systems sit on the Profile's paper, wherever they are opened from.
        .ground(.profile)
    }

    @ToolbarContentBuilder
    private func barButtons(_ system: RankingSystem) -> some ToolbarContent {
        let archived = model.isArchived(system)
        let main = mainAction(for: system)
        if !archived, main != .continueEditing {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { editing = system }
            }
        }
        // An archived standard system can only be restored, so it would have an empty menu.
        if !(archived && system.isStandard) {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    SystemMenuItems(system: system, showsUseAsDefault: main != .useAsDefault, showsEdit: false,
                                    isWorking: $isWorking, editing: $editing,
                                    onArchive: { confirmArchive = true }, onDelete: { confirmDelete = true })
                } label: {
                    Label("More actions", systemImage: "ellipsis.circle")
                }
                .disabled(isWorking)
            }
        }
    }

    private func content(_ system: RankingSystem) -> some View {
        let criteria = model.currentVersion(of: system)?.criteria ?? system.draft?.criteria ?? []
        let versions = model.versions(of: system.id)

        return VStack(alignment: .leading, spacing: 28) {
            keyPanel(system, criteria: criteria)
            CriterionMeanings(criteria: criteria)
            if versions.count > 1 || model.hasRatings(system) {
                VersionsPanel(system: system, versions: versions)
            }
        }
        .confirmationDialog("Delete “\(system.name)”?", isPresented: $confirmDelete, titleVisibility: .visible) {
            AsyncButton("Delete system", role: .destructive) {
                try await model.deleteSystem(system)
                dismiss()
            }
        } message: {
            Text("This system has no ratings, so it can be removed completely.")
        }
        .archiveConfirmation(for: system, isPresented: $confirmArchive)
    }

    // MARK: Key panel

    /// The title flat on the ground, then what kind it is, what it is for and how it splits ten.
    private func keyPanel(_ system: RankingSystem, criteria: [Criterion]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(system.name)
                .font(.display(.largeTitle))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            tags(system)
            if !system.summary.isBlank { ClampedText(text: system.summary) }
            if !criteria.isEmpty { AllocationStrip(criteria: criteria) }
            mainButton(system)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Plain tags; the default is circled by the pen ring rather than tagged.
    private func tags(_ system: RankingSystem) -> some View {
        FlowLayout(spacing: 8, lineSpacing: 6) {
            if model.defaultSystem?.id == system.id { DefaultMark() }
            KeyPanelKindTag(system: system)
            if model.isArchived(system) { Tag(text: "Archived", symbol: "archivebox") }
            if system.isDraftOnly { Tag(text: "Draft", symbol: "pencil") }
            if system.hasUnpublishedEdits { Tag(text: "Unpublished edits", symbol: "pencil") }
            if let number = model.currentVersion(of: system)?.number, number > 1 { Tag(text: "Version \(number)") }
        }
    }

    @ViewBuilder
    private func mainButton(_ system: RankingSystem) -> some View {
        switch mainAction(for: system) {
        case .restore:
            AsyncButton {
                try await model.setArchived(system, archived: false)
            } label: {
                Label("Restore", systemImage: "arrow.uturn.backward")
            }
            .buttonStyle(.primary)
        case .continueEditing:
            VStack(alignment: .leading, spacing: 10) {
                Text(system.isDraftOnly
                     ? "Finish its criteria and score descriptions, then activate it to use it for ratings."
                     : "Ratings keep using version \(model.currentVersion(of: system)?.number ?? 1) until you publish the edits.")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                Button {
                    editing = system
                } label: {
                    Label("Continue editing", systemImage: "pencil")
                }
                .buttonStyle(.primary)
            }
        case .useAsDefault:
            AsyncButton {
                try await model.setDefaultSystem(system)
                model.toast = "\(system.name) is now your default"
            } label: {
                Label("Use as my default", systemImage: "star")
            }
            .buttonStyle(.primary)
        case nil:
            EmptyView()
        }
    }
}

/// Three lines of text, with a button for the rest when there is more.
private struct ClampedText: View {
    var text: String
    @State private var isOpen = false
    @State private var isTruncated = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(text)
                .foregroundStyle(Theme.inkSoft)
                .lineLimit(isOpen ? nil : 3)
                .background {
                    // The clear view is chosen only when the whole text doesn't fit the space it got.
                    ViewThatFits(in: .vertical) {
                        Text(text).hidden()
                        Color.clear
                            .onAppear { isTruncated = true }
                            .onDisappear { isTruncated = false }
                    }
                    .accessibilityHidden(true)
                }
            if isTruncated || isOpen {
                Button {
                    isOpen.toggle()
                } label: {
                    Text(isOpen ? "Less" : "More")
                        .fontWeight(.semibold)
                        .underline()
                        .foregroundStyle(Theme.ink)
                        .padding(.vertical, 12)
                        .padding(.trailing, 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.squish)
                .padding(.vertical, -12) // a full-height target that doesn't push the text around
                .accessibilityLabel(isOpen ? "Show less of the description" : "Show the whole description")
            }
        }
        .font(.subheadline)
    }
}

/// Every published version, closed until asked for.
private struct VersionsPanel: View {
    @Environment(AppModel.self) private var model
    var system: RankingSystem
    var versions: [SystemVersion]
    @State private var isOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            RowDivider(inset: 0)
            DisclosureRow(title: "Versions", detail: "\(versions.count) version\(versions.count == 1 ? "" : "s")",
                          isOpen: $isOpen)
            if isOpen {
                ForEach(versions) { version in
                    RowDivider(inset: 0)
                    line(version)
                }
                RowDivider(inset: 0)
                Text("Each rating keeps the version it was made with. Old ratings are never recalculated.")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                    .padding(.vertical, 14)
            }
            RowDivider(inset: 0)
        }
    }

    private func line(_ version: SystemVersion) -> some View {
        let count = model.visits.filter { $0.activeRevision?.versionID == version.id }.count
        return VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text("Version \(version.number)").font(.display(.headline, weight: .bold)).foregroundStyle(Theme.ink)
                if version.id == system.currentVersionID { Tag(text: "Current", tone: .positive) }
                Spacer()
                Text("\(count) rating\(count == 1 ? "" : "s")").font(.footnote).foregroundStyle(Theme.inkSoft)
            }
            Text(version.allocationSummary).font(.footnote).foregroundStyle(Theme.inkSoft)
            Text("Published \(version.publishedAt.visitFormatted)").font(.caption).foregroundStyle(Theme.inkSoft)
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}
