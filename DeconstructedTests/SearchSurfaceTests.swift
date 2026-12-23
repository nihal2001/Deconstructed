import XCTest
@testable import Deconstructed

/// The rules behind Discover's recent searches, cuisine chips and result headings. Each tap on
/// one of those is a billed request in live mode, so the counts matter.
@MainActor
final class SearchSurfaceTests: XCTestCase {
    private let center = Coordinate(latitude: 37.7763, longitude: -122.4242)
    private let provider = RecordingPlacesProvider()
    private var defaults: UserDefaults!
    private let suite = "SearchSurfaceTests"

    override func setUp() async throws {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    private func makeDiscovery() -> DiscoveryModel {
        var config = AppConfig()
        config.autocompleteMinCharacters = 3
        config.autocompleteDebounce = .milliseconds(20)
        return DiscoveryModel(provider: provider, config: config, defaults: defaults)
    }

    private func settle() async { try? await Task.sleep(for: .milliseconds(120)) }

    func testTappingARecentSearchOrCuisineSendsOneRequest() async {
        let discovery = makeDiscovery()
        await discovery.search(for: "ramen", near: center, areaLabel: "Hayes Valley")
        // The field's change handler runs after the text is filled in, as it does on screen.
        discovery.queryChanged(near: center)
        await settle()

        XCTAssertEqual(provider.textSearches, ["ramen"])
        XCTAssertEqual(provider.autocompleteQueries, [], "filling in the field isn't typing")
        XCTAssertEqual(discovery.query, "ramen")
        XCTAssertFalse(discovery.results.isEmpty)
    }

    func testTypingAfterASearchSuggestsAgain() async {
        let discovery = makeDiscovery()
        await discovery.search(for: "ramen", near: center)
        discovery.query = "tacos"
        discovery.queryChanged(near: center)
        await settle()
        XCTAssertEqual(provider.autocompleteQueries, ["tacos"])
        XCTAssertEqual(discovery.suggestedQuery, "tacos")
    }

    func testSubmittingWhileSuggestionsAreDueCancelsThem() async {
        let discovery = makeDiscovery()
        discovery.query = "tacos"
        discovery.queryChanged(near: center)
        await discovery.searchText(near: center)
        await settle()
        XCTAssertEqual(provider.autocompleteQueries, [])
        XCTAssertTrue(discovery.suggestions.isEmpty)
        XCTAssertEqual(provider.textSearches, ["tacos"])
    }

    func testResultsRememberWhereTheyWereSearchedFrom() async {
        let discovery = makeDiscovery()
        await discovery.searchArea(center: center, radiusMeters: 1_500, areaLabel: "Hayes Valley")
        XCTAssertEqual(discovery.resultAreaLabel, "Hayes Valley")
        XCTAssertEqual(discovery.resultOrigin, center)

        // A failed search keeps the old results, so it must keep their label too.
        provider.failure = .network
        await discovery.searchArea(center: Coordinate(latitude: 37.80, longitude: -122.41), radiusMeters: 1_500, areaLabel: "North Beach")
        XCTAssertEqual(discovery.resultAreaLabel, "Hayes Valley")
        provider.failure = nil
        await discovery.retry()
        XCTAssertEqual(discovery.resultAreaLabel, "North Beach")

        // A search from the map covers whatever was on screen, which has no name.
        await discovery.searchArea(DiscoveryModel.MapArea(center: center, radiusMeters: 1_500))
        XCTAssertNil(discovery.resultAreaLabel)
    }

    func testClearingEmptiesTheFieldAndTheResults() async {
        let discovery = makeDiscovery()
        await discovery.search(for: "ramen", near: center, areaLabel: "Hayes Valley")
        discovery.clearResults()
        discovery.queryChanged(near: center)
        await settle()
        XCTAssertEqual(discovery.query, "")
        XCTAssertTrue(discovery.results.isEmpty)
        XCTAssertNil(discovery.resultSource)
        XCTAssertEqual(provider.totalRequests, 1, "clearing sends nothing")
    }

    func testRecentSearchesAreShortUniqueAndForgottenOnSignOut() async {
        let discovery = makeDiscovery()
        for text in ["ramen", "tacos", "Ramen", "sushi", "pizza", "bakery", "indian"] {
            await discovery.search(for: text, near: center)
        }
        XCTAssertEqual(discovery.recentSearches, ["indian", "bakery", "pizza", "sushi", "Ramen"])
        XCTAssertEqual(makeDiscovery().recentSearches, discovery.recentSearches, "kept between launches")

        discovery.removeRecentSearch("pizza")
        XCTAssertFalse(discovery.recentSearches.contains("pizza"))
        discovery.reset()
        XCTAssertTrue(makeDiscovery().recentSearches.isEmpty)
    }

    func testASlowOldSearchNeverReplacesANewerOne() async {
        let slow = SlowPlacesProvider()
        var config = AppConfig()
        config.autocompleteMinCharacters = 3
        let discovery = DiscoveryModel(provider: slow, config: config, defaults: defaults)
        async let first: Void = discovery.search(for: "slow", near: center)
        try? await Task.sleep(for: .milliseconds(20))
        await discovery.search(for: "fast", near: center)
        XCTAssertFalse(discovery.isSearching)
        await first
        XCTAssertEqual(discovery.results.map(\.placeID), ["fast"])
        XCTAssertEqual(discovery.resultSource, .text("fast"))
    }

    func testAnAreaSearchLeavesNoWordsInTheField() async {
        let discovery = makeDiscovery()
        await discovery.search(for: "ramen", near: center)
        await discovery.searchArea(DiscoveryModel.MapArea(center: center, radiusMeters: 1_500))
        XCTAssertEqual(discovery.query, "")
    }

    func testClearingTheFieldSettlesAFailedSuggestion() async {
        let discovery = makeDiscovery()
        provider.failure = .network
        discovery.query = "tacos"
        discovery.queryChanged(near: center)
        await settle()
        XCTAssertEqual(discovery.error, .network)
        discovery.query = ""
        discovery.queryChanged(near: center)
        XCTAssertNil(discovery.error)
        XCTAssertFalse(discovery.canRetry)
    }
}

/// Answers "slow" late and everything else at once, with one place named after the query.
@MainActor
private final class SlowPlacesProvider: PlacesProvider {
    let providerKey = "slow"
    let isDemo = true

    func autocomplete(query: String, near: Coordinate?, session: PlacesSession) async throws -> [PlaceSuggestion] { [] }
    func searchArea(_ bounds: GeoBounds) async throws -> [Place] { [] }
    func details(placeID: String, level: PlaceDetailLevel, session: PlacesSession?) async throws -> Place { throw PlacesError.notFound }
    func searchText(_ query: String, near: Coordinate?) async throws -> [Place] {
        if query == "slow" { try await Task.sleep(for: .milliseconds(150)) }
        return [Place(placeID: query, level: .core, name: query, isDemo: true)]
    }
}
