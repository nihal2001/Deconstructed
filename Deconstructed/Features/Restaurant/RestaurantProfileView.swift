import SwiftUI

/// One restaurant: what it is and the main action, then the scores, your visits and the listing.
struct RestaurantProfileView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    var placeID: String

    @State private var community: [CommunityScore]?
    @State private var communityError: String?
    @State private var showLogVisit = false

    private var place: Place? { model.places[placeID] }
    private var visits: [Visit] { model.visits(forPlaceID: placeID) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                keyPanel
                if let error = model.loadError(placeID: placeID), place?.name == nil {
                    ErrorBanner(message: error.localizedDescription,
                                retry: error.isRetryable ? { model.retryPlaceLoads() } : nil)
                }
                actions
                RestaurantScoresSection(visit: visits.first(where: \.isCompleted), community: community,
                                        communityError: communityError) {
                    Task { await loadCommunity() }
                }
                VisitHistorySection(visits: visits)
                if let place { RestaurantListingSection(place: place) }
            }
            .padding(Theme.spacing)
        }
        .screenBackground()
        .navigationBarTitleDisplayMode(.inline)
        .task(id: model.placeReloadToken) {
            await model.ensurePlace(placeID, level: .core)
        }
        .task(id: visits.map(\.updatedAt)) {
            await loadCommunity()
        }
        .sheet(isPresented: $showLogVisit) {
            if let place { LogVisitView(place: place, existing: nil) }
        }
    }

    // MARK: Key panel

    private var keyPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(place?.name ?? "Restaurant")
                        .font(.display(.largeTitle, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .redacted(reason: model.isLoadingName(placeID: placeID) ? .placeholder : [])
                    if place?.isDemo == true { DemoBadge() }
                }
                if let place { subtitle(place) }
                PlaceStatusTags(placeID: placeID, showsScore: false)
            }
            Button {
                showLogVisit = true
            } label: {
                Label("Log a visit", systemImage: "square.and.pencil")
            }
            .buttonStyle(.primary)
            .disabled(place == nil)
        }
        .hero()
    }

    /// Cuisine and area, with the price level when an earlier screen already loaded it.
    @ViewBuilder
    private func subtitle(_ place: Place) -> some View {
        let text = [place.subtitle, place.priceSymbols].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        if !text.isEmpty {
            Text(text)
                .font(.title3)
                .foregroundStyle(Theme.inkSoft)
                .accessibilityLabel([place.subtitle, place.priceAccessibilityLabel]
                    .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
        }
    }

    // MARK: Actions

    private var actions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                saveButton
                mapButton
                // The longest label keeps its full width and the other two share the rest.
                directionsButton.fixedSize(horizontal: true, vertical: false)
            }
            VStack(spacing: 10) {
                saveButton
                mapButton
                directionsButton
            }
        }
    }

    private var saveButton: some View {
        let isSaved = model.isSaved(placeID: placeID)
        return AsyncButton {
            guard let place else { return }
            try await model.setSaved(place, saved: !isSaved)
        } label: {
            actionLabel(isSaved ? "Saved" : "Save", symbol: isSaved ? "bookmark.fill" : "bookmark")
        }
        .buttonStyle(.secondary(tint: isSaved ? Theme.saved : Theme.ink))
        .disabled(place == nil)
        .accessibilityLabel(isSaved ? "Saved to Want to try. Tap to remove." : "Save to Want to try")
    }

    private var mapButton: some View {
        Button {
            model.showOnMap(placeID: placeID)
        } label: {
            actionLabel("Map", symbol: "map")
        }
        .buttonStyle(.secondary)
        .disabled(place?.coordinate == nil)
        .accessibilityLabel("View on map")
    }

    @ViewBuilder
    private var directionsButton: some View {
        if let url = place?.directionsURL {
            Button {
                openURL(url)
            } label: {
                actionLabel("Directions", symbol: "arrow.triangle.turn.up.right.diamond")
            }
            .buttonStyle(.secondary)
            .accessibilityHint("Opens Google Maps")
        }
    }

    private func actionLabel(_ text: String, symbol: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).imageScale(.small)
            Text(text).lineLimit(1).minimumScaleFactor(0.85)
        }
    }

    private func loadCommunity() async {
        do {
            let scores = try await model.communityScores(placeID: placeID)
            community = scores
            communityError = nil
        } catch {
            if community == nil { communityError = error.localizedDescription }
        }
    }
}
