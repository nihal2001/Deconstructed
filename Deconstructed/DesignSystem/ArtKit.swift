import SwiftUI

/// The cut-paper artwork drawn in the design mockups, shipped as path data (ArtKit.json): the
/// dish illustrations and the pen ring. The paths use only M, L, C, Q and Z, in absolute
/// coordinates inside each drawing's box.
enum ArtKit {
    struct Shape {
        let path: Path
        let fill: Color?
        let stroke: Color?
        let width: CGFloat
        let opacity: Double
    }

    struct Drawing {
        let box: CGRect
        let shapes: [Shape]
    }

    /// A dish by key, parsed the first time it is drawn.
    static func dish(_ key: String) -> Drawing? {
        lock.lock(); defer { lock.unlock() }
        if let ready = parsedDishes[key] { return ready }
        guard let raw = file?.dishes[key] else { return nil }
        let drawing = Drawing(box: box(raw.box), shapes: raw.shapes.map { shape in
            Shape(path: SVGPath.parse(shape.d), fill: color(shape.fill), stroke: color(shape.stroke),
                  width: CGFloat(shape.width ?? 0), opacity: shape.opacity ?? 1)
        })
        parsedDishes[key] = drawing
        return drawing
    }

    /// Every dish, parsed now. For tests.
    static var dishes: [String: Drawing] {
        Dictionary(uniqueKeysWithValues: (file?.dishes.keys.map { $0 } ?? []).compactMap { key in dish(key).map { (key, $0) } })
    }

    /// The pen ring: watercolour stains under one ink loop. Small, and drawn on almost every
    /// screen, so it is ready before anything else.
    static let ringStains: Drawing = ring.stains
    static let ringStroke: Drawing = ring.stroke

    private struct File: Decodable {
        struct DrawnShape: Decodable { let d: String; let fill: String?; let stroke: String?; let width: Double?; let opacity: Double? }
        struct Dish: Decodable { let box: String; let shapes: [DrawnShape] }
        struct RingShape: Decodable { let d: String; let opacity: Double? }
        struct Ring: Decodable { let box: String; let stains: [RingShape]; let strokes: [RingShape] }
        let dishes: [String: Dish]
        let ring: Ring
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var parsedDishes: [String: Drawing] = [:]

    private static let file: File? = {
        guard let url = Bundle.main.url(forResource: "ArtKit", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(File.self, from: data)
    }()

    private static let ring: (stains: Drawing, stroke: Drawing) = {
        guard let ring = file?.ring else {
            let empty = Drawing(box: CGRect(x: 0, y: 0, width: 50, height: 50), shapes: [])
            return (empty, empty)
        }
        let ringBox = box(ring.box)
        let stains = Drawing(box: ringBox, shapes: ring.stains.map {
            Shape(path: SVGPath.parse($0.d), fill: .black, stroke: nil, width: 0, opacity: $0.opacity ?? 1)
        })
        let stroke = Drawing(box: ringBox, shapes: ring.strokes.map {
            Shape(path: SVGPath.parse($0.d), fill: .black, stroke: nil, width: 0, opacity: $0.opacity ?? 1)
        })
        return (stains, stroke)
    }()

    private static func box(_ text: String) -> CGRect {
        let n = text.split(separator: " ").compactMap { Double($0) }
        guard n.count == 4 else { return CGRect(x: 0, y: 0, width: 300, height: 300) }
        return CGRect(x: n[0], y: n[1], width: n[2], height: n[3])
    }

    private static func color(_ hex: String?) -> Color? {
        guard let hex, hex.hasPrefix("#"), hex.count == 7, let value = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        return Color(hex: value)
    }
}

/// Reads the absolute M, L, C, Q and Z commands of an SVG path.
enum SVGPath {
    static func parse(_ d: String) -> Path {
        var path = Path()
        var tokens: [Substring] = []
        var number = ""
        func flush() { if !number.isEmpty { tokens.append(Substring(number)); number = "" } }
        for ch in d {
            if "MLCQZ".contains(ch) { flush(); tokens.append(Substring(String(ch))) }
            else if ch == " " || ch == "," { flush() }
            else if ch == "-" && !number.isEmpty && !number.hasSuffix("e") { flush(); number.append(ch) }
            else { number.append(ch) }
        }
        flush()
        var i = 0, command: Character = "M"
        func value() -> CGFloat { defer { i += 1 }; return i < tokens.count ? CGFloat(Double(tokens[i]) ?? 0) : 0 }
        func point() -> CGPoint { let x = value(); return CGPoint(x: x, y: value()) }
        while i < tokens.count {
            if let first = tokens[i].first, "MLCQZ".contains(first) { command = first; i += 1 }
            switch command {
            case "M": path.move(to: point()); command = "L"
            case "L": path.addLine(to: point())
            case "C": let c1 = point(), c2 = point(); path.addCurve(to: point(), control1: c1, control2: c2)
            case "Q": let c = point(); path.addQuadCurve(to: point(), control: c)
            case "Z": path.closeSubpath()
            default: i += 1
            }
        }
        return path
    }
}

/// Draws an ArtKit drawing scaled to fit its frame, centred.
struct ArtCanvas: View {
    let drawing: ArtKit.Drawing
    /// Recolours every shape: a dish cut from one sheet of paper.
    var tint: Color? = nil
    /// The width of a pale paper edge cut round the whole drawing, like a sticker's.
    var edge: CGFloat = 0

    var body: some View {
        Canvas { context, size in
            let box = drawing.box
            let scale = min((size.width - edge * 2) / box.width, (size.height - edge * 2) / box.height)
            guard scale > 0 else { return }
            context.translateBy(x: (size.width - box.width * scale) / 2, y: (size.height - box.height * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -box.minX, y: -box.minY)
            if edge > 0 {
                // Every shape swollen by the edge's width, in one colour, under the drawing.
                for shape in drawing.shapes {
                    context.stroke(shape.path, with: .color(Theme.pale),
                                   style: StrokeStyle(lineWidth: shape.width + edge * 2 / scale, lineCap: .round, lineJoin: .round))
                }
            }
            for shape in drawing.shapes {
                var layer = context
                layer.opacity = shape.opacity
                if let fill = shape.fill { layer.fill(shape.path, with: .color(tint ?? fill)) }
                if let stroke = shape.stroke, shape.width > 0 {
                    layer.stroke(shape.path, with: .color(tint ?? stroke),
                                 style: StrokeStyle(lineWidth: shape.width, lineCap: .round, lineJoin: .round))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// A famous dish, cut from paper: the restaurant's own signature, the same on every visit
/// whatever the score.
struct DishArt: View {
    let key: String
    var tint: Color? = nil

    var body: some View {
        if let drawing = ArtKit.dish(key) {
            ArtCanvas(drawing: drawing, tint: tint)
        }
    }
}

enum Dish {
    /// The dish that stands for a place, from its cuisine (or, failing that, its name). Nil
    /// when nothing fits: a place without a matching dish shows none rather than a wrong one.
    static func key(cuisine: String?, name: String = "") -> String? {
        let text = ((cuisine ?? "") + " " + name).lowercased()
        let table: [(String, [String])] = [
            ("ramen", ["ramen", "noodle", "udon", "soba", "pho"]),
            ("nigiri", ["sushi", "omakase", "izakaya", "japanese"]),
            ("yellowtail", ["peruvian", "ceviche", "nikkei", "crudo", "seafood", "raw bar"]),
            ("tacos", ["taco", "mexican", "taqueria", "burrito"]),
            ("pizza", ["pizza", "pizzeria", "neapolitan"]),
            ("spaghetti", ["italian", "pasta", "trattoria", "osteria"]),
        ]
        return table.first { _, words in words.contains { text.contains($0) } }?.0
    }
}

/// The pen ring that marks anything selected: a loose ink loop over a watercolour wash. The
/// wash takes `stain`; the loop takes `ink`. Square by default; `stretch` lets it run wide
/// round a word.
struct PenRing: View {
    var stain: Color? = Theme.pale
    var ink: Color = Theme.ink
    var stretch = false

    var body: some View {
        GeometryReader { geo in
            let box = ArtKit.ringStroke.box
            let sx = geo.size.width / box.width, sy = geo.size.height / box.height
            let s = min(sx, sy)
            let (scaleX, scaleY) = stretch ? (sx, sy) : (s, s)
            let transform = CGAffineTransform(translationX: (geo.size.width - box.width * scaleX) / 2,
                                              y: (geo.size.height - box.height * scaleY) / 2)
                .scaledBy(x: scaleX, y: scaleY)
            ZStack {
                if let stain {
                    ForEach(Array(ArtKit.ringStains.shapes.enumerated()), id: \.offset) { _, shape in
                        shape.path.applying(transform).fill(stain.opacity(shape.opacity))
                    }
                    .blur(radius: 1.2)
                }
                ForEach(Array(ArtKit.ringStroke.shapes.enumerated()), id: \.offset) { _, shape in
                    shape.path.applying(transform).fill(ink.opacity(shape.opacity))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct PenRingModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var selected: Bool
    var stain: Color?
    var ink: Color
    var inset: EdgeInsets
    var stretch: Bool

    func body(content: Content) -> some View {
        content.background {
            if selected {
                PenRing(stain: stain, ink: ink, stretch: stretch)
                    .padding(EdgeInsets(top: -inset.top, leading: -inset.leading, bottom: -inset.bottom, trailing: -inset.trailing))
                    // Drawn on with a little spring; with Reduce Motion it just fades in.
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.6).combined(with: .opacity))
            }
        }
    }
}

extension View {
    /// Circles this view with the pen ring when `selected`. `inset` widens the ring past the
    /// view's edges; round words, pass a wide horizontal inset so the loop's tail clears the text.
    func penRing(_ selected: Bool, stain: Color? = Theme.pale, ink: Color = Theme.ink,
                 inset: EdgeInsets = EdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6), stretch: Bool = false) -> some View {
        modifier(PenRingModifier(selected: selected, stain: stain, ink: ink, inset: inset, stretch: stretch))
    }
}
