import SwiftUI
import SafariServices

/// A round photo, or initials on a tint when there's no photo.
struct Avatar: View {
    let name: String
    let photoURL: String
    var size: CGFloat = 32

    var body: some View {
        Group {
            if let url = URL(string: Self.sharp(photoURL, points: size)), !photoURL.isEmpty {
                AsyncImage(url: url) { phase in
                    if let img = phase.image { img.resizable().scaledToFill() } else { initials }
                }
            } else { initials }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }

    /// Google profile photos come at 96 px ("=s96-c"); ask for one sharp enough for the size on screen.
    static func sharp(_ url: String, points: CGFloat) -> String {
        guard url.contains("googleusercontent.com") else { return url }
        let px = max(96, Int(points * 3))
        if let r = url.range(of: #"=s\d+(-c)?$"#, options: .regularExpression) { return url.replacingCharacters(in: r, with: "=s\(px)-c") }
        return url
    }

    private var initials: some View {
        let letters = name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
        // A steady colour per name (Swift's hashValue changes every launch, so the circle used to change colour)
        let hue = Double(name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 360 }) / 360
        return ZStack {
            Circle().fill(Color(hue: hue, saturation: 0.45, brightness: 0.55))
            Text(letters.uppercased()).font(.system(size: size * 0.4, weight: .semibold)).foregroundStyle(.white)
        }
    }
}

struct PersonAvatar: View {
    @Environment(AppModel.self) private var model
    let id: String
    var size: CGFloat = 24
    var body: some View {
        let p = model.person(id)
        Avatar(name: p?.name ?? "?", photoURL: p?.photoURL ?? "", size: size)
    }
}

/// Overlapping faces for a task's owners.
struct AvatarStack: View {
    let ids: [String]
    var size: CGFloat = 22
    var body: some View {
        HStack(spacing: -size * 0.3) {
            ForEach(ids.prefix(4), id: \.self) { id in
                PersonAvatar(id: id, size: size).overlay(Circle().stroke(Color.card, lineWidth: 2))
            }
        }
    }
}

struct Pill: View {
    let text: String
    var systemImage: String?
    var tint: Color = .secondary
    var body: some View {
        HStack(spacing: 4) {
            if let systemImage { Image(systemName: systemImage) }
            Text(text)
        }
        .type(.label, .medium)
        .padding(.horizontal, Space.s1).padding(.vertical, Space.half)
        .foregroundStyle(tint)
        .background(tint.opacity(0.14), in: Capsule())
    }
}

/// Due-date pill coloured by how close it is.
struct DuePill: View {
    let iso: String
    var done = false
    var body: some View {
        if !iso.isEmpty {
            let n = Day.until(iso) ?? 99
            let tint: Color = done ? .secondary : n < 0 ? .red : n <= 2 ? .orange : .secondary
            Pill(text: n < 0 && !done ? "Overdue · \(Day.pretty(iso))" : Day.pretty(iso), systemImage: "calendar", tint: tint)
        }
    }
}

struct SubteamDot: View {
    let color: Color
    var size: CGFloat = 9
    var body: some View { Circle().fill(color).frame(width: size, height: size) }
}

/// A rounded card on the page background.
struct Card<Content: View>: View {
    var level: GlassLevel = .base
    var spacing: CGFloat = Space.tight
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: spacing) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Space.s2)
            .glass(level: level)
    }
}

extension View {
    /// A tick circle or a face next to text that can run to several lines: level with the middle of the first one.
    func besideFirstLine() -> some View { modifier(BesideFirstLine()) }
}
private struct BesideFirstLine: ViewModifier {
    @ScaledMetric(relativeTo: .body) private var line: CGFloat = 20
    func body(content: Content) -> some View { content.frame(height: line) }
}

struct SectionTitle: View {
    let text: String
    var body: some View {
        Text(text).type(.heading).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, Space.s2).accessibilityAddTraits(.isHeader)
    }
}

/// Placeholder rows shaped like the content while it loads (the website's skeletons).
struct SkeletonRows: View {
    var count = 4
    var body: some View {
        VStack(spacing: 8) {
            ForEach(0..<count, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.card).frame(height: 64)
            }
        }
        .redacted(reason: .placeholder)
        .opacity(0.7)
    }
}

/// A page of the website in Safari's sheet. Google lets people sign in there (it won't in an embedded web view).
struct SafariView: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController { SFSafariViewController(url: url) }
    func updateUIViewController(_ vc: SFSafariViewController, context: Context) {}
}

extension URL: @retroactive Identifiable { public var id: String { absoluteString } }

/// A short message that floats above the tab bar and goes away by itself. With the keyboard up it sits just
/// above the keyboard instead of 70 points over it; a tap sends it away early.
struct ToastModifier: ViewModifier {
    @Environment(AppModel.self) private var model
    @State private var keyboard = false
    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            ZStack {
                if let t = model.toast {
                    Text(t)
                        .type(.detail, .medium)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        .background(.regularMaterial, in: Capsule())
                        .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
                        .id(t)
                        .transition(.asymmetric(insertion: .offset(y: 16).combined(with: .opacity).combined(with: .scale(scale: 0.96)),
                                                removal: .opacity.combined(with: .scale(scale: 0.96))))
                        .onTapGesture { model.toast = nil }
                        .task(id: t) {
                            try? await Task.sleep(for: .seconds(3))
                            if model.toast == t { model.toast = nil }
                        }
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, keyboard ? 12 : 70)
            .animation(.spring(response: 0.4, dampingFraction: 0.85), value: model.toast)
            .animation(.spring(response: 0.4, dampingFraction: 0.9), value: keyboard)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboard = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboard = false }
    }
}

/// Lays children out in rows, wrapping onto the next line (for subteam chips and pills).
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews)
        let height = rows.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(0, rows.count - 1))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews) {
            var x = bounds.minX
            for i in row.items {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + lineSpacing
        }
    }

    private struct Row { var items: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, _ subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            let extra = rows[rows.count - 1].items.isEmpty ? size.width : size.width + spacing
            if rows[rows.count - 1].width + extra > width && !rows[rows.count - 1].items.isEmpty {
                rows.append(Row())
            }
            let add = rows[rows.count - 1].items.isEmpty ? size.width : size.width + spacing
            rows[rows.count - 1].items.append(i)
            rows[rows.count - 1].width += add
            rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
        }
        return rows
    }
}

/// What a list says when there's nothing in it: what belongs here, and the way to add it if you can.
struct EmptyNote: View {
    let systemImage: String
    let title: String
    var detail = ""
    var action: (label: String, run: () -> Void)?
    var body: some View {
        VStack(spacing: Space.s1) {
            Image(systemName: systemImage).type(.figure, .regular).foregroundStyle(.secondary).padding(.bottom, Space.half).accessibilityHidden(true)
            Text(title).type(.heading)
            if !detail.isEmpty { Text(detail).type(.detail).foregroundStyle(.secondary) }
            if let action {
                Button(action.label, action: action.run).type(.detail, .semibold).buttonStyle(.bordered).buttonBorderShape(.capsule).padding(.top, Space.s1)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(Space.s3)
        .glass(Radius.card)
    }
}
