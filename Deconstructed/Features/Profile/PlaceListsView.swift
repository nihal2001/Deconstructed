import SwiftUI

/// Restaurants with a finished rating, with the latest score for each.
struct VisitedListView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        PlaceList(
            entries: model.ranked(scope: .allSystems).newestFirst(in: model),
            newestTitle: "Most recent", oldestTitle: "Oldest first",
            searchPrompt: "Search visited",
            emptySymbol: "checkmark.circle", emptyTitle: "No visits yet",
            emptyMessage: "Restaurants appear here once you've submitted a rating for them.")
            .navigationTitle("Visited")
            .navigationBarTitleDisplayMode(.large)
    }
}

/// The want-to-try list. A place removed here stays in its row until the list is next opened,
/// so a slip is one tap to undo.
struct SavedListView: View {
    @Environment(AppModel.self) private var model
    /// Everything saved since the screen opened, with the date it was first seen with, so saving
    /// a place again doesn't move its row.
    @State private var kept: [SavedPlace] = []

    private var listed: [SavedPlace] {
        let known = Set(kept.map(\.restaurantID))
        return kept + model.saved.filter { !known.contains($0.restaurantID) }
    }

    private var entries: [PlaceListEntry] {
        let savedDates = Dictionary(model.saved.map { ($0.restaurantID, $0.savedAt) }, uniquingKeysWith: { first, _ in first })
        return listed.sorted { $0.savedAt > $1.savedAt }.compactMap { place in
            guard let ref = model.restaurants[place.restaurantID] else { return nil }
            let savedAt = savedDates[place.restaurantID]
            return PlaceListEntry(
                id: place.restaurantID, placeID: ref.providerPlaceID,
                detail: savedAt.map { "Saved \($0.visitFormatted)" } ?? "Removed. Tap the bookmark to save it again.",
                isCurrent: savedAt != nil)
        }
    }

    var body: some View {
        PlaceList(
            entries: entries,
            newestTitle: "Recently saved", oldestTitle: "Oldest saved",
            searchPrompt: "Search want to try",
            emptySymbol: "bookmark", emptyTitle: "Nothing saved",
            emptyMessage: "Save a restaurant from Discover or the map to keep it on your want-to-try list.")
            .navigationTitle("Want to try")
            .navigationBarTitleDisplayMode(.large)
            .onChange(of: model.saved, initial: true) { kept = listed }
            // Logging a first visit takes a place off the list for good, so it keeps no row to undo.
            .onChange(of: model.visitedRestaurantIDs) { old, new in
                kept.removeAll { new.contains($0.restaurantID) && !old.contains($0.restaurantID) }
            }
    }
}

/// The restaurants behind one bar of the score chart. Uses the chart's own system and version,
/// so the list always matches the count on the bar.
struct ScoredListView: View {
    @Environment(AppModel.self) private var model
    var systemID: UUID
    var versionID: UUID
    var total: Int

    private var versionLabel: String {
        if model.systems[systemID]?.currentVersionID == versionID { return "current version" }
        return model.version(versionID).map { "version \($0.number)" } ?? "earlier version"
    }

    var body: some View {
        let name = model.systemName(systemID)
        PlaceList(
            entries: model.ranked(scope: .version(systemID: systemID, versionID: versionID))
                .filter { $0.total == total }
                .newestFirst(in: model),
            lead: "\(name) · \(versionLabel)",
            newestTitle: "Most recent", oldestTitle: "Oldest first",
            searchPrompt: "Search scored \(total)",
            emptySymbol: "chart.bar", emptyTitle: "Nothing scored \(total)",
            emptyMessage: "Restaurants whose latest \(name) score is \(total) appear here.")
            .navigationTitle("Scored \(total)")
            .navigationBarTitleDisplayMode(.large)
    }
}

// MARK: - Shared list

private struct PlaceListEntry: Identifiable {
    /// The restaurant's ID.
    var id: UUID
    var placeID: String
    /// The date the list is ordered by, in words.
    var detail: String
    /// The score to show. Nil on the want-to-try list, whose rows have a bookmark instead.
    var rating: RankedRestaurant?
    /// False for a place taken off the list while it is open. It isn't counted.
    var isCurrent = true
}

private extension [RankedRestaurant] {
    @MainActor
    func newestFirst(in model: AppModel) -> [PlaceListEntry] {
        sorted { RankingEngine.isLater($0.visit, than: $1.visit) }.compactMap { entry in
            guard let ref = model.restaurants[entry.restaurantID] else { return nil }
            let visits = entry.completedVisitCount > 1 ? " · \(entry.completedVisitCount) visits" : ""
            return PlaceListEntry(id: entry.restaurantID, placeID: ref.providerPlaceID,
                                  detail: entry.visit.visitedOn.visitFormatted + visits, rating: entry)
        }
    }
}

/// A list of your own restaurants with search, sort and filters. All of it works on names
/// already in memory and never searches the provider.
private struct PlaceList: View {
    private enum Order: Hashable {
        case newest, oldest, name
    }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    /// Newest first. The other orders are worked out from this one.
    var entries: [PlaceListEntry]
    var lead: String?
    var newestTitle: String
    var oldestTitle: String
    var searchPrompt: String
    var emptySymbol: String
    var emptyTitle: String
    var emptyMessage: String

    @State private var query = ""
    @State private var order: Order = .newest
    @State private var cuisine: String?
    @State private var area: String?

    var body: some View {
        Group {
            if entries.isEmpty {
                list
            } else {
                list.searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: searchPrompt)
            }
        }
        // Every name is needed for search and A–Z, including rows a filter has hidden.
        .task(id: "\(entries.count)-\(model.placeReloadToken)") {
            for entry in entries {
                guard !Task.isCancelled else { return }
                await model.ensurePlace(for: entry.id)
            }
        }
    }

    private var list: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let lead { Text(lead).font(.subheadline).foregroundStyle(Theme.inkSoft) }
                if entries.isEmpty {
                    EmptyState(symbol: emptySymbol, title: emptyTitle, message: emptyMessage,
                               actionTitle: "Find a restaurant", action: findRestaurant)
                } else {
                    filledList
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.vertical, Theme.spacing)
            .stickersBelow(.places)
        }
        .scrollDismissesKeyboard(.immediately)
        .screenBackground()
    }

    @ViewBuilder
    private var filledList: some View {
        let shown = shownEntries
        controls
        Text(countLine(shown)).font(.footnote).foregroundStyle(Theme.inkSoft)
        if let error = model.placeLoadError {
            ErrorBanner(message: error.localizedDescription, retry: error.isRetryable ? { model.retryPlaceLoads() } : nil)
        }
        if shown.isEmpty {
            EmptyState(symbol: "magnifyingglass", title: "No matches",
                       message: "Nothing here fits that search or filter.",
                       actionTitle: "Clear", action: clear)
        } else {
            // Flat rows on the ground, split by rules. The shared row brings a 14pt inset of its
            // own, so the list reaches past the margin by as much to line its text up.
            VStack(spacing: 0) {
                rule
                ForEach(shown) { entry in
                    PlaceListRow(entry: entry)
                    rule
                }
            }
            .padding(.horizontal, -14)
        }
        ProviderAttribution(isDemo: model.isDemo)
    }

    private var controls: some View {
        let cuisines = counts(of: \.cuisine)
        let areas = counts(of: \.area)
        return ChipRow {
            SortMenu(options: [Order.newest, .oldest, .name], selection: $order, label: orderTitle)
            // One option is no choice, but a filter that is on must stay in reach.
            if cuisines.count > 1 || cuisine != nil {
                FilterMenu(title: "Cuisine", options: cuisines.keys.sorted(), counts: cuisines, selection: $cuisine)
            }
            if areas.count > 1 || area != nil {
                FilterMenu(title: "Area", options: areas.keys.sorted(), counts: areas, selection: $area)
            }
        }
    }

    private var rule: some View {
        RowDivider(inset: 14).padding(.trailing, 14)
    }

    // MARK: Derived state

    private var isFiltering: Bool { !query.isBlank || cuisine != nil || area != nil }

    private var shownEntries: [PlaceListEntry] {
        let matching = isFiltering ? entries.filter(matches) : entries
        switch order {
        case .newest: return matching
        case .oldest: return Array(matching.reversed())
        case .name: return matching.sorted(by: isNamedBefore)
        }
    }

    private func matches(_ entry: PlaceListEntry) -> Bool {
        guard let place = model.place(for: entry.id), let name = place.name else { return false }
        if let cuisine, place.cuisine != cuisine { return false }
        if let area, place.area != area { return false }
        let text = "\(name) \(place.subtitle)"
        return query.split(whereSeparator: \.isWhitespace).allSatisfy { text.localizedStandardContains($0) }
    }

    /// A–Z, with names that haven't loaded at the end.
    private func isNamedBefore(_ lhs: PlaceListEntry, _ rhs: PlaceListEntry) -> Bool {
        guard let left = model.place(for: lhs.id)?.name else { return false }
        guard let right = model.place(for: rhs.id)?.name else { return true }
        return left.localizedCaseInsensitiveCompare(right) == .orderedAscending
    }

    private func counts(of value: KeyPath<Place, String?>) -> [String: Int] {
        let values = entries.compactMap { model.place(for: $0.id)?[keyPath: value] }
        return Dictionary(values.map { ($0, 1) }, uniquingKeysWith: +)
    }

    private func countLine(_ shown: [PlaceListEntry]) -> String {
        let total = entries.filter(\.isCurrent).count
        guard isFiltering else { return "\(total) restaurant\(total == 1 ? "" : "s")" }
        let isLoading = entries.contains { model.isLoadingName(of: $0.id) }
        return "\(shown.filter(\.isCurrent).count) of \(total)" + (isLoading ? " · some names are still loading" : "")
    }

    private func orderTitle(_ order: Order) -> String {
        switch order {
        case .newest: newestTitle
        case .oldest: oldestTitle
        case .name: "A–Z"
        }
    }

    // MARK: Actions

    private func clear() {
        query = ""
        cuisine = nil
        area = nil
    }

    /// Leaves the list as well, because it may be open in the Discover tab itself.
    private func findRestaurant() {
        dismiss()
        model.openRoot(of: .discover)
    }
}

private struct PlaceListRow: View {
    @Environment(AppModel.self) private var model
    var entry: PlaceListEntry

    var body: some View {
        if let rating = entry.rating {
            link(trailing: AnyView(ScoreBadge(total: rating.total, systemName: model.systemName(rating.revision.systemID), size: .compact)))
        } else {
            // Beside the link, not inside it, so the two taps stay separate.
            HStack(spacing: 0) {
                link(trailing: AnyView(EmptyView()))
                bookmark.padding(.trailing, 12)
            }
        }
    }

    private func link(trailing: AnyView) -> some View {
        NavigationLink(value: Route.restaurant(placeID: entry.placeID)) {
            SavedRestaurantRow(restaurantID: entry.id, detail: entry.detail, trailing: trailing)
        }
        .buttonStyle(.plain)
    }

    private var bookmark: some View {
        let place = model.place(for: entry.id)
        let name = place?.name ?? "this restaurant"
        // The ID is enough to take a place off the list, so one whose listing won't load can
        // still be removed.
        return SaveButton(place: place ?? Place(placeID: entry.placeID, level: .location))
            .accessibilityLabel(entry.isCurrent ? "Remove \(name) from Want to try" : "Save \(name) to Want to try")
    }
}
