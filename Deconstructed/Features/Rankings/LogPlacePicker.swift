import SwiftUI

/// What the log flow opens with: a place, and the draft to finish if there is one.
struct LogRequest: Identifiable {
    var place: Place
    var existing: Visit?

    var id: String { existing?.id.uuidString ?? place.placeID }
}

/// Chooses the place for "Log a visit" from the ones you already have: drafts, Want to try
/// and places you've been. It runs no search of its own. Finding a new place is Discover's job.
struct LogPlacePicker: View {
    enum Choice {
        case log(LogRequest)
        case search
    }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// Called just before the sheet closes. Act on it in the sheet's `onDismiss`, so the log
    /// flow never tries to open over this one.
    var onChoose: (Choice) -> Void

    private struct Entry: Identifiable {
        var id: UUID
        var restaurantID: UUID
        var detail: String?
        var draft: Visit?
    }

    private static let previewCount = 5
    @State private var showsAllSaved = false
    @State private var showsAllVisited = false

    // MARK: Derived state

    private var drafts: [Entry] {
        model.draftVisits.map {
            Entry(id: $0.id, restaurantID: $0.restaurantID, detail: model.draftProgress($0), draft: $0)
        }
    }

    private var wantToTry: [Entry] {
        model.saved.sorted { $0.savedAt > $1.savedAt }
            .map { Entry(id: $0.restaurantID, restaurantID: $0.restaurantID) }
    }

    /// Most recent visit first, without repeating anything under Want to try.
    private var beenBefore: [Entry] {
        var seen = Set(model.saved.map(\.restaurantID))
        return model.visits.filter(\.isCompleted)
            .sorted { RankingEngine.isLater($0, than: $1) }
            .filter { seen.insert($0.restaurantID).inserted }
            .map { Entry(id: $0.restaurantID, restaurantID: $0.restaurantID,
                         detail: "Last visit \($0.visitedOn.visitFormatted)") }
    }

    var body: some View {
        let drafts = drafts, wantToTry = wantToTry, beenBefore = beenBefore
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.spacing) {
                    searchRow
                    if drafts.isEmpty, wantToTry.isEmpty, beenBefore.isEmpty {
                        Text("Find the place first, then score it.")
                            .font(.footnote).foregroundStyle(Theme.inkSoft)
                    } else {
                        if let error = model.placeLoadError {
                            ErrorBanner(message: error.localizedDescription,
                                        retry: error.isRetryable ? { model.retryPlaceLoads() } : nil)
                        }
                        section("Unfinished", drafts, showsAll: .constant(true))
                        section("Want to try", wantToTry, showsAll: $showsAllSaved)
                        section("Been before", beenBefore, showsAll: $showsAllVisited)
                        ProviderAttribution(isDemo: model.isDemo,
                                            thirdParty: model.thirdPartyCredits(
                                                for: (drafts + wantToTry + beenBefore).map(\.restaurantID)))
                    }
                }
                .padding(.horizontal, Theme.margin)
                .padding(.vertical, Theme.spacing)
                .stickersBelow(.places)
            }
            .partialSheetBackground()
            .navigationTitle("Log a visit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        // Opened from Scores, so it stays on its blue rather than glass.
        .ground(.rank)
    }

    // MARK: Sections

    private var searchRow: some View {
        Button {
            choose(.search)
        } label: {
            // Looks like the search well it leads to.
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass")
                    .font(.headline).foregroundStyle(Theme.ink)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Search for a place").font(.display(.headline, weight: .bold)).foregroundStyle(Theme.ink)
                    Text("Opens Discover").font(.footnote).foregroundStyle(Theme.inkSoft)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold)).foregroundStyle(Theme.inkSoft)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Theme.fill, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.squish)
    }

    /// Long lists start short: each row looks up its name when it appears, so showing them all
    /// at once could send a request per saved place.
    @ViewBuilder
    private func section(_ title: String, _ entries: [Entry], showsAll: Binding<Bool>) -> some View {
        if !entries.isEmpty {
            let isShortened = !showsAll.wrappedValue && entries.count > Self.previewCount
            SectionTitle(title, actionTitle: isShortened ? "See all \(entries.count)" : nil) {
                withAnimation(.snappy) { showsAll.wrappedValue = true }
            }
            // Plain rows on the ground, split by rules. The rows bring their own inset, so the
            // list steps back out to the margin.
            VStack(spacing: 0) {
                ForEach(Array((isShortened ? Array(entries.prefix(Self.previewCount)) : entries).enumerated()),
                        id: \.element.id) { index, entry in
                    if index > 0 { RowDivider(inset: 14).padding(.trailing, 14) }
                    row(entry)
                }
            }
            .padding(.horizontal, -14)
        }
    }

    private func row(_ entry: Entry) -> some View {
        let place = model.place(for: entry.restaurantID)
        return Button {
            if let place { choose(.log(LogRequest(place: place, existing: entry.draft))) }
        } label: {
            SavedRestaurantRow(restaurantID: entry.restaurantID, detail: entry.detail)
                .opacity(place?.name == nil ? 0.6 : 1)
        }
        .buttonStyle(.plain)
        .disabled(place?.name == nil)
        .accessibilityHint(entry.draft == nil ? "Starts a new visit" : "Carries on with this draft")
    }

    private func choose(_ choice: Choice) {
        onChoose(choice)
        dismiss()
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
}
