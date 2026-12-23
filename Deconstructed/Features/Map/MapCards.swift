import SwiftUI

/// The card shown when a pin is tapped. The name is loaded now, on demand. The text is a link to
/// the restaurant's page; saving and closing sit beside it.
struct MapPreviewCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    var placeID: String
    /// Nil in a group, whose cards share one close button.
    var close: (() -> Void)?

    private var place: Place? { model.places[placeID] }
    private var isLoading: Bool { model.isLoadingName(placeID: placeID) }

    var body: some View {
        // Beside the text, or under it once the text needs the whole width.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 0))
        VStack(alignment: .leading, spacing: 0) {
            layout {
                link
                actions
            }
            if let error = model.loadError(placeID: placeID), place?.name == nil {
                ErrorBanner(message: error.localizedDescription, retry: error.isRetryable ? { model.retryPlaceLoads() } : nil)
                    .padding([.horizontal, .bottom], 14)
            }
        }
        .liquidGlass(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
        .task(id: "\(placeID)-\(model.placeReloadToken)") {
            // Extended so the tile can show the price level. One Place Details Enterprise request per
            // place per launch; the restaurant page then opens with hours and contact already loaded.
            // When the name is already here (a search result), a failure only leaves the price out.
            let hasName = model.places[placeID]?.name != nil
            await model.ensurePlace(placeID, level: .extended, reportsErrors: !hasName)
        }
    }

    private var link: some View {
        NavigationLink(value: Route.restaurant(placeID: placeID)) {
            VStack(alignment: .leading, spacing: 4) {
                title
                details
                PlaceStatusTags(placeID: placeID)
            }
            .multilineTextAlignment(.leading)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.squish)
        .accessibilityHint("Opens the restaurant profile")
    }

    private var title: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(place?.name ?? (isLoading ? "Restaurant name" : "Name unavailable"))
                .font(.display(.title3))
                .foregroundStyle(Theme.ink)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                .redacted(reason: isLoading ? .placeholder : [])
                .accessibilityLabel(place?.name ?? (isLoading ? "Loading restaurant" : "Name unavailable"))
            if place?.isDemo == true { DemoBadge() }
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.inkSoft)
                .accessibilityHidden(true)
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
                .accessibilityLabel([place?.subtitle, place?.priceAccessibilityLabel]
                    .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
        }
    }

    private var actions: some View {
        HStack(spacing: 4) {
            if let place {
                SaveButton(place: place)
            } else if isLoading {
                Color.clear.frame(width: 44, height: 44) // the save button's place, so the text doesn't rewrap
            }
            if let close { MapCloseButton(label: "Close preview", action: close) }
        }
        .padding(typeSize.isAccessibilitySize ? [.horizontal, .bottom] : [.vertical, .trailing], 8)
    }
}

/// The cross that closes or clears something floating on the map.
struct MapCloseButton: View {
    var label: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.inkSoft)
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
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlass(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
        .padding(.horizontal, 12)
    }
}
