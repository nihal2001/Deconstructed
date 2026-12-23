import SwiftUI
import UIKit

/// One search surface. What sits under the field follows what the person is doing: choosing
/// where to look, opening the field, typing, waiting, or comparing results.
struct DiscoverView: View {
    @Environment(AppModel.self) private var model
    @State private var path = NavigationPath()
    @State private var isSearchPresented = false
    @State private var showAreaPicker = false
    @State private var openingSuggestionID: String?
    /// Opening a suggestion closes the autocomplete session and empties the model's list, so
    /// the rows on screen are kept here until the text changes.
    @State private var openedSuggestions: [PlaceSuggestion] = []
    /// Kept here rather than in the list, so opening and closing the field leaves them alone.
    @State private var filters = ResultFilters()

    private enum Content {
        case searching, typing, starting, results, landing
    }

    private var discovery: DiscoveryModel { model.discovery }
    private var origin: Coordinate? { model.location.searchOrigin }

    /// The only place that decides what is on screen, in order of precedence.
    private var content: Content {
        if discovery.isSearching { return .searching }
        let typed = discovery.query.trimmed
        // Text that was just searched for isn't typing: its results belong under it.
        if !typed.isEmpty, typed != discovery.submittedQuery { return .typing }
        if typed.isEmpty, isSearchPresented { return .starting }
        return discovery.resultSource == nil ? .landing : .results
    }

    var body: some View {
        @Bindable var discovery = model.discovery
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    sections
                }
                .padding(.horizontal, Theme.margin)
                .padding(.vertical, Theme.spacing)
                .background(alignment: .top) {
                    // Up beside the title, above the search field. Opening the field takes the
                    // title away and moves the content up, so the sticker goes too.
                    if content == .landing, !isSearchPresented {
                        TitleStickers(set: .discover, size: 66, trailing: 28, top: -112)
                    }
                }
                .stickersBelow(.discover)
            }
            .screenBackground()
            .navigationTitle("Discover")
            // The title shares the bar's own line, so the search field starts higher up.
            .toolbarTitleDisplayMode(.inlineLarge)
            .searchable(text: $discovery.query, isPresented: $isSearchPresented,
                        placement: .navigationBarDrawer(displayMode: .always), prompt: "Restaurant or cuisine")
            .onSubmit(of: .search, searchTypedText)
            .onChange(of: discovery.query) {
                openedSuggestions = []
                discovery.queryChanged(near: origin)
            }
            .onChange(of: discovery.results) { filters = ResultFilters() }
            .onChange(of: discovery.resultOrigin) { filters = ResultFilters() }
            .appRoutes()
            .onChange(of: model.tabToReset, initial: true) { _, tab in
                guard tab == .discover else { return }
                path = NavigationPath()
                model.tabToReset = nil
            }
            .sheet(isPresented: $showAreaPicker) { AreaPickerSheet() }
        }
    }

    // MARK: Sections

    @ViewBuilder
    private var sections: some View {
        let content = content
        if content != .landing {
            AreaLine { showAreaPicker = true }
        }
        if content == .typing {
            TypedSearchCard(suggestions: shownSuggestions, openingID: openingSuggestionID,
                            onSearch: searchTypedText, onOpen: open)
        }
        if let error = discovery.error {
            ErrorBanner(message: error.localizedDescription,
                        retry: discovery.canRetry ? { Task { await discovery.retry() } } : nil)
        }
        switch content {
        case .searching:
            ProgressView(searchingLabel)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
        case .typing:
            EmptyView()
        case .starting:
            RecentSearchList(onSelect: runSearch)
            CuisineChips(title: "Cuisines", onSelect: runSearch)
        case .results:
            SearchResults(filters: $filters, onSearchAgain: searchAgain,
                          onChangeArea: { showAreaPicker = true }, onClear: clearResults)
        case .landing:
            DiscoverLanding(onChooseArea: { showAreaPicker = true }, onSearchArea: searchArea, onSearch: runSearch,
                            onMoreCuisines: { isSearchPresented = true },
                            onSeeAllSaved: { path.append(Route.saved) })
        }
    }

    private var shownSuggestions: [PlaceSuggestion] {
        discovery.suggestions.isEmpty ? openedSuggestions : discovery.suggestions
    }

    private var searchingLabel: String {
        discovery.searchingAreaLabel.map { "Searching near \(AreaName.inSentence($0))…" } ?? "Searching…"
    }

    // MARK: Actions

    /// Nearby search. Only ever called by a button that says so.
    private func searchArea() {
        guard let origin else {
            showAreaPicker = true
            return
        }
        isSearchPresented = false
        let label = model.location.searchAreaLabel
        Task { await discovery.searchArea(center: origin, radiusMeters: 1_500, areaLabel: label) }
    }

    private func searchTypedText() {
        dismissKeyboard()
        let origin = origin, label = model.location.searchAreaLabel
        Task { await discovery.searchText(near: origin, areaLabel: label) }
    }

    /// Runs a recent search or a cuisine. One request per tap.
    private func runSearch(_ text: String) {
        guard let origin else {
            showAreaPicker = true
            return
        }
        dismissKeyboard()
        let label = model.location.searchAreaLabel
        Task { await discovery.search(for: text, near: origin, areaLabel: label) }
    }

    /// Repeats the search behind the current results in the area chosen since.
    private func searchAgain() {
        if case .text(let text) = discovery.resultSource {
            runSearch(text)
        } else {
            searchArea()
        }
    }

    private func clearResults() {
        isSearchPresented = false
        discovery.clearResults()
    }

    private func open(_ suggestion: PlaceSuggestion) {
        guard openingSuggestionID == nil else { return }
        openingSuggestionID = suggestion.id
        openedSuggestions = shownSuggestions
        // Picking a suggestion ends the autocomplete session: the details request carries its token.
        let session = discovery.takeSessionForSelection()
        Task {
            await model.ensurePlace(suggestion.placeID, level: .core, session: session)
            openingSuggestionID = nil
            path.append(Route.restaurant(placeID: suggestion.placeID))
        }
    }

    /// Puts the keyboard away but keeps the text. Closing the search field would empty it.
    private func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}
