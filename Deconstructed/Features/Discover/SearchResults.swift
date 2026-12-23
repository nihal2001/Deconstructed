import SwiftUI
import UIKit

/// How the loaded results are narrowed and ordered. Applied in memory, so it never costs a
/// request.
struct ResultFilters: Equatable {
    enum Sort: Hashable {
        case bestMatch, nearest, name

        var title: String {
            switch self {
            case .bestMatch: "Best match"
            case .nearest: "Nearest"
            case .name: "Name A–Z"
            }
        }
    }

    var sort = Sort.bestMatch
    var cuisine: String?
    /// True for visited only, false for not visited only. One value, so they can't both be on.
    var isVisited: Bool?
    var wantToTryOnly = false

    var isNarrowing: Bool { cuisine != nil || isVisited != nil || wantToTryOnly }

    /// Shows everything again, in the same order.
    mutating func showAll() {
        self = ResultFilters(sort: sort)
    }
}

/// What the last search found, under a heading that says where it looked, even after the area
/// has changed or when the search was made from the map.
struct SearchResults: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @Binding var filters: ResultFilters
    var onSearchAgain: () -> Void
    var onChangeArea: () -> Void
    var onClear: () -> Void

    private var discovery: DiscoveryModel { model.discovery }
    private var results: [Place] { discovery.results }

    private var visitedIDs: Set<String> {
        Set(model.visitedRestaurantIDs.compactMap { model.restaurants[$0]?.providerPlaceID })
    }

    private var savedIDs: Set<String> {
        Set(model.saved.compactMap { model.restaurants[$0.restaurantID]?.providerPlaceID })
    }

    var body: some View {
        let shown = shownPlaces
        VStack(alignment: .leading, spacing: 12) {
            if let message = areaChangeMessage {
                areaChanged(message)
            }
            heading(shownCount: shown.count)
            if results.count >= 3 {
                chipRow
            }
            if results.isEmpty {
                nothingFound
            } else if shown.isEmpty {
                EmptyState(symbol: "line.3.horizontal.decrease.circle",
                           title: "No matches in \(results.count == 1 ? "this place" : "these \(results.count) places")",
                           message: "None of them fit every filter you've chosen.",
                           actionTitle: "Clear filters") { filters.showAll() }
            } else {
                list(shown)
            }
        }
    }

    // MARK: Heading

    private func heading(shownCount: Int) -> some View {
        // The area line above already says "Near Mission", so the count alone is the heading.
        let isNamedAbove = discovery.resultSource == .area && discovery.resultAreaLabel != nil
            && discovery.resultAreaLabel == model.location.searchAreaLabel
        return HStack(spacing: 8) {
            if isNamedAbove, let count = countLabel(shownCount) {
                SectionTitle(count)
            } else {
                SectionTitle(title, detail: countLabel(shownCount))
            }
            iconButton("map", label: "Show on map", action: model.showResultsOnMap)
                .disabled(!results.contains { $0.coordinate != nil })
            iconButton("xmark", label: "Clear results", action: onClear)
                .padding(.trailing, -10) // the glyph lines up with the edge, its target still whole
        }
    }

    private var title: String {
        let area = discovery.resultAreaLabel.map(AreaName.inSentence)
        switch discovery.resultSource {
        case .text(let query):
            guard let area else { return "Results for “\(query)”" }
            return "\(query.prefix(1).uppercased())\(query.dropFirst()) near \(area)"
        case .area:
            return area.map { "Near \($0)" } ?? "In the map area"
        case nil:
            return ""
        }
    }

    private func countLabel(_ shownCount: Int) -> String? {
        guard !results.isEmpty else { return nil }
        let places = results.count == 1 ? "1 place" : "\(results.count) places"
        return filters.isNarrowing ? "\(shownCount) of \(places)" : places
    }

    private func iconButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            IconDisc(symbol: symbol)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    /// A bare 44pt glyph in ink: icon buttons lie on the ground like everything else.
    private struct IconDisc: View {
        @Environment(\.isEnabled) private var isEnabled
        var symbol: String

        var body: some View {
            Image(systemName: symbol)
                .font(.title3.weight(.medium))
                .foregroundStyle(isEnabled ? Theme.ink : Theme.inkSoft.opacity(0.5))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
    }

    // MARK: Area changed

    /// Set when the chosen area is no longer the one these results came from.
    private var areaChangeMessage: String? {
        guard let origin = model.location.searchOrigin, let label = model.location.searchAreaLabel else { return nil }
        let area = AreaName.inSentence(label)
        guard let searchedFrom = discovery.resultOrigin else {
            return "These results weren't searched near an area. Yours is now \(area)."
        }
        // A search from the map covers what was on screen, whatever area is chosen here.
        guard let searchedLabel = discovery.resultAreaLabel else { return nil }
        if searchedLabel != label {
            return "Area changed to \(area). These results are for \(AreaName.inSentence(searchedLabel))."
        }
        // Small shifts in the device's position aren't a new area.
        guard model.location.manualArea == nil, searchedFrom.distance(to: origin) > 500 else { return nil }
        return "You've moved since this search. These results are for where you were."
    }

    private func areaChanged(_ message: String) -> some View {
        let isArea = discovery.resultSource == .area
        return VStack(alignment: .leading, spacing: 12) {
            Text(message).font(.subheadline).foregroundStyle(Theme.ink)
            Button(action: onSearchAgain) {
                Label(isArea ? "Search this area" : "Search again", systemImage: isArea ? "scope" : "magnifyingglass")
            }
            .buttonStyle(.primary)
        }
        .padding(Theme.spacing)
        .frame(maxWidth: .infinity, alignment: .leading)
        .paperSheet()
    }

    // MARK: Filters

    @ViewBuilder
    private var chipRow: some View {
        if typeSize.isAccessibilitySize {
            FlowLayout(spacing: 8, lineSpacing: 2) { chips }.environment(\.chipPaper, Theme.pale)
        } else {
            ChipRow { chips }.environment(\.chipPaper, Theme.pale)
        }
    }

    @ViewBuilder
    private var chips: some View {
        let counts = Dictionary(results.compactMap(\.cuisine).map { ($0, 1) }, uniquingKeysWith: +)
        let visited = visitedIDs
        let saved = savedIDs
        let visitedCount = results.filter { visited.contains($0.placeID) }.count
        let savedCount = results.filter { saved.contains($0.placeID) }.count

        SortMenu(options: discovery.resultOrigin == nil ? [.bestMatch, .name] : [.bestMatch, .nearest, .name],
                 selection: $filters.sort) { $0.title }
        if counts.count > 1 {
            FilterMenu(title: "Cuisine", options: counts.keys.sorted(), counts: counts, selection: $filters.cuisine)
        }
        if isUseful(visitedCount) || filters.isVisited != nil {
            toggle("Not visited", isOn: filters.isVisited == false) {
                filters.isVisited = filters.isVisited == false ? nil : false
            }
            toggle("Visited", isOn: filters.isVisited == true) {
                filters.isVisited = filters.isVisited == true ? nil : true
            }
        }
        if isUseful(savedCount) || filters.wantToTryOnly {
            toggle("Want to try", isOn: filters.wantToTryOnly) { filters.wantToTryOnly.toggle() }
        }
    }

    /// A chip that would keep every result, or none, has nothing to offer.
    private func isUseful(_ matches: Int) -> Bool { matches > 0 && matches < results.count }

    private func toggle(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(Motion.pop, action)
        } label: {
            ChipLabel(text: title, isOn: isOn)
        }
        .buttonStyle(.squish)
        .sensoryFeedback(.selection, trigger: isOn)
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }

    private var shownPlaces: [Place] {
        let visited = visitedIDs
        let saved = savedIDs
        let matches = results.filter { place in
            if let cuisine = filters.cuisine, place.cuisine != cuisine { return false }
            if let isVisited = filters.isVisited, visited.contains(place.placeID) != isVisited { return false }
            return !filters.wantToTryOnly || saved.contains(place.placeID)
        }
        switch filters.sort {
        case .bestMatch:
            return matches
        case .nearest:
            guard let origin = discovery.resultOrigin else { return matches }
            func distance(_ place: Place) -> Double { place.coordinate?.distance(to: origin) ?? .infinity }
            return matches.sorted { distance($0) < distance($1) }
        case .name:
            return matches.sorted { ($0.name ?? "").localizedStandardCompare($1.name ?? "") == .orderedAscending }
        }
    }

    // MARK: Places

    private func list(_ places: [Place]) -> some View {
        let names = Dictionary(results.compactMap(\.name).map { ($0, 1) }, uniquingKeysWith: +)
        let originName = discovery.resultAreaLabel.map(AreaName.inSentence) ?? "the middle of the map"
        return LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(places) { place in
                PlaceRow(place: place, origin: discovery.resultOrigin, originName: originName,
                         // Branches of a chain share a name, so only the address tells them apart.
                         showsAddress: names[place.name ?? "", default: 0] > 1)
                RowDivider(inset: 0)
            }
            ProviderAttribution(isDemo: places.first?.isDemo ?? model.isDemo)
                .padding(.vertical, 12)
        }
        .padding(.horizontal, 14)
        .paperSheet()
    }

    private var nothingFound: some View {
        EmptyState(symbol: "fork.knife", title: "Nothing found",
                   message: model.isDemo
                       ? "The demo only knows about its own invented restaurants. Try “tacos”, “Mission” or “ramen”."
                       : "Try a different name, or widen the area.",
                   actionTitle: "Change area", action: onChangeArea)
    }
}

/// A search result: what it is, where, how far, and whether you've been. Shows what the search
/// already returned, so opening it costs nothing more. A place you've scored shows its tally and
/// total; any other says "Not scored". Every row ends with the bookmark.
struct PlaceRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    var place: Place
    /// Where distances are measured from, in a straight line.
    var origin: Coordinate?
    /// What VoiceOver calls `origin`.
    var originName: String
    var showsAddress = false

    var body: some View {
        let rating = PlaceScore.latest(in: model, placeID: place.placeID)
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
        // The link and the bookmark sit side by side, so each is its own target. Every place
        // keeps its bookmark, scored or not, so any of them can go on Want to try from here.
        layout {
            NavigationLink(value: Route.restaurant(placeID: place.placeID)) {
                details(rating, isLarge: isLarge)
            }
            .buttonStyle(.plain)
            SaveButton(place: place)
                .padding(.trailing, isLarge ? 0 : -6)
        }
        .padding(.vertical, 14)
        .accessibilityElement(children: .contain)
    }

    private func details(_ rating: RatingRevision?, isLarge: Bool) -> some View {
        let photo = isLarge ? nil : PlaceScore.photo(in: model, placeID: place.placeID)
        // Beside a photo the badge goes under the name, which needs the whole line.
        let title = photo == nil ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
        return HStack(alignment: .center, spacing: 12) {
            if let photo {
                VisitPhotoTile(photo: photo, size: 56)
            }
            VStack(alignment: .leading, spacing: 4) {
                title {
                    PlaceName(place.name ?? "Restaurant", sizes: [20, 17], relativeTo: .title3)
                    if place.isDemo { DemoBadge() }
                }
                let facts = facts(width: .abbreviated)
                if !facts.isEmpty {
                    Text(facts.joined(separator: " · "))
                        .font(.subheadline)
                        .foregroundStyle(Theme.inkSoft)
                        .lineLimit(isLarge ? nil : 2) // the distance comes last, and must show
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(self.facts(width: .wide, from: originName).joined(separator: ", "))
                }
                if showsAddress, let address = place.address {
                    Text(address).font(.footnote).foregroundStyle(Theme.inkSoft).lineLimit(1)
                }
                if let rating {
                    if isLarge { PlaceTotal(revision: rating, alignment: .leading) }
                    PlaceTally(revision: rating).padding(.top, 4)
                } else {
                    Text("Not scored")
                        .font(.subheadline)
                        .foregroundStyle(Theme.inkSoft)
                        .padding(.top, 6)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let rating, !isLarge {
                PlaceTotal(revision: rating)
            }
        }
        .contentShape(Rectangle())
    }

    private func facts(width: Measurement<UnitLength>.FormatStyle.UnitWidth, from name: String? = nil) -> [String] {
        var facts = [place.cuisine, place.area].compactMap { $0 }
        if let origin, let distance = place.coordinate?.distanceLabel(from: origin, width: width) {
            facts.append(name.map { "\(distance) from \($0)" } ?? distance)
        }
        return facts
    }
}

// MARK: - Your score for a place, shared with the map's preview card

/// Your own latest score and photo for a place, from what the app already holds.
@MainActor
enum PlaceScore {
    /// The active rating of the newest completed visit. Nil if you haven't been.
    static func latest(in model: AppModel, placeID: String) -> RatingRevision? {
        model.visits(forPlaceID: placeID).first(where: \.isCompleted)?.activeRevision
    }

    /// The first photo from your newest visit that has any. Listings carry no photos, so a place
    /// you haven't photographed shows none.
    static func photo(in model: AppModel, placeID: String) -> VisitPhoto? {
        model.visits(forPlaceID: placeID).first { !$0.photos.isEmpty }?.photos.first
    }
}

/// A whole score as its tally strip. Speaks the total, the system and each criterion.
struct PlaceTally: View {
    @Environment(AppModel.self) private var model
    var revision: RatingRevision

    var body: some View {
        Group {
            if let version = model.versions[revision.versionID] {
                ScoreBar(version: version, scores: revision.scores)
            } else {
                // The criteria aren't loaded: the total beside it still says how it went.
                Text("Visited").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var spoken: String {
        let total = "Your score \(revision.total.map(String.init) ?? "none") out of \(RankingRules.totalPoints), \(model.systemName(revision.systemID))"
        guard let version = model.versions[revision.versionID] else { return total }
        return total + ". " + ScoreText.spoken(version: version, scores: revision.scores)
    }
}

/// The total, big in Bricolage with a small "/10", and the system's name under it. Silent to
/// VoiceOver: the tally beside it says the same.
struct PlaceTotal: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    var revision: RatingRevision
    var alignment: HorizontalAlignment = .trailing
    var size: CGFloat = 38

    var body: some View {
        VStack(alignment: alignment, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(revision.total.map(String.init) ?? "–")
                    .font(.display(size: size, weight: .heavy, relativeTo: .title))
                    .foregroundStyle(Theme.ink)
                Text("/\(RankingRules.totalPoints)")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.inkSoft)
            }
            // A long system name wraps here, so it can't take the restaurant name's room. At
            // accessibility sizes the total has a line of its own.
            CappedWidth(width: typeSize.isAccessibilitySize ? 280 : 92) {
                Text(model.systemName(revision.systemID))
                    .font(.caption)
                    .foregroundStyle(Theme.inkSoft)
                    .multilineTextAlignment(alignment == .leading ? .leading : .trailing)
                    .lineLimit(3)
            }
        }
        .fixedSize()
        .accessibilityHidden(true)
    }
}

/// One of your own visit photos, as a square with soft corners. Loaded through the shared
/// PhotoStore; a photo that can't be loaded leaves no box behind.
struct VisitPhotoTile: View {
    var photo: VisitPhoto
    var size: CGFloat

    var body: some View {
        StoredPhoto(photo: photo, points: size, cornerRadius: 14)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
