import Foundation
import UIKit
import FirebaseFirestore

/// What the two owners can see about each phone running the app: presence/{uid}. Every signed-in phone writes only its
/// own document (once a minute while the app is open, online=false when it leaves); only the two owners can read them.
struct PresenceEntry: Identifiable, Hashable {
    let id: String
    var name: String
    var platform: String
    var version: String
    var build: String
    var device: String
    var os: String
    var push: Bool
    var online: Bool
    var lastSeen: Double
    var opens: Int
    /// yyyy-MM-dd → minutes the app was open that day
    var days: [String: Int]
    init(id: String, _ d: Doc) {
        self.id = id; name = d.str("name"); platform = d.str("platform"); version = d.str("version"); build = d.str("build")
        device = d.str("device"); os = d.str("os"); push = d.bool("push"); online = d.bool("online"); lastSeen = d.num("lastSeen")
        opens = Int(d.num("opens"))
        days = (d["days"] as? Doc)?.reduce(into: [:]) { $0[$1.key] = Int(($1.value as? NSNumber)?.doubleValue ?? 0) } ?? [:]
    }
    /// Online and heard from in the last 3 minutes (a killed app never says goodbye).
    func isOnNow(_ now: Double) -> Bool { online && now - lastSeen < 180_000 }
    var platformLabel: String { platform == "ios" ? "iPhone" : "Android" }
    var totalMinutes: Int { days.values.reduce(0, +) }
    var daysActive: Int { days.values.filter { $0 > 0 }.count }
}

extension AppModel {
    static var deviceModel: String {
        var u = utsname(); uname(&u)
        return withUnsafePointer(to: &u.machine) { $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) } }
    }

    /// `opened` counts a new open; `tick` adds a minute to today's activity.
    func setPresence(_ online: Bool, opened: Bool = false, tick: Bool = false) async {
        guard !demo, phase == .ready, !uid.isEmpty else { return }
        var data: Doc = [
            "uid": uid, "name": profile?.name ?? authName, "platform": "ios", "version": Self.appVersion,
            "build": Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "", "device": Self.deviceModel,
            "os": UIDevice.current.systemVersion, "push": pushAllowed, "online": online, "lastSeen": nowMs,
        ]
        if opened { data["opens"] = FieldValue.increment(Int64(1)) }
        if tick { data["days"] = [Day.iso(): FieldValue.increment(Int64(1))] }
        try? await db.document("presence/\(uid)").setData(data, merge: true)
    }

    /// Call when the app comes to the front: says "here" now and every minute until `presenceStop`.
    func presenceStart() {
        presenceTask?.cancel()
        presenceTask = Task { [weak self] in
            var first = true
            while !Task.isCancelled {
                await self?.setPresence(true, opened: first, tick: !first)
                first = false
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
