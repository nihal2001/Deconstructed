import SwiftUI

/// The card shown when a pin is tapped: a solid lilac card, the restaurant's own paper. Your
/// photo (if you took one), the name, cuisine and area, then your tally and total, or "Not
/// scored". The name is loaded now, on demand. The text is the link to the restaurant's page,
/// and the dark arrow opens it too; saving and closing sit beside them.
struct MapPreviewCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    var placeID: String
    /// Nil in a group, whose cards share one close button.
    var close: (() -> Void)?

    private var place: Place? { model.places[placeID] }
    private var isLoading: Bool { model.isLoadingName(placeID: placeID) }

    var body: some View {
        let rating = PlaceScore.latest(in: model, placeID: placeID)
        let isLarge = typeSize.isAccessibilitySize
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                if !isLarge, let photo = PlaceScore.photo(in: model, placeID: placeID) {
                    openLink { VisitPhotoTile(photo: photo, size: 76) }
                        .accessibilityHidden(true) // the name is the link VoiceOver uses
                }
                VStack(alignment: .leading, spacing: 8) {
                    // Beside the text, or under it once the text needs the whole width.
                    let top = isLarge
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                        : AnyLayout(HStackLayout(alignment: .top, spacing: 6))
                    top {
                        link(rating)
                        if let rating { PlaceTotal(revision: rating, alignment: isLarge ? .leading : .trailing, size: 34) }
                        if let close {
                            MapCloseButton(label: "Close preview", action: close)
                                .padding(.top, -10)
                                .padding(.trailing, -10)
                        }
                    }
                    bottomRow(rating, isLarge: isLarge)
                }
            }
            if let error = model.loadError(placeID: placeID), place?.name == nil {
                ErrorBanner(message: error.localizedDescription, retry: error.isRetryable ? { model.retryPlaceLoads() } : nil)
                    .padding(.top, 10)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.ground, .place)
        .liquidGlass(RoundedRectangle(cornerRadius: 26, style: .continuous), tint: Ground.place.color)
        .task(id: "\(placeID)-\(model.placeReloadToken)") {
            // Extended so the tile can show the price level. One Place Details Enterprise request per
            // place per launch; the restaurant page then opens with hours and contact already loaded.
            // When the name is already here (a search result), a failure only leaves the price out.
            let hasName = model.places[placeID]?.name != nil
            await model.ensurePlace(placeID, level: .extended, reportsErrors: !hasName)
        }
    }

    /// The name and the line under it: the card's link for VoiceOver.
    private func link(_ rating: RatingRevision?) -> some View {
        NavigationLink(value: Route.restaurant(placeID: placeID)) {
            VStack(alignment: .leading, spacing: 3) {
                title
                details
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.squish)
        .accessibilityHint("Opens the restaurant profile")
    }

    /// Your tally or "Not scored", then the bookmark and the dark arrow.
    private func bottomRow(_ rating: RatingRevision?, isLarge: Bool) -> some View {
        HStack(alignment: .center, spacing: 4) {
            if let rating {
                PlaceTally(revision: rating)
            } else if !isLoading {
                Text("Not scored")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSoft)
            }
            Spacer(minLength: 4)
            if let place {
                SaveButton(place: place)
            } else if isLoading {
                Color.clear.frame(width: 44, height: 44) // the save button's place, so the row doesn't jump
            }
            openLink {
                Image(systemName: "arrow.right")
                    .font(.body.weight(.bold))
                    .foregroundStyle(Theme.pale)
                    .frame(width: 44, height: 44)
                    .background(Theme.night, in: Circle())
                    .contentShape(Circle())
            }
            // The name above is the same link, so VoiceOver meets it once.
            .accessibilityHidden(true)
        }
    }

    /// Another way into the restaurant's page, for the photo and the arrow.
    private func openLink<Label: View>(@ViewBuilder _ label: () -> Label) -> some View {
        NavigationLink(value: Route.restaurant(placeID: placeID)) { label() }
            .buttonStyle(.squish)
    }

    private var title: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(place?.name ?? (isLoading ? "Restaurant name" : "Name unavailable"))
                .font(.display(.title3))
                .foregroundStyle(Theme.ink)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 3)
                .redacted(reason: isLoading ? .placeholder : [])
                .accessibilityLabel(place?.name ?? (isLoading ? "Loading restaurant" : "Name unavailable"))
            if place?.isDemo == true { DemoBadge() }
        }
    }

    /// Cuisine, area and price on one line, such as "Izakaya · Japantown · $$". A stand-in holds
    /// the line while it loads, so the card doesn't grow.
    @ViewBuilder
    private var details: some View {
        let parts = [place?.subtitle, place?.priceSymbols].compactMap { $0 }.filter { !$0.isEmpty }
        if isLoading {
            Text("Cuisine · Area · $$")
                .font(.subheadline)
                .foregroundStyle(Theme.inkSoft)
                .redacted(reason: .placeholder)
                .accessibilityHidden(true)
        } else if !parts.isEmpty {
            Text(parts.joined(separator: " · "))
                .font(.subheadline)
                .foregroundStyle(Theme.inkSoft)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                .accessibilityLabel([place?.subtitle, place?.priceAccessibilityLabel]
                    .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
        }
    }
}

/// The cross that closes or clears something floating on the map.
struct MapCloseButton: View {
    var label: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Theme.ink)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Says why the map has nothing to show and how to get past it, where a pin's card would be.
struct MapMessageCard<Actions: View>: View {
    var title: String?
    var text: String
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                if let title {
                    Text(title)
                        .font(.display(.headline))
                        .foregroundStyle(Theme.ink)
                        .accessibilityAddTraits(.isHeader)
                }
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(title == nil ? Theme.ink : Theme.inkSoft)
            }
            .fixedSize(horizontal: false, vertical: true)
            actions
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlass(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .padding(.horizontal, 12)
    }
}
