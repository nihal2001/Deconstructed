import SwiftUI

/// The provider's listing as plain rows on the ground, split by rules: address, hours, phone,
/// website and price. A row that opens something carries an outward arrow.
struct RestaurantListingSection: View {
    @Environment(AppModel.self) private var model
    var place: Place

    @State private var isLoading = false
    @State private var loadFailed = false
    @State private var showsHours = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("About this place")
            VStack(alignment: .leading, spacing: 0) {
                RowDivider(inset: 0)
                address
                if place.level < .extended {
                    loadRow
                    RowDivider(inset: 0)
                } else {
                    details
                }
                ProviderAttribution(isDemo: place.isDemo, thirdParty: place.thirdPartyAttribution)
                    .padding(.vertical, 14)
            }
        }
    }

    // MARK: Address

    @ViewBuilder
    private var address: some View {
        if let address = place.address {
            if let url = place.directionsURL {
                Link(destination: url) {
                    ListingRow(symbol: "mappin", text: address, trailingSymbol: "arrow.up.right")
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button("Copy address", systemImage: "doc.on.doc") { UIPasteboard.general.string = address }
                }
                .accessibilityLabel("Address: \(address)")
                .accessibilityHint("Opens directions in Google Maps")
            } else {
                ListingRow(symbol: "mappin", text: address)
            }
            RowDivider(inset: 0)
        }
    }

    // MARK: Hours and contact details

    /// Hours and contact details are a pricier request, so they wait for a tap.
    private var loadRow: some View {
        Button(action: loadDetails) {
            HStack(spacing: 12) {
                Image(systemName: "clock").frame(width: 22).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(loadTitle).font(.subheadline.weight(.semibold))
                    if loadFailed, let error = loadError {
                        Text(error.localizedDescription).font(.footnote).foregroundStyle(Theme.inkSoft)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if isLoading {
                    ProgressView()
                } else if canLoad {
                    Image(systemName: loadFailed ? "arrow.clockwise" : "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .accessibilityHidden(true)
                }
            }
            .foregroundStyle(Theme.ink)
            .listingRowPadding()
        }
        .buttonStyle(.plain)
        .disabled(isLoading || !canLoad)
    }

    private var loadTitle: String {
        guard loadFailed else { return "Show hours, phone and website" }
        return canLoad ? "Couldn't load the details. Try again" : "Couldn't load the details"
    }

    /// False once a load has failed for a reason that trying again won't fix.
    private var canLoad: Bool { !loadFailed || loadError?.isRetryable ?? true }

    private var loadError: PlacesError? { model.loadError(placeID: place.placeID) }

    private func loadDetails() {
        // A failed lookup pauses every later one until someone asks for another try.
        if loadFailed, loadError != nil { model.retryPlaceLoads() }
        isLoading = true
        Task {
            let loaded = await model.ensurePlace(place.placeID, level: .extended)
            loadFailed = (loaded?.level ?? .core) < .extended
            isLoading = false
        }
    }

    @ViewBuilder
    private var details: some View {
        if !place.openingHours.isEmpty {
            if place.isDemo {
                // The line says the hours are invented, so it isn't folded away.
                ListingRow(symbol: "clock", text: place.openingHours.joined(separator: "\n"))
            } else {
                hours
            }
            RowDivider(inset: 0)
        }
        if let phone = place.phone {
            phoneRow(phone)
            RowDivider(inset: 0)
        }
        if let website = place.website {
            Link(destination: website) {
                ListingRow(symbol: "safari", text: website.host() ?? "Website", trailingSymbol: "arrow.up.right")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Website: \(website.host() ?? "open")")
            RowDivider(inset: 0)
        }
        if let price = place.priceSymbols {
            ListingRow(symbol: "banknote", text: price)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(place.priceAccessibilityLabel ?? price)
            RowDivider(inset: 0)
        }
        if place.openingHours.isEmpty, place.phone == nil, place.website == nil, place.priceSymbols == nil {
            ListingRow(symbol: "clock", text: "No hours or contact details listed.")
            RowDivider(inset: 0)
        }
    }

    private var hours: some View {
        DisclosureGroup(isExpanded: $showsHours) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(place.openingHours, id: \.self) { line in
                    Text(line).font(.footnote).foregroundStyle(Theme.inkSoft)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 34) // under the row's text
            .padding(.bottom, 12)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "clock").foregroundStyle(Theme.inkSoft).frame(width: 22).accessibilityHidden(true)
                Text("Opening hours").foregroundStyle(Theme.ink)
            }
            .font(.subheadline)
            .frame(minHeight: 44)
        }
        .tint(Theme.inkSoft)
    }

    @ViewBuilder
    private func phoneRow(_ phone: String) -> some View {
        if let url = Self.callURL(phone) {
            Link(destination: url) {
                ListingRow(symbol: "phone", text: phone, trailingSymbol: "arrow.up.right")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Call \(phone)")
        } else {
            ListingRow(symbol: "phone", text: phone)
        }
    }

    /// Digits and a leading plus only. Anything from the first letter on is an extension.
    private static func callURL(_ phone: String) -> URL? {
        let number = phone.prefix { !$0.isLetter }
        let digits = number.filter { $0.isASCII && $0.isNumber }
        guard !digits.isEmpty else { return nil }
        return URL(string: "tel:\(number.trimmingCharacters(in: .whitespaces).hasPrefix("+") ? "+" : "")\(digits)")
    }
}

private struct ListingRow: View {
    var symbol: String
    var text: String
    var trailingSymbol: String?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(Theme.inkSoft).frame(width: 22).accessibilityHidden(true)
            Text(text)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let trailingSymbol {
                Image(systemName: trailingSymbol)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .accessibilityHidden(true)
            }
        }
        .font(.subheadline)
        .listingRowPadding()
    }
}

private extension View {
    /// At least 44pt high, and tappable across the whole width. Rows lie on the ground, so they
    /// line up with the page's margin.
    func listingRowPadding() -> some View {
        frame(minHeight: 24)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
    }
}

extension Place {
    /// Directions in the Google Maps app, or in the browser without it. Nil for demo places,
    /// whose addresses are invented. Needs no provider request.
    var directionsURL: URL? {
        guard !isDemo else { return nil }
        let destination: String
        if let address {
            destination = [name, address].compactMap { $0 }.joined(separator: ", ")
        } else if let coordinate {
            destination = "\(coordinate.latitude),\(coordinate.longitude)"
        } else {
            return nil
        }
        guard var components = URLComponents(string: "https://www.google.com/maps/dir/") else { return nil }
        components.queryItems = [URLQueryItem(name: "api", value: "1"),
                                 URLQueryItem(name: "destination", value: destination),
                                 URLQueryItem(name: "destination_place_id", value: placeID)]
        // URLComponents leaves "+" alone, and servers read it as a space.
        let query = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        components.percentEncodedQuery = query
        return components.url
    }
}
