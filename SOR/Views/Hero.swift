import SwiftUI

// The top of all five tabs, and the cards under it. Home set the look (2026-12-27); Tasks, Create, Meetings and You
// use the same pieces, so a change here changes every tab.

/// A tab's header: edge to edge, up behind the clock, lit in the page's colour. An eyebrow, the one headline, a line
/// under it, then whatever the page puts inside. The first card floats up over its lower edge.
struct TabHero<Extra: View>: View {
    var eyebrow = ""
    let title: String
    var detail = ""
    let color: Color
    var symbol: String?
    @ViewBuilder var extra: Extra

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            HStack(alignment: .top, spacing: Space.tight) {
                HeroTitle(eyebrow: eyebrow, title: title, detail: detail)
                HelperButton()
            }
            extra
        }
        .heroSurface(color, symbol)
    }
}

extension TabHero where Extra == EmptyView {
    init(eyebrow: String = "", title: String, detail: String = "", color: Color, symbol: String? = nil) {
        self.init(eyebrow: eyebrow, title: title, detail: detail, color: color, symbol: symbol) { EmptyView() }
    }
}

struct HeroTitle: View {
    var eyebrow = ""
    let title: String
    var detail = ""
    var body: some View {
        VStack(alignment: .leading, spacing: Space.half) {
            if !eyebrow.isEmpty { Text(eyebrow).type(.eyebrow).foregroundStyle(.primary.opacity(0.7)) }
            Text(title).type(.display).lineLimit(2).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                .foregroundStyle(Look.isMetal ? AnyShapeStyle(Look.silver) : AnyShapeStyle(.primary))
            if !detail.isEmpty { Text(detail).type(.detail).foregroundStyle(.primary.opacity(0.8)) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    /// The hero's margins and light, for a header whose first card floats over its edge.
    func heroSurface(_ color: Color, _ symbol: String?) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Space.margin)
            .padding(.top, Space.s1)
            .padding(.bottom, Space.s3 + Space.s4)
            .background { HeroBackdrop(color: color, symbol: symbol) }
    }
}

/// A tab's page: the hero, then its cards, on the page's light. No navigation bar: the hero is the title.
struct HeroPage<Hero: View, Content: View>: View {
    let color: Color
    @ViewBuilder var hero: Hero
    @ViewBuilder var content: Content
    /// Scrolled far enough that cards pass under the clock
    @State private var under = false
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                hero.background {
                    GeometryReader { g in
                        Color.clear.onChange(of: g.frame(in: .global).maxY < 120) { _, now in under = now }
                            .onAppear { under = g.frame(in: .global).maxY < 120 }
                    }
                }
                VStack(alignment: .leading, spacing: Space.s4) { content }
                    .padding(.horizontal, Space.margin)
                    .padding(.top, -Space.s4) // up over the hero's lower edge (heroSurface leaves room)
                    .padding(.bottom, Space.s4)
            }
        }
        .scrollIndicators(.hidden)
        #if DEBUG
        .defaultScrollAnchor(ProcessInfo.processInfo.arguments.contains("-bottom") ? .bottom : .top) // for screenshots
        #endif
        .overlay(alignment: .top) {
            // Keeps the clock readable over whatever scrolls under it: a strip of frost no taller than the status bar
            Color.clear.frame(height: 0).background(alignment: .bottom) {
                Rectangle().fill(.ultraThinMaterial).frame(height: 120)
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0.8), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                    .offset(y: Space.s1)
            }
            .opacity(under ? 1 : 0).animation(.easeOut(duration: 0.2), value: under)
            .allowsHitTesting(false)
        }
        .appBackground(color)
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// The hero's light: the meeting's colour at full strength at the top, falling away into the page (which is lit in the
/// same colour, so there's no edge). Still gradients only; see AppBackground's note. It runs on above the screen, so
/// pulling down to refresh never shows a gap.
struct HeroBackdrop: View {
    let color: Color
    var symbol: String?
    @Environment(\.colorScheme) private var scheme
    private static let above: CGFloat = 600

    var body: some View {
        let dark = scheme == .dark
        let k = Look.isMetal ? (dark ? 0.2 : 0.12) : (dark ? 0.5 : 0.36)
        VStack(spacing: 0) {
            color.opacity(k).frame(height: Self.above)
            LinearGradient(stops: [.init(color: color.opacity(k), location: 0), .init(color: color.opacity(k * 0.7), location: 0.5), .init(color: color.opacity(0), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .overlay {
                    // A lamp up in the right corner
                    RadialGradient(colors: [.white.opacity(dark ? 0.16 : 0.5), .clear], center: UnitPoint(x: 0.9, y: 0), startRadius: 0, endRadius: 280)
                        .mask(LinearGradient(colors: [.clear, .black, .clear], startPoint: .top, endPoint: .bottom))
                }
                .overlay(alignment: .topTrailing) {
                    // Behind the headline, clear of the buttons
                    if let symbol {
                        Image(systemName: symbol).font(.system(size: 144, weight: .bold)).foregroundStyle(.primary.opacity(dark ? 0.08 : 0.05))
                            .rotationEffect(.degrees(-12)).offset(x: 32, y: 40)
                    }
                }
                .clipped()
        }
        .padding(.top, -Self.above)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// What kind of meeting it is, as a symbol for the hero.
func kindSymbol(_ e: CalEvent) -> String {
    if e.isCompetition { return "trophy.fill" }
    if e.isHangar { return "wrench.and.screwdriver.fill" }
    switch e.track {
    case "board": return "person.3.fill"
    case "build": return "hammer.fill"
    case "ops": return "briefcase.fill"
    default: return "calendar"
    }
}

/// Numbers side by side on the raised card under a hero, or one under the other at the largest text sizes, so no label
/// is cut off.
struct StatStrip: View {
    struct Stat: Identifiable {
        let value: Int, label: String, color: Color
        var open: (() -> Void)?
        var id: String { label }
    }
    let stats: [Stat]
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Space.s2)) : AnyLayout(HStackLayout(spacing: 0))
        layout {
            ForEach(stats) { s in
                if s.id != stats.first?.id { Divider() }
                if let open = s.open { Button(action: open) { label(s) } } else { label(s) }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, Space.s2)
        .glass(level: .raised)
        .buttonStyle(.plain)
        .animation(.snappy, value: stats.map(\.value))
    }

    private func label(_ s: Stat) -> some View {
        VStack(alignment: .leading, spacing: Space.half) {
            Figure(value: "\(s.value)")
            HStack(spacing: Space.half) {
                SubteamDot(color: s.color, size: 8)
                Text(s.label).type(.label).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Space.s2)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Rows on one glass card, with a heading above and a note below: what a grouped list is, in the look of Home's cards.
/// Buttons and NavRows are rows already; anything else needs `.groupRow()`.
struct RowGroup<Content: View>: View {
    var title = ""
    var footer = ""
    var level: GlassLevel = .base
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            if !title.isEmpty { SectionTitle(text: title) }
            VStack(spacing: 0) { content }
                .buttonStyle(GroupRowStyle())
                .padding(.top, -1) // every row draws the line above it; this tucks the first one under the card's edge
                .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                .glass(level: level)
            if !footer.isEmpty { Text(footer).font(.footnote).foregroundStyle(.secondary).padding(.horizontal, Space.s2) }
        }
    }
}

struct GroupRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(configuration.role == .destructive ? Color.red : Color.primary)
            .groupRow()
            .background(Color.primary.opacity(configuration.isPressed ? 0.08 : 0))
    }
}

extension View {
    func groupRow() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Space.s2).padding(.vertical, Space.tight)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
            .overlay(alignment: .top) { Rectangle().fill(.primary.opacity(0.1)).frame(height: 0.5).padding(.leading, Space.s2) }
    }
}

/// A row that opens a page.
struct NavRow<Value: Hashable, Label: View>: View {
    let value: Value
    @ViewBuilder var label: Label
    var body: some View {
        NavigationLink(value: value) {
            HStack(spacing: Space.s1) {
                HStack(spacing: Space.s1) { label }.frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary).accessibilityHidden(true)
            }
        }
    }
}

extension AppModel {
    /// The next meeting that isn't on yet.
    var nextMeeting: CalEvent? {
        let now = Date().timeIntervalSince1970 * 1000
        return events.first { !$0.allDay && $0.start > now && !isCancelled($0) && $0.id != meetingNow?.id }
    }
}
