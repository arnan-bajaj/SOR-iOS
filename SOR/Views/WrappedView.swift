import SwiftUI

// Your season, wrapped: a short story of full-screen cards (the website's openWrapped, native). Tap the right side
// for the next card, the left side to go back. Big numbers count up and land with a tap of haptics. Reduce Motion:
// they just appear. Nothing here animates on its own once a card has landed (see AppBackground's note).

enum WrappedLook {
    /// Card tones, in the analytics order (aqua, yellow, blue, red); tone 0 is the team's violet.
    static func tone(_ i: Int) -> Color {
        [Brand.violet, Color(hex: "#1baf7a")!, Color(hex: "#eda100")!, Color(hex: "#2a78d6")!, Color(hex: "#e34948")!][max(0, min(4, i))]
    }
    static func num(_ n: Double) -> String {
        if n == n.rounded() { return String(Int(n)) }
        var s = String(format: "%.2f", n)
        if s.hasSuffix("0") { s.removeLast() }
        return s
    }
    static func longDay(_ iso: String) -> String { Day.date(iso)?.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) ?? iso }
    static func monthDay(_ iso: String) -> String { Day.date(iso)?.formatted(.dateTime.month(.abbreviated).day().year()) ?? iso }
    /// "43 hours" means more as something you can picture.
    static func picture(_ h: Int) -> String {
        h >= 48 ? "That's \(Int((Double(h) / 24).rounded())) whole days of building robots."
            : h >= 24 ? "That's more than a full day, start to finish, on the robot."
            : h >= 6 ? "That's \(Int((Double(h) / 2).rounded())) movies' worth of robot." : ""
    }
}

struct WrappedFact: Hashable {
    var bold: String
    var text: String
    var dot: Color? = nil
}

enum WrappedPage {
    case stat(tone: Int, kicker: String, big: String, count: Double?, small: Bool, say: String, facts: [WrappedFact], ghost: String)
    case badges([EarnedBadge])
    case summary(WrappedStats, empty: Bool, soFar: Bool)
    case failed(String)

    var tone: Int {
        switch self {
        case .stat(let t, _, _, _, _, _, _, _): t
        case .badges: 2
        default: 0
        }
    }

    /// cards() in mod-wrapped.
    static func pages(_ d: WrappedStats, soFar: Bool) -> [WrappedPage] {
        let p = Badge.plural
        let s = d.season
        var out: [WrappedPage] = []
        out.append(.stat(tone: 0, kicker: s.name + (soFar ? " · so far" : ""), big: "\(d.firstName), this was your season.", count: nil, small: true,
                         say: "\(WrappedLook.monthDay(s.start)) – \(WrappedLook.monthDay(s.end)). Let's look at what you did.", facts: [], ghost: ""))
        if d.score.score > 0 || d.came > 0 {
            var facts: [WrappedFact] = []
            if d.timesAvg > 0 { facts.append(.init(bold: "\(WrappedLook.num(d.timesAvg))×", text: "the average student")) }
            if d.topPct > 0 { facts.append(.init(bold: "Top \(d.topPct)%", text: "of the whole team")) }
            if d.inPerson > 0 { facts.append(.init(bold: "\(d.inPerson)", text: "in the hangar" + (d.online > 0 ? ", plus \(d.online) online" : ""))) }
            else if d.online > 0 { facts.append(.init(bold: "\(d.online)", text: "online")) }
            let kicker = d.rate >= 95 && d.came >= 5 ? "You did not miss." : d.score.score >= 10 ? "You showed up. Big time." : "You showed up."
            out.append(.stat(tone: 1, kicker: kicker, big: WrappedLook.num(d.score.score), count: d.score.score, small: false,
                             say: "\(d.score.score == 1 ? "shift" : "shifts") on the books.", facts: facts, ghost: "SHIFTS"))
        }
        if d.hours >= 3 {
            var facts: [WrappedFact] = []
            if d.onTime > 0 && d.came >= 3 { facts.append(.init(bold: "\(d.onTime)%", text: "of the time you were there right at the start")) }
            if d.lateNights >= 3 { facts.append(.init(bold: "\(d.lateNights)", text: "late-night \(p(d.lateNights, "meeting", nil)) you were at")) }
            let pic = WrappedLook.picture(d.hours)
            out.append(.stat(tone: 2, kicker: "Hours you put in", big: "\(d.hours)", count: Double(d.hours), small: false,
                             say: pic.isEmpty ? "\(p(d.hours, "hour", nil)) at meetings." : pic, facts: facts, ghost: "HOURS"))
        }
        if d.day != nil || d.streak > 1 || d.month != nil {
            var facts: [WrappedFact] = []
            if let day = d.day, d.streak > 1 { facts.append(.init(bold: day.name, text: "were your day: \(day.n) \(p(day.n, "meeting", nil))")) }
            if let m = d.month { facts.append(.init(bold: m.name, text: "was your peak, with \(m.n) meetings")) }
            if d.weekends >= 2 { facts.append(.init(bold: "\(d.weekends)", text: "weekends you gave to the team")) }
            if !d.first.isEmpty { facts.append(.init(bold: "It started", text: WrappedLook.longDay(d.first))) }
            let streaky = d.streak > 1
            out.append(.stat(tone: 4, kicker: d.streak >= 4 ? "You were unstoppable." : "You had a rhythm.", big: streaky ? "\(d.streak)" : d.day?.name ?? "",
                             count: streaky ? Double(d.streak) : nil, small: !streaky,
                             say: streaky ? "weeks in a row, every single week." : "were your day.", facts: facts, ghost: streaky ? "STREAK" : ""))
        }
        if d.tasksDone > 0 || d.tasksStarted > 0 {
            let every = d.tasksDone >= 3 ? max(1, Int((Double(d.days) / Double(d.tasksDone)).rounded())) : 0
            let brag = every > 0 && every <= 14 // only when it sounds like a lot
            var facts: [WrappedFact] = []
            if let st = d.subteam { facts.append(.init(bold: st.name, text: "owes you \(st.n) of them", dot: st.color)) }
            if d.tasksStarted > 0 { facts.append(.init(bold: "\(d.tasksStarted)", text: "\(p(d.tasksStarted, "task", nil)) you put on a board")) }
            if d.goals > 0 { facts.append(.init(bold: "\(d.goals)", text: "team \(p(d.goals, "goal", nil)) with your name on \(d.goals == 1 ? "it" : "them")")) }
            if d.itemsDone > 0 { facts.append(.init(bold: "\(d.itemsDone)", text: "action \(p(d.itemsDone, "item", nil)) from meetings, done")) }
            out.append(.stat(tone: 3, kicker: d.tasksDone >= 5 ? "You closed things out." : "You got things done.", big: "\(d.tasksDone)", count: Double(d.tasksDone), small: false,
                             say: "\(p(d.tasksDone, "task", nil)) finished" + (brag ? ". That's one every \(every == 1 ? "single day" : "\(every) days")." : "."), facts: facts, ghost: "DONE"))
        }
        if d.signups >= 2 {
            out.append(.stat(tone: 1, kicker: "You planned ahead.", big: "\(d.signups)", count: Double(d.signups), small: false,
                             say: "\(p(d.signups, "meeting", nil)) you signed up for before anyone had to ask.",
                             facts: d.firstSignup.isEmpty ? [] : [.init(bold: "The first:", text: WrappedLook.longDay(d.firstSignup))], ghost: ""))
        }
        if d.showUps > 0 || d.teamDone > 0 {
            var facts: [WrappedFact] = []
            if d.showUps > 0 && d.held > 0 { facts.append(.init(bold: "\(d.held)", text: "\(p(d.held, "meeting", nil)) held")) }
            if d.showUps > 0 && d.teamDone > 0 { facts.append(.init(bold: "\(d.teamDone)", text: "\(p(d.teamDone, "task", nil)) finished")) }
            if d.came > 0 && d.held > 0 { facts.append(.init(bold: "\(d.rate)%", text: "of them had you in the room")) }
            let n = d.showUps > 0 ? d.showUps : d.teamDone
            out.append(.stat(tone: 3, kicker: "And you weren't alone.", big: "\(n)", count: Double(n), small: false,
                             say: d.showUps > 0 ? "times someone on System Overload walked in to build." : "\(p(d.teamDone, "task", nil)) finished by the team.",
                             facts: facts, ghost: "6059"))
        }
        let badges = d.badges
        if !badges.isEmpty { out.append(.badges(badges)) }
        out.append(.summary(d, empty: out.count == 1, soFar: soFar))
        return out
    }
}

// MARK: - The story

struct WrappedStoryView: View {
    let season: Season
    /// How to show it, for an owner looking before it's out. Everyone else gets it the way it was released.
    var preview: WrappedRelease? = nil
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var pages: [WrappedPage] = []
    @State private var at = 0
    @State private var forward = true
    @State private var width: CGFloat = 390

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 14) {
                HStack(spacing: 10) {
                    HStack(spacing: 4) {
                        ForEach(pages.indices, id: \.self) { i in
                            Capsule().fill(.white.opacity(i <= at ? 0.9 : 0.22)).frame(height: 3)
                        }
                    }
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 34, height: 34).background(.white.opacity(0.14), in: Circle())
                    }
                    .accessibilityLabel("Close")
                }
                .padding(.horizontal, 16)

                ZStack {
                    if pages.isEmpty {
                        WrappedLoadingCard()
                    } else {
                        WrappedCardView(page: pages[at], index: at)
                            .id(at)
                            .transition(.asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                                                    removal: .opacity))
                    }
                }
                .padding(.horizontal, 12)
                .contentShape(Rectangle())
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                // The left third goes back, the rest goes forward, like a story
                .gesture(SpatialTapGesture().onEnded { e in step(e.location.x < width / 3 ? -1 : 1) })
                .gesture(DragGesture(minimumDistance: 30).onEnded { e in
                    if e.translation.height > 120 && abs(e.translation.width) < 80 { dismiss() }
                    else if abs(e.translation.width) > 50 { step(e.translation.width < 0 ? 1 : -1) }
                })

                if !pages.isEmpty {
                    Text("\(at + 1) of \(pages.count)").font(.footnote.weight(.medium)).monospacedDigit().foregroundStyle(.white.opacity(0.55))
                }
            }
            .padding(.vertical, 8)
        }
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .accessibilityAction(named: "Next card") { step(1) }
        .accessibilityAction(named: "Previous card") { step(-1) }
        .task {
            do { pages = WrappedPage.pages(try await model.wrapped(season), soFar: (preview ?? model.wrappedRelease(season)) == .soFar) }
            catch { pages = [.failed(season.name)] }
        }
    }

    private func step(_ by: Int) {
        let to = max(0, min(pages.count - 1, at + by))
        guard to != at else { if by > 0 && at == pages.count - 1 { dismiss() }; return }
        forward = by > 0
        withAnimation(.spring(response: 0.38, dampingFraction: 0.9)) { at = to }
    }
}

/// A placeholder shaped like a card while the season is read.
private struct WrappedLoadingCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            RoundedRectangle(cornerRadius: 6).fill(.white.opacity(0.12)).frame(width: 140, height: 16)
            RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.12)).frame(height: 44)
            RoundedRectangle(cornerRadius: 6).fill(.white.opacity(0.12)).frame(width: 220, height: 16)
            Spacer()
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 30, style: .continuous).fill(Color(white: 0.08)))
        .accessibilityLabel("Loading your season")
    }
}

/// A number that counts up from zero (easeOutCubic), then shows exactly.
private struct CountUpText: View, Animatable {
    var value: Double
    var whole: Bool
    var animatableData: Double { get { value } set { value = newValue } }
    var body: some View { Text(whole ? String(Int(value.rounded())) : WrappedLook.num((value * 100).rounded() / 100)) }
}

struct WrappedCardView: View {
    let page: WrappedPage
    let index: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0.0

    private var tone: Color { WrappedLook.tone(page.tone) }

    var body: some View {
        FitToHeight { content }
            .padding(.horizontal, 28).padding(.top, 28).padding(.bottom, 40)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .foregroundStyle(.white)
            .background {
                ZStack(alignment: .bottomTrailing) {
                    Color(white: 0.07)
                    RadialGradient(colors: [tone.opacity(0.55), tone.opacity(0.12), .clear], center: .topLeading, startRadius: 0, endRadius: 520)
                    RadialGradient(colors: [tone.opacity(0.22), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 360)
                    if case .stat(_, _, _, _, _, _, _, let ghost) = page, !ghost.isEmpty {
                        Text(ghost).font(.system(size: 120, weight: .black)).italic().foregroundStyle(.white.opacity(0.05))
                            // Kept inside the card, clear of its edges (Arnan, 2026-12-03)
                            .lineLimit(1).minimumScaleFactor(0.3).padding(.horizontal, 24).padding(.bottom, 20)
                            .accessibilityHidden(true)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(.white.opacity(0.1), lineWidth: 1))
            }
    }

    @ViewBuilder private var content: some View {
        switch page {
        case let .stat(_, kicker, big, count, small, say, facts, _):
            VStack(alignment: .leading, spacing: 14) {
                Text(kicker).font(.headline).foregroundStyle(tone == Brand.violet ? .white.opacity(0.75) : tone)
                if let count {
                    CountUpText(value: shown, whole: count == count.rounded())
                        .font(.system(size: big.count >= 4 ? 84 : 112, weight: .heavy, design: .rounded))
                        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                        .onAppear { land(count) }
                        .accessibilityLabel(big)
                } else {
                    Text(big).font(.system(size: small ? 40 : 64, weight: .heavy)).fixedSize(horizontal: false, vertical: true)
                }
                if !say.isEmpty { Text(say).font(.title3.weight(.semibold)).foregroundStyle(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true) }
                if !facts.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(facts, id: \.self) { f in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                if let dot = f.dot { Circle().fill(dot).frame(width: 9, height: 9) }
                                (Text(f.bold).fontWeight(.bold) + Text(" " + f.text).foregroundColor(.white.opacity(0.78))).font(.body)
                            }
                        }
                    }
                    .padding(.top, 10)
                }
                Spacer(minLength: 0)
            }
        case let .badges(list):
            let gold = list.filter { $0.level == 3 }.count
            VStack(alignment: .leading, spacing: 14) {
                Text("You earned \(list.count == 1 ? "a badge" : "\(list.count) badges")" + (gold > 0 ? ", \(gold) gold" : ""))
                    .font(.headline).foregroundStyle(tone)
                ForEach(Array(list.prefix(6).enumerated()), id: \.element.id) { i, b in
                    HStack(spacing: 14) {
                        MedalView(symbol: b.badge.symbol, level: b.level, size: 46)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(b.badge.name).font(.headline)
                            (Text(Badge.levelNames[b.level]).foregroundColor(MedalView.metal(b.level)).fontWeight(.semibold)
                             + Text(" · " + b.says).foregroundColor(.white.opacity(0.72))).font(.subheadline)
                        }
                    }
                    .modifier(RiseIn(delay: Double(i) * 0.07, reduce: reduceMotion))
                }
                if list.count > 6 {
                    Text("+\(list.count - 6) more. See them all in You › Badges.").font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.7))
                }
                Spacer(minLength: 0)
            }
        case let .summary(d, empty, soFar):
            summary(d, empty: empty, soFar: soFar)
        case let .failed(name):
            VStack(alignment: .leading, spacing: 14) {
                Text(name).font(.headline).foregroundStyle(.white.opacity(0.75))
                Text("Couldn't load it").font(.system(size: 40, weight: .heavy))
                Text("Check your connection and try again.").font(.title3.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder private func summary(_ d: WrappedStats, empty: Bool, soFar: Bool) -> some View {
        let badges = d.badges
        let tiles: [(String, String)] = [
            (WrappedLook.num(d.score.score), d.score.score == 1 ? "shift" : "shifts"),
            (d.hours > 0 ? "\(d.hours)" : "\(d.tasksDone)", d.hours > 0 ? "hours" : Badge.plural(d.tasksDone, "task") + " done"),
            (d.hours > 0 ? "\(d.tasksDone)" : "\(d.signups)", d.hours > 0 ? Badge.plural(d.tasksDone, "task") + " done" : Badge.plural(d.signups, "signup")),
            (d.streak > 1 ? "\(d.streak)" : d.topPct > 0 ? "\(d.topPct)%" : "\(d.itemsDone)", d.streak > 1 ? "week streak" : d.topPct > 0 ? "top of the team" : "action items"),
        ]
        VStack(alignment: .leading, spacing: 16) {
            Text(empty ? d.season.name : d.season.name + (soFar ? ", so far" : "")).font(.headline).foregroundStyle(.white.opacity(0.75))
            Text(empty ? "Not much here yet" : d.firstName).font(.system(size: 52, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.5)
            if empty {
                Text("Once you've been to a meeting or finished a task this season, it shows up here.").font(.title3.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
            } else {
                if let top = badges.first {
                    HStack(spacing: 10) {
                        MedalView(symbol: top.badge.symbol, level: top.level, size: 30)
                        Text(top.badge.name).font(.title3.weight(.bold)).foregroundStyle(MedalView.metal(top.level))
                    }
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                    ForEach(tiles.indices, id: \.self) { i in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tiles[i].0).font(.system(size: 34, weight: .heavy, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                            Text(tiles[i].1).font(.subheadline.weight(.medium)).foregroundStyle(.white.opacity(0.7))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                }
                Text(soFar ? "And the season isn't over yet." : "That's a season to be proud of.").font(.title3.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
                Text("System Overload · FRC 6059").font(.footnote.weight(.bold)).tracking(1.2).textCase(.uppercase).foregroundStyle(.white.opacity(0.5))
            }
            if !d.hasMarks { Text("Attendance couldn't be read, so shifts aren't counted here.").font(.footnote).foregroundStyle(.white.opacity(0.6)) }
            Spacer(minLength: 0)
        }
    }

    private func land(_ to: Double) {
        guard !reduceMotion, to > 0 else { shown = to; return }
        shown = 0
        let duration = min(1.5, 0.65 + to * 0.022)
        withAnimation(.timingCurve(0.33, 1, 0.68, 1, duration: duration)) { shown = to } completion: {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }
}

/// Rows that rise into place one after another, once.
private struct RiseIn: ViewModifier {
    let delay: Double
    let reduce: Bool
    @State private var on = false
    func body(content: Content) -> some View {
        content
            .opacity(on || reduce ? 1 : 0)
            .offset(y: on || reduce ? 0 : 12)
            .onAppear { withAnimation(.spring(response: 0.45, dampingFraction: 0.85).delay(delay)) { on = true } }
    }
}

// MARK: - Medals

/// A badge's medal in its level's metal (.medal.lv0-3 on the website). Not earned: a dashed ring.
struct MedalView: View {
    let symbol: String
    let level: Int
    var size: CGFloat = 52

    /// The level's colour for text and pips: bright on dark, deeper on light so silver and gold stay readable.
    static func metal(_ level: Int) -> Color {
        func pair(_ dark: UInt32, _ light: UInt32) -> Color {
            func ui(_ v: UInt32) -> UIColor { UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1) }
            return Color(UIColor { $0.userInterfaceStyle == .dark ? ui(dark) : ui(light) })
        }
        switch level {
        case 1: return pair(0xD9A06C, 0xA4622E)
        case 2: return pair(0xC9CCD4, 0x6E7380)
        case 3: return pair(0xF2C94C, 0xA97A06)
        default: return .secondary
        }
    }
    static func stops(_ level: Int) -> [Gradient.Stop] {
        switch level {
        case 1: [.init(color: Color(hex: "#f4c59a")!, location: 0), .init(color: Color(hex: "#c98a52")!, location: 0.38), .init(color: Color(hex: "#7d4a22")!, location: 0.62), .init(color: Color(hex: "#e0a776")!, location: 1)]
        case 2: [.init(color: .white, location: 0), .init(color: Color(hex: "#d9dbe0")!, location: 0.35), .init(color: Color(hex: "#8e919a")!, location: 0.6), .init(color: Color(hex: "#f1f1f3")!, location: 1)]
        default: [.init(color: Color(hex: "#fff4c2")!, location: 0), .init(color: Color(hex: "#f2c94c")!, location: 0.35), .init(color: Color(hex: "#a87711")!, location: 0.62), .init(color: Color(hex: "#ffe08a")!, location: 1)]
        }
    }

    var body: some View {
        ZStack {
            if level == 0 {
                Circle().strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])).foregroundStyle(.secondary.opacity(0.6))
                Image(systemName: symbol).font(.system(size: size * 0.42, weight: .semibold)).foregroundStyle(.secondary)
            } else {
                Circle().fill(LinearGradient(stops: Self.stops(level), startPoint: UnitPoint(x: 0.3, y: 0), endPoint: UnitPoint(x: 0.7, y: 1)))
                    .overlay(Circle().strokeBorder(.white.opacity(0.5), lineWidth: 1))
                    .shadow(color: Self.metal(level).opacity(level == 3 ? 0.5 : 0.35), radius: size * 0.16, y: size * 0.08)
                Image(systemName: symbol).font(.system(size: size * 0.42, weight: .bold))
                    .foregroundStyle(Color(red: level == 2 ? 0.04 : 0.1, green: level == 2 ? 0.05 : 0.07, blue: level == 2 ? 0.06 : 0.02))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Lays a card out at full size, and shrinks it to fit when it holds more than a short phone can show, so nothing
/// runs into the card's bottom edge.
private struct FitToHeight<Content: View>: View {
    @ViewBuilder var content: Content
    @State private var natural: CGFloat = 0
    var body: some View {
        GeometryReader { geo in
            let s = natural > geo.size.height && natural > 0 ? geo.size.height / natural : 1
            content
                .frame(width: geo.size.width, alignment: .topLeading)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { natural = $0 }
                .scaleEffect(s, anchor: .topLeading)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
    }
}
