import SwiftUI

struct MapScreen: View {
    @Environment(AppModel.self) private var model

    enum Filter: String, CaseIterable, Identifiable {
        case all = "All"
        case wantToTry = "Want to try"
        case visited = "Visited"

        var id: String { rawValue }

        /// The same symbols as the pins, so the chips also say what the pins mean.
        var symbol: String? {
            switch self {
            case .all: nil
            case .wantToTry: "bookmark.fill"
            case .visited: "checkmark"
            }
        }
    }

    /// What the one slot under the filters shows.
    private enum StatusSlot: Equatable {
        case hidden, search, searching, failed
        case results(Int)
    }

    /// What the one slot at the bottom of the map shows.
    private enum BottomSlot: Equatable {
        case none
        case preview(placeID: String)
        case needsArea, nothingSaved, noVisits, noResults
    }

    @State private var filter: Filter = .all
    @State private var selection: String?
    /// The restaurants behind a tapped count marker, shown as cards to swipe through.
    /// Empty unless the selection is one of them.
    @State private var group: [String] = []
    @State private var camera: MapCameraRequest?
    /// Coordinates resolved for saved and visited places, by restaurant ID.
    @State private var coordinates: [UUID: Coordinate] = [:]
    @State private var showAreaPicker = false
    @State private var path = NavigationPath()
    /// False until the map has had a chance to find somewhere to look, so the prompt for an area
    /// doesn't flash on the way in.
    @State private var hasAppeared = false
    /// How much of the map the controls and the card cover, measured so the map can keep the
    /// Google logo and the selected pin clear of them at any text size. The slot under the filters
    /// keeps its height while it is empty, so filling it never pans the map.
    @State private var filtersHeight: CGFloat = 0
    @State private var statusHeight: CGFloat = 52
    @State private var floatingHeight: CGFloat = 52
    @State private var cardHeight: CGFloat = 0

    private var discovery: DiscoveryModel { model.discovery }
    private var location: LocationService { model.location }

    private var pins: [MapPin] {
        var pins: [MapPin] = []
        var used = Set<String>()
        let visited = model.visitedRestaurantIDs

        func add(_ restaurantID: UUID, kind: MapPin.Kind) {
            guard let ref = model.restaurants[restaurantID], let coordinate = coordinates[restaurantID],
                  used.insert(ref.providerPlaceID).inserted else { return }
            let score = kind == .visited ? PlaceScore.latest(in: model, placeID: ref.providerPlaceID)?.total : nil
            pins.append(MapPin(id: ref.providerPlaceID, coordinate: coordinate, kind: kind, score: score))
        }

        if filter != .wantToTry {
            visited.forEach { add($0, kind: .visited) }
        }
        if filter != .visited {
            model.saved.map(\.restaurantID).filter { !visited.contains($0) }.forEach { add($0, kind: .wantToTry) }
        }
        if filter == .all {
            for place in discovery.results {
                guard let coordinate = place.coordinate, used.insert(place.placeID).inserted else { continue }
                pins.append(MapPin(id: place.placeID, coordinate: coordinate, kind: .result))
            }
            // A place opened with "View on map" that is neither saved nor in the results.
            if let focus = model.mapFocusPlaceID ?? selection, !used.contains(focus),
               let coordinate = model.places[focus]?.coordinate {
                pins.append(MapPin(id: focus, coordinate: coordinate, kind: .result))
            }
        }
        return pins
    }

    private var isGroupOpen: Bool {
        guard let selection else { return false }
        return group.count > 1 && group.contains(selection)
    }

    private var needsArea: Bool { hasAppeared && camera == nil && selection == nil }

    /// Whether what is on screen has yet to be searched. A text search, or one around somewhere
    /// that isn't in view, doesn't cover it.
    private var needsSearch: Bool {
        guard discovery.resultSource == .area, !discovery.mapMovedSinceSearch,
              let origin = discovery.resultOrigin, let area = discovery.visibleMapArea else { return true }
        return !area.bounds.contains(origin)
    }

    private var statusSlot: StatusSlot {
        if needsArea { return .hidden }
        if discovery.isSearching { return .searching }
        if discovery.error != nil { return .failed }
        if discovery.visibleMapArea == nil { return .hidden }
        if needsSearch { return .search }
        return filter == .all ? .results(discovery.results.count) : .hidden
    }

    /// One card at a time. Empty lists are judged by the person's own data, not by the pins, so
    /// nothing is called empty while its pins are still loading.
    private var bottomSlot: BottomSlot {
        if let selection { return .preview(placeID: selection) }
        if needsArea { return .needsArea }
        let visited = model.visitedRestaurantIDs
        if filter == .wantToTry, model.saved.allSatisfy({ visited.contains($0.restaurantID) }) { return .nothingSaved }
        if filter == .visited, visited.isEmpty { return .noVisits }
        return statusSlot == .results(0) ? .noResults : .none
    }

    /// The bottom safe area, which includes the floating tab bar.
    @State private var safeBottom: CGFloat = 0

    var body: some View {
        NavigationStack(path: $path) {
            ZStack(alignment: .top) {
                map
                // The controls float as flat pale paper over the map, so it needs no fade behind them.
                controls
            }
            // The map runs under the floating tab bar, so its logo and legal link need lifting
            // by the bottom safe area too.
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { safeBottom = $0 }
            .overlay(alignment: .bottom) { floatingRow }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if bottomSlot != .none {
                    bottomCard(bottomSlot)
                        .padding(.bottom, 8)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { cardHeight = $0 }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.snappy, value: bottomSlot)
            .animation(.snappy, value: statusSlot)
            .onChange(of: selection) { _, selection in
                if let selection, group.contains(selection) { return }
                group = []
            }
            // The map runs edge to edge, with its controls floating over it.
            .navigationTitle("Map")
            .toolbar(.hidden, for: .navigationBar)
            .appRoutes()
            .sheet(isPresented: $showAreaPicker) { AreaPickerSheet(ground: .map) }
            // Tapping the Map tab again comes back to the map itself, as the system tab bar did.
            .onChange(of: model.tabToReset, initial: true) { _, tab in
                guard tab == .map else { return }
                path = NavigationPath()
                model.tabToReset = nil
            }
            .task(id: pinSourceKey) { await resolveCoordinates() }
            .onAppear(perform: setInitialCamera)
            .onChange(of: location.searchOrigin) { _, origin in
                if let origin { camera = MapCameraRequest(center: origin, radiusMeters: 2_200) }
            }
            .onChange(of: model.mapFocusPlaceID, initial: true) { _, placeID in
                focus(on: placeID)
            }
            .onChange(of: model.mapShowsResults, initial: true) { _, showsResults in
                if showsResults { showResults() }
            }
        }
    }

    private var map: some View {
        RestaurantMap(
            usesGoogle: !model.isDemo, pins: pins, selection: $selection, camera: camera,
            showsUserLocation: location.access == .granted,
            topInset: filtersHeight + statusHeight,
            // A group's count sits over the logo's corner, so the logo moves above that too.
            bottomInset: safeBottom + (bottomSlot == .none ? 0 : cardHeight + (isGroupOpen ? floatingHeight : 0)),
            revealInset: safeBottom + cardHeight + floatingHeight,
            onMove: { center, radius, bounds in discovery.mapMoved(center: center, radiusMeters: radius, bounds: bounds) },
            onSelectGroup: { ids in
                group = ids
                selection = ids.first
            })
            .ignoresSafeArea()
    }

    // MARK: Top controls

    private var controls: some View {
        VStack(spacing: 0) {
            filterRow
                .padding(.top, 8)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { filtersHeight = $0 }
            if statusSlot != .hidden {
                statusView(statusSlot)
                    .padding(.top, 8)
                    .padding(.horizontal, 12)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { statusHeight = $0 }
                    .transition(.opacity)
            }
        }
    }

    /// Always one line: at large text sizes it scrolls instead of covering more of the map. The
    /// chips sit on one pale paper pill, so they read over any part of the map.
    private var filterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            SegmentedChips(title: "Filter pins", options: Filter.allCases, selection: $filter,
                           wraps: false, symbol: { $0.symbol }) { $0.rawValue }
                .padding(.horizontal, 5)
                .liquidGlass(Capsule())
        }
        .contentMargins(.horizontal, 12, for: .scrollContent)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .scrollClipDisabled()
    }

    @ViewBuilder
    private func statusView(_ slot: StatusSlot) -> some View {
        switch slot {
        case .hidden: EmptyView()
        case .search: searchRow
        case .searching: searchingCapsule
        case .failed: searchError
        case .results(let count): resultsCapsule(count)
        }
    }

    /// Results found elsewhere stay on the map until they are cleared, so the way to do that stays
    /// beside the search button.
    private var searchRow: some View {
        HStack(spacing: 8) {
            searchButton
            if discovery.resultSource != nil, filter == .all {
                MapCloseButton(label: "Clear results") { discovery.clearResults() }
                    .liquidGlass(Circle(), interactive: true)
            }
        }
    }

    /// Nearby search costs money per request, so it only ever runs from this button.
    private var searchButton: some View {
        Button(action: searchThisArea) {
            HStack(spacing: 6) {
                Image(systemName: "scope")
                Text("Search this area")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 18)
            .frame(minHeight: 44)
            .contentShape(Capsule())
            .liquidGlass(Capsule(), interactive: true)
        }
        .buttonStyle(.plain)
        .disabled(discovery.visibleMapArea == nil)
    }

    /// Doesn't say "this area": a search started on Discover shows here too.
    private var searchingCapsule: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text("Searching…")
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 16)
        .frame(minHeight: 44)
        .liquidGlass(Capsule())
        .accessibilityElement(children: .combine)
    }

    private func resultsCapsule(_ count: Int) -> some View {
        HStack(spacing: 6) {
            Text(Self.resultsLabel(count)).foregroundStyle(Theme.ink)
            Text("·").foregroundStyle(Theme.inkSoft).accessibilityHidden(true)
            Button { discovery.clearResults() } label: {
                Text("Clear")
                    .fontWeight(.semibold)
                    .foregroundStyle(Theme.tint)
                    .padding(.trailing, 16)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Clear results")
        }
        .font(.subheadline)
        .padding(.leading, 16)
        .liquidGlass(Capsule())
    }

    /// The search button comes back under the message when trying again can't help, or would
    /// search somewhere the map has since left.
    private var searchError: some View {
        VStack(spacing: 8) {
            if let error = discovery.error {
                ErrorBanner(message: error.localizedDescription,
                            retry: discovery.canRetry ? { run { await discovery.retry() } } : nil)
                    .liquidGlass(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
            }
            if !discovery.canRetry || discovery.mapMovedSinceSearch { searchRow }
        }
    }

    private static func resultsLabel(_ count: Int) -> String {
        switch count {
        case 0: "No results"
        case 1: "1 result"
        default: "\(count) results"
        }
    }

    // MARK: Bottom controls

    /// Floats just above the card or the tab bar. The leading side is left to the map's logo
    /// unless a group is open.
    private var floatingRow: some View {
        HStack(spacing: 8) {
            if isGroupOpen { groupCapsule }
            Spacer(minLength: 0)
            if !needsArea { recenterButton }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { if $0 > 8 { floatingHeight = $0 } }
    }

    /// Says where the card in view comes in its group, and closes the whole group.
    @ViewBuilder
    private var groupCapsule: some View {
        if let index = group.firstIndex(where: { $0 == selection }) {
            HStack(spacing: 0) {
                Text("\(index + 1) of \(group.count) here")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                    .padding(.leading, 16)
                    .accessibilityLabel("Restaurant \(index + 1) of \(group.count). Swipe for the others.")
                MapCloseButton(label: "Close previews") { selection = nil }
            }
            .liquidGlass(Capsule())
        }
    }

    private var recenterButton: some View {
        Button(action: recenter) {
            Image(systemName: recenterSymbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
                .liquidGlass(Circle(), interactive: true)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Change area", systemImage: "mappin.and.ellipse") { showAreaPicker = true }
        }
        .accessibilityLabel(recenterLabel)
        .accessibilityHint("Touch and hold to change the area")
    }

    private var recenterSymbol: String {
        if location.manualArea != nil { return "mappin.and.ellipse" }
        return location.access == .denied && location.searchOrigin == nil ? "location.slash" : "location.fill"
    }

    /// Says what a tap does, which without an area is to ask for one.
    private var recenterLabel: String {
        if location.searchOrigin != nil { return "Centre on \(location.originLabel)" }
        switch location.access {
        case .notDetermined: return "Use your location"
        case .denied: return "Location is off. Choose an area"
        case .granted: return "Choose an area"
        }
    }

    // MARK: Cards

    @ViewBuilder
    private func bottomCard(_ slot: BottomSlot) -> some View {
        switch slot {
        case .none: EmptyView()
        case .preview(let placeID):
            if isGroupOpen {
                groupPreview
            } else {
                MapPreviewCard(placeID: placeID) { selection = nil }.padding(.horizontal, 12)
            }
        case .needsArea: needsAreaCard
        case .nothingSaved:
            MapMessageCard(text: model.saved.isEmpty
                ? "Nothing saved yet. Tap the bookmark on a restaurant to see it here."
                : "You've visited everything you saved. Those places are under Visited.") { showAllButton }
        case .noVisits:
            MapMessageCard(text: "No visits yet. Places you log appear here.") { showAllButton }
        case .noResults:
            MapMessageCard(text: "No restaurants found here. Move or zoom the map, then search again.") { EmptyView() }
        }
    }

    private var showAllButton: some View {
        Button("Show all") { withAnimation(Motion.pop) { filter = .all } }.buttonStyle(.secondary)
    }

    private var needsAreaCard: some View {
        MapMessageCard(title: "Where should the map look?", text: needsAreaText) {
            Button("Choose an area") { showAreaPicker = true }.buttonStyle(.primary)
            if !myRecentPlaces.isEmpty {
                Button("Show my places", action: showMyPlaces).buttonStyle(.secondary)
            }
        }
    }

    private var needsAreaText: String {
        switch location.access {
        case .denied: "Set an area, or turn on location in Settings."
        case .granted: "Finding your location. You can also set an area."
        case .notDetermined: "Share your location or set an area."
        }
    }

    /// The restaurants behind a count marker, one card each, swiped sideways. The card in view
    /// is the selection, so its pin is highlighted on the map.
    private var groupPreview: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .bottom, spacing: 8) {
                ForEach(group, id: \.self) { placeID in
                    MapPreviewCard(placeID: placeID)
                        .containerRelativeFrame(.horizontal)
                }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, 12, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $selection)
        .scrollClipDisabled()
        .fixedSize(horizontal: false, vertical: true) // as tall as the cards, not the screen
    }

    // MARK: Actions

    /// Changes whenever the set of saved or visited places does.
    private var pinSourceKey: [UUID] {
        (model.saved.map(\.restaurantID) + Array(model.visitedRestaurantIDs)).sorted { $0.uuidString < $1.uuidString }
    }

    /// Finds a coordinate for each saved or visited place. This uses the short-lived stored
    /// coordinate where there is one, and otherwise a location-only details request.
    private func resolveCoordinates() async {
        for id in pinSourceKey where coordinates[id] == nil {
            guard let ref = model.restaurants[id] else { continue }
            if let coordinate = await model.pinCoordinate(for: ref) { coordinates[id] = coordinate }
        }
    }

    private func setInitialCamera() {
        hasAppeared = true
        guard camera == nil else { return }
        if let origin = location.searchOrigin ?? (model.isDemo ? DemoCatalog.home : nil) {
            camera = MapCameraRequest(center: origin, radiusMeters: model.isDemo && location.searchOrigin == nil ? 5_500 : 2_200)
        } else if location.access == .notDetermined {
            location.requestAccess()
        }
    }

    private func recenter() {
        if let origin = location.searchOrigin {
            camera = MapCameraRequest(center: origin, radiusMeters: 2_200)
        } else if location.access == .notDetermined {
            location.requestAccess()
        } else {
            showAreaPicker = true
        }
    }

    private func searchThisArea() {
        guard let area = discovery.visibleMapArea else { return }
        filter = .all
        selection = nil
        run { await discovery.searchArea(area) }
    }

    /// Runs a search and tells VoiceOver how it went, since the outcome appears away from the button.
    private func run(_ search: @escaping () async -> Void) {
        Task {
            await search()
            if let error = discovery.error {
                UIAccessibility.post(notification: .announcement, argument: error.localizedDescription)
            } else if discovery.resultSource != nil {
                UIAccessibility.post(notification: .announcement,
                                     argument: "\(Self.resultsLabel(discovery.results.count)) on the map")
            }
        }
    }

    /// Frames what a search on Discover already found. Sends no search.
    private func showResults() {
        model.mapShowsResults = false
        path = NavigationPath() // a profile left open here would hide the results
        filter = .all
        selection = nil
        frame(discovery.results.compactMap(\.coordinate))
    }

    /// The person's own places near the one saved or visited last. Places in other cities are left
    /// out, because framing them all would show no streets.
    private var myRecentPlaces: [Coordinate] {
        let saved = model.saved.map { (id: $0.restaurantID, date: $0.savedAt) }
        let visited = model.visits.filter(\.isCompleted).map { (id: $0.restaurantID, date: $0.visitedOn) }
        let known = (saved + visited).filter { coordinates[$0.id] != nil }
        guard let latest = known.max(by: { $0.date < $1.date }), let center = coordinates[latest.id] else { return [] }
        return known.compactMap { coordinates[$0.id] }.filter { $0.distance(to: center) < 50_000 }
    }

    private func showMyPlaces() {
        filter = .all
        frame(myRecentPlaces)
    }

    /// Moves the map to show all of `coordinates`, with room round them for the controls.
    private func frame(_ coordinates: [Coordinate]) {
        let latitudes = coordinates.map(\.latitude), longitudes = coordinates.map(\.longitude)
        guard let south = latitudes.min(), let north = latitudes.max(),
              let west = longitudes.min(), let east = longitudes.max() else { return }
        let center = GeoBounds(southWest: Coordinate(latitude: south, longitude: west),
                               northEast: Coordinate(latitude: north, longitude: east)).center
        let farthest = coordinates.map { $0.distance(to: center) }.max() ?? 0
        camera = MapCameraRequest(center: center, radiusMeters: max(700, farthest * 1.3))
    }

    private func focus(on placeID: String?) {
        guard let placeID else { return }
        filter = .all
        path = NavigationPath() // a page left open here would cover the pin
        Task {
            let place = await model.ensurePlace(placeID, level: .location)
            if let coordinate = place?.coordinate {
                camera = MapCameraRequest(center: coordinate, radiusMeters: 700)
            }
            selection = placeID
            // Keep the focus pin alive through `selection`, then release the request.
            model.mapFocusPlaceID = nil
        }
    }
}
