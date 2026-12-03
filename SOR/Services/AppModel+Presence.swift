import Foundation
import FirebaseFirestore

/// Who is in the app right now. Every signed-in phone writes presence/{uid} once a minute while the app is open
/// (and online=false when it goes to the background); only the two owners can read it.
struct PresenceEntry: Identifiable, Hashable {
    let id: String
    var name: String
    var platform: String
    var version: String
    var online: Bool
    var lastSeen: Double
    init(id: String, _ d: Doc) {
        self.id = id; name = d.str("name"); platform = d.str("platform"); version = d.str("version")
        online = d.bool("online"); lastSeen = d.num("lastSeen")
    }
    /// Online and heard from in the last 3 minutes (a killed app never says goodbye).
    func isOnNow(_ now: Double) -> Bool { online && now - lastSeen < 180_000 }
}

extension AppModel {
    func setPresence(_ online: Bool) async {
        guard !demo, phase == .ready, !uid.isEmpty else { return }
        try? await db.document("presence/\(uid)").setData([
            "uid": uid, "name": profile?.name ?? authName, "platform": "ios", "version": Self.appVersion,
            "online": online, "lastSeen": nowMs,
        ])
    }

    /// Call when the app comes to the front: says "here" now and every minute until `presenceStop`.
    func presenceStart() {
        presenceTask?.cancel()
        presenceTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.setPresence(true)
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    func presenceStop() {
        presenceTask?.cancel(); presenceTask = nil
        Task { await setPresence(false) }
    }

    /// The two owners only: everyone's presence, newest first.
    func wantPresence() {
        guard isOwner, phase == .ready, lazyRegs["presence"] == nil else { return }
        lazyRegs["presence"] = db.collection("presence").addSnapshotListener { [weak self] snap, _ in
            MainActor.assumeIsolated {
                self?.presence = (snap?.documents ?? []).map { PresenceEntry(id: $0.documentID, $0.data()) }.sorted { $0.lastSeen > $1.lastSeen }
                self?.loaded.insert("presence")
            }
        }
    }
}
