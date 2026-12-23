import SwiftUI

/// Discover before anything is searched for: where to look, kinds of food, and the places
/// saved for later. Each part has a look of its own, so they can be told apart at a glance.
struct DiscoverLanding: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    var onChooseArea: () -> Void
    var onSearchArea: () -> Void
    var onSearch: (String) -> Void
    var onMoreCuisines: () -> Void
    var onSeeAllSaved: () -> Void

    private var location: LocationService { model.location }
    /// Bigger text would cut the area's name short beside the button, so the two stack.
    private var isAreaStacked: Bool { typeSize >= .xxLarge }

    var body: some View {
        areaBar
        CuisineTiles(onSelect: onSearch, onMore: onMoreCuisines)
        if !model.saved.isEmpty {
            wantToTry
        }
        if !savedRows.isEmpty {
            // These rows look their names up, so a failed lookup is explained and retried here.
            if let error = model.placeLoadError {
                ErrorBanner(message: error.localizedDescription, retry: error.isRetryable ? { model.retryPlaceLoads() } : nil)
            }
            ProviderAttribution(isDemo: model.isDemo)
        }
    }

    // MARK: Where, then search

    /// One line: the area on pale paper, and the dark pill that searches it.
    @ViewBuilder
    private var areaBar: some View {
        if location.searchOrigin != nil || location.isFindingLocation {
            let layout = isAreaStacked
                ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
            layout {
                areaButton
                Button(action: onSearchArea) {
                    Text("Search area")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.onTint)
                        .lineLimit(1)
                        .padding(.horizontal, 18)
                        .frame(maxWidth: isAreaStacked ? .infinity : nil, minHeight: 46)
                        .background(Theme.ink, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.squish)
                .fixedSize(horizontal: !isAreaStacked, vertical: false)
                .accessibilityLabel("Search this area")
            }
        } else {
            Button(action: onChooseArea) { Label("Choose an area", systemImage: "mappin.and.ellipse") }
                .buttonStyle(.primary)
        }
    }

    private var areaButton: some View {
        Button(action: onChooseArea) {
            HStack(spacing: 8) {
                Image(systemName: location.areaSymbol).accessibilityHidden(true)
                Text(location.originLabel).lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "chevron.down").imageScale(.small).accessibilityHidden(true)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 16)
            .frame(minHeight: 46)
            .overlay { Capsule().strokeBorder(Theme.ink, lineWidth: 1.5) }
            .contentShape(Capsule())
        }
        .buttonStyle(.squish)
        .accessibilityLabel("Search area, \(location.originLabel)")
        .accessibilityHint("Changes the area")
    }

    // MARK: Saved for later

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
                // A sheet of pale paper, so the list reads as one thing lying on the ground.
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(rows) { ref in
                        if ref.id != rows.first?.id { RowDivider(inset: 14).padding(.trailing, 14) }
                        NavigationLink(value: Route.restaurant(placeID: ref.providerPlaceID)) {
                            SavedRestaurantRow(restaurantID: ref.id)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .paperSheet()
            }
        }
    }
}

/// Kinds of food as cut-paper tiles, each its own colour with its own dish. Each tap is a paid
/// search in live mode, so nothing here runs by itself.
private struct CuisineTiles: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    var onSelect: (String) -> Void
    var onMore: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle("Cuisines", actionTitle: "More", action: onMore)
            let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: typeSize.isAccessibilitySize ? 1 : 3)
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(CuisinePaper.tiles(isDemo: model.isDemo), id: \.name) { cuisine in
                    Button { onSelect(cuisine.name) } label: {
                        tile(cuisine.name, dish: cuisine.dish, paper: Color(hex: cuisine.paper))
                    }
                    .buttonStyle(.squish)
                    .accessibilityLabel(cuisine.name)
                    .accessibilityHint(hint)
                }
            }
        }
    }

    private func tile(_ name: String, dish: String, paper: Color) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous)
        return Text(name)
            .font(.display(.headline, weight: .bold))
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
            .background(alignment: .bottomTrailing) {
                // Runs off the corner; the word above it stays clear.
                Sticker(key: dish, size: 82, angle: -8).offset(x: 14, y: 20)
            }
            .background(paper)
            .clipShape(shape)
            .contentShape(shape)
    }

    private var hint: String {
        model.location.searchAreaLabel.map { "Searches near \(AreaName.inSentence($0))" } ?? "Asks for an area first"
    }
}

/// The paper each cuisine is cut from, the same on its tile and on its chip.
enum CuisinePaper {
    private static let papers: [UInt32] = [0x9CC9FF, 0xFFD430, 0x9EE6C0, Theme.paleHex, 0xC4B2FF, 0xFF8A6B]

    /// The first cuisine for each drawn dish, so every tile has a picture and none repeats.
    static func tiles(isDemo: Bool) -> [(name: String, dish: String, paper: UInt32)] {
        var seen = Set<String>()
        let drawn = CuisineChips.cuisines(isDemo: isDemo).compactMap { name in
            Dish.key(cuisine: name).flatMap { seen.insert($0).inserted ? (name, $0) : nil }
        }
        return drawn.enumerated().map { ($1.0, $1.1, papers[$0 % papers.count]) }
    }

    /// Every cuisine with its paper. One without a tile takes the next colour its neighbours
    /// don't have, never the coral, which is too close to Discover's ground for a small chip.
    static func all(isDemo: Bool) -> [(name: String, paper: UInt32)] {
        let names = CuisineChips.cuisines(isDemo: isDemo)
        let tiled = Dictionary(uniqueKeysWithValues: tiles(isDemo: isDemo).map { ($0.name, $0.paper) })
        let spare = Array(papers.dropLast())
        var turn = 0
        var result: [(name: String, paper: UInt32)] = []
        for (index, name) in names.enumerated() {
            var paper = tiled[name]
            if paper == nil {
                let next = index + 1 < names.count ? tiled[names[index + 1]] : nil
                while spare[turn % spare.count] == result.last?.paper || spare[turn % spare.count] == next { turn += 1 }
                paper = spare[turn % spare.count]
                turn += 1
            }
            result.append((name, paper ?? Theme.paleHex))
        }
        return result
    }
}
