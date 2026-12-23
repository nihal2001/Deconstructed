import XCTest
import SwiftUI
@testable import Deconstructed

/// The cut-paper art ships as path data. Every drawing must load, and every path must parse to
/// something that sits inside its drawing's box.
@MainActor
final class ArtKitTests: XCTestCase {
    func testEveryDishLoadsAndStaysInItsBox() {
        let keys = ["yellowtail", "ramen", "pizza", "tacos", "nigiri", "spaghetti"]
        for key in keys {
            guard let dish = ArtKit.dishes[key] else { return XCTFail("\(key) is missing from ArtKit.json") }
            XCTAssertFalse(dish.shapes.isEmpty, "\(key) has no shapes")
            let slack = dish.box.insetBy(dx: -dish.box.width * 0.1, dy: -dish.box.height * 0.1)
            for (index, shape) in dish.shapes.enumerated() {
                let bounds = shape.path.boundingRect
                XCTAssertFalse(bounds.isEmpty && bounds.width == 0 && bounds.height == 0, "\(key) shape \(index) parsed empty")
                XCTAssertTrue(slack.contains(bounds), "\(key) shape \(index) at \(bounds) falls outside \(dish.box)")
                XCTAssertTrue(shape.fill != nil || shape.stroke != nil, "\(key) shape \(index) has no colour")
            }
        }
    }

    func testThePenRingLoads() {
        XCTAssertFalse(ArtKit.ringStroke.shapes.isEmpty)
        XCTAssertFalse(ArtKit.ringStains.shapes.isEmpty)
        let box = ArtKit.ringStroke.box.insetBy(dx: -10, dy: -10)
        for shape in ArtKit.ringStroke.shapes + ArtKit.ringStains.shapes {
            XCTAssertTrue(box.contains(shape.path.boundingRect))
        }
    }

    func testThePathReaderHandlesEveryCommand() {
        let path = SVGPath.parse("M0 0L10 0C10 5 5 10 0 10Q-5 5 0 0ZM20 20L30 30")
        XCTAssertEqual(path.boundingRect.minX, -2.5, accuracy: 0.5)
        XCTAssertEqual(path.boundingRect.maxX, 30, accuracy: 0.01)
        XCTAssertEqual(path.boundingRect.maxY, 30, accuracy: 0.01)
    }

    func testDishesFollowCuisineAndNeverGuess() {
        XCTAssertEqual(Dish.key(cuisine: "Ramen"), "ramen")
        XCTAssertEqual(Dish.key(cuisine: "Peruvian"), "yellowtail")
        XCTAssertEqual(Dish.key(cuisine: "Tacos"), "tacos")
        XCTAssertEqual(Dish.key(cuisine: "Neapolitan pizza"), "pizza")
        XCTAssertEqual(Dish.key(cuisine: "Izakaya"), "nigiri")
        XCTAssertEqual(Dish.key(cuisine: "Italian"), "spaghetti")
        XCTAssertNil(Dish.key(cuisine: "Bakery"))
        XCTAssertNil(Dish.key(cuisine: nil))
    }

    func testTallyWidthsAreFixedPerPoint() {
        XCTAssertEqual(TallyMetrics.width(max: 1), TallyMetrics.markWidth + 1)
        XCTAssertEqual(TallyMetrics.width(max: 5) - TallyMetrics.width(max: 4), TallyMetrics.pitch)
    }
}
