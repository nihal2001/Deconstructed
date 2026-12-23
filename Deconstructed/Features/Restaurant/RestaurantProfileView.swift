import SwiftUI

/// One restaurant, on its lilac ground: the name with its dish, the main action, your photos,
/// then the scores, your visits and the listing.
struct RestaurantProfileView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    var placeID: String

    @State private var community: [CommunityScore]?
    @State private var communityError: String?
    @State private var showLogVisit = false

    private var place: Place? { model.places[placeID] }
    private var visits: [Visit] { model.visits(forPlaceID: placeID) }
    private var dishKey: String? { place.flatMap { Dish.key(cuisine: $0.cuisine, name: $0.name ?? "") } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    if let error = model.loadError(placeID: placeID), place?.name == nil {
                        ErrorBanner(message: error.localizedDescription,
                                    retry: error.isRetryable ? { model.retryPlaceLoads() } : nil)
                    }
                    actions
                }
                photos
                RestaurantScoresSection(visit: visits.first(where: \.isCompleted), community: community,
                                        communityError: communityError) {
                    Task { await loadCommunity() }
                }
                VisitHistorySection(visits: visits)
                if let place { RestaurantListingSection(place: place) }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.top, 8)
            .padding(.bottom, 32)
            .stickersBelow(.visit)
        }
        .ground(.place)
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

    // MARK: Header

    /// The name, big, with the place's dish cut out top-right and running off the edge.
    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(place?.name ?? "Restaurant")
                .font(.display(.largeTitle))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .redacted(reason: model.isLoadingName(placeID: placeID) ? .placeholder : [])
                .accessibilityAddTraits(.isHeader)
            if place?.isDemo == true { DemoBadge() }
            if let place { subtitle(place) }
            PlaceStatusTags(placeID: placeID, showsScore: false)
        }
        .dishCorner(dishKey)
    }

    /// Cuisine and area, with the price level when an earlier screen already loaded it.
    @ViewBuilder
    private func subtitle(_ place: Place) -> some View {
        let text = [place.subtitle, place.priceSymbols].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        if !text.isEmpty {
            Text(text)
                .font(.body)
                .foregroundStyle(Theme.inkSoft)
                .accessibilityLabel([place.subtitle, place.priceAccessibilityLabel]
                    .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
        }
    }

    // MARK: Actions

    /// The dark pill, then the bookmark, map and directions as bare glyphs. The glyphs drop
    /// under the pill when the two don't fit on one line.
    private var actions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                logButton
                glyphs
            }
            VStack(alignment: .leading, spacing: 8) {
                logButton
                glyphs
            }
        }
    }

    private var logButton: some View {
        Button {
            showLogVisit = true
        } label: {
            Text("Log a visit")
        }
        .buttonStyle(.primary)
        .disabled(place == nil)
    }

    private var glyphs: some View {
        HStack(spacing: 6) {
            saveButton
            mapButton
            directionsButton
        }
        .fixedSize()
    }

    @ViewBuilder
    private var saveButton: some View {
        if let place {
            SaveButton(place: place)
        } else {
            // Nothing to save until the place has loaded.
            Button {} label: { glyph("bookmark") }
                .buttonStyle(.squish)
                .disabled(true)
                .opacity(0.35)
                .accessibilityLabel("Save to Want to try")
        }
    }

    private var mapButton: some View {
        Button {
            model.showOnMap(placeID: placeID)
        } label: {
            glyph("map")
        }
        .buttonStyle(.squish)
        .disabled(place?.coordinate == nil)
        .opacity(place?.coordinate == nil ? 0.35 : 1)
        .accessibilityLabel("View on map")
    }

    @ViewBuilder
    private var directionsButton: some View {
        if let url = place?.directionsURL {
            Button {
                openURL(url)
            } label: {
                glyph("arrow.triangle.turn.up.right.diamond")
            }
            .buttonStyle(.squish)
            .accessibilityLabel("Directions")
            .accessibilityHint("Opens Google Maps")
        }
    }

    private func glyph(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.title3)
            .foregroundStyle(Theme.ink)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    // MARK: Photos

    /// Every photo from your visits here, newest visit first. Each opens its visit.
    @ViewBuilder
    private var photos: some View {
        let items = visits.flatMap { visit in visit.photos.map { (visit: visit, photo: $0) } }
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Photos")
                        .font(.display(.headline, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Text("\(items.count)")
                        .font(.subheadline)
                        .foregroundStyle(Theme.inkSoft)
                        .accessibilityLabel("\(items.count) \(items.count == 1 ? "photo" : "photos")")
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(items, id: \.photo.id) { item in
                            NavigationLink(value: Route.visit(item.visit, author: nil)) {
                                PhotoThumbnail(photo: item.photo, size: 232, height: 186)
                            }
                            .buttonStyle(.squish)
                            .accessibilityLabel("Photo from your visit on \(item.visit.visitedOn.visitFormatted)")
                            .accessibilityHint("Opens the visit")
                        }
                    }
                }
                .contentMargins(.horizontal, Theme.margin, for: .scrollContent)
                .padding(.horizontal, -Theme.margin)
            }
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

// MARK: - The dish in the corner

/// A place's dish, cut from paper, in the top-right corner of a header and running off the
/// screen's edge. It takes no space of its own: the header's text keeps clear of it, and the
/// header is tall enough that nothing below runs under it. Left out at accessibility text
/// sizes, where the title needs the whole width, and for places no dish fits.
struct DishCorner: ViewModifier {
    var key: String?
    @Environment(\.dynamicTypeSize) private var typeSize

    static let size: CGFloat = 190
    /// How far the drawing runs past the content's trailing edge.
    static let bleed: CGFloat = 95
    /// The width the header's text leaves free for it.
    static let clearance: CGFloat = 105
    /// How far it rises above the header's top.
    static let rise: CGFloat = 52

    private var shows: Bool { key != nil && !typeSize.isAccessibilitySize }

    func body(content: Content) -> some View {
        content
            .padding(.trailing, shows ? Self.clearance : 0)
            .frame(maxWidth: .infinity, minHeight: shows ? Self.size - Self.rise : nil, alignment: .topLeading)
            .background(alignment: .topTrailing) {
                if shows, let key {
                    DishArt(key: key)
                        .frame(width: Self.size, height: Self.size)
                        .offset(x: Self.bleed, y: -Self.rise)
                        .allowsHitTesting(false)
                }
            }
    }
}

extension View {
    /// Puts the dish for `key` in this header's top-right corner. Nil draws nothing.
    func dishCorner(_ key: String?) -> some View {
        modifier(DishCorner(key: key))
    }
}
