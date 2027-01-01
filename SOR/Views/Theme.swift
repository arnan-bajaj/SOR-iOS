import SwiftUI

// The look: the board's dark slate under one soft light, with frosted glass floating at three depths.
// Everything sits on an 8-point grid (Space) and one type scale (TypeRole). Calm motion with a reduced-motion answer,
// tints and rings instead of coloured stripes, rounded numbers.

enum Brand {
    static let red = Color(red: 0.86, green: 0.13, blue: 0.16)
    static let blue = Color(red: 0.18, green: 0.56, blue: 1.0)
    /// The light at the top of every page: one deep, quiet blue. Orange and green up there fought the slate (2027-01-01)
    static let dusk = Color(red: 0.16, green: 0.38, blue: 0.74)
    static let violet = Color(red: 0.55, green: 0.36, blue: 0.96)
    static let teal = Color(red: 0.16, green: 0.78, blue: 0.75)
    static let amber = Color(red: 1.0, green: 0.62, blue: 0.16)

    /// A two-stop gradient from one colour, for hero cards and tiles.
    static func wash(_ c: Color) -> LinearGradient {
        LinearGradient(colors: [c.opacity(0.95), c.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// The 8-point grid. Gaps and padding are whole steps; `half` and `tight` are the only in-between sizes, for things
/// that belong together (an icon and its label, a title and its subtitle).
enum Space {
    static let half: CGFloat = 4, s1: CGFloat = 8, tight: CGFloat = 12, s2: CGFloat = 16, s3: CGFloat = 24, s4: CGFloat = 32, s6: CGFloat = 48
    /// The page's side margin
    static let margin = s2
}

/// Corner radii: a card, and what sits inside one (card minus its inner step, so the curves stay parallel).
enum Radius { static let card: CGFloat = 24, row: CGFloat = 16, inner: CGFloat = 8 }

/// The type scale, the only text sizes in the app: 34, 28, 22, 17, 15, 13, 12. Each step is one job, built on the system
/// text styles, so it follows the phone's text size. Big text is tightened and small capitals are opened up. One
/// `display` per screen: the thing that matters most. Screens never call `.font` for text; `tools/design-audit.py` checks.
enum TypeRole {
    case display    // 34 bold: the one headline on a screen
    case figure     // 28 bold: a number that is the point of its card
    case title      // 22 bold: a section of the page, or a form's main field
    case heading    // 17 semibold: the name of a card
    case body       // 17: rows and reading
    case detail     // 15: when, where, who
    case note       // 13: a footnote, a sentence of explanation
    case label      // 12: pills, captions under numbers
    case eyebrow    // 12 bold caps, above a title

    /// The empty space the font keeps above its capitals and below its baseline. It's why a gap of 16 to some text looks
    /// like 23; `.optical` takes it off.
    fileprivate func air(_ size: DynamicTypeSize) -> (top: CGFloat, bottom: CGFloat) {
        let f = metrics(size)
        return (f.ascender - f.capHeight, -f.descender)
    }

    /// How tall a line of it is once `.optical` has trimmed it: its capitals.
    func capitals(_ size: DynamicTypeSize) -> CGFloat { metrics(size).capHeight }

    private func metrics(_ size: DynamicTypeSize) -> UIFont {
        let ui: UIFont.TextStyle = switch self {
        case .display: .largeTitle
        case .figure: .title1
        case .title: .title2
        case .heading, .body: .body
        case .detail: .subheadline
        case .note: .footnote
        case .label, .eyebrow: .caption1
        }
        return UIFont.preferredFont(forTextStyle: ui, compatibleWith: UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(size)))
    }

    private var style: Font.TextStyle {
        switch self {
        case .display: .largeTitle
        case .figure: .title
        case .title: .title2
        case .heading, .body: .body
        case .detail: .subheadline
        case .note: .footnote
        case .label, .eyebrow: .caption
        }
    }
    private var weight: Font.Weight {
        switch self {
        case .display, .figure, .title, .eyebrow: .bold
        case .heading: .semibold
        default: .regular
        }
    }
    func font(_ w: Font.Weight?) -> Font {
        let f = Font.system(style).weight(w ?? weight)
        return self == .figure ? f.monospacedDigit() : f
    }
    var tracking: CGFloat {
        switch self {
        case .display: -0.6
        case .figure: -0.4
        case .title: -0.3
        case .eyebrow: 0.6
        default: 0
        }
    }
}

/// Trims text, or a stack of it, to what you can see: from the top of the first line's capitals to the last line's baseline.
private struct Optical: ViewModifier {
    let first: TypeRole, last: TypeRole
    @Environment(\.dynamicTypeSize) private var size
    func body(content: Content) -> some View {
        content.padding(.top, -first.air(size).top).padding(.bottom, -last.air(size).bottom)
    }
}

/// Symbols inside fixed-size buttons and marks. (A symbol beside text takes the text's role instead.)
enum GlyphSize: CGFloat { case button = 16, mark = 24, action = 32, poster = 56 }

extension View {
    func type(_ r: TypeRole, _ weight: Font.Weight? = nil) -> some View { font(r.font(weight)).tracking(r.tracking).textCase(r == .eyebrow ? .uppercase : nil) }
    /// Gaps around this are measured from its capitals and its baseline, not from the font's empty space. Give the roles of the
    /// first and last lines. Headings, numbers and the words in cards use it, so "16 to the edge" is 16 on screen.
    func optical(_ first: TypeRole, _ last: TypeRole? = nil) -> some View { modifier(Optical(first: first, last: last ?? first)) }
    func glyph(_ s: GlyphSize, _ weight: Font.Weight = .regular) -> some View { font(.system(size: s.rawValue, weight: weight)) }
}

/// The app's two looks (You › Appearance › Look, 2026-12-03): Glass, the default, with colour pools behind frosted
/// cards; and Liquid metal, the website's BayWay look: pearl and silver in light mode, graphite and chrome in dark,
/// solid cards with a thin chrome edge, and an animated liquid metal ring on the main actions. Switching rebuilds the
/// screens (SORApp gives the root an id per look), so colours can read the look directly.
enum Look: String {
    case glass, metal
    static let key = "look"
    static var current: Look { Look(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .glass }
    static var isMetal: Bool { current == .metal }

    /// A colour per light and dark mode, from hex numbers.
    static func pair(_ light: UInt32, _ dark: UInt32, alpha: CGFloat = 1) -> Color {
        func ui(_ v: UInt32) -> UIColor { UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: alpha) }
        return Color(UIColor { $0.userInterfaceStyle == .dark ? ui(dark) : ui(light) })
    }
    // The website's BayWay tokens (index.html, "BayWay look")
    static let bg = pair(0xE8E8EB, 0x060607)
    static let sheen = pair(0xFFFFFF, 0x1D1E23)
    static let surface = pair(0xFAFAFB, 0x0F1012)
    static let surface2 = pair(0xF1F1F3, 0x15161A)
    static let surface3 = pair(0xE5E5E9, 0x1C1D22)
    static let line2 = pair(0xC2C4CB, 0x34373E)
    /// The website's page titles: silver that falls off towards the bottom
    static let silver = LinearGradient(colors: [pair(0x0B0C0F, 0xFFFFFF), pair(0x3A3C42, 0xB9BBC2)], startPoint: .top, endPoint: .bottom)
    static let accent = pair(0x1D4ED8, 0x6F9BFF)
    /// --chrome-soft: the thin metal edge on cards
    static func chromeEdge(_ scheme: ColorScheme) -> LinearGradient {
        let hex: [UInt32] = scheme == .dark ? [0x5E616A, 0x26282D, 0x6C6F78, 0x222428, 0x4A4D55] : [0xFFFFFF, 0xD0D1D7, 0xFFFFFF, 0xBFC1C8, 0xF3F3F5]
        let stops: [Double] = [0, 0.28, 0.52, 0.78, 1]
        return LinearGradient(stops: zip(hex, stops).map { .init(color: Color(hex: String(format: "#%06X", $0.0))!, location: $0.1) },
                              startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// The light every page sits in: one quiet key light falling from the top (the same blue on all five tabs),
/// and two weak bounces lower down so glass always has something to pick up.
/// Plain gradients that never move. The colours used to drift (a 20 fps animation of three big blurred circles). On
/// 2026-11-24 that made the iPhone's display server (backboardd) grow to 3.5 GB in a few minutes until iOS killed it:
/// the screen flashed white and showed a spinner. Blurs and endless animation on full-screen layers live in that
/// shared process, so: no `.blur`, no TimelineView, nothing that redraws on its own.
struct AppBackground: View {
    @Environment(\.colorScheme) private var scheme
    var tint: Color = Brand.dusk

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let dark = scheme == .dark
            ZStack {
                if Look.isMetal {
                    // Liquid metal: white light on pearl or graphite, with only a breath of the page's colour in it
                    Look.bg
                    keyLight(Look.sheen, 1, w, min(h, 560) * 0.9)
                    keyLight(tint, dark ? 0.12 : 0.08, w, min(h, 560) * 0.7)
                } else {
                    Color.page
                    keyLight(tint, dark ? 0.28 : 0.18, w, h * 0.6)
                    RadialGradient(colors: [Brand.red.opacity(dark ? 0.15 : 0.09), .clear], center: UnitPoint(x: 1.05, y: 0.55), startRadius: 0, endRadius: w * 0.8)
                    RadialGradient(colors: [Brand.violet.opacity(dark ? 0.2 : 0.12), .clear], center: UnitPoint(x: 0.1, y: 1.0), startRadius: 0, endRadius: max(w, h) * 0.5)
                }
            }
            .frame(width: w, height: h)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    /// A wide pool of light centred just above the screen, reaching `reach` points down it.
    private func keyLight(_ c: Color, _ strength: Double, _ w: CGFloat, _ reach: CGFloat) -> some View {
        EllipticalGradient(stops: [.init(color: c.opacity(strength), location: 0), .init(color: c.opacity(strength * 0.45), location: 0.45), .init(color: c.opacity(0), location: 1)],
                           center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
            .frame(width: w * 2, height: reach * 2)
            .position(x: w * 0.4, y: 0)
    }
}

extension Color {
    /// Solid black or white, for a filled button. (`.primary` goes see-through on glass, and the button looks switched off.)
    static let ink = Color(UIColor { $0.userInterfaceStyle == .dark ? .white : .black })
    /// List rows: frosted, so the colour pools show through a little.
    static let row = Color(UIColor {
        if Look.isMetal { return $0.userInterfaceStyle == .dark ? UIColor(red: 0x0F / 255, green: 0x10 / 255, blue: 0x12 / 255, alpha: 1) : UIColor(red: 0xFA / 255, green: 0xFA / 255, blue: 0xFB / 255, alpha: 1) }
        return $0.userInterfaceStyle == .dark ? UIColor(red: 0x24 / 255, green: 0x2A / 255, blue: 0x2F / 255, alpha: 0.82) : UIColor.white.withAlphaComponent(0.78)
    })
}

/// How far a surface floats above the page. Depth is the hierarchy: most cards are `base`, a screen has at most one
/// `raised` (the thing you came for), and anything inside a card is `sunken`, never a second sheet of glass.
enum GlassLevel { case sunken, base, raised }

/// Frosted glass with a lit top edge, for cards. Liquid Glass on iOS 26.
struct GlassBackground: ViewModifier {
    var radius: CGFloat = Radius.card
    var tint: Color?
    var level: GlassLevel = .base
    @Environment(\.colorScheme) private var scheme
    @ViewBuilder func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let dark = scheme == .dark, up = level == .raised
        if level == .sunken {
            content.background(shape.fill(Look.isMetal ? AnyShapeStyle(Look.surface3) : AnyShapeStyle((tint ?? .primary).opacity(tint == nil ? 0.07 : 0.16))))
        } else if Look.isMetal {
            // Solid, with a 1px chrome edge, like the website's cards (no colour wash: colour lives in the text and dots)
            content
                .background(shape.fill(up ? Look.surface2 : Look.surface))
                .overlay(shape.strokeBorder(Look.chromeEdge(scheme), lineWidth: 1))
                .shadow(color: .black.opacity(dark ? 0.5 : up ? 0.14 : 0.06), radius: up ? 16 : 1.5, y: up ? 8 : 1)
        } else if #available(iOS 26.0, *) {
            content
                .background(shape.fill(Color.row.opacity(up ? (dark ? 0.45 : 0.8) : 0.55).shadow(.drop(color: .black.opacity(up ? (dark ? 1 : 0.24) : 0), radius: 20, y: 12))))
                .glassEffect(tint.map { .regular.tint($0.opacity(up ? 0.12 : 0.2)) } ?? .regular, in: shape)
                .overlay(edge(shape, up))
        } else {
            content
                .background(up ? .regularMaterial : .ultraThinMaterial, in: shape)
                .background(shape.fill((tint ?? .clear).opacity(0.12)))
                .overlay(edge(shape, up))
                .shadow(color: .black.opacity(up ? (dark ? 0.45 : 0.14) : 0), radius: 24, y: 12)
        }
    }

    /// Light catching the top edge, brighter the higher the glass floats
    private func edge(_ shape: RoundedRectangle, _ up: Bool) -> some View {
        shape.strokeBorder(LinearGradient(colors: [.white.opacity(up ? 0.2 : 0.1), .white.opacity(0.03)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
            .allowsHitTesting(false)
    }
}

extension View {
    func glass(_ radius: CGFloat = Radius.card, tint: Color? = nil, level: GlassLevel = .base) -> some View { modifier(GlassBackground(radius: radius, tint: tint, level: level)) }
    func appBackground(_ tint: Color = Brand.dusk) -> some View { background(AppBackground(tint: tint)) }
}

/// A round progress ring (goals, countdowns).
struct Ring: View {
    let progress: Double
    var color: Color = Brand.blue
    var width: CGFloat = 6
    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.18), lineWidth: width)
            Circle().trim(from: 0, to: max(0.001, min(1, progress)))
                .stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

/// A small coloured square with a symbol (list rows, stat tiles).
struct IconTile: View {
    let systemImage: String
    let color: Color
    var size: CGFloat = 32
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        if Look.isMetal {
            // The website's icons: a coloured line symbol on a quiet chip
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(Look.surface3)
                .overlay(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).strokeBorder(Look.chromeEdge(scheme), lineWidth: 1))
                .frame(width: size, height: size)
                .overlay(Image(systemName: systemImage).font(.system(size: size * 0.45, weight: .medium)).foregroundStyle(color))
        } else {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(Brand.wash(color))
            .frame(width: size, height: size)
            .overlay(Image(systemName: systemImage).font(.system(size: size * 0.45, weight: .semibold)).foregroundStyle(.white))
        }
    }
}

/// A number that's the point of its card: `figure` type, or moving metal cut to the shape of the digits.
struct Figure: View {
    let value: String
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let text = Text(value).type(.figure).lineLimit(1).minimumScaleFactor(0.6)
        if Look.isMetal {
            text.contentTransition(.numericText())
                .foregroundStyle(.clear)
                .overlay { LiquidMetalFill(speed: 0.8).colorMultiply(scheme == .dark ? .white : Color(white: 0.45)).mask { text } }
                .shadow(color: .black.opacity(scheme == .dark ? 0.6 : 0.15), radius: 1, y: 1)
        } else {
            text.contentTransition(.numericText())
        }
    }
}

/// A number with a label, for the stat rows on Analytics.
struct StatTile: View {
    let value: String
    let label: String
    let systemImage: String
    let color: Color
    var body: some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            Image(systemName: systemImage).type(.detail, .semibold).foregroundStyle(color)
            Figure(value: value)
            Text(label).type(.label).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Space.s2)
        .glass(Radius.row, tint: color)
    }
}

/// Bouncy press feedback for tappable cards.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// A list row label with a coloured tile, used on You and in menus.
struct RowLabel: View {
    let title: String
    let systemImage: String
    let color: Color
    var body: some View {
        HStack(spacing: Space.tight) {
            if Look.isMetal {
                // Like the website's You list: a plain line icon in the accent colour
                Image(systemName: systemImage).glyph(.button).symbolVariant(.none)
                    .foregroundStyle(Look.accent).frame(width: 32)
            } else {
                IconTile(systemImage: systemImage, color: color, size: 32)
            }
            Text(title).type(.body, .medium)
        }
        .preference(key: RowIcon.self, value: RowIcon.tile)
    }
}

// MARK: - Liquid metal

/// Moving liquid metal, drawn from gradients (no shader: this Mac has no Metal toolchain). Chrome bands turn slowly
/// one way, a second, softer set turns the other way and mixes in like liquid, and bright streaks of light slide
/// across. It animates only while on screen, at 30 fps, and holds still with Reduce Motion. It only ever fills small
/// things (rings, pills, a card edge): never a full-screen layer (see AppBackground's note).
struct LiquidMetalFill: View {
    var speed: Double = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// --chrome in dark mode, round the circle and back to the start
    static let chrome: [Color] = [0xF4F4F6, 0x54575E, 0xD6D7DC, 0x2D2F35, 0xB1B3BA, 0x44474E, 0xF4F4F6, 0x5A5D64, 0xE2E3E7, 0x34363C, 0xF4F4F6]
        .map { Color(hex: String(format: "#%06X", $0))! }
    /// A cooler, bluer chrome for the counter-turning layer, so the mix shimmers like the website's shader
    static let chromeCool: [Color] = [0xDCE3F2, 0x2A2E38, 0xF7F8FB, 0x4B5163, 0xBFC6D6, 0x1F2229, 0xDCE3F2]
        .map { Color(hex: String(format: "#%06X", $0))! }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { ctx in
            let t = reduceMotion ? 2.0 : ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600) * speed
            GeometryReader { g in
                let w = g.size.width, h = g.size.height
                let side = max(w, h) * 1.25
                let squash = max(0.2, h / side * 2.2)
                ZStack {
                    AngularGradient(colors: Self.chrome, center: .center)
                        .frame(width: side, height: side)
                        .rotationEffect(.degrees(t * 28))
                        .scaleEffect(x: 1, y: squash)
                    // The liquid: a second chrome turning the other way, mixed in with overlay, so the bands pool and split
                    AngularGradient(colors: Self.chromeCool, center: UnitPoint(x: 0.5 + 0.18 * sin(t * 0.7), y: 0.5 + 0.12 * cos(t * 0.9)))
                        .frame(width: side, height: side)
                        .rotationEffect(.degrees(-t * 41))
                        .scaleEffect(x: 1, y: squash)
                        .blendMode(.overlay)
                        .opacity(0.85)
                    // Bright streaks that slide along, like light running over the metal
                    LinearGradient(stops: [.init(color: .clear, location: 0.3), .init(color: .white.opacity(0.95), location: 0.45),
                                           .init(color: .clear, location: 0.51), .init(color: .white.opacity(0.6), location: 0.59), .init(color: .clear, location: 0.68)],
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(width: w * 1.6, height: h * 1.6)
                        .rotationEffect(.degrees(18))
                        .offset(x: CGFloat(sin(t * 0.55)) * w * 0.6)
                        .blendMode(.screen)
                        .opacity(0.8)
                }
                .frame(width: w, height: h)
            }
        }
        .drawingGroup()
    }
}

/// The website's main-action button: liquid metal round a black face, light text.
struct LiquidMetalPill: ViewModifier {
    var radius: CGFloat? = nil
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius ?? 999, style: .continuous)
        content
            .foregroundStyle(Color(red: 0.914, green: 0.914, blue: 0.925))
            .shadow(color: .black.opacity(0.5), radius: 1, y: 1)
            .background {
                ZStack {
                    LiquidMetalFill().clipShape(shape)
                    shape.inset(by: 3).fill(LinearGradient(colors: [Color(white: 0.125), .black], startPoint: .top, endPoint: .bottom))
                }
                .compositingGroup()
                .shadow(color: .black.opacity(0.15), radius: 2.5, y: 2)
                .shadow(color: .black.opacity(0.1), radius: 4.5, y: 9)
            }
            .overlay(shape.stroke(.black.opacity(0.3), lineWidth: 1))
    }
}

/// A liquid metal ring round any shape: avatars, round buttons, the edge of the card that matters right now.
struct LiquidMetalRing<S: InsettableShape>: ViewModifier {
    let shape: S
    var width: CGFloat = 2.5
    var speed: Double = 1
    func body(content: Content) -> some View {
        content
            .padding(width)
            .background { LiquidMetalFill(speed: speed).clipShape(shape) }
            .overlay(shape.strokeBorder(.black.opacity(0.25), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.25), radius: 3, y: 2)
    }
}

/// Chrome lettering for big numbers: polished metal, lit from above (static, so it costs nothing).
extension Look {
    static func chromeText(_ scheme: ColorScheme) -> LinearGradient {
        let hex: [UInt32] = scheme == .dark
            ? [0xFFFFFF, 0xD6D7DC, 0x8A8D96, 0xF4F4F6, 0xB1B3BA]
            : [0x5A5D64, 0x2D2F35, 0x8A8D96, 0x1C1D22, 0x54575E]
        let stops: [Double] = [0, 0.38, 0.52, 0.7, 1]
        return LinearGradient(stops: zip(hex, stops).map { .init(color: Color(hex: String(format: "#%06X", $0.0))!, location: $0.1) },
                              startPoint: .top, endPoint: .bottom)
    }
}

extension View {
    func liquidMetal(radius: CGFloat? = nil) -> some View { modifier(LiquidMetalPill(radius: radius)) }
    /// A metal ring round a circle (avatars, round buttons); nothing in the Glass look
    @ViewBuilder func metalRing(width: CGFloat = 2.5) -> some View {
        if Look.isMetal { modifier(LiquidMetalRing(shape: Circle(), width: width)) } else { self }
    }
    /// The website's everyday button (.btn): a pill with a thin line, on a raised surface
    func metalPill() -> some View {
        foregroundStyle(.primary)
            .background(Capsule().fill(Look.surface2))
            .overlay(Capsule().strokeBorder(Look.line2, lineWidth: 1))
    }
}

/// Press feedback for liquid metal: it pushes in a little, like the website's.
struct MetalPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .offset(y: configuration.isPressed ? 1 : 0)
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

// MARK: - Changing look

/// A change of look (You › Appearance): a curtain in the new look rises from the bottom and covers the screen, the
/// look changes underneath it (the screens rebuild there, unseen), then it slides back down to show the new look.
/// Reduce Motion: a quick cross-fade instead of the slide.
@Observable @MainActor final class LookCurtain {
    static let shared = LookCurtain()
    /// 0 hidden below the screen, 1 covering it
    var cover: CGFloat = 0
    /// The look it's bringing in, while it moves
    var coming: Look?
    /// Set when the switch lands, so You scrolls back to the picker
    @ObservationIgnored var returnToPicker = false

    func change(to look: Look) {
        guard look != Look.current, coming == nil else { return }
        coming = look
        let rise = Animation.timingCurve(0.32, 0.72, 0, 1, duration: 0.52)
        let fall = Animation.timingCurve(0.32, 0.72, 0, 1, duration: 0.56)
        // A beat first: iOS lifts the segmented control's selection into a lens above everything while it moves
        Task { @MainActor in
        try? await Task.sleep(for: .milliseconds(240))
        withAnimation(UIAccessibility.isReduceMotionEnabled ? .easeInOut(duration: 0.2) : rise) { self.cover = 1 } completion: {
            self.returnToPicker = true
            UserDefaults.standard.set(look.rawValue, forKey: Look.key)
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(180)) // let the new look draw under the curtain
                withAnimation(UIAccessibility.isReduceMotionEnabled ? .easeInOut(duration: 0.2) : fall) { self.cover = 0 } completion: {
                    self.coming = nil
                }
            }
        }
        }
    }
}

struct LookCurtainView: View {
    @Environment(\.colorScheme) private var scheme
    private let curtain = LookCurtain.shared

    var body: some View {
        GeometryReader { geo in
            let metal = (curtain.coming ?? Look.current) == .metal
            let fade = UIAccessibility.isReduceMotionEnabled
            let shape = UnevenRoundedRectangle(topLeadingRadius: 36, topTrailingRadius: 36, style: .continuous)
            ZStack {
                if metal {
                    Look.bg
                    EllipticalGradient(colors: [Look.sheen, Look.sheen.opacity(0)], center: UnitPoint(x: 0.5, y: -0.05), startRadiusFraction: 0, endRadiusFraction: 0.7)
                } else {
                    (scheme == .dark ? Color(red: 0.043, green: 0.051, blue: 0.078) : Color(red: 0.95, green: 0.95, blue: 0.97))
                    Circle().fill(Brand.blue.opacity(scheme == .dark ? 0.34 : 0.2)).frame(width: 420).blur(radius: 90).offset(x: -140, y: -260)
                    Circle().fill(Brand.violet.opacity(scheme == .dark ? 0.34 : 0.2)).frame(width: 420).blur(radius: 90).offset(x: 160, y: 40)
                    Circle().fill(Brand.red.opacity(scheme == .dark ? 0.24 : 0.14)).frame(width: 380).blur(radius: 90).offset(x: -120, y: 320)
                }
                VStack(spacing: 8) {
                    if metal {
                        Text("Liquid Metal").font(.system(size: 34, weight: .black))
                            .foregroundStyle(.clear)
                            .overlay { LiquidMetalFill(speed: 0.8).colorMultiply(scheme == .dark ? .white : Color(white: 0.45)).mask(Text("Liquid Metal").font(.system(size: 34, weight: .black))) }
                    } else {
                        Text("Glass").font(.system(size: 34, weight: .black))
                    }
                    Text(metal ? "The website's look" : "Soft colour behind frosted cards").type(.detail).foregroundStyle(.secondary)
                }
            }
            .clipShape(shape)
            .overlay {
                // The leading edge: moving liquid metal for Liquid Metal, a bright hairline for Glass
                if metal { LiquidMetalFill(speed: 0.7).mask(shape.strokeBorder(lineWidth: 3)) }
                else { shape.strokeBorder(.white.opacity(scheme == .dark ? 0.35 : 0.9), lineWidth: 1) }
            }
            .shadow(color: .black.opacity(0.35), radius: 30, y: -6)
            .frame(width: geo.size.width, height: geo.size.height + 60)
            .offset(y: fade ? 0 : (1 - curtain.cover) * (geo.size.height + 100))
            .opacity(fade ? curtain.cover : 1)
        }
        .ignoresSafeArea()
        .allowsHitTesting(curtain.coming != nil)
        .opacity(curtain.cover > 0 || curtain.coming != nil ? 1 : 0)
        .accessibilityHidden(true)
    }
}
