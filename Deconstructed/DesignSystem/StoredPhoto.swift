import SwiftUI
import ImageIO

/// Visit photos, loaded once and shared. Each stored photo is fetched at most once per launch
/// however many views ask for it at the same time, decoded off the main thread at only the size
/// a view needs, and kept in memory so lists that redraw don't fetch it again.
@MainActor
final class PhotoStore {
    static let shared = PhotoStore()

    private let images: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 120
        return cache
    }()
    private var inFlight: [String: Task<UIImage?, Never>] = [:]

    /// Decoded sizes are rounded up to a few buckets so views of similar size share one copy.
    static func bucket(_ pixels: CGFloat) -> Int {
        [240, 480, 960, 1600].first { CGFloat($0) >= pixels } ?? 1600
    }

    private func key(_ photo: VisitPhoto, _ bucket: Int) -> NSString {
        "\(photo.storagePath)|\(bucket)" as NSString
    }

    /// A copy already in memory, for a view's first frame.
    func cached(_ photo: VisitPhoto, pixels: CGFloat) -> UIImage? {
        images.object(forKey: key(photo, Self.bucket(pixels)))
    }

    /// The photo at least `pixels` on its shorter side, or nil when it can't be loaded.
    func image(_ photo: VisitPhoto, pixels: CGFloat, fetch: @escaping () async -> Data?) async -> UIImage? {
        let bucket = Self.bucket(pixels)
        let key = key(photo, bucket)
        if let image = images.object(forKey: key) { return image }
        if let running = inFlight[key as String] { return await running.value }
        let task = Task<UIImage?, Never> {
            guard let data = await fetch() else { return nil }
            return await Task.detached(priority: .userInitiated) { Self.decode(data, maxPixels: bucket) }.value
        }
        inFlight[key as String] = task
        let image = await task.value
        inFlight[key as String] = nil
        if let image { images.setObject(image, forKey: key) }
        return image
    }

    /// Uploads run up to 1,600 pixels; most views need far less, so each is decoded small.
    nonisolated private static func decode(_ data: Data, maxPixels: Int) -> UIImage? {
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

/// One stored visit photo, filling whatever frame it is given with soft corners. A sunk well
/// holds its place while it loads; a photo that can't be loaded leaves nothing behind.
struct StoredPhoto: View {
    @Environment(AppModel.self) private var model
    @Environment(\.displayScale) private var displayScale
    var photo: VisitPhoto
    /// The longest side the photo is shown at, in points: it is decoded to fit that.
    var points: CGFloat
    var cornerRadius: CGFloat = Theme.controlRadius
    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        if !failed {
            Theme.fill
                .overlay {
                    if let shown = image ?? PhotoStore.shared.cached(photo, pixels: points * displayScale) {
                        Image(uiImage: shown).resizable().scaledToFill()
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .task(id: photo.id) {
                    let pixels = points * displayScale
                    if let cached = PhotoStore.shared.cached(photo, pixels: pixels) { image = cached; return }
                    let loaded = await PhotoStore.shared.image(photo, pixels: pixels) { await model.photoData(photo) }
                    if let loaded { image = loaded } else { failed = true }
                }
        }
    }
}
