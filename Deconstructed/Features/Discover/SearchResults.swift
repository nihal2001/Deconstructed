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
        // A notice, sunk into the ground like the error banner.
        .background(Theme.fill, in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
    }

    // MARK: Filters

    @ViewBuilder
    private var chipRow: some View {
        if typeSize.isAccessibilitySize {
            FlowLayout(spacing: 8, lineSpacing: 2) { chips }
        } else {
            ChipRow { chips }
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
        // Plain rows on the ground, each under a thin rule.
        return LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(places) { place in
                RowDivider(inset: 0)
                PlaceRow(place: place, origin: discovery.resultOrigin, originName: originName,
                         // Branches of a chain share a name, so only the address tells them apart.
                         showsAddress: names[place.name ?? "", default: 0] > 1)
            }
            RowDivider(inset: 0)
            ProviderAttribution(isDemo: places.first?.isDemo ?? model.isDemo)
                .padding(.top, 12)
        }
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
/// total; any other says "Not scored" beside the bookmark.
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
        // The link and the bookmark sit side by side, so each is its own target. A scored place
        // keeps its bookmark only while it is saved, so it can still be taken off the list.
        layout {
            NavigationLink(value: Route.restaurant(placeID: place.placeID)) {
                details(rating, isLarge: isLarge)
            }
            .buttonStyle(.plain)
            if rating == nil || model.isSaved(placeID: place.placeID) {
                SaveButton(place: place)
                    .padding(.trailing, isLarge ? 0 : -6)
            }
        }
        .padding(.vertical, 14)
        .accessibilityElement(children: .contain)
    }

    private func details(_ rating: RatingRevision?, isLarge: Bool) -> some View {
        HStack(alignment: .center, spacing: 14) {
            if !isLarge, let photo = PlaceScore.photo(in: model, placeID: place.placeID) {
                VisitPhotoTile(photo: photo, size: 76)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(place.name ?? "Restaurant")
                        .font(.display(.title3, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(isLarge ? nil : 2)
                    if place.isDemo { DemoBadge() }
                }
                let facts = facts(width: .abbreviated)
                if !facts.isEmpty {
                    Text(facts.joined(separator: " · "))
                        .font(.subheadline)
                        .foregroundStyle(Theme.inkSoft)
                        .lineLimit(isLarge ? nil : 1)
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
    var revision: RatingRevision
    var alignment: HorizontalAlignment = .trailing
    var size: CGFloat = 38

    var body: some View {
        VStack(alignment: alignment, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(revision.total.map(String.init) ?? "–")
                    .font(.display(size: size, weight: .heavy, relativeTo: .title1))
                    .foregroundStyle(Theme.ink)
                Text("/\(RankingRules.totalPoints)")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.inkSoft)
            }
            Text(model.systemName(revision.systemID))
                .font(.caption)
                .foregroundStyle(Theme.inkSoft)
                .lineLimit(1)
        }
        .fixedSize()
        .accessibilityHidden(true)
    }
}

/// One of your own visit photos, as a square with soft corners. Each photo is fetched once per
/// launch, shrunk to tile size and kept in memory, so scrolling back past it costs nothing. A
/// photo that can't be loaded leaves no box behind: the row closes up round its text.
struct VisitPhotoTile: View {
    @Environment(AppModel.self) private var model
    @Environment(\.displayScale) private var displayScale
    var photo: VisitPhoto
    var size: CGFloat
    @State private var image: UIImage?
    @State private var failed = false

    init(photo: VisitPhoto, size: CGFloat) {
        self.photo = photo
        self.size = size
        _image = State(initialValue: VisitPhotoCache.shared.image(for: photo.id))
    }

    var body: some View {
        if !failed {
            ZStack {
                Theme.fill
                if let image { Image(uiImage: image).resizable().scaledToFill() }
            }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .task(id: photo.id) { await load() }
            .accessibilityHidden(true)
        }
    }

    private func load() async {
        if let cached = VisitPhotoCache.shared.image(for: photo.id) {
            image = cached
            return
        }
        guard let data = await model.photoData(photo), let loaded = UIImage(data: data),
              loaded.size.width > 0, loaded.size.height > 0 else {
            failed = true
            return
        }
        // Enough pixels to fill the tile, not the full photo.
        let scale = size * displayScale / min(loaded.size.width, loaded.size.height)
        let target = CGSize(width: loaded.size.width * scale, height: loaded.size.height * scale)
        let tile = scale < 1 ? await loaded.byPreparingThumbnail(ofSize: target) ?? loaded : loaded
        VisitPhotoCache.shared.store(tile, for: photo.id)
        image = tile
    }
}

@MainActor
final class VisitPhotoCache {
    static let shared = VisitPhotoCache()
    private let images = NSCache<NSUUID, UIImage>()

    func image(for id: UUID) -> UIImage? { images.object(forKey: id as NSUUID) }
    func store(_ image: UIImage, for id: UUID) { images.setObject(image, forKey: id as NSUUID) }
}
