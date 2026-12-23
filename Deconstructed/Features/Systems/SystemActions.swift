import SwiftUI

/// What can be done to a system, as menu items. The detail page's menu and the list's context
/// menus both use this, so they can't disagree about what is allowed.
struct SystemMenuItems: View {
    @Environment(AppModel.self) private var model
    var system: RankingSystem
    /// Turn off where a button on the screen already offers it.
    var showsUseAsDefault = true
    var showsEdit = true
    /// Held by the screen, because a menu throws its own state away when it closes.
    @Binding var isWorking: Bool
    @Binding var editing: RankingSystem?
    var onArchive: () -> Void
    /// Nil where deleting isn't offered.
    var onDelete: (() -> Void)?

    var body: some View {
        if !model.isArchived(system) {
            if showsUseAsDefault, system.currentVersionID != nil, model.defaultSystem?.id != system.id {
                Button("Use as my default", systemImage: "star") {
                    perform {
                        try await model.setDefaultSystem(system)
                        model.toast = "\(system.name) is now your default"
                    }
                }
            }
            if showsEdit {
                Button("Edit", systemImage: "pencil") { editing = system }
            }
            Button("Duplicate", systemImage: "plus.square.on.square") {
                perform { editing = try await model.duplicateSystem(system) }
            }
            if model.selectableSystems.count > 1 || system.isDraftOnly {
                Divider()
                Button("Archive", systemImage: "archivebox", action: onArchive)
            }
        }
        if let onDelete, !system.isStandard {
            if model.hasRatings(system) {
                Button("Can't delete: has ratings", systemImage: "trash") {}.disabled(true)
            } else {
                Button("Delete", systemImage: "trash", role: .destructive, action: onDelete)
            }
        }
    }

    /// Ignores a second tap while the first is running, and reports failure through the toast.
    private func perform(_ action: @escaping () async throws -> Void) {
        guard !isWorking else { return }
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                try await action()
            } catch is CancellationError {
                // The person backed out, so there's nothing to report.
            } catch {
                model.toast = error.localizedDescription
            }
        }
    }
}

private struct ArchiveConfirmation: ViewModifier {
    @Environment(AppModel.self) private var model
    var system: RankingSystem?
    @Binding var isPresented: Bool

    func body(content: Content) -> some View {
        content.confirmationDialog("Archive “\(system?.name ?? "")”?", isPresented: $isPresented,
                                   titleVisibility: .visible, presenting: system) { system in
            AsyncButton("Archive") { try await model.setArchived(system, archived: true) }
        } message: { _ in
            Text("It won't be offered for new ratings. Ratings you've already made with it stay exactly as they are, and you can restore it at any time.")
        }
    }
}

extension View {
    /// Asks before archiving `system`, in the same words wherever archiving is offered.
    func archiveConfirmation(for system: RankingSystem?, isPresented: Binding<Bool>) -> some View {
        modifier(ArchiveConfirmation(system: system, isPresented: isPresented))
    }
}
