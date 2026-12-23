import ImageIO
import SwiftUI
import UIKit

// Small pieces the Rankings and Friends screens share: the in-page title, a bare glyph button,
// a visit's own photo and the quiet shapes on the ground.

/// A tab's title set big on its own ground, with the screen's actions as bare glyphs beside it.
/// Used where the navigation bar is hidden, so the title leads the page like the mockups.
struct TabTitleRow<Actions: View>: View {
    var title: String
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(alignment: .center, spacing: 4) {
            Text(title)
                .font(.display(.largeTitle))
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 0) { actions }
                .padding(.trailing, -10) // lines the glyph up with the margin, not its target
        }
    }
}

/// An icon button with no surface: a 44pt glyph in ink.
struct TabGlyphButton: View {
    var title: String
    var symbol: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.squish)
        .accessibilityLabel(title)
    }
}

/// A visit's own photo, cut with soft corners to whatever frame it is given. Loaded through the
/// shared PhotoStore. Callers only make room for one when the visit has a photo.
struct OwnVisitPhoto: View {
    var photo: VisitPhoto
    var cornerRadius: CGFloat = Theme.controlRadius
    /// The longest side it is shown at, so it is decoded no bigger than that.
    var points: CGFloat = 200

    var body: some View {
        StoredPhoto(photo: photo, points: points, cornerRadius: cornerRadius)
            .accessibilityHidden(true)
    }
}

/// A big quiet circle cut from a shade of the ground, behind a page's title. Decoration only.
struct TitleShapes: View {
    @Environment(\.ground) private var ground

    var body: some View {
        Circle()
            .fill(ground.tone)
            .frame(width: 230, height: 230)
            .offset(x: 110, y: -120)
            .frame(maxWidth: .infinity, alignment: .topTrailing)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
