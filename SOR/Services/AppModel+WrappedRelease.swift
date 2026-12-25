import Foundation
import FirebaseFirestore

/// How a season's Wrapped is out (settings/wrapped on the website, mod-wrapped in index.html).
enum WrappedRelease: String, CaseIterable {
    case soFar = "sofar", overall
    var label: String { self == .soFar ? "So far" : "Overall" }
}

/// Nobody sees a season's Wrapped until one of the two owners releases it (Arnan, 2026-12-24). It lives in settings/wrapped
/// { seasons: { <season id>: "sofar" | "overall" }, by, byName, at }: a season that isn't listed isn't out. Badges count
/// released seasons only. The website and the Android app read and write the same document: change all three together.
extension AppModel {
    private var wrappedReleases: [String: String] { settings["wrapped"]?["seasons"] as? [String: String] ?? [:] }

    func wrappedRelease(_ s: Season) -> WrappedRelease? { wrappedReleases[s.id].flatMap(WrappedRelease.init) }

    /// Only the seasons passed in change, on top of what's saved now (nil takes one back).
    func releaseWrapped(_ changes: [String: WrappedRelease?]) async throws {
        var next = wrappedReleases
        for (id, r) in changes { next[id] = r?.rawValue }
        if demo { settings["wrapped"] = ["seasons": next]; return }
        guard isOwner else { return }
        try await db.document("settings/wrapped").setData(["seasons": next, "by": uid, "byName": profile?.name ?? authName, "at": nowMs])
    }
}
