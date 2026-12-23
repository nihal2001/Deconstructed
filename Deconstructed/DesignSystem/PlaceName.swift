import SwiftUI

/// A restaurant's name, always shown in full. It takes the largest of `sizes` that keeps every
/// word whole and the name within about `lines` lines; at the smallest size it wraps as far as it
/// needs to. It never ends in "…", even when the views around it are short of height.
struct PlaceName: View {
    var name: String
    var sizes: [CGFloat]
    var weight: Font.Weight = .bold
    var style: Font.TextStyle
    var lines: CGFloat = 2

    init(_ name: String, sizes: [CGFloat], weight: Font.Weight = .bold, relativeTo style: Font.TextStyle, lines: CGFloat = 2) {
        self.name = name
        self.sizes = sizes
        self.weight = weight
        self.style = style
        self.lines = lines
    }

    var body: some View {
        // One piece to a line, so the text is as wide as its widest piece.
        let pieces = Self.pieces(of: name).joined(separator: "\n")
        ViewThatFits(in: .horizontal) {
            ForEach(sizes, id: \.self) { size in
                NameLayout(lines: lines) {
                    Text(name)
                    Text(pieces).hidden().accessibilityHidden(true)
                }
                .font(.display(size: size, weight: weight, relativeTo: style))
            }
        }
        .foregroundStyle(Theme.ink)
        .lineLimit(nil)
        .multilineTextAlignment(.leading)
    }

    /// The parts a line can't break inside: words, or single characters in Japanese and Chinese.
    static func pieces(of name: String) -> [String] {
        let text = name as NSString
        let tokenizer = CFStringTokenizerCreate(nil, text, CFRange(location: 0, length: text.length),
                                                kCFStringTokenizerUnitLineBreak, nil)
        var pieces: [String] = []
        while !CFStringTokenizerAdvanceToNextToken(tokenizer).isEmpty {
            let range = CFStringTokenizerGetCurrentTokenRange(tokenizer)
            let piece = text.substring(with: NSRange(location: range.location, length: range.length))
            pieces.append(piece.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return pieces
    }
}

/// Lays out a name, with its pieces along only to be measured. The ideal width is the
/// narrowest the name reads well at, which is what `ViewThatFits` compares with the space.
private struct NameLayout: Layout {
    var lines: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let width = proposal.width else {
            // Lines never fill completely, so the name needs a little more than its even share.
            let share = subviews[0].sizeThatFits(.unspecified).width * (lines > 1 ? 1.15 : 1) / lines
            let ideal = max(subviews[1].sizeThatFits(.unspecified).width, share).rounded(.up)
            return size(of: subviews[0], width: ideal)
        }
        return size(of: subviews[0], width: width)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews {
            subview.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }

    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
                           subviews: Subviews, cache: inout ()) -> CGFloat? {
        bounds.minY + subviews[0].dimensions(in: ProposedViewSize(width: bounds.width, height: nil))[guide]
    }

    /// The height is always the name's own, whatever height is on offer.
    private func size(of name: LayoutSubview, width: CGFloat) -> CGSize {
        name.sizeThatFits(ProposedViewSize(width: width, height: nil))
    }
}

/// As wide as its content wants to be, up to `width`, where the content wraps instead.
struct CappedWidth: Layout {
    var width: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else { return .zero }
        let ideal = content.sizeThatFits(.unspecified)
        return ideal.width <= width ? ideal : content.sizeThatFits(ProposedViewSize(width: width, height: nil))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}
