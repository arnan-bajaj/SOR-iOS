import SwiftUI
import CoreMotion
import QuartzCore

// Badges, collected (the website's openBadges, native): every badge, lit if you've earned it in any season, with
// how far you got (bronze, silver, gold) and what the next level takes; dimmed with how to earn it if you haven't.
// Tapping one shows it as a holographic trading card that follows how you hold the phone.

struct BadgesView: View {
    @Environment(AppModel.self) private var model
    @State private var progress: [BadgeProgress]?
    @State private var open: BadgeProgress?

    var body: some View {
        ScrollView {
            if let progress {
                let got = progress.filter { $0.level > 0 }
                let gold = got.filter { $0.level == 3 }.count
                Text("\(got.count) of \(Badge.all.count) collected" + (gold > 0 ? " · \(gold) gold" : ""))
                    .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                    ForEach(progress) { g in
                        Button { open = g } label: { BadgeCell(g: g) }
                            .buttonStyle(PressableStyle())
                            .accessibilityLabel(g.level > 0 ? "\(g.badge.name), \(Badge.levelNames[g.level])" : "\(g.badge.name), not earned yet")
                    }
                }
                .padding(.horizontal, 16)
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                    ForEach(0..<8, id: \.self) { _ in
                        VStack(alignment: .leading, spacing: 10) {
                            Circle().fill(.secondary.opacity(0.15)).frame(width: 52, height: 52)
                            RoundedRectangle(cornerRadius: 5).fill(.secondary.opacity(0.15)).frame(width: 100, height: 14)
                            RoundedRectangle(cornerRadius: 5).fill(.secondary.opacity(0.15)).frame(height: 12)
                        }
                        .frame(maxWidth: .infinity, minHeight: 170, alignment: .topLeading)
                        .padding(14).glass(20)
                    }
                }
                .padding(16)
                .accessibilityLabel("Loading your badges")
            }
        }
        .contentMargins(.bottom, 24, for: .scrollContent)
        .appBackground(Brand.violet)
        .navigationTitle("Badges")
        .navigationBarTitleDisplayMode(.large)
        .task { await load() }
        .fullScreenCover(item: $open) { g in
            BadgeCardScreen(g: g).presentationBackground(.black.opacity(0.95))
        }
    }

    /// Each season read the way its Wrapped is (once per visit), then every badge's best level across them.
    private func load() async {
        var seen: [WrappedStats] = []
        for s in model.wrappedSeasons {
            if let d = try? await model.wrapped(s) { seen.append(d) }
        }
        let all = Badge.all.map { b in
            BadgeProgress(badge: b, by: seen.map { EarnedBadge(badge: b, level: b.level($0), stats: $0) }.filter { $0.level > 0 }.sorted { $0.level > $1.level })
        }
        // Earned first, gold to bronze; the rest after, still to get
        withAnimation(.easeOut(duration: 0.25)) {
            progress = all.filter { $0.level > 0 }.sorted { $0.level > $1.level } + all.filter { $0.level == 0 }
        }
    }
}

private struct BadgeCell: View {
    let g: BadgeProgress
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topTrailing) {
                MedalView(symbol: g.badge.symbol, level: g.level, size: 52)
                if g.by.count > 1 {
                    Text("×\(g.by.count)").font(.caption2.weight(.heavy)).foregroundStyle(.white)
                        .padding(.horizontal, 5).padding(.vertical, 1).background(Brand.violet, in: Capsule()).offset(x: 10, y: -4)
                } else if g.level == 0 {
                    Image(systemName: "lock.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
                        .padding(4).background(.thinMaterial, in: Circle()).offset(x: 4, y: -2)
                }
            }
            Text(g.badge.name).font(.headline).foregroundStyle(.primary).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 4) {
                ForEach(1...3, id: \.self) { k in
                    Capsule().fill(k <= g.level ? MedalView.metal(k) : Color.secondary.opacity(0.2)).frame(width: 16, height: 4)
                }
            }
            if let best = g.best {
                (Text(Badge.levelNames[best.level]).foregroundColor(MedalView.metal(best.level)).fontWeight(.semibold) + Text(" · " + best.says).foregroundColor(.secondary))
                    .font(.caption).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Text(g.level == 3 ? "Maxed out" : g.next).font(.caption2.weight(.medium)).foregroundStyle(.tertiary)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                FlowLayout(spacing: 4) {
                    ForEach(g.by, id: \.stats.season.id) { e in
                        Text(e.stats.season.name).font(.caption2.weight(.semibold)).foregroundStyle(MedalView.metal(e.level))
                            .padding(.horizontal, 6).padding(.vertical, 2).background(MedalView.metal(e.level).opacity(0.14), in: Capsule())
                    }
                }
            } else {
                Text(g.badge.need(g.badge.levels[0])).font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 170, alignment: .topLeading)
        .padding(14)
        .glass(20, tint: g.level > 0 ? MedalView.metal(g.level) : nil)
        .opacity(g.level == 0 ? 0.72 : 1)
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

// MARK: - One badge, as a card

/// The badge as a trading card (the website's openBadgeCard, after a "2026 Wrapped" racing card the user sent):
/// a notched card in its level's metal, the medal in a big ring, the season up the side, what you did along the bottom.
/// Tilting the phone tilts the card (Core Motion; the user asked for this in the app, 2026-12-02), and so does a finger.
/// A rainbow sheen and a glare follow the light. Held still, it floats a little. Reduce Motion: it sits still.
struct BadgeCardScreen: View {
    let g: BadgeProgress
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tilt = CardTilt()

    var body: some View {
        GeometryReader { geo in
            let k = max(0.6, min(1.25, (geo.size.width - 40) / BadgeCard.w, (geo.size.height - 170) / BadgeCard.h))
            ZStack(alignment: .topTrailing) {
                Color.clear.contentShape(Rectangle()).onTapGesture { dismiss() }
                VStack(spacing: 22) {
                    BadgeCard(g: g, x: tilt.x, y: tilt.y)
                        .frame(width: BadgeCard.w, height: BadgeCard.h)
                        .scaleEffect(k)
                        .frame(width: BadgeCard.w * k, height: BadgeCard.h * k)
                        .gesture(DragGesture(minimumDistance: 0)
                            .onChanged { v in
                                let w = BadgeCard.w * k, h = BadgeCard.h * k
                                tilt.touch = CGPoint(x: max(-1, min(1, v.location.x / w * 2 - 1)), y: max(-1, min(1, v.location.y / h * 2 - 1)))
                            }
                            .onEnded { _ in tilt.touch = nil })
                    Text(g.next).font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.75))
                        .multilineTextAlignment(.center).frame(maxWidth: 340).padding(.horizontal, 24)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 36, height: 36).background(.white.opacity(0.14), in: Circle())
                }
                .padding(16)
                .accessibilityLabel("Close")
            }
        }
        .preferredColorScheme(.dark)
        .accessibilityElement(children: .contain)
        .onAppear { if !reduceMotion { tilt.start() } }
        .onDisappear { tilt.stop() }
    }
}

/// The card's tilt: a spring toward a target. A finger wins; otherwise the phone's tilt (relative to how you held it
/// when the card opened, about ±30° to the edge) plus a gentle float. Velocity carries, so a flick overshoots a little.
@Observable @MainActor final class CardTilt {
    var x = 0.0
    var y = 0.0
    @ObservationIgnored var touch: CGPoint?
    @ObservationIgnored private var vx = 0.0
    @ObservationIgnored private var vy = 0.0
    @ObservationIgnored private var phone: CGPoint?
    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var proxy: LinkProxy?
    @ObservationIgnored private let motion = CMMotionManager()
    @ObservationIgnored private var reference: CMAttitude?
    @ObservationIgnored private var last = CACurrentMediaTime()
    @ObservationIgnored private let started = CACurrentMediaTime()

    /// The website's spring: response 0.45 s, damping 0.72.
    private let k = pow(2 * Double.pi / 0.45, 2), c = 4 * Double.pi * 0.72 / 0.45

    func start() {
        guard link == nil else { return }
        let proxy = LinkProxy { [weak self] in self?.frame() }
        self.proxy = proxy
        let link = CADisplayLink(target: proxy, selector: #selector(LinkProxy.tick))
        link.add(to: .main, forMode: .common)
        self.link = link
        last = CACurrentMediaTime()
        if motion.isDeviceMotionAvailable {
            motion.deviceMotionUpdateInterval = 1 / 60
            motion.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
                guard let m else { return }
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if self.reference == nil { self.reference = m.attitude.copy() as? CMAttitude }
                    let a = m.attitude
                    if let ref = self.reference { a.multiply(byInverseOf: ref) }
                    let span = Double.pi / 6 // 30°
                    self.phone = CGPoint(x: max(-1, min(1, a.roll / span)), y: max(-1, min(1, a.pitch / span)))
                }
            }
        }
    }

    func stop() {
        link?.invalidate()
        link = nil
        proxy = nil
        motion.stopDeviceMotionUpdates()
    }

    private func frame() {
        let now = CACurrentMediaTime()
        let dt = min(0.032, now - last)
        last = now
        let t = now - started
        let float = CGPoint(x: sin(t / 1.9) * 0.22, y: cos(t / 2.6) * 0.16)
        let want: CGPoint
        if let touch { want = touch }
        else if let phone { want = CGPoint(x: phone.x + float.x * 0.4, y: phone.y + float.y * 0.4) }
        else { want = float }
        vx += (k * (want.x - x) - c * vx) * dt
        vy += (k * (want.y - y) - c * vy) * dt
        x += vx * dt
        y += vy * dt
    }
}

/// CADisplayLink holds its target strongly; this keeps it from holding the tilt.
private final class LinkProxy: NSObject {
    let fire: () -> Void
    init(_ fire: @escaping () -> Void) { self.fire = fire }
    @objc func tick() { MainActor.assumeIsolated { fire() } }
}

/// The notched outline, drawn for 320 × 448: a tab cut out of the top-left for the medal's ring.
struct NotchedCard: Shape {
    func path(in r: CGRect) -> Path {
        let sx = r.width / 320, sy = r.height / 448
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * sx, y: r.minY + y * sy) }
        var path = Path()
        path.move(to: p(24, 52))
        path.addLine(to: p(122, 52))
        path.addQuadCurve(to: p(148, 26), control: p(148, 52))
        path.addQuadCurve(to: p(174, 0), control: p(148, 0))
        path.addLine(to: p(296, 0))
        path.addQuadCurve(to: p(320, 24), control: p(320, 0))
        path.addLine(to: p(320, 424))
        path.addQuadCurve(to: p(296, 448), control: p(320, 448))
        path.addLine(to: p(24, 448))
        path.addQuadCurve(to: p(0, 424), control: p(0, 448))
        path.addLine(to: p(0, 76))
        path.addQuadCurve(to: p(24, 52), control: p(0, 52))
        path.closeSubpath()
        return path
    }
}

struct BadgeCard: View {
    static let w: CGFloat = 320, h: CGFloat = 448
    let g: BadgeProgress
    let x: Double
    let y: Double
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var level: Int { g.level }
    private var faceStops: [Gradient.Stop] {
        let hex: [(String, Double)] = switch level {
        // Each rank its own metal, and showier as it goes up (the user, 2026-12-03)
        case 1: [("#f3c08f", 0), ("#c27a43", 0.3), ("#7a4220", 0.66), ("#3b2014", 1)]
        case 2: [("#f6f8fc", 0), ("#c3c9d4", 0.28), ("#7b8494", 0.62), ("#2e3440", 1)]
        case 3: [("#fff4b8", 0), ("#f7cc4a", 0.3), ("#c98a17", 0.62), ("#4d3205", 1)]
        default: [("#2a2c33", 0), ("#17181c", 0.55), ("#2f3138", 1)]
        }
        return hex.map { .init(color: Color(hex: $0.0)!, location: $0.1) }
    }
    private var seasonName: String { g.best?.stats.season.name ?? "Not earned yet" }
    /// "Build Season 2027" → ("Build Season", "2027")
    private var seasonParts: (label: String, year: String) {
        let s = seasonName
        if let r = s.range(of: #"\s*(\d{4})$"#, options: .regularExpression) {
            return (String(s[..<r.lowerBound]), s[r].trimmingCharacters(in: .whitespaces))
        }
        return (s, "")
    }

    var body: some View {
        let d = min(1, hypot(x, y))
        let light = UnitPoint(x: 0.5 + x * 0.5, y: 0.5 + y * 0.5)
        ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                LinearGradient(stops: faceStops, startPoint: .topLeading, endPoint: .bottomTrailing)
                TierPattern(level: level, x: x, y: y).allowsHitTesting(false)
                if !reduceTransparency {
                    // Rainbow foil that slides with the light
                    LinearGradient(colors: ["#ff7eb3", "#ffd36e", "#7dffb1", "#6ecbff", "#b18cff", "#ff7eb3", "#ffd36e", "#7dffb1", "#6ecbff", "#b18cff", "#ff7eb3"].map { Color(hex: $0)! },
                                   startPoint: UnitPoint(x: -0.6 + x * 0.35, y: -0.2 + y * 0.35), endPoint: UnitPoint(x: 1.6 + x * 0.35, y: 1.2 + y * 0.35))
                        .blendMode(.colorDodge)
                        .opacity([0.06, 0.08 + d * 0.14, 0.18 + d * 0.32, 0.3 + d * 0.45][level])
                    if level >= 2 { Sparkle(x: x, y: y, count: level == 3 ? 90 : 40, twinkle: level == 3).blendMode(.overlay).opacity(level == 3 ? 0.85 : 0.5) }
                    if level == 3 { GoldShimmer() }
                }
                LinearGradient(colors: [.clear, Color(red: 10 / 255, green: 8 / 255, blue: 30 / 255).opacity(level >= 2 ? 0.55 : 0.42)], startPoint: UnitPoint(x: 0.5, y: 0.45), endPoint: .bottom)
                RadialGradient(colors: [.white.opacity(0.55), .white.opacity(0.08), .clear], center: light, startRadius: 0, endRadius: 270)
                    .blendMode(.softLight).opacity(0.5 + d * 0.5)
                side
                bottom
            }
            .clipShape(NotchedCard())
            .overlay { frame }
            ring
        }
        .frame(width: Self.w, height: Self.h)
        .foregroundStyle(.white)
        .compositingGroup()
        .shadow(color: level == 3 ? Color(hex: "#f7cc4a")!.opacity(0.45) : .clear, radius: 36)
        .shadow(color: .black.opacity(0.55), radius: 25, y: 30)
        .rotation3DEffect(.degrees(-y * 16), axis: (x: 1, y: 0, z: 0), perspective: 0.45)
        .rotation3DEffect(.degrees(x * 16), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(g.badge.name), \(level > 0 ? Badge.levelNames[level] : "not earned yet"). \(g.best?.says ?? g.badge.need(g.badge.levels[0])).")
    }

    /// The card's edge: a thin line for bronze, a chrome frame for silver, a thick gold one for gold
    @ViewBuilder private var frame: some View {
        switch level {
        case 1:
            NotchedCard().stroke(.white.opacity(0.3), lineWidth: 2).clipShape(NotchedCard())
        case 2:
            ZStack {
                NotchedCard().stroke(LinearGradient(colors: [.white, Color(hex: "#8e96a6")!, .white, Color(hex: "#5d6576")!, .white],
                                                    startPoint: UnitPoint(x: x * 0.5, y: 0), endPoint: UnitPoint(x: 1 + x * 0.5, y: 1)), lineWidth: 8)
                NotchedCard().stroke(.white.opacity(0.75), lineWidth: 1).scaleEffect(x: 0.955, y: 0.968)
            }
            .clipShape(NotchedCard())
        case 3:
            ZStack {
                NotchedCard().stroke(AngularGradient(colors: ["#fff4b8", "#c98a17", "#ffe27a", "#8a5a08", "#fff4b8", "#d9a12a", "#fff4b8"].map { Color(hex: $0)! },
                                                     center: .center, angle: .degrees(x * 40)), lineWidth: 12)
                NotchedCard().stroke(Color(hex: "#fff4b8")!.opacity(0.85), lineWidth: 1.2).scaleEffect(x: 0.94, y: 0.957)
            }
            .clipShape(NotchedCard())
        default:
            EmptyView()
        }
    }

    /// 6059 and the season, up the right side
    private var side: some View {
        VStack(spacing: 14) {
            Text("6059").font(.system(size: 13, weight: .heavy)).foregroundStyle(Color(hex: "#15161a")!)
                .padding(.horizontal, 6).padding(.vertical, 4).background(.white.opacity(0.92), in: RoundedRectangle(cornerRadius: 6))
            HStack(spacing: 8) {
                Text((seasonParts.year.isEmpty ? "" : seasonParts.year + " ") + "WRAPPED").font(.system(size: 26, weight: .black)).italic()
                Text(seasonParts.label.uppercased()).font(.system(size: 11, weight: .semibold)).tracking(1.8).opacity(0.85)
            }
            .fixedSize()
            // Laid out sideways, then turned: its start sits right under the 6059 chip, and it's cut at the bottom
            .frame(width: 262, height: 40, alignment: .leading)
            .rotationEffect(.degrees(90))
            .frame(width: 40, height: 262)
            Spacer(minLength: 0)
        }
        .frame(width: 64, height: Self.h - 124, alignment: .top)
        .overlay(alignment: .leading) { Rectangle().fill(.white.opacity(0.35)).frame(width: 1) }
        .clipped()
        .offset(x: Self.w - 64, y: 14)
    }

    private var bottom: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text(level > 0 ? Badge.levelNames[level].uppercased() : "LOCKED").font(.system(size: 13, weight: .heavy)).tracking(2.3).opacity(0.9)
                if level > 0 { Text(String(repeating: "★", count: level)).font(.system(size: 12, weight: .heavy)).foregroundStyle(level == 3 ? Color(hex: "#fff4b8")! : .white.opacity(0.85)) }
            }
            Text(g.badge.name.uppercased()).font(.system(size: 38, weight: .black)).lineSpacing(-6).minimumScaleFactor(0.6)
                .padding(.top, 2).padding(.bottom, 10).fixedSize(horizontal: false, vertical: true)
            Rectangle().fill(.white.opacity(0.55)).frame(height: 1).padding(.bottom, 6)
            Group {
                Text((g.best?.says ?? g.badge.need(g.badge.levels[0])).uppercased())
                Text(g.by.count > 1 ? "EARNED IN \(g.by.count) SEASONS" : g.best != nil ? "EARNED IN \(seasonName.uppercased())" : "STILL TO COLLECT")
            }
            .font(.system(size: 12.5, weight: .bold)).tracking(0.75).opacity(0.92).padding(.top, 4)
        }
        .shadow(color: .black.opacity(0.25), radius: 6, y: 1)
        .frame(width: Self.w - 22 - 80, alignment: .leading)
        .padding(.leading, 22)
        .padding(.bottom, 22)
        .frame(width: Self.w, height: Self.h, alignment: .bottomLeading)
        .overlay(alignment: .bottomTrailing) {
            Text("FRC 6059").font(.system(size: 10, weight: .heavy)).tracking(1.6).fixedSize()
                .rotationEffect(.degrees(90)).frame(width: 64, height: 70).padding(.bottom, 22)
        }
    }

    /// The medal in a big ring that breaks over the notch, like the photo on the reference card
    private var ring: some View {
        ZStack {
            Circle().fill(Color(red: 10 / 255, green: 10 / 255, blue: 14 / 255).opacity(0.35))
            Circle().fill(RadialGradient(colors: [.white.opacity(0.35), .white.opacity(0.06)], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 106))
            switch level {
            case 3: Circle().strokeBorder(AngularGradient(colors: ["#fff4b8", "#c98a17", "#ffe27a", "#8a5a08", "#fff4b8"].map { Color(hex: $0)! }, center: .center, angle: .degrees(x * 60)), lineWidth: 5)
            case 2: Circle().strokeBorder(LinearGradient(colors: [.white, Color(hex: "#8e96a6")!, .white], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 4)
            default: Circle().strokeBorder(.white.opacity(0.85), lineWidth: 3)
            }
            MedalView(symbol: g.badge.symbol, level: level, size: 112)
                .environment(\.colorScheme, .dark)
        }
        .frame(width: 176, height: 176)
        .shadow(color: .black.opacity(0.35), radius: 17, y: 14)
        .offset(x: 22 + x * 6, y: 8 + y * 6) // a little parallax: it sits above the card
    }
}

/// A few specks of glitter that drift against the tilt.
private struct Sparkle: View {
    let x: Double
    let y: Double
    var count = 70
    var twinkle = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let dots: [(CGFloat, CGFloat, CGFloat)] = {
        var g = SystemRandomNumberGenerator()
        return (0..<90).map { _ in (CGFloat.random(in: 0...1, using: &g), CGFloat.random(in: 0...1, using: &g), CGFloat.random(in: 0.6...1.2, using: &g)) }
    }()
    var body: some View {
        TimelineView(.animation(paused: !twinkle || reduceMotion)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                for (i, (dx, dy, r)) in Self.dots.prefix(count).enumerated() {
                    let shift = i % 2 == 0 ? 8.0 : -12.0
                    let p = CGPoint(x: dx * size.width + x * shift, y: dy * size.height + y * shift)
                    let k = twinkle ? 0.35 + 0.65 * abs(sin(t * 1.7 + Double(i) * 1.3)) : 1
                    let rr = r * (twinkle && i % 7 == 0 ? 1.8 : 1)
                    ctx.opacity = k
                    ctx.fill(Path(ellipseIn: CGRect(x: p.x - rr, y: p.y - rr, width: rr * 2, height: rr * 2)), with: .color(.white))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// A texture under the foil that says the rank at a glance: brushed copper, a silver holo crosshatch, gold sunburst.
private struct TierPattern: View {
    let level: Int
    let x: Double
    let y: Double
    var body: some View {
        Canvas { ctx, size in
            switch level {
            case 1: // brushed metal
                var path = Path()
                var yy = 0.0
                while yy < size.height { path.addRect(CGRect(x: 0, y: yy, width: size.width, height: 0.7)); yy += 3 }
                ctx.fill(path, with: .color(.white.opacity(0.07)))
            case 2: // holo crosshatch that slides with the light
                let off = x * 18 + y * 10
                for dir in [1.0, -1.0] {
                    var path = Path()
                    var k = -size.height
                    while k < size.width + size.height {
                        path.move(to: CGPoint(x: k + off, y: 0))
                        path.addLine(to: CGPoint(x: k + off + dir * size.height, y: size.height))
                        k += 16
                    }
                    ctx.stroke(path, with: .color(.white.opacity(0.09)), lineWidth: 1)
                }
            case 3: // sunburst from behind the medal
                let c = CGPoint(x: 110 + x * 6, y: 96 + y * 6)
                let rays = 40, reach = 900.0
                for i in 0..<rays where i % 2 == 0 {
                    let a0 = (Double(i) / Double(rays)) * 2 * .pi + x * 0.12
                    let a1 = a0 + 2 * .pi / Double(rays)
                    var p = Path()
                    p.move(to: c)
                    p.addLine(to: CGPoint(x: c.x + cos(a0) * reach, y: c.y + sin(a0) * reach))
                    p.addLine(to: CGPoint(x: c.x + cos(a1) * reach, y: c.y + sin(a1) * reach))
                    p.closeSubpath()
                    ctx.fill(p, with: .color(.white.opacity(0.10)))
                }
            default: break
            }
        }
        .blendMode(.overlay)
    }
}

/// Gold only: a band of light that sweeps across the card every few seconds.
private struct GoldShimmer: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3.4) / 3.4 // 0…1
            GeometryReader { g in
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .white.opacity(0.55), location: 0.5), .init(color: .clear, location: 1)],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(width: 90, height: g.size.height * 1.6)
                    .rotationEffect(.degrees(20))
                    .offset(x: -160 + (g.size.width + 320) * min(1, t * 1.6), y: -g.size.height * 0.3)
                    .opacity(t < 0.62 ? 1 : 0)
            }
        }
        .blendMode(.softLight)
        .allowsHitTesting(false)
    }
}
