import SwiftUI

/// Unfinished ratings, one tap from carrying on. Shows the latest draft and folds the rest away,
/// so old drafts never push the ranking down the screen. Plain rows on the ground, split by rules.
struct DraftsCard: View {
    @Environment(AppModel.self) private var model
    /// Newest first.
    var drafts: [Visit]
    var onResume: (LogRequest) -> Void
    var onView: (Visit) -> Void

    @State private var showsAll = false
    @State private var draftToDelete: Visit?

    var body: some View {
        VStack(spacing: 0) {
            ForEach(showsAll ? drafts : Array(drafts.prefix(1))) { visit in
                if visit.id != drafts.first?.id { RowDivider(inset: 0) }
                row(visit)
            }
            if drafts.count > 1 {
                RowDivider(inset: 0)
                toggle
            }
        }
        .confirmationDialog(
            "Delete this visit?",
            isPresented: Binding(get: { draftToDelete != nil }, set: { if !$0 { draftToDelete = nil } }),
            titleVisibility: .visible, presenting: draftToDelete
        ) { visit in
            AsyncButton("Delete visit", role: .destructive) { try await model.deleteVisit(visit) }
        } message: { _ in
            Text("Its scores, notes and photos are removed and your rankings update. This can't be undone.")
        }
    }

    private func row(_ visit: Visit) -> some View {
        let place = model.place(for: visit.restaurantID)
        return Button {
            if let place { onResume(LogRequest(place: place, existing: visit)) }
        } label: {
            DraftRow(visit: visit)
        }
        .buttonStyle(.squish)
        .disabled(place?.name == nil)
        .accessibilityHint("Carries on scoring")
        // Outside `disabled`, so a draft can still be read or deleted when its name won't load.
        .contextMenu {
            Button("View draft", systemImage: "doc.text") { onView(visit) }
            Button("Delete visit", systemImage: "trash", role: .destructive) { draftToDelete = visit }
        }
    }

    private var toggle: some View {
        let others = drafts.count - 1
        return Button {
            withAnimation(.snappy) { showsAll.toggle() }
        } label: {
            Text(showsAll ? "Show fewer" : "Show \(others) more draft\(others == 1 ? "" : "s")")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.tint)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.squish)
    }
}

private struct DraftRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    var visit: Visit

    var body: some View {
        let place = model.place(for: visit.restaurantID)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(model.displayName(for: visit.restaurantID))
                        .font(.display(.headline, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .redacted(reason: model.isLoadingName(of: visit.restaurantID) ? .placeholder : [])
                    if place?.isDemo == true { DemoBadge() }
                }
                Text("Draft, not ranked · \(model.draftProgress(visit))")
                    .font(.footnote).foregroundStyle(Theme.inkSoft)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)

            // Only the look of a button: the whole row is the target. A sunk pill, like `.secondary`.
            Text("Resume")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 16)
                .frame(minHeight: 38)
                .background(Theme.fill, in: Capsule())
                .fixedSize()
                .opacity(place?.name == nil ? 0.5 : 1)
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}

extension AppModel {
    /// "2 of 4 scored · General", or "Not scored yet" for a visit saved without a rating.
    func draftProgress(_ visit: Visit) -> String {
        guard let draft = visit.draftRevision else { return "Not scored yet" }
        guard let version = versions[draft.versionID] else { return systemName(draft.systemID) }
        let answered = RatingEngine.answeredCount(scores: draft.scores, version: version)
        return "\(answered) of \(version.criteria.count) scored · \(systemName(draft.systemID))"
    }

    /// The third-party credits the provider requires beside these listings, each printed once.
    func thirdPartyCredits(for restaurantIDs: [UUID]) -> String? {
        let credits = Set(restaurantIDs.compactMap { place(for: $0)?.thirdPartyAttribution }.filter { !$0.isBlank })
        return credits.isEmpty ? nil : credits.sorted().joined(separator: ", ")
    }
}
