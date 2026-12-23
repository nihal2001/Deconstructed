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

/// A visit's own photo, cut with soft corners to whatever frame it is given. A sunk well holds
/// its place while it loads. Callers only make room for one when the visit has a photo.
struct OwnVisitPhoto: View {
    @Environment(AppModel.self) private var model
    var photo: VisitPhoto
    var cornerRadius: CGFloat = Theme.controlRadius
    @State private var loaded: UIImage?

    var body: some View {
        let image = loaded ?? PhotoCache.image(for: photo)
        Theme.fill
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .task(id: photo.id) {
                if let cached = PhotoCache.image(for: photo) {
                    loaded = cached
                    return
                }
                guard let data = await model.photoData(photo), let image = PhotoCache.thumbnail(from: data) else { return }
                PhotoCache.store(image, for: photo)
                loaded = image
            }
            .accessibilityHidden(true)
    }
}

/// Photos already fetched this session, so lists that redraw don't fetch them again.
@MainActor
private enum PhotoCache {
    private static let images: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 60
        return cache
    }()

    static func image(for photo: VisitPhoto) -> UIImage? {
        images.object(forKey: photo.storagePath as NSString)
    }

    static func store(_ image: UIImage, for photo: VisitPhoto) {
        images.setObject(image, forKey: photo.storagePath as NSString)
    }

    /// Uploads run up to 1,600 pixels; lists only need a small copy, so each is decoded small
    /// rather than held full size.
    static func thumbnail(from data: Data, maxPixels: Int = 600) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }
}

/// Big quiet shapes cut from a shade of the ground, behind a page's title. Decoration only.
struct TitleShapes: View {
    @Environment(\.ground) private var ground
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The small star's colour. Nil leaves only the circle, where an action sits up there.
    var star: Color?

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Circle()
                .fill(ground.tone)
                .frame(width: 230, height: 230)
                .offset(x: 110, y: -120)
            // A bigger title would run under the star, so it only shows at ordinary sizes.
            if let star, typeSize <= .xLarge {
                // Between the title and the glyph beside it.
                Image(systemName: "sparkle")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(star)
                    .offset(x: -92, y: 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topTrailing)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
