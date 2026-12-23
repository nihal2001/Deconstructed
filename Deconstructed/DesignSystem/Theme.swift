import SwiftUI
import UIKit

/// Palette and type for the app: cut paper.
///
/// Every area of the app sits on its own bright paper ground: lilac for a restaurant, peach
/// for Discover, cream for the map, blue for Rankings, mint for Friends, pink for Profile.
/// Content lies flat on the ground, split by thin rules rather than boxed in panels. Ink is a
/// deep aubergine; actions are dark pills. Scores are tally marks, one hand-cut mark per point,
/// in the criterion's colour. Anything selected is circled by the same pen ring.
///
/// Text and surfaces are dynamic: a subtree on a dark ground (the aubergine total, the cobalt
/// and green scoring sheets) runs in the dark colour scheme, so ink and rules turn pale on it.
/// The app itself is light only.
enum Theme {
    // Ink and paper
    static let inkHex: UInt32 = 0x1A0F16
    static let paleHex: UInt32 = 0xFFF4E2
    static let inkSoftHex: UInt32 = 0x5F5459
    static let stockHex: UInt32 = Ground.place.hex
    static let steelBottomHex: UInt32 = Ground.place.hex

    // Cut-paper criterion colours (on light grounds), kept under their old names
    static let coralHex: UInt32 = 0xE0301F
    static let cobaltHex: UInt32 = 0x1F2FA8
    static let amberHex: UInt32 = 0xE39B00
    static let aquaHex: UInt32 = 0x00693F
    static let violetHex: UInt32 = 0x6B3FA0
    static let pinkHex: UInt32 = 0xD6307A

    static let coral = Color(hex: coralHex)
    static let cobalt = Color(hex: cobaltHex)
    static let amber = Color(hex: amberHex)
    static let aqua = Color(hex: aquaHex)
    static let violet = Color(hex: violetHex)
    static let pink = Color(hex: pinkHex)

    /// The pale paper: text on dark pills and dark grounds.
    static let pale = Color(hex: paleHex)
    /// The deep aubergine of ink, pills and the total sheet.
    static let night = Color(hex: inkHex)

    // Surfaces
    static let canvas = Color(hex: Ground.place.hex)
    static let canvasGradient = LinearGradient(colors: [canvas, canvas], startPoint: .top, endPoint: .bottom)
    /// A flat paper layer on the ground, for the few things that need a panel.
    static let plate = dynamic(light: UIColor.white.withAlphaComponent(0.3), dark: UIColor.white.withAlphaComponent(0.1))
    /// Sunk wells: search fields, unselected chips, tracks.
    static let fill = dynamic(light: UIColor(hex: inkHex).withAlphaComponent(0.09), dark: UIColor(hex: paleHex).withAlphaComponent(0.12))
    /// Thin rules between rows.
    static let hairline = dynamic(light: UIColor(hex: inkHex).withAlphaComponent(0.16), dark: UIColor(hex: paleHex).withAlphaComponent(0.22))
    /// Edges, where one is still drawn.
    static let rule = hairline
    static let ruleWidth: CGFloat = 1
    /// Shadows are flat paper drops, in ink.
    static let shadowInk = Color(hex: inkHex)

    // Text
    static let ink = dynamic(light: UIColor(hex: inkHex), dark: UIColor(hex: paleHex))
    /// Secondary text: 82% ink on light grounds (4.5:1 on every paper, the vermillion sheet
    /// included), 90% paper on dark ones.
    static let inkSoft = dynamic(light: UIColor(hex: inkHex).withAlphaComponent(0.82), dark: UIColor(hex: paleHex).withAlphaComponent(0.9))
    /// Text on a dark pill.
    static let onTint = dynamic(light: UIColor(hex: paleHex), dark: UIColor(hex: inkHex))

    // Roles
    /// The one interactive colour: ink. Links read as ink with weight, not as blue.
    static let tint = ink
    /// Dark pills: the main action on a screen. Pale on dark grounds.
    static let keyGradient = LinearGradient(colors: [ink, ink], startPoint: .top, endPoint: .bottom)
    /// Done, visited, balanced.
    static let positive = dynamic(light: UIColor(hex: 0x00693F), dark: UIColor(hex: 0x45C886))
    /// Saved / want to try.
    static let saved = ink
    /// Problems and anything that needs attention, including the demo marker. Text-safe on
    /// every light ground.
    static let warning = dynamic(light: UIColor(hex: 0x8A0C08), dark: UIColor(hex: 0xFF9A88))

    /// One colour per criterion, by position, so a criterion keeps its colour everywhere its
    /// score appears: red, blue, amber, green, pink, violet, then round again. Brighter on dark
    /// grounds. Colour is never the only cue: names and numbers sit beside it.
    static let criterionColors: [Color] = [
        dynamic(light: UIColor(hex: 0xE0301F), dark: UIColor(hex: 0xFF8A78)),
        dynamic(light: UIColor(hex: 0x1F2FA8), dark: UIColor(hex: 0x7FB2FF)),
        dynamic(light: UIColor(hex: 0xD18E00), dark: UIColor(hex: 0xFFD430)),
        dynamic(light: UIColor(hex: 0x00693F), dark: UIColor(hex: 0x45C886)),
        dynamic(light: UIColor(hex: 0xD6307A), dark: UIColor(hex: 0xFF8FB1)),
        dynamic(light: UIColor(hex: 0x6B3FA0), dark: UIColor(hex: 0xC2A3FF)),
    ]

    static func criterionColor(_ index: Int) -> Color {
        criterionColors[index % criterionColors.count]
    }

    /// A missed point in a tally: the mark's place, in faint ink.
    static let missedMark = dynamic(light: UIColor(hex: inkHex).withAlphaComponent(0.3), dark: UIColor(hex: paleHex).withAlphaComponent(0.3))

    /// The scoring sheet for criterion `index`: vermillion, cobalt, amber, green, magenta,
    /// violet, then round again. The total sheet is aubergine.
    static func sheet(_ index: Int?) -> Ground {
        guard let index else { return .total }
        return [Ground.food, .service, .value, .atmosphere, .magenta, .violet][index % 6]
    }

    /// Ranked places no longer stand on a podium: the rank is a big number on the ground.
    /// Kept for callers; every rank is the same flat well.
    static func podium(_ rank: Int) -> LinearGradient {
        LinearGradient(colors: [Color.clear, Color.clear], startPoint: .top, endPoint: .bottom)
    }

    static func podiumGlow(_ rank: Int) -> Color { .clear }

    static func onPodium(_ rank: Int) -> Color { ink }

    /// Ink or paper, whichever reads better on `color`.
    static func text(on color: Color) -> Color {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        func lin(_ c: CGFloat) -> CGFloat { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let luminance = 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
        return luminance > 0.25 ? Color(hex: inkHex) : Color(hex: paleHex)
    }

    static let cornerRadius: CGFloat = 22
    static let controlRadius: CGFloat = 16
    static let badgeRadius: CGFloat = 14
    static let spacing: CGFloat = 16
    /// The side margin every screen's content keeps from the edge.
    static let margin: CGFloat = 20

    fileprivate static func dynamic(light: UIColor, dark: UIColor) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }
}

/// A paper ground: the colour a screen or sheet sits on. Dark grounds run their content in the
/// dark colour scheme so ink turns pale.
enum Ground: Hashable {
    /// A restaurant and everything about one visit.
    case place
    /// Discover and search.
    case find
    /// Rankings.
    case rank
    /// Friends and other people.
    case friends
    /// Profile, settings and ranking systems.
    case profile
    /// The map's paper.
    case map
    /// The total, sign in, and anything at night.
    case total
    /// Scoring sheets, one per criterion.
    case food, service, value, atmosphere, magenta, violet

    var hex: UInt32 {
        switch self {
        case .place: 0xB9A4FA
        case .find: 0xFFB09E
        case .rank: 0x9CC9FF
        case .friends: 0x9EE6C0
        case .profile: 0xFFB3D1
        case .map: 0xFFF1D9
        case .total: 0x24112A
        case .food: 0xFF5A3A
        case .service: 0x1F2FA8
        case .value: 0xF9A800
        case .atmosphere: 0x00693F
        case .magenta: 0xB8226A
        case .violet: 0x5B2A86
        }
    }

    var color: Color { Color(hex: hex) }

    /// Big quiet shapes on this ground: one shade off it.
    var tone: Color {
        switch self {
        case .place: Color(hex: 0xC4B2FF)
        case .find: Color(hex: 0xFFC3B5)
        case .rank: Color(hex: 0xB5D8FF)
        case .friends: Color(hex: 0xB9F0D4)
        case .profile: Color(hex: 0xFF9EC4)
        case .map: Color(hex: 0xF6E4C4)
        case .total: Color(hex: 0x361C42)
        case .food: Color(hex: 0xFF7A5E)
        case .service: Color(hex: 0x3044C6)
        case .value: Color(hex: 0xFFBE33)
        case .atmosphere: Color(hex: 0x0B8553)
        case .magenta: Color(hex: 0xC93A7C)
        case .violet: Color(hex: 0x6B3A98)
        }
    }

    var isDark: Bool {
        switch self {
        case .total, .service, .atmosphere, .magenta, .violet: true
        default: false
        }
    }
}

private struct GroundKey: EnvironmentKey {
    static let defaultValue: Ground = .place
}

extension EnvironmentValues {
    /// The ground the current view sits on.
    var ground: Ground {
        get { self[GroundKey.self] }
        set { self[GroundKey.self] = newValue }
    }
}

extension View {
    /// Puts this view on `ground`: fills behind it to the edges and tells everything inside
    /// which ground it is on. A dark ground runs its content in the dark colour scheme.
    func ground(_ ground: Ground) -> some View {
        environment(\.ground, ground)
            .environment(\.colorScheme, ground.isDark ? .dark : .light)
            .background { ground.color.ignoresSafeArea().accessibilityHidden(true) }
    }
}

/// The app's springs, so every surface moves the same way.
enum Motion {
    /// Presses: quick squish, small overshoot on release.
    static let press = Animation.spring(duration: 0.28, bounce: 0.45)
    /// Selection and state changes.
    static let pop = Animation.spring(duration: 0.4, bounce: 0.35)
    /// Score points filling in, one after another.
    static func fill(_ index: Int) -> Animation {
        .spring(duration: 0.5, bounce: 0.3).delay(min(Double(index) * 0.035, 0.4))
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(uiColor: UIColor(hex: hex))
    }

    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

// MARK: - Type

enum Bricolage {
    /// The family as iOS registers it from the bundled variable font.
    static let family = "Bricolage Grotesque"

    /// Bricolage Grotesque at `size` and `weight` (200 to 800), scaled with Dynamic Type like
    /// `style`. The variable font's optical size follows the point size.
    static func uiFont(size: CGFloat, weight: CGFloat, relativeTo style: UIFont.TextStyle) -> UIFont {
        // Building a variable font is slow and views ask for the same few faces on every redraw,
        // so each face is made once per text size setting.
        let category = UITraitCollection.current.preferredContentSizeCategory
        let key = "\(size)|\(weight)|\(style.rawValue)|\(category.rawValue)"
        cacheLock.lock(); defer { cacheLock.unlock() }
        if let cached = cache[key] { return cached }
        let made = make(size: size, weight: weight, relativeTo: style)
        cache[key] = made
        return made
    }

    private static var cache: [String: UIFont] = [:]
    private static let cacheLock = NSLock()

    private static func make(size: CGFloat, weight: CGFloat, relativeTo style: UIFont.TextStyle) -> UIFont {
        let axes: [NSNumber: CGFloat] = [
            NSNumber(value: 0x7767_6874): weight,                 // 'wght'
            NSNumber(value: 0x6F70_737A): min(max(size, 12), 96), // 'opsz'
        ]
        let descriptor = UIFontDescriptor(fontAttributes: [
            .family: family,
            UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): axes,
        ])
        let font = UIFont(descriptor: descriptor, size: size)
        let base = font.familyName == family ? font : UIFont.systemFont(ofSize: size, weight: weight >= 700 ? .heavy : .semibold)
        return UIFontMetrics(forTextStyle: style).scaledFont(for: base)
    }
}

extension Font {
    /// Headings, names and scores, in Bricolage Grotesque. Scales with Dynamic Type from the
    /// environment, so `.dynamicTypeSize` limits apply, and follows text-size changes live.
    static func display(_ style: Font.TextStyle, weight: Font.Weight = .heavy) -> Font {
        let size: CGFloat = switch style {
        case .largeTitle: 46
        case .title: 30
        case .title2: 24
        case .title3: 20
        case .headline: 17
        case .subheadline: 15
        case .callout: 16
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        default: 17
        }
        return .custom(Bricolage.family, size: size, relativeTo: style).weight(weight)
    }

    /// Bricolage at a fixed design size, still scaled with Dynamic Type like `relativeTo`.
    static func display(size: CGFloat, weight: Font.Weight = .heavy, relativeTo style: Font.TextStyle = .title) -> Font {
        .custom(Bricolage.family, size: size, relativeTo: style).weight(weight)
    }

    /// Small keys over data ("Ranked with", "System").
    static let dataKey: Font = .system(.caption, weight: .semibold)
}

// MARK: - Surfaces and buttons

/// Everything behind the content: the ground the view sits on.
struct AmbientBackground: View {
    @Environment(\.ground) private var ground

    var body: some View {
        ground.color
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}

/// Paper has no gloss. Kept for callers; draws nothing.
struct Gloss<S: Shape>: View {
    var shape: S
    var strength: Double = 0.5

    var body: some View { Color.clear.allowsHitTesting(false) }
}

extension View {
    /// A flat paper drop below the view, in ink.
    func softShadow(_ color: Color = Theme.shadowInk, strength: Double = 1) -> some View {
        shadow(color: color.opacity(0.14 * min(strength, 1)), radius: 0, x: 0, y: 4)
    }

    /// Controls that float over content (map buttons, the toast): a flat pale paper pill with a
    /// paper drop. `tint` fills it instead.
    func liquidGlass<S: InsettableShape>(_ shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        background(tint ?? Theme.pale, in: shape)
            .overlay { shape.strokeBorder(Theme.night.opacity(0.12), lineWidth: 1) }
            .shadow(color: Theme.night.opacity(0.16), radius: 0, x: 0, y: 4)
    }

    /// A flat paper layer on the ground. `shadow` adds a paper drop; nil leaves it flat.
    func plate<S: InsettableShape>(_ shape: S, fill: Color = Theme.plate, shadow: Color? = nil,
                                   distance: CGFloat = 0) -> some View {
        background(fill, in: shape)
            .shadow(color: (shadow ?? .clear).opacity(shadow == nil ? 0 : 0.14), radius: 0, x: 0, y: 4)
    }

    /// Squishes on press and springs back, for anything tappable that isn't a Button style.
    func pressable(_ isPressed: Bool) -> some View {
        scaleEffect(isPressed ? 0.94 : 1)
            .animation(Motion.press, value: isPressed)
    }
}

/// Kept for callers: groups its content, with no glass to share.
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat = 4
    @ViewBuilder var content: Content

    var body: some View { content }
}

/// A flat paper panel: a lighter layer of the ground, no edge, no shadow.
struct CardModifier: ViewModifier {
    var padding: CGFloat = Theme.spacing
    var shadow: Color? = nil

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .plate(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous), shadow: nil)
    }
}

/// The key block at the top of a screen. On paper it has no panel of its own: it lies on the
/// ground like everything else, so the title and its actions lead the screen.
struct HeroModifier: ViewModifier {
    var padding: CGFloat = 18

    func body(content: Content) -> some View {
        content
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    /// A flat paper panel. `shadow` is ignored: paper panels lie flat.
    func card(padding: CGFloat = Theme.spacing, shadow: Color? = nil) -> some View {
        modifier(CardModifier(padding: padding, shadow: shadow))
    }

    /// A sheet of pale paper on the ground, so a list reads as one thing and stands clear of it.
    func paperSheet() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.pale, in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
    }

    /// The screen's ground, from the environment.
    func screenBackground() -> some View {
        background(AmbientBackground())
    }

    /// Sheets sit on their own ground too, never on glass.
    func partialSheetBackground() -> some View {
        scrollContentBackground(.hidden).screenBackground().presentationBackgroundGround()
    }

    func hero(padding: CGFloat = 18) -> some View {
        modifier(HeroModifier(padding: padding))
    }

    /// A bar pinned under a scrolling screen, on the screen's ground.
    func floatingFooter<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            bar().background { AmbientBackground() }
        }
    }

    /// Text input: a sunk well in the ground.
    func inputField() -> some View {
        padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Theme.fill, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
    }
}

private struct PresentationGround: ViewModifier {
    @Environment(\.ground) private var ground

    func body(content: Content) -> some View {
        content.presentationBackground(ground.color)
    }
}

extension View {
    /// The sheet's own background, in its ground, so iOS 26 doesn't turn it to glass.
    func presentationBackgroundGround() -> some View {
        modifier(PresentationGround())
    }
}

/// The dark pill, for the one main action on a screen: ink with paper text. On a dark ground it
/// turns to paper with ink text. Squishes on press.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = Capsule()
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.onTint)
            .frame(maxWidth: .infinity, minHeight: 28)
            .padding(.vertical, 13)
            .padding(.horizontal, 18)
            .contentShape(shape)
            .background(Theme.ink.opacity(isEnabled ? 1 : 0.4), in: shape)
            .pressable(configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, pressed in pressed }
    }
}

/// A quiet pill sunk into the ground, for actions beside the primary one.
struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var tint: Color = Theme.ink

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(isEnabled ? tint : Theme.inkSoft.opacity(0.7))
            .frame(maxWidth: .infinity, minHeight: 24)
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .contentShape(Capsule())
            .background(Theme.fill, in: Capsule())
            .pressable(configuration.isPressed)
    }
}

/// For tappable things that aren't buttons-with-a-look: chips, rows, tiles. Squish only.
struct SquishButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.pressable(configuration.isPressed)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    static var secondary: SecondaryButtonStyle { SecondaryButtonStyle() }
}

extension ButtonStyle where Self == SquishButtonStyle {
    static var squish: SquishButtonStyle { SquishButtonStyle() }
}
