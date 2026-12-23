import Foundation
import Observation

/// Search state shared by the Discover and Map tabs.
///
/// Cost rules live here so they hold wherever search is triggered from:
/// - Autocomplete waits for a pause in typing and a minimum query length.
/// - One session token covers a run of keystrokes and is closed by the details request made
///   when a suggestion is picked. A new token is created for the next run.
/// - Nearby search only ever runs from `searchArea`, which is called by an explicit button.
///   Moving the map calls `mapMoved`, which records the area and sends nothing.
@MainActor
@Observable
final class DiscoveryModel {
    enum ResultSource: Equatable {
        case text(String)
        case area
    }

    struct MapArea: Equatable {
        var center: Coordinate
        var radiusMeters: Double
        /// What is actually on screen; a square around the circle when no map reported one.
        var bounds: GeoBounds

        init(center: Coordinate, radiusMeters: Double, bounds: GeoBounds? = nil) {
            self.center = center
            self.radiusMeters = radiusMeters
            self.bounds = bounds ?? GeoBounds(center: center, radiusMeters: radiusMeters)
        }
    }

    /// A map search is split into this many tiles across and down, one request each, so the
    /// results spread over the whole screen instead of bunching where the provider ranks best.
    static let mapSearchGrid = 3

    var query = ""
    private(set) var suggestions: [PlaceSuggestion] = []
    private(set) var results: [Place] = []
    private(set) var resultSource: ResultSource?
    /// The area the current results were searched from, as it was named at the time. Nil for a
    /// search made from the map, or one with nowhere to centre on.
    private(set) var resultAreaLabel: String?
    private(set) var resultOrigin: Coordinate?
    /// The text of the last full search. Text equal to this is never autocompleted.
    private(set) var submittedQuery: String?
    /// The text `suggestions` belong to, so "no matches" can be told from "still looking".
    private(set) var suggestedQuery: String?
    /// Earlier searches, newest first. Kept on this device only.
    private(set) var recentSearches: [String]
    private(set) var isSearching = false
    /// The area the running search covers, by name. It can differ from the one chosen since.
    private(set) var searchingAreaLabel: String?
    private(set) var isSuggesting = false
    private(set) var error: PlacesError?
    /// The area currently on screen in the Map tab. Never searched until the user asks.
    private(set) var visibleMapArea: MapArea?
    /// True once the map has moved away from the area the current results cover.
    private(set) var mapMovedSinceSearch = false

    @ObservationIgnored var onResults: ([Place]) -> Void = { _ in }
    @ObservationIgnored private let provider: PlacesProvider
    @ObservationIgnored private let minCharacters: Int
    @ObservationIgnored private let debounce: Duration
    @ObservationIgnored private var session: PlacesSession?
    @ObservationIgnored private var suggestTask: Task<Void, Never>?
    /// Counts searches, so an answer that arrives after a newer search began is dropped.
    @ObservationIgnored private var searchID = 0
    /// Whether `error` came from suggestions, which typing on or clearing the field settles.
    @ObservationIgnored private var errorIsFromSuggestions = false
    @ObservationIgnored private var lastAction: (() async -> Void)?
    /// Where the map was when results were last loaded (or when it first appeared).
    @ObservationIgnored private var anchorArea: MapArea?

    @ObservationIgnored private let defaults: UserDefaults
    private static let recentKey = "recent-searches"

    var minimumQueryLength: Int { minCharacters }
    var canRetry: Bool { error?.isRetryable == true && lastAction != nil }

    init(provider: PlacesProvider, config: AppConfig, defaults: UserDefaults = .standard) {
        self.provider = provider
        self.defaults = defaults
        recentSearches = defaults.stringArray(forKey: Self.recentKey) ?? []
        minCharacters = config.autocompleteMinCharacters
        debounce = config.autocompleteDebounce
    }

    func reset() {
        suggestTask?.cancel()
        abandonSearch()
        query = ""
        suggestions = []
        suggestedQuery = nil
        submittedQuery = nil
        results = []
        resultSource = nil
        resultAreaLabel = nil
        resultOrigin = nil
        error = nil
        session = nil
        clearRecentSearches()
    }

    // MARK: Recent searches

    func removeRecentSearch(_ text: String) {
        recentSearches.removeAll { $0 == text }
        defaults.set(recentSearches, forKey: Self.recentKey)
    }

    func clearRecentSearches() {
        recentSearches = []
        defaults.removeObject(forKey: Self.recentKey)
    }

    private func rememberSearch(_ text: String) {
        recentSearches = Array(([text] + recentSearches.filter { $0.caseInsensitiveCompare(text) != .orderedSame }).prefix(5))
        defaults.set(recentSearches, forKey: Self.recentKey)
    }

    // MARK: Autocomplete

    /// Call on every change to the search text. Sends at most one request per typing pause.
    func queryChanged(near origin: Coordinate?) {
        suggestTask?.cancel()
        let text = query.trimmed
        // A search that was just submitted, or filled in by tapping a recent one or a cuisine,
        // isn't typing, so it must not cost an autocomplete request as well.
        if text == submittedQuery {
            suggestions = []
            isSuggesting = false
            return
        }
        if errorIsFromSuggestions {
            error = nil
            lastAction = nil
            errorIsFromSuggestions = false
        }
        guard text.count >= minCharacters else {
            suggestions = []
            suggestedQuery = nil
            isSuggesting = false
            // Clearing the field abandons the session; the next one gets a fresh token.
            if text.isEmpty {
                session = nil
                submittedQuery = nil
            }
            return
        }
        suggestTask = Task { [debounce] in
            try? await Task.sleep(for: debounce)
            guard !Task.isCancelled else { return }
            await self.loadSuggestions(for: text, near: origin)
        }
    }

    private func loadSuggestions(for text: String, near origin: Coordinate?) async {
        let session = session ?? PlacesSession()
        self.session = session
        isSuggesting = true
        defer { isSuggesting = false }
        do {
            let loaded = try await provider.autocomplete(query: text, near: origin, session: session)
            guard !Task.isCancelled, query.trimmed == text else { return }
            suggestions = loaded
            suggestedQuery = text
            error = nil
        } catch {
            guard !Task.isCancelled, query.trimmed == text else { return }
            suggestions = []
            suggestedQuery = nil
            errorIsFromSuggestions = true
            self.error = (error as? PlacesError) ?? .other(error.localizedDescription)
            lastAction = { [weak self] in await self?.loadSuggestions(for: text, near: origin) }
        }
    }

    /// Hands over the open session so the details request can close it, and forgets it here
    /// so it is never reused.
    func takeSessionForSelection() -> PlacesSession? {
        suggestTask?.cancel()
        defer { session = nil }
        suggestions = []
        return session
    }

    // MARK: Searches

    /// Runs a search for `text` from a tap on a recent search or a cuisine. One request.
    func search(for text: String, near origin: Coordinate?, areaLabel: String? = nil) async {
        submittedQuery = text.trimmed // before the field changes, so it isn't taken for typing
        query = text.trimmed
        await searchText(near: origin, areaLabel: areaLabel)
    }

    func searchText(near origin: Coordinate?, areaLabel: String? = nil) async {
        let text = query.trimmed
        guard !text.isEmpty else { return }
        suggestTask?.cancel()
        submittedQuery = text
        rememberSearch(text)
        suggestions = []
        session = nil // A full search is its own request, not part of the autocomplete session.
        await run(source: .text(text), origin: origin, areaLabel: origin == nil ? nil : areaLabel) { [provider] in try await provider.searchText(text, near: origin) }
    }

    /// Searches around a point, for screens without a map. One request.
    func searchArea(center: Coordinate, radiusMeters: Double, areaLabel: String? = nil) async {
        await searchArea(MapArea(center: center, radiusMeters: radiusMeters), grid: 1, areaLabel: areaLabel)
    }

    /// The only entry point for area discovery. Bound to the "Search this area" buttons.
    /// Searches each of `grid` × `grid` tiles of the area at once. Tiles that fail are left
    /// out; the search only fails if every tile does.
    func searchArea(_ area: MapArea, grid: Int = mapSearchGrid, areaLabel: String? = nil) async {
        // An area search has no words, so none are left in Discover's field above its results.
        suggestTask?.cancel()
        submittedQuery = nil
        query = ""
        visibleMapArea = visibleMapArea ?? area
        anchorArea = area
        mapMovedSinceSearch = false // before the requests, so a move while they run still counts
        let tiles = area.bounds.tiles(grid)
        await run(source: .area, origin: area.center, areaLabel: areaLabel) { [provider] in
            let outcomes = await withTaskGroup(of: (Int, Result<[Place], Error>).self) { group in
                for (index, tile) in tiles.enumerated() {
                    group.addTask { @MainActor in
                        do { return (index, .success(try await provider.searchArea(tile))) } catch { return (index, .failure(error)) }
                    }
                }
                var outcomes: [(Int, Result<[Place], Error>)] = []
                for await outcome in group { outcomes.append(outcome) }
                return outcomes.sorted { $0.0 < $1.0 }.map(\.1)
            }
            var places: [Place] = []
            var seen = Set<String>()
            for case .success(let found) in outcomes {
                places += found.filter { seen.insert($0.placeID).inserted }
            }
            if places.isEmpty, case .failure(let error)? = outcomes.first(where: { if case .failure = $0 { true } else { false } }) {
                throw error
            }
            return places
        }
    }

    /// Records where the map is looking. Deliberately performs no request.
    func mapMoved(center: Coordinate, radiusMeters: Double, bounds: GeoBounds? = nil) {
        let area = MapArea(center: center, radiusMeters: radiusMeters, bounds: bounds)
        visibleMapArea = area
        guard let anchor = anchorArea else {
            anchorArea = area
            return
        }
        let panned = anchor.center.distance(to: center) > max(150, anchor.radiusMeters * 0.3)
        let zoomed = radiusMeters > anchor.radiusMeters * 1.6 || radiusMeters < anchor.radiusMeters / 1.6
        mapMovedSinceSearch = panned || zoomed
    }

    /// Ignores whatever a running search still brings back.
    private func abandonSearch() {
        searchID += 1
        isSearching = false
    }

    func clearResults() {
        abandonSearch()
        query = ""
        submittedQuery = nil
        results = []
        resultSource = nil
        resultAreaLabel = nil
        resultOrigin = nil
        error = nil
    }

    func retry() async {
        await lastAction?()
    }

    private func run(source: ResultSource, origin: Coordinate?, areaLabel: String?, _ search: @escaping () async throws -> [Place]) async {
        searchID += 1
        let id = searchID
        isSearching = true
        searchingAreaLabel = areaLabel
        error = nil
        errorIsFromSuggestions = false
        defer { if id == searchID { isSearching = false } }
        do {
            let loaded = try await search()
            guard id == searchID else { return }
            results = loaded
            resultSource = source
            resultOrigin = origin
            resultAreaLabel = areaLabel
            onResults(loaded)
        } catch {
            guard id == searchID else { return }
            self.error = (error as? PlacesError) ?? .other(error.localizedDescription)
            lastAction = { [weak self] in await self?.run(source: source, origin: origin, areaLabel: areaLabel, search) }
        }
    }
}
