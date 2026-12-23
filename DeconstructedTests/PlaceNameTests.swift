import SwiftUI
import Vision
import XCTest
@testable import Deconstructed

/// A restaurant's name is always shown in full: it wraps or gets smaller, and never ends in "…".
@MainActor
final class PlaceNameTests: XCTestCase {
    private static let longNote = "Solid. Nothing I'd change, nothing I'd rave about."

    /// A visit from the demo's feed without a photo, at a restaurant called `name`.
    private func feed(named name: String) async throws -> (AppModel, Visit) {
        let places = RecordingPlacesProvider()
        places.name = name
        let model = AppModel(environment: .ephemeralDemo(places: places))
        try await model.signInDemo()
        try await model.acceptTerms()
        let feed = try await model.loadFeed()
        var visit = try XCTUnwrap(feed.first { $0.visit.photos.isEmpty && $0.visit.activeRevision != nil }).visit
        visit.notes = Self.longNote
        await model.ensurePlace(for: visit.restaurantID)
        return (model, visit)
    }

    private func render(_ view: some View, model: AppModel, width: CGFloat, size: DynamicTypeSize = .large) async throws -> UIImage {
        let controller = UIHostingController(rootView: ScrollView {
            LazyVStack { view }.padding(16)
        }.background(.white).environment(model).dynamicTypeSize(size))
        let window = UIWindow(windowScene: try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        window.frame = CGRect(x: 0, y: 0, width: width, height: 1100)
        window.rootViewController = controller
        window.isHidden = false
        defer { window.isHidden = true }
        try await Task.sleep(for: .milliseconds(300))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        return UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
    }

    /// The views that show a name, one at a time.
    private func views(_ visit: Visit, _ model: AppModel) -> [(name: String, view: AnyView)] {
        let place = model.place(for: visit.restaurantID)!
        return [("feed", AnyView(FeedVisitBlock(visit: visit))),
                ("visit row", AnyView(VisitRowBlock(visit: visit))),
                ("saved row", AnyView(SavedRestaurantRow(restaurantID: visit.restaurantID))),
                ("result", AnyView(PlaceRow(place: place, originName: ""))),
                ("map card", AnyView(MapPreviewCard(placeID: place.placeID)))]
    }

    private func words(in image: UIImage) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: try XCTUnwrap(image.cgImage)).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
    }

    /// Reads the drawn screen, so a name cut off for any reason fails.
    func testNamesAreNeverCutShort() async throws {
        for name in ["Nine Lanterns Noodle Bar", "Smokestack Sandwich Company of the Outer Sunset"] {
            let (model, visit) = try await feed(named: name)
            let views = views(visit, model)
            for width in [375, 402] as [CGFloat] {
                let image = try await render(VStack(spacing: 24) { ForEach(views, id: \.name) { $0.view } }, model: model, width: width)
                let seen = try words(in: image).split(separator: " ")
                // Short words are easily misread ("of" as "or").
                for word in name.split(separator: " ") where word.count > 3 {
                    XCTAssertEqual(seen.filter { $0 == word }.count, views.count, "\(word) at \(Int(width)): \(seen.joined(separator: " "))")
                }
            }
        }
    }

    /// A scoring system's name is the user's own, and can be long too.
    func testALongSystemNameLeavesRoomForTheRestaurant() async throws {
        let name = "Smokestack Sandwich Company of the Outer Sunset"
        let (model, visit) = try await feed(named: name)
        let place = try XCTUnwrap(model.place(for: visit.restaurantID))
        let general = try XCTUnwrap(model.systems[StarterSystems.general])
        var draft = general.editableDraft(currentVersion: try XCTUnwrap(model.currentVersion(of: general)))
        draft.name = "Weeknight Neighbourhood Dinner Spots"
        let system = try await model.publishSystem(draft, for: general)
        let version = try XCTUnwrap(model.currentVersion(of: system))
        let scores = Dictionary(uniqueKeysWithValues: version.criteria.map { ($0.id, $0.maxPoints) })
        _ = try await model.saveVisit(existing: nil, place: place, details: VisitDetails(),
                                      rating: RatingInput(versionID: version.id, scores: scores, complete: true))
        let image = try await render(VStack(spacing: 24) {
            PlaceRow(place: place, originName: "")
            MapPreviewCard(placeID: place.placeID, close: {})
        }, model: model, width: 375)
        let seen = try words(in: image).split(separator: " ")
        for word in name.split(separator: " ") where word.count > 3 {
            XCTAssertEqual(seen.filter { $0 == word }.count, 2, "\(word): \(seen.joined(separator: " "))")
        }
    }

    /// The tightest search result: a photo, a total and the bookmark all share the row.
    func testAResultWithAPhotoKeepsWordsWhole() async throws {
        let name = "Smokestack Dumpling Almanac"
        let (model, visit) = try await feed(named: name)
        let place = try XCTUnwrap(model.place(for: visit.restaurantID))
        let version = try XCTUnwrap(model.systems[StarterSystems.fineDining].flatMap(model.currentVersion(of:)))
        let scores = Dictionary(uniqueKeysWithValues: version.criteria.map { ($0.id, $0.maxPoints) })
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 60, height: 60)).jpegData(withCompressionQuality: 0.8) {
            UIColor.orange.setFill()
            $0.fill(CGRect(x: 0, y: 0, width: 60, height: 60))
        }
        _ = try await model.saveVisit(existing: nil, place: place, details: VisitDetails(),
                                      rating: RatingInput(versionID: version.id, scores: scores, complete: true), newPhotos: [photo])
        XCTAssertNotNil(PlaceScore.photo(in: model, placeID: place.placeID))
        let image = try await render(PlaceRow(place: place, originName: "").padding(.horizontal, 18), model: model, width: 375)
        let seen = try words(in: image).split(separator: " ")
        for word in name.split(separator: " ") {
            XCTAssertTrue(seen.contains(word), "\(word): \(seen.joined(separator: " "))")
        }
    }

    func testNamesBreakOnlyWhereALineCan() {
        XCTAssertEqual(PlaceName.pieces(of: "Olive & Thistle"), ["Olive", "&", "Thistle"])
        XCTAssertEqual(PlaceName.pieces(of: "寿司銀座"), ["寿", "司", "銀", "座"])
        XCTAssertEqual(PlaceName.pieces(of: ""), [])
    }
}
