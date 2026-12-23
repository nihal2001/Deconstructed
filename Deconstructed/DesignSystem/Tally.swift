import SwiftUI

/// Scores as a tally: one hand-cut mark per point, every mark the same size on every screen, so
/// a 4 always looks like a 4. Earned points take the criterion's colour; missed points keep
/// their place in faint ink.
enum TallyMetrics {
    /// The distance from one mark to the next.
    static let pitch: CGFloat = 14
    static let markWidth: CGFloat = 10
    static let height: CGFloat = 24
    /// The gap between criteria in a whole-score strip.
    static let groupGap: CGFloat = 8

    static func width(max: Int) -> CGFloat {
        max <= 0 ? 0 : CGFloat(max - 1) * pitch + markWidth + 1
    }
}

/// One hand-cut mark: a slightly crooked quad, the same shape every time for the same slot.
struct TallyMark: Shape {
    var seed: Int

    func path(in rect: CGRect) -> Path {
        var g = SplitMix(seed: UInt64(truncatingIfNeeded: seed &* 2_654_435_761 &+ 97))
        func j(_ k: CGFloat) -> CGFloat { (CGFloat(g.next()) - 0.5) * k }
        let sx = rect.width / 10, sy = rect.height / 24
        let points = [CGPoint(x: j(2), y: 2 + j(4)), CGPoint(x: 9 + j(2), y: 3 + j(4)),
                      CGPoint(x: 10 + j(3), y: 21 + j(4)), CGPoint(x: 1 + j(3), y: 22 + j(3))]
        var path = Path()
        path.addLines(points.map { CGPoint(x: rect.minX + $0.x * sx, y: rect.minY + $0.y * sy) })
        path.closeSubpath()
        return path
    }
}

/// A small deterministic random source, so marks keep their shape between launches.
struct SplitMix {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> Double {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE5_E9B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Double((z ^ (z >> 31)) >> 11) / Double(1 << 53)
    }
}

/// One criterion's tally: `max` marks, the first `points` in `color`. Nil points (not scored
/// yet) draws every mark faint.
struct TallyRow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let points: Int?
    let max: Int
    let color: Color
    /// Keeps a criterion's marks the same shape wherever its row appears.
    var slot: Int = 0

    var body: some View {
        HStack(spacing: TallyMetrics.pitch - TallyMetrics.markWidth) {
            ForEach(0..<Swift.max(max, 0), id: \.self) { n in
                TallyMark(seed: slot * 31 + n)
                    .fill(n < (points ?? 0) ? color : Theme.missedMark)
                    .frame(width: TallyMetrics.markWidth, height: TallyMetrics.height)
                    .animation(reduceMotion ? nil : Motion.fill(n), value: points)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A whole score in one strip, grouped by criterion, missed points faint.
struct TallyStrip: View {
    struct Part: Identifiable {
        let id: Int
        let points: Int?
        let max: Int
    }

    let parts: [Part]

    var body: some View {
        HStack(spacing: TallyMetrics.groupGap) {
            ForEach(parts) { part in
                TallyRow(points: part.points, max: part.max, color: Theme.criterionColor(part.id), slot: part.id)
            }
        }
        .accessibilityHidden(true)
    }
}
