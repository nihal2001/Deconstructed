import XCTest
@testable import Deconstructed

/// Trying again after something failed part way must carry on, not start over or leave copies.
@MainActor
final class RecoveryTests: XCTestCase {
    private func signedIn() async throws -> AppModel {
        let model = AppModel(environment: .ephemeralDemo())
        try await model.signInDemo()
        try await model.acceptTerms()
        return model
    }

    func testRetryingAPartlySavedVisitDoesNotCreateAnother() async throws {
        let model = try await signedIn()
        let place = try XCTUnwrap(DemoCatalog.restaurant(placeID: "demo-miso-hour")).place
        let version = try XCTUnwrap(model.defaultSystem.flatMap(model.currentVersion(of:)))
        let scores = Dictionary(uniqueKeysWithValues: version.criteria.map { ($0.id, $0.maxPoints) })
        let rating = RatingInput(versionID: version.id, scores: scores, complete: true)
        let before = model.visits.count
        var photos = [Data([1]), Data([2])]
        var stored: Visit?

        // The connection drops once the first photo is up.
        await assertThrows(try await model.saveVisit(existing: nil, place: place, details: VisitDetails(), rating: rating,
                                                     newPhotos: photos) { progress in
            switch progress {
            case .stored(let visit): stored = visit
            case .uploadedPhoto:
                photos.removeFirst()
                model.environment.demoControls.simulateOffline = true
            }
        })
        XCTAssertEqual(photos, [Data([2])])
        XCTAssertEqual(stored?.photos.count, 1)

        model.environment.demoControls.simulateOffline = false
        let saved = try await model.saveVisit(existing: stored, place: place, details: VisitDetails(), rating: rating, newPhotos: photos)
        XCTAssertEqual(model.visits.count, before + 1)
        XCTAssertEqual(saved.photos.count, 2)
        XCTAssertTrue(saved.isCompleted)
    }

    func testOneMissingPlaceDoesNotStopTheOthersLoading() async throws {
        let model = try await signedIn()
        let missing = await model.ensurePlace("demo-closed-for-good")
        XCTAssertNil(missing)
        XCTAssertNil(model.placeLoadError)
        XCTAssertEqual(model.loadError(placeID: "demo-closed-for-good"), .notFound)
        let other = await model.ensurePlace("demo-miso-hour")
        XCTAssertEqual(other?.name, "Miso Hour")
    }

    func testRetryingToActivateASystemReusesItsDraft() async throws {
        let model = try await signedIn()
        let general = try XCTUnwrap(model.systems[StarterSystems.general])
        var draft = general.editableDraft(currentVersion: model.currentVersion(of: general))
        draft.name = "My General"
        let before = model.mySystems.count
        let copy = try await model.saveSystemDraft(draft, for: general)

        draft.criteria[0].levels[0].detail = "kys"
        await assertThrows(try await model.publishSystem(draft, for: general, into: copy))
        draft.criteria[0].levels[0].detail = "Sent back."
        let published = try await model.publishSystem(draft, for: general, into: copy)

        XCTAssertEqual(published.id, copy.id)
        XCTAssertEqual(model.mySystems.count, before + 1)
        XCTAssertTrue(model.isArchived(general), "the standard one is still put away")
        XCTAssertEqual(model.defaultSystem?.id, copy.id, "and the default still moves across")
    }

    func testLoweringAMaximumByMistakeKeepsTheDescription() {
        var criterion = Criterion(id: UUID(), name: "Food", guidance: "", maxPoints: 2, levels: [
            ScoreLevel(points: 0, label: "Poor", detail: "Bad."), ScoreLevel(points: 1, label: "Fine", detail: "OK."),
            ScoreLevel(points: 2, label: "Great", detail: "Superb."),
        ])
        var removed: [Int: ScoreLevel] = [:]
        criterion.setMaxPoints(1, restoring: &removed)
        XCTAssertEqual(criterion.levels.count, 2)
        criterion.setMaxPoints(3, restoring: &removed)
        XCTAssertEqual(criterion.level(for: 2)?.detail, "Superb.")
        XCTAssertEqual(criterion.level(for: 3)?.detail, "")
        XCTAssertTrue(criterion.needsLevelReview, "the numbers still mean something different now")
    }
}
