import SwiftUI

// Pieces that describe a restaurant, shared by every tab.

/// "Visited · 8/10 · General" or "Want to try", from the user's own data. Draws nothing for a
/// place that is neither.
struct PlaceStatusTags: View {
    @Environment(AppModel.self) private var model
    var placeID: String
    /// False where the score is already on the page: the tag then only says how often you've been.
    var showsScore = true
    /// Whose score it is, for a place shown among other people's: "You: 8/10 · General".
    var owner: String?

    var body: some View {
        let completed = model.visits(forPlaceID: placeID).filter(\.isCompleted)
        if let latest = completed.first?.activeRevision {
            Tag(text: showsScore ? "\(owner.map { "\($0): " } ?? "Visited · ")\(model.ratingLabel(latest))"
                    : completed.count == 1 ? "Visited" : "Visited \(completed.count) times",
                symbol: "checkmark", tone: .positive, solid: true)
        } else if model.isSaved(placeID: placeID) {
            Tag(text: "Want to try", symbol: "bookmark.fill", tone: .saved, solid: true)
        }
    }
}

struct SaveButton: View {
    @Environment(AppModel.self) private var model
    var place: Place

    var body: some View {
        let isSaved = model.isSaved(placeID: place.placeID)
        AsyncButton {
            try await model.setSaved(place, saved: !isSaved)
        } label: {
            // Saved is "on": the bookmark fills and the pen ring circles it.
            Image(systemName: isSaved ? "bookmark.fill" : "bookmark")
                .font(.title3)
                .foregroundStyle(Theme.ink)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
                .penRing(isSaved, inset: EdgeInsets(top: -2, leading: -2, bottom: -2, trailing: -2))
                .symbolEffect(.bounce, value: isSaved)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isSaved ? "Remove from Want to try" : "Save to Want to try")
    }
}

/// A row for a restaurant the app only knows by ID. Its name is fetched on demand and kept
/// in memory, never stored. Sits in a `RowPanel`, or in a card of its own with `isCard`.
struct SavedRestaurantRow: View {
    @Environment(AppModel.self) private var model
    var restaurantID: UUID
    /// A quiet line under the cuisine and area, such as when it was visited or saved.
    var detail: String?
    var isCard = false
    var trailing: AnyView?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let place = model.place(for: restaurantID)
        // At accessibility sizes a badge beside the name would leave it no room.
        let isStacked = typeSize.isAccessibilitySize
        let row = isStacked && trailing != nil
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        let title = isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
        row {
            VStack(alignment: .leading, spacing: 3) {
                title {
                    PlaceName(model.displayName(for: restaurantID), sizes: [17, 15], weight: .heavy, relativeTo: .headline)
                        .redacted(reason: model.isLoadingName(of: restaurantID) ? .placeholder : [])
                    if place?.isDemo == true { DemoBadge() }
                }
                if let subtitle = place?.subtitle, !subtitle.isEmpty {
                    Text(subtitle).font(.subheadline).foregroundStyle(Theme.inkSoft)
                }
                if let detail { Text(detail).font(.footnote).foregroundStyle(Theme.inkSoft) }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let trailing { trailing } else {
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.inkSoft)
            }
        }
        .padding(.horizontal, isCard ? 0 : 14)
        .padding(.vertical, isCard ? 0 : 12)
        .contentShape(Rectangle())
        .modifier(OptionalCard(isCard: isCard))
        .task(id: model.placeReloadToken) { await model.ensurePlace(for: restaurantID) }
    }
}

/// Required provider credit wherever listing content is shown.
struct ProviderAttribution: View {
    var isDemo: Bool
    var thirdParty: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if isDemo {
                Text("Demo listings · invented for this demo, not real search results")
            } else {
                // Google's guidelines: the words "Google Maps", unstyled by the app's brand.
                Text("Google Maps")
                    .font(.system(.footnote, design: .default).weight(.medium))
                    .foregroundStyle(Color(light: 0x5E5E5E, dark: 0xFFFFFF))
                    .accessibilityLabel("Listing information from Google Maps")
                if let thirdParty, !thirdParty.isBlank { Text(thirdParty) }
            }
        }
        .font(.caption)
        .foregroundStyle(Theme.inkSoft)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct OptionalCard: ViewModifier {
    var isCard: Bool

    func body(content: Content) -> some View {
        if isCard { content.card(padding: 14) } else { content }
    }
}

extension Coordinate {
    /// How far away this is in a straight line, in the reader's units: "450 m", "1.2 mi".
    func distanceLabel(from origin: Coordinate, width: Measurement<UnitLength>.FormatStyle.UnitWidth = .abbreviated) -> String {
        Measurement(value: distance(to: origin), unit: UnitLength.meters)
            .formatted(.measurement(width: width, usage: .road))
    }
}

extension AppModel {
    /// The third-party credits the provider requires beside these listings, each printed once.
    func thirdPartyCredits(for restaurantIDs: [UUID]) -> String? {
        let credits = Set(restaurantIDs.compactMap { place(for: $0)?.thirdPartyAttribution }.filter { !$0.isBlank })
        return credits.isEmpty ? nil : credits.sorted().joined(separator: ", ")
    }
}
