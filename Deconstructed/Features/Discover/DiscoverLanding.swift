import SwiftUI

/// Discover before anything is searched for: where to look, kinds of food, and what the person
/// left unfinished or saved for later.
struct DiscoverLanding: View {
    @Environment(AppModel.self) private var model
    var onChooseArea: () -> Void
    var onSearchArea: () -> Void
    var onSearch: (String) -> Void
    var onResume: (Visit, Place) -> Void
    var onSeeAllSaved: () -> Void

    private var location: LocationService { model.location }

    var body: some View {
        keyPanel
        CuisineChips(title: "Search by cuisine", isOneLine: true, onSelect: onSearch)
        if let draft = model.draftVisits.first {
            unfinished(draft)
        }
        if !model.saved.isEmpty {
            wantToTry
        }
        if !model.draftVisits.isEmpty || !savedRows.isEmpty {
            // These rows look their names up, so a failed lookup is explained and retried here.
            if let error = model.placeLoadError {
                ErrorBanner(message: error.localizedDescription, retry: error.isRetryable ? { model.retryPlaceLoads() } : nil)
            }
            ProviderAttribution(isDemo: model.isDemo)
        }
    }

    // MARK: Where, then search

    /// Lies flat on the ground: a heading, the area as a sunk well, and the one dark pill.
    private var keyPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Find somewhere to eat")
                .font(.display(.title2, weight: .bold))
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            areaWell
            if location.searchOrigin != nil || location.isFindingLocation {
                Button(action: onSearchArea) { Label("Search this area", systemImage: "scope") }
                    .buttonStyle(.primary)
            } else {
                Button(action: onChooseArea) { Label("Choose an area", systemImage: "mappin.and.ellipse") }
                    .buttonStyle(.primary)
            }
        }
        .padding(.top, 4)
    }

    private var areaWell: some View {
        let shape = Capsule()
        let name = location.searchOrigin != nil || location.isFindingLocation ? location.originLabel : "Choose an area"
        return Button(action: onChooseArea) {
            HStack(spacing: 10) {
                Image(systemName: location.areaSymbol).accessibilityHidden(true)
                Text(name).lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "chevron.down").imageScale(.small).accessibilityHidden(true)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(minHeight: 48)
            .background(Theme.fill, in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.squish)
        .accessibilityLabel("Search area, \(location.originLabel)")
        .accessibilityHint("Changes the area")
    }

    // MARK: Picking up where they left off

    private func unfinished(_ visit: Visit) -> some View {
        let count = model.draftVisits.count
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle("Finish your rating", detail: "Not ranked until submitted",
                         actionTitle: count > 1 ? "See all \(count)" : nil) { model.openRoot(of: .rankings) }
            // A plain row under a thin rule, like the rows below it.
            VStack(alignment: .leading, spacing: 0) {
                RowDivider(inset: 0)
                Button {
                    if let place = model.place(for: visit.restaurantID) { onResume(visit, place) }
                } label: {
                    SavedRestaurantRow(restaurantID: visit.restaurantID, detail: "Visited \(visit.visitedOn.visitFormatted)",
                                       trailing: AnyView(Tag(text: "Draft", symbol: "pencil", tone: .warning)))
                        .padding(.horizontal, -14) // the row's own inset, so its text lines up with the heading
                }
                .buttonStyle(.plain)
                // The form needs the restaurant, which the row is loading until its name appears.
                .disabled(model.place(for: visit.restaurantID)?.name == nil)
                .accessibilityHint("Carries on with this rating")
            }
        }
        .padding(.top, 8)
    }

    /// The newest saved places still to be visited. Three, because each uncached name is a lookup.
    private var savedRows: [RestaurantRef] {
        let visited = model.visitedRestaurantIDs
        let refs = model.saved
            .filter { !visited.contains($0.restaurantID) }
            .sorted { $0.savedAt > $1.savedAt }
            .compactMap { model.restaurants[$0.restaurantID] }
        return Array(refs.prefix(3))
    }

    private var wantToTry: some View {
        let rows = savedRows
        let total = model.saved.count
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle("Want to try", detail: rows.isEmpty ? "You've visited every place you saved" : nil,
                         actionTitle: total > rows.count ? "See all \(total)" : nil, action: onSeeAllSaved)
            if !rows.isEmpty {
                // Plain rows on the ground, split by thin rules.
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(rows) { ref in
                        RowDivider(inset: 0)
                        NavigationLink(value: Route.restaurant(placeID: ref.providerPlaceID)) {
                            SavedRestaurantRow(restaurantID: ref.id)
                                .padding(.horizontal, -14)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.top, 8)
    }
}
