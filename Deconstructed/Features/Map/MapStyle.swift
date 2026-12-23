import GoogleMaps
import MapKit
import SwiftUI
import UIKit

/// The look of the Map tab: cut paper. Cream streets run between soft blocks in a shade or two
/// darker, water is the blue of Rankings and parks the mint of Friends. Land, water, parks,
/// roads and place names stay; everything else goes (businesses, landmarks, transit, road
/// shields, indoor maps), so the only places on the map are the app's own pins.
///
/// Map styles take opaque colours, so tints are flattened to single values.
enum MapStyle {
    // MARK: Palette, as the map uses it

    /// The map's own ground: cream paper.
    private static let paper: UInt32 = Ground.map.hex

    static let land = mix(0xF2C48E, 0.38, over: paper)
    static let buildings = mix(0xF2C48E, 0.6, over: paper)
    static let water = hex(Ground.rank.hex)
    static let parks = hex(Ground.friends.hex)
    static let localRoads = hex(Theme.paleHex) // the cream lanes between the blocks
    static let arterialRoads = mix(0xFFFFFF, 0.45, over: Theme.paleHex)
    static let highways = mix(Theme.amberHex, 0.22, over: Theme.paleHex)
    static let borders = mix(Theme.inkHex, 0.25, over: paper)
    static let cityLabels = hex(Theme.inkHex)
    static let areaLabels = mix(Theme.inkHex, 0.62, over: paper)
    static let roadLabels = mix(Theme.inkHex, 0.5, over: paper)
    static let waterLabels = mix(Theme.cobaltHex, 0.7, over: Theme.inkHex)
    static let halo = hex(Theme.paleHex)

    // MARK: Google (live)

    static let google: GMSMapStyle? = {
        let rules: [[String: Any]] = [
            // Base: everything is land-coloured and unlabelled until a rule below says otherwise.
            rule(element: "geometry", ["color": land]),
            rule(element: "labels.icon", ["visibility": "off"]),
            rule(element: "labels.text.fill", ["color": areaLabels]),
            rule(element: "labels.text.stroke", ["color": halo]),

            // Points of interest and transit are hidden; park shapes stay as green space.
            rule("poi", ["visibility": "off"]),
            rule("poi.park", element: "geometry", ["visibility": "on"], ["color": parks]),
            rule("transit", ["visibility": "off"]),

            rule("water", element: "geometry", ["color": water]),
            rule("water", element: "labels.text.fill", ["color": waterLabels]),
            rule("landscape.man_made", element: "geometry", ["color": buildings]),

            // Streets are cream lanes; highways a touch of amber. Names are soft and never shielded.
            rule("road", element: "geometry.stroke", ["visibility": "off"]),
            rule("road.local", element: "geometry.fill", ["color": localRoads]),
            rule("road.arterial", element: "geometry.fill", ["color": arterialRoads]),
            rule("road.highway", element: "geometry.fill", ["color": highways]),
            rule("road", element: "labels.text.fill", ["color": roadLabels]),

            // Place names: cities strongest, then regions, then neighbourhoods.
            rule("administrative", element: "geometry.stroke", ["color": borders]),
            rule("administrative.land_parcel", ["visibility": "off"]),
            rule("administrative.locality", element: "labels.text.fill", ["color": cityLabels]),
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: rules),
              let json = String(data: data, encoding: .utf8) else { return nil }
        return try? GMSMapStyle(jsonString: json)
    }()

    static func apply(to map: GMSMapView) {
        map.mapStyle = google
        map.backgroundColor = UIColor(hex: Ground.map.hex) // no grey flash before tiles load
        map.overrideUserInterfaceStyle = .light // dark Google logo on the light map
        map.isIndoorEnabled = false
        map.settings.indoorPicker = false
    }

    // MARK: Apple (demo)

    /// MapKit can't be recoloured, so the demo uses Apple's light map without points of
    /// interest, with a cream wash laid between the roads and the labels to warm it to paper.
    static func apply(to map: MKMapView) {
        let configuration = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .default)
        configuration.pointOfInterestFilter = .excludingAll // keep real businesses out of a fictional demo
        configuration.showsTraffic = false
        map.preferredConfiguration = configuration
        map.overrideUserInterfaceStyle = .light
        map.addOverlay(Wash(), level: .aboveRoads)
    }

    /// A world-sized overlay; its renderer tints whatever lies beneath it.
    final class Wash: NSObject, MKOverlay {
        let coordinate = CLLocationCoordinate2D(latitude: 0, longitude: 0)
        let boundingMapRect = MKMapRect.world

        static func renderer(for wash: Wash) -> MKOverlayRenderer {
            let renderer = Renderer(overlay: wash)
            renderer.alpha = 0.42
            return renderer
        }

        private final class Renderer: MKOverlayRenderer {
            override func draw(_ mapRect: MKMapRect, zoomScale: MKZoomScale, in context: CGContext) {
                context.setFillColor(UIColor(hex: 0xF7D9B0).cgColor)
                context.fill(rect(for: mapRect))
            }
        }
    }

    // MARK: Pins

    /// The visible disc of a pin, by kind. A scored place is a dark aubergine disc with its total
    /// in pale; a place you haven't scored is a small pale disc ringed in ink.
    static func discDiameter(for pin: MapPin) -> CGFloat {
        switch pin.kind {
        case .visited: 30
        case .wantToTry: 24
        case .result: 20
        }
    }

    /// The badge's square: room for a fair tap and the paper drop, and when selected for the
    /// pen ring too. The disc stays centred, so the centre anchor holds either way.
    static func badgeSize(for pin: MapPin, selected: Bool) -> CGFloat {
        let diameter = discDiameter(for: pin)
        return selected ? diameter * 2.3 + 8 : max(diameter + 12, 40)
    }

    /// A pin as cut paper. Visited: a dark disc with the score (or a check while it has none).
    /// Want to try: a pale disc with a small bookmark. A search result: a plain pale disc. Each
    /// casts a flat paper drop. The selected pin is circled by the pen ring.
    static func badge(for pin: MapPin, selected: Bool) -> UIImage {
        let diameter = discDiameter(for: pin)
        let side = badgeSize(for: pin, selected: selected)
        let night = UIColor(hex: Theme.inkHex), pale = UIColor(hex: Theme.paleHex)
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { context in
            let cg = context.cgContext
            let circle = CGRect(x: (side - diameter) / 2, y: (side - diameter) / 2, width: diameter, height: diameter)

            // The ring's loop spans about two thirds of its box, so the box runs well past the disc.
            if selected { drawPenRing(in: circle.insetBy(dx: -diameter * 0.65, dy: -diameter * 0.65), context: cg) }

            // The paper drop: the same disc in faint ink, a little lower.
            night.withAlphaComponent(0.18).setFill()
            UIBezierPath(ovalIn: circle.offsetBy(dx: 0, dy: 2)).fill()

            switch pin.kind {
            case .visited:
                night.setFill()
                UIBezierPath(ovalIn: circle).fill()
                if let score = pin.score {
                    drawText("\(score)", in: circle, size: diameter * 0.5, color: pale)
                } else {
                    drawSymbol("checkmark", in: circle, size: diameter * 0.36, color: pale)
                }
            case .wantToTry, .result:
                pale.setFill()
                UIBezierPath(ovalIn: circle).fill()
                night.setStroke()
                let edge = UIBezierPath(ovalIn: circle.insetBy(dx: 0.9, dy: 0.9))
                edge.lineWidth = 1.8
                edge.stroke()
                if pin.kind == .wantToTry {
                    drawSymbol("bookmark.fill", in: circle, size: diameter * 0.36, color: night)
                }
            }
        }
    }

    /// Several restaurants too close to tell apart: a little stack of pale paper discs with the
    /// count in ink, so it never reads as a score.
    static func clusterBadge(count: Int) -> UIImage {
        let diameter: CGFloat = 34
        let side: CGFloat = diameter + 12
        let night = UIColor(hex: Theme.inkHex), pale = UIColor(hex: Theme.paleHex)
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { _ in
            let front = CGRect(x: 4, y: 6, width: diameter, height: diameter)
            let back = front.offsetBy(dx: 5, dy: -4)
            for (index, disc) in [back, front].enumerated() {
                night.withAlphaComponent(0.18).setFill()
                UIBezierPath(ovalIn: disc.offsetBy(dx: 0, dy: 2)).fill()
                pale.setFill()
                UIBezierPath(ovalIn: disc).fill()
                night.withAlphaComponent(index == 0 ? 0.55 : 1).setStroke()
                let edge = UIBezierPath(ovalIn: disc.insetBy(dx: 1, dy: 1))
                edge.lineWidth = 2
                edge.stroke()
            }
            drawText("\(count)", in: front, size: 15, color: night)
        }
    }

    /// The pen ring from the art kit, fitted square into `rect`: a pale wash under one ink loop.
    private static func drawPenRing(in rect: CGRect, context: CGContext) {
        let box = ArtKit.ringStroke.box
        guard box.width > 0, box.height > 0 else { return }
        let scale = min(rect.width / box.width, rect.height / box.height)
        let transform = CGAffineTransform(translationX: rect.midX - box.midX * scale, y: rect.midY - box.midY * scale)
            .scaledBy(x: scale, y: scale)
        let pale = UIColor(hex: Theme.paleHex), ink = UIColor(hex: Theme.inkHex)
        for shape in ArtKit.ringStains.shapes {
            context.addPath(shape.path.applying(transform).cgPath)
            context.setFillColor(pale.withAlphaComponent(shape.opacity).cgColor)
            context.fillPath()
        }
        for shape in ArtKit.ringStroke.shapes {
            context.addPath(shape.path.applying(transform).cgPath)
            context.setFillColor(ink.withAlphaComponent(shape.opacity).cgColor)
            context.fillPath()
        }
    }

    /// A number in Bricolage at a fixed size, centred in `rect`. Pins don't grow with Dynamic Type.
    private static func drawText(_ text: String, in rect: CGRect, size: CGFloat, color: UIColor) {
        let font = Bricolage.uiFont(size: size, weight: 800, relativeTo: .body).withSize(size)
        let string = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
        let bounds = string.size()
        string.draw(at: CGPoint(x: rect.midX - bounds.width / 2, y: rect.midY - bounds.height / 2))
    }

    private static func drawSymbol(_ name: String, in rect: CGRect, size: CGFloat, color: UIColor) {
        let weight = UIImage.SymbolConfiguration(pointSize: size, weight: .bold)
        guard let symbol = UIImage(systemName: name, withConfiguration: weight)?
            .withTintColor(color, renderingMode: .alwaysOriginal) else { return }
        symbol.draw(at: CGPoint(x: rect.midX - symbol.size.width / 2, y: rect.midY - symbol.size.height / 2))
    }

    // MARK: Helpers

    private static func rule(_ feature: String? = nil, element: String? = nil, _ stylers: [String: String]...) -> [String: Any] {
        var rule: [String: Any] = ["stylers": stylers]
        rule["featureType"] = feature
        rule["elementType"] = element
        return rule
    }

    private static func hex(_ value: UInt32) -> String {
        String(format: "#%06X", value)
    }

    /// `color` at `opacity` over `base`, as one opaque colour.
    private static func mix(_ color: UInt32, _ opacity: Double, over base: UInt32) -> String {
        func channel(_ shift: UInt32) -> UInt32 {
            let top = Double((color >> shift) & 0xFF), bottom = Double((base >> shift) & 0xFF)
            return UInt32((bottom + (top - bottom) * opacity).rounded())
        }
        return hex(channel(16) << 16 | channel(8) << 8 | channel(0))
    }
}
