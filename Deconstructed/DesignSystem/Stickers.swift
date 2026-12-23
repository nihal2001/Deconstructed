import SwiftUI

// The dish drawings as die-cut stickers: small, tilted, edged in pale paper. They fill space a
// page leaves empty (beside a title, below the last row) and never sit under text.

/// A dish as a sticker: the drawing with a pale paper edge, stuck on at an angle.
struct Sticker: View {
    let key: String
    var size: CGFloat = 72
    var angle: Double = 0

    var body: some View {
        if let drawing = ArtKit.dish(key) {
            ArtCanvas(drawing: drawing, edge: max(2.5, size * 0.04))
                .frame(width: size, height: size)
                .shadow(color: Theme.night.opacity(0.16), radius: 0, x: 0, y: 2)
                .rotationEffect(.degrees(angle))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// Which stickers a page wears, so neighbouring pages don't repeat each other.
enum StickerSet {
    case discover, rankings, friends, profile, places, systems, settings, people, visit

    /// The dishes in the order they are placed.
    var keys: [String] {
        switch self {
        case .discover: ["pizza", "nigiri", "tacos"]
        case .rankings: ["ramen", "tacos", "yellowtail"]
        case .friends: ["nigiri", "spaghetti", "pizza"]
        case .profile: ["yellowtail", "ramen", "nigiri"]
        case .places: ["tacos", "yellowtail", "ramen"]
        case .systems: ["spaghetti", "nigiri", "pizza"]
        case .settings: ["pizza", "ramen", "tacos"]
        case .people: ["yellowtail", "tacos", "spaghetti"]
        case .visit: ["nigiri", "pizza", "ramen"]
        }
    }

    /// The dish beside the title: one that isn't also at the foot of the page.
    var titleKey: String {
        switch self {
        case .discover: "yellowtail"
        case .rankings: "pizza"
        case .friends: "tacos"
        default: "spaghetti"
        }
    }

    /// Mirrors every other page's arrangement.
    var isMirrored: Bool {
        switch self {
        case .rankings, .profile, .systems, .people: true
        default: false
        }
    }
}

/// A sticker beside a page's title, in the gap between the words and the actions.
/// Goes in the background of the page's content; `trailing` is the room the actions need.
struct TitleStickers: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var set: StickerSet
    var size: CGFloat = 76
    var trailing: CGFloat = 60
    var top: CGFloat = 0

    var body: some View {
        // A bigger title runs into the gap, so this only shows up to the default text size.
        if typeSize <= .large {
            Sticker(key: set.titleKey, size: size, angle: set.isMirrored ? -12 : 14)
                .padding(.trailing, trailing)
                .padding(.top, top)
                .frame(maxWidth: .infinity, alignment: .topTrailing)
        }
    }
}

/// Stickers scattered over the space below a page's last row. Always a short strip; on a page
/// that doesn't fill the screen it grows to the bottom and spreads them out.
private struct StickerField: View {
    static let minHeight: CGFloat = 132

    var set: StickerSet

    /// Where each sticker sits, as fractions of the field, with its size and tilt.
    private static let places: [(x: CGFloat, y: CGFloat, size: CGFloat, angle: Double)] = [
        (0.80, 0.30, 104, 12), (0.20, 0.52, 88, -14), (0.52, 0.76, 72, 8),
    ]

    var body: some View {
        GeometryReader { geo in
            let height = geo.size.height
            // In a short strip the three sit side by side, a little up and down.
            let spread = max(0, height - Self.minHeight)
            ForEach(Array(zip(set.keys, Self.places).enumerated()), id: \.offset) { index, pair in
                let (key, place) = pair
                let half = place.size / 2
                let y = Self.minHeight / 2 + (CGFloat(index) - 1) * 6 + spread * place.y
                Sticker(key: key, size: place.size, angle: set.isMirrored ? -place.angle : place.angle)
                    .position(x: geo.size.width * (set.isMirrored ? 1 - place.x : place.x),
                              y: min(max(y, half + 6), height - half - 6))
            }
        }
        .frame(minHeight: Self.minHeight, maxHeight: .infinity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct StickersBelow: ViewModifier {
    var set: StickerSet
    @State private var visibleHeight: CGFloat = 0

    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            content
                // Keeps its full height: the page's own rows are never squeezed to make room.
                .fixedSize(horizontal: false, vertical: true)
            StickerField(set: set)
        }
        .frame(minHeight: visibleHeight, alignment: .top)
        .background(alignment: .top) {
            // Measures the scroll view's visible height without taking part in the layout.
            Color.clear
                .containerRelativeFrame(.vertical)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { visibleHeight = $0 }
                .accessibilityHidden(true)
        }
    }
}

extension View {
    /// Scatters `set` over the empty space below this content. For the content of a vertical
    /// `ScrollView`, after its padding.
    func stickersBelow(_ set: StickerSet) -> some View {
        modifier(StickersBelow(set: set))
    }
}
