import SwiftUI
import CoreMotion

// Home opens on a render of the team's robot, with glass floating over it (the user's pick for 1.3.0, 2027-01-01).
// The robot is a still picture, path-traced from the CAD (tools/robot-render), so it costs no more to draw than a photo.

/// How far the phone is tipped from how it's being held, -1...1 each way. Only runs while the hero is on screen.
@Observable final class Tilt {
    private(set) var x: CGFloat = 0
    private(set) var y: CGFloat = 0
    @ObservationIgnored private let motion = CMMotionManager()
    @ObservationIgnored private var rest: (Double, Double)?

    func start() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1 / 30
        motion.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let self, let g = m?.gravity else { return }
            // "Level" drifts to however the phone is held, so the picture always settles back to centre
            let r = rest ?? (g.x, g.y)
            rest = (r.0 + (g.x - r.0) * 0.02, r.1 + (g.y - r.1) * 0.02)
            let nx = max(-1, min(1, (g.x - r.0) * 3)), ny = max(-1, min(1, (g.y - r.1) * 3))
            x += (nx - x) * 0.15; y += (ny - y) * 0.15
        }
    }
    func stop() { motion.stopDeviceMotionUpdates(); rest = nil }
}

/// Moves with the phone: the deeper the layer, the less it travels.
private struct Floats: ViewModifier {
    let tilt: Tilt
    let travel: CGFloat
    func body(content: Content) -> some View { content.offset(x: tilt.x * travel, y: -tilt.y * travel) }
}

struct RobotHero<Top: View, Panel: View, Tile: View>: View {
    @ViewBuilder var top: Top
    /// The glass panel with the headline
    @ViewBuilder var panel: Panel
    /// A smaller piece of glass over the panel's corner
    @ViewBuilder var tile: Tile

    @State private var tilt = Tilt()
    /// 0 dark, 1 lit: the lights come up once, when Home first opens
    @State private var lights = 0.0
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var phase

    private static var stage: CGFloat { 344 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            top
            Color.clear.frame(height: Self.stage)
            panel
                .padding(Space.s2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glass()
                .overlay(alignment: .topTrailing) {
                    // Its bottom edge laps 8 over the panel, however tall its text makes it, so it never covers the words
                    tile.modifier(Floats(tilt: tilt, travel: 8)).padding(.trailing, Space.s2).alignmentGuide(.top) { $0[.bottom] - Space.s1 }
                }
                .modifier(Floats(tilt: tilt, travel: 4))
        }
        .padding(.horizontal, Space.margin)
        .padding(.top, Space.s1)
        .padding(.bottom, Space.s3 + Space.s4) // like heroSurface
        .background(alignment: .top) { scene }
        .onAppear {
            if !still { tilt.start() }
            guard lights == 0 else { return }
            if still { lights = 1 } else { withAnimation(.easeOut(duration: 1.4).delay(0.15)) { lights = 1 } }
        }
        .onDisappear { tilt.stop() }
        .onChange(of: phase) { _, now in if now == .active && !still { tilt.start() } else { tilt.stop() } }
    }

    private var scene: some View {
        GeometryReader { g in
            let w = g.size.width, dark = scheme == .dark
            let art = w * 1.42
            ZStack(alignment: .top) {
                // The room: the team's red from behind, and a white lamp up in the corner, as in the render
                ZStack {
                    lamp(Brand.red, dark ? 0.3 : 0.18, UnitPoint(x: 0.12, y: 0.26), w * 0.95)
                    lamp(.white, dark ? 0.12 : 0.6, UnitPoint(x: 0.9, y: 0.16), w * 0.85)
                    lamp(Brand.red, dark ? 0.22 : 0.1, UnitPoint(x: 1, y: 0.62), w * 0.8)
                }
                .frame(width: w, height: g.size.height + 400).padding(.top, -200)
                .opacity(lights)
                .modifier(Floats(tilt: tilt, travel: -12))

                Image("Robot").resizable().scaledToFit().frame(width: art)
                    .mask { LinearGradient(stops: [.init(color: .black, location: 0.78), .init(color: .clear, location: 0.99)], startPoint: .top, endPoint: .bottom) }
                    .brightness(dark ? (lights - 1) * 0.35 : 0)
                    .opacity(0.25 + 0.75 * lights)
                    .modifier(Floats(tilt: tilt, travel: -6))
                    .frame(width: w).offset(x: -w * 0.02, y: 8)
                    .visualEffect { [still] view, g in
                        // Scrolls slower than the glass in front of it
                        view.offset(y: still ? 0 : max(0, -g.frame(in: .scrollView).minY) * 0.3)
                    }
            }
            .frame(width: w, height: g.size.height, alignment: .top)
            .mask(alignment: .bottom) {
                // Runs on above the screen for pull to refresh, and melts into the page at the bottom
                LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.8), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)
                    .padding(.top, -400)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func lamp(_ c: Color, _ k: Double, _ at: UnitPoint, _ r: CGFloat) -> some View {
        RadialGradient(stops: [.init(color: c.opacity(k), location: 0), .init(color: c.opacity(k * 0.35), location: 0.5), .init(color: c.opacity(0), location: 1)], center: at, startRadius: 0, endRadius: r)
    }
}
