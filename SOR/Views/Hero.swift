import SwiftUI

// The top of all five tabs, and the cards under it. Home set the look (2026-12-27); Tasks, Create, Meetings and You
// use the same pieces, so a change here changes every tab.
//
// The vertical rhythm, the same on every tab. Pages don't set their own gaps; they use HeroPage, PageSection and RowGroup:
//   24 between the hero, cards and groups · 32 above a section title, 12 under it · 8 between rows that are their own
//   cards · 16 inside a card · 16 between a headline's lines · list rows 56, so their icons are 24 apart
// These are measured to what you see: a capital's top or a baseline, not the font's empty space (`.optical` in Theme).
// Nothing inside a card sits further apart than the cards themselves do.
// Titles, rows and dividers sit where a grouped list in Settings puts them: the title small, grey and in line with what's
// inside the card, dividers starting at the words and stopping short of the edge. (Bigger white titles on the card's edge,
// 16 between groups and edge-to-edge dividers looked wrong to the user, 2027-01-01.)

/// A tab's header: edge to edge, up behind the clock, in the same quiet blue light on every tab. An eyebrow, the one headline, a line
/// under it, then whatever the page puts inside. The first card floats up over its lower edge.
struct TabHero<Extra: View>: View {
    var eyebrow = ""
    let title: String
    var detail = ""
    @ViewBuilder var extra: Extra

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            HeroTop(eyebrow: eyebrow, title: title, detail: detail) { HelperButton() }
            extra
        }
        .heroSurface()
    }
}

extension TabHero where Extra == EmptyView {
    init(eyebrow: String = "", title: String, detail: String = "") {
        self.init(eyebrow: eyebrow, title: title, detail: detail) { EmptyView() }
    }
}

/// A hero's words with its buttons beside them. The eyebrow and the buttons sit exactly where Home has the date and its
/// buttons, so nothing moves when you change tabs: Home centres the date and the greeting, 12 apart, on a 44 row.
struct HeroTop<Buttons: View>: View {
    var eyebrow = ""
    let title: String
    var detail = ""
    @ViewBuilder var buttons: Buttons
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let words = TypeRole.eyebrow.capitals(size) + Space.tight + TypeRole.heading.capitals(size)
        let row = max(44, words)
        HStack(alignment: .top, spacing: Space.tight) {
            HeroTitle(eyebrow: eyebrow, title: title, detail: detail).padding(.top, (row - words) / 2)
            HStack(spacing: Space.tight) { buttons }.frame(height: row)
        }
    }
}

struct HeroTitle: View {
    var eyebrow = ""
    let title: String
    var detail = ""
    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            if !eyebrow.isEmpty { Text(eyebrow).type(.eyebrow).foregroundStyle(.primary.opacity(0.7)).optical(.eyebrow) }
            Text(title).type(.display).lineLimit(2).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                .foregroundStyle(Look.isMetal ? AnyShapeStyle(Look.silver) : AnyShapeStyle(.primary)).optical(.display)
            if !detail.isEmpty { Text(detail).type(.detail).foregroundStyle(.primary.opacity(0.8)).optical(.detail) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    /// The hero's margins and light, for a header whose first card floats over its edge.
    func heroSurface() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Space.margin)
            .padding(.top, Space.s1)
            .padding(.bottom, Space.s3 + Space.s4)
            .background { HeroBackdrop() }
    }
}

/// A tab's page: the hero, then its cards, on the page's light. No navigation bar: the hero is the title.
struct HeroPage<Hero: View, Content: View>: View {
    var light = Brand.dusk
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
                VStack(alignment: .leading, spacing: Space.s3) { content }
                    .padding(.horizontal, Space.margin)
                    .padding(.top, -Space.s4) // up over the hero's lower edge (heroSurface leaves room)
                    .padding(.bottom, Space.s4)
            }
        }
        .scrollIndicators(.hidden)
        #if DEBUG
        .defaultScrollAnchor(ProcessInfo.processInfo.arguments.contains("-bottom") ? .bottom : ProcessInfo.processInfo.arguments.contains("-middle") ? .center : .top) // for screenshots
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
        .appBackground(light)
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// The hero's light, strongest at the top and falling away into the page (lit in the same blue, so there's no edge). Still gradients only; see AppBackground's note. It runs on above the screen, so
/// pulling down to refresh never shows a gap.
struct HeroBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    private static let above: CGFloat = 600

    var body: some View {
        let dark = scheme == .dark
        let light = Brand.dusk
        let k = Look.isMetal ? (dark ? 0.2 : 0.12) : (dark ? 0.3 : 0.2)
        VStack(spacing: 0) {
            light.opacity(k).frame(height: Self.above)
            LinearGradient(stops: [.init(color: light.opacity(k), location: 0), .init(color: light.opacity(k * 0.7), location: 0.5), .init(color: light.opacity(0), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .overlay {
                    // A lamp up in the right corner
                    RadialGradient(colors: [.white.opacity(dark ? 0.08 : 0.5), .clear], center: UnitPoint(x: 0.9, y: 0), startRadius: 0, endRadius: 280)
                        .mask(LinearGradient(colors: [.clear, .black, .clear], startPoint: .top, endPoint: .bottom))
                }
                .clipped()
        }
        .padding(.top, -Self.above)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
        VStack(alignment: .leading, spacing: Space.tight) {
            Figure(value: "\(s.value)").optical(.figure)
            HStack(spacing: Space.half) {
                SubteamDot(color: s.color, size: 8)
                Text(s.label).type(.label, .medium).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
            .optical(.label)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Space.s2)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// A titled part of a page: 8 under the title, rows 8 apart.
struct PageSection<Trailing: View, Content: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            HStack(alignment: .firstTextBaseline, spacing: Space.s1) { SectionTitle(text: title); trailing }.padding(.trailing, Space.s2)
                .sectionGap()
            content
        }
    }
}

extension PageSection where Trailing == EmptyView {
    init(_ title: String, @ViewBuilder content: () -> Content) { self.init(title: title, trailing: { EmptyView() }, content: content) }
}

/// Rows on one glass card, with a heading above and a note below: what a grouped list is, in the look of Home's cards.
/// Buttons and NavRows are rows already; anything else needs `.groupRow()`.
struct RowGroup<Content: View>: View {
    var title = ""
    var footer = ""
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            if !title.isEmpty { SectionTitle(text: title).sectionGap() }
            VStack(spacing: 0) { content }
                .buttonStyle(GroupRowStyle())
                .padding(.top, -1) // every row draws the line above it; this tucks the first one under the card's edge
                .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                .modifier(GroupCard())
            if !footer.isEmpty { Text(footer).type(.note).foregroundStyle(.secondary).optical(.note).padding(.horizontal, Space.s2).padding(.top, Space.half) }
        }
    }
}

/// The card under a list's rows: plain frost with no outline, as in Settings. Glass with a lit edge is for single cards.
private struct GroupCard: ViewModifier {
    func body(content: Content) -> some View {
        if Look.isMetal { content.glass() } else { content.background(Color.row, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous)) }
    }
}

/// How far a row's words sit from its start: its icon and the gap after it. RowLabel and BoardRow set it.
struct RowIcon: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static let tile: CGFloat = 32 + Space.tight
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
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
            .frame(minHeight: 56) // 12 above and below a 32 icon: icons 24 apart, never further than one card is from the next
            .contentShape(Rectangle())
            .rowLine()
    }

    /// Around a section's title: 32 above it (24 on the page and 8 here), 12 below (8 in the section and 4 here)
    fileprivate func sectionGap() -> some View { optical(.heading).padding(.top, Space.s1).padding(.bottom, Space.half) }

    /// The hairline above a row, from the row's words to 16 short of the edge
    func rowLine() -> some View {
        overlayPreferenceValue(RowIcon.self, alignment: .top) { icon in
            Rectangle().fill(Color(.separator)).frame(height: 0.5).padding(.leading, Space.s2 + icon).padding(.trailing, Space.s2).allowsHitTesting(false)
        }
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
                Image(systemName: "chevron.right").type(.note, .semibold).foregroundStyle(.tertiary).accessibilityHidden(true)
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
