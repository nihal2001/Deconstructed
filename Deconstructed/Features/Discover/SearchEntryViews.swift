import SwiftUI

// What Discover shows around the search field: the area, recent searches, cuisines, and the
// card that follows the typing.

/// How an area is named in results and sentences.
enum AreaName {
    static let device = "Current location"

    /// "near your location", but "near Hayes Valley".
    static func inSentence(_ label: String) -> String {
        label == device ? "your location" : label
    }
}

extension LocationService {
    /// The name that goes with `searchOrigin`, kept with the results of a search from there.
    /// Nil when there is nowhere to search from, so it never reads "Location off".
    var searchAreaLabel: String? {
        searchOrigin == nil ? nil : manualArea?.name ?? AreaName.device
    }

    /// Allowed to use the device's location, but still waiting for the first fix.
    var isFindingLocation: Bool { searchOrigin == nil && access == .granted }

    var areaSymbol: String {
        manualArea == nil && searchOrigin != nil ? "location.fill" : "mappin.and.ellipse"
    }
}

/// The area searches look in, as one compact line that opens the area sheet.
struct AreaLine: View {
    @Environment(AppModel.self) private var model
    var onChange: () -> Void

    var body: some View {
        let location = model.location
        Button(action: onChange) {
            ChipLabel(text: text, symbol: location.areaSymbol, trailingSymbol: "chevron.down")
        }
        .buttonStyle(.squish)
        .accessibilityLabel("Search area, \(location.originLabel)")
        .accessibilityHint("Changes the area")
    }

    private var text: String {
        if let label = model.location.searchAreaLabel { return "Near \(AreaName.inSentence(label))" }
        return model.location.isFindingLocation ? model.location.originLabel : "Choose an area"
    }
}

/// Earlier searches, each run again with a tap. Draws nothing when there are none.
struct RecentSearchList: View {
    @Environment(AppModel.self) private var model
    var onSelect: (String) -> Void

    var body: some View {
        let discovery = model.discovery
        if !discovery.recentSearches.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle("Recent searches", actionTitle: "Clear", action: discovery.clearRecentSearches)
                // Plain rows on the ground, each under a thin rule.
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(discovery.recentSearches, id: \.self) { text in
                        RowDivider(inset: 0)
                        row(text)
                    }
                }
            }
        }
    }

    private func row(_ text: String) -> some View {
        HStack(spacing: 0) {
            Button {
                onSelect(text)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "clock").foregroundStyle(Theme.inkSoft).accessibilityHidden(true)
                    Text(text).foregroundStyle(Theme.ink).lineLimit(2).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .font(.subheadline.weight(.semibold))
                .padding(.vertical, 8)
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Searches for this again")
            Button {
                withAnimation(Motion.pop) { model.discovery.removeRecentSearch(text) }
            } label: {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.inkSoft)
                    .frame(width: 48, height: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.trailing, -12) // the cross lines up with the edge, its target still whole
            .accessibilityLabel("Remove \(text) from recent searches")
        }
    }
}

/// Cuisines to search for with a tap, for someone who knows the kind of food but not a name.
/// Each tap is a paid search in live mode, so nothing here runs by itself.
struct CuisineChips: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    var title: String
    /// On the landing the chips stay on one line that scrolls, so the rows below stay in view.
    var isOneLine = false
    var onSelect: (String) -> Void

    private static let common = ["Italian", "Japanese", "Mexican", "Chinese", "Indian", "Thai", "Pizza", "Bakery"]

    /// In the demo, only cuisines its invented restaurants serve, so each one finds something.
    private var cuisines: [String] {
        guard model.isDemo else { return Self.common }
        var seen = Set<String>()
        return Array(DemoCatalog.restaurants.map(\.cuisine).filter { seen.insert($0).inserted }.prefix(8))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title, detail: detail)
            if isOneLine, !typeSize.isAccessibilitySize {
                ChipRow { chips }
            } else {
                FlowLayout(spacing: 8, lineSpacing: 2) { chips }
            }
        }
    }

    private var chips: some View {
        ForEach(cuisines, id: \.self) { cuisine in
            Button { onSelect(cuisine) } label: { ChipLabel(text: cuisine) }
                .buttonStyle(.squish)
                .accessibilityHint("Searches for this cuisine")
        }
    }

    private var detail: String {
        model.location.searchAreaLabel.map { "Tap to search near \(AreaName.inSentence($0))" }
            ?? "You'll need to choose an area first"
    }
}

/// Shown while typing. The typed words come first, so searching for them never waits for
/// suggestions, followed by the restaurants whose names match.
struct TypedSearchCard: View {
    @Environment(AppModel.self) private var model
    var suggestions: [PlaceSuggestion]
    /// The suggestion being loaded before its page opens.
    var openingID: String?
    var onSearch: () -> Void
    var onOpen: (PlaceSuggestion) -> Void

    private var discovery: DiscoveryModel { model.discovery }
    private var typed: String { discovery.query.trimmed }

    var body: some View {
        // Rows lie on the ground, split by thin rules, like every other list.
        VStack(alignment: .leading, spacing: 0) {
            searchRow
            ForEach(suggestions) { suggestion in
                RowDivider(inset: 0)
                row(suggestion)
            }
            if let first = suggestions.first {
                RowDivider(inset: 0)
                ProviderAttribution(isDemo: first.isDemo)
                    .padding(.vertical, 10)
            } else if discovery.suggestedQuery == typed, !discovery.isSuggesting {
                RowDivider(inset: 0)
                Text("No restaurant names match. Search to look at cuisines and areas too.")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                    .padding(.vertical, 14)
            }
        }
    }

    private var searchRow: some View {
        Button(action: onSearch) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass").accessibilityHidden(true)
                Text(searchTitle).lineLimit(3).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if discovery.isSuggesting {
                    ProgressView().accessibilityLabel("Looking for matching names")
                }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.tint)
            .padding(.vertical, 10)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(openingID != nil)
    }

    private var searchTitle: String {
        guard let label = model.location.searchAreaLabel else { return "Search “\(typed)”" }
        return "Search “\(typed)” near \(AreaName.inSentence(label))"
    }

    private func row(_ suggestion: PlaceSuggestion) -> some View {
        let rating = model.visits(forPlaceID: suggestion.placeID).first(where: \.isCompleted)?.activeRevision
        return Button {
            onOpen(suggestion)
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(suggestion.title)
                            .font(.display(.headline, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(2)
                        if suggestion.isDemo { DemoBadge() }
                    }
                    if let subtitle = suggestion.subtitle {
                        Text(subtitle).font(.footnote).foregroundStyle(Theme.inkSoft).lineLimit(1)
                    }
                    if let rating {
                        Text(model.ratingLabel(rating))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                trailing(suggestion, isVisited: rating != nil)
            }
            .padding(.vertical, 10)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // The row being opened stays at full strength; `onOpen` ignores a second tap on it.
        .disabled(openingID != nil && openingID != suggestion.id)
    }

    @ViewBuilder
    private func trailing(_ suggestion: PlaceSuggestion, isVisited: Bool) -> some View {
        if openingID == suggestion.id {
            ProgressView().accessibilityLabel("Opening")
        } else if isVisited {
            Image(systemName: "checkmark")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Theme.ink)
                .frame(width: 28)
                .accessibilityLabel("Visited")
        } else if model.isSaved(placeID: suggestion.placeID) {
            Image(systemName: "bookmark.fill")
                .foregroundStyle(Theme.saved)
                .frame(width: 28)
                .accessibilityLabel("Want to try")
        }
    }
}
