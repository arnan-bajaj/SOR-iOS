import Foundation
import UIKit
import FirebaseFirestore

/// What the two owners can see about each phone running the app: presence/{uid} (You › Who's Online). Every signed-in
/// phone writes only its own document; only the two owners can read them.
///
/// Who's Online first wrote once a minute while the app was open, and both owners' phones kept a listener on every
/// document all the time, so each of those writes was also two reads; that was taken out on 2026-12-06 for the database's
/// daily quota. Since 1.1.3 it is back, but a phone writes only:
///   • when it comes to the front from the background (not when Control Center or a sheet only made it inactive),
///   • every `presenceBeat` (5 minutes) while it stays open, adding those minutes to today,
///   • when it goes to the background, `presenceLeaveDelay` (20 s) later, and not at all if it's back by then,
/// and the owners listen only while Who's Online or People's Notifications is on screen.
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
    /// Online and heard from within one beat and a bit (a killed app never says goodbye).
    func isOnNow(_ now: Double) -> Bool { online && now - lastSeen < (AppModel.presenceBeat + 120) * 1000 }
    /// 1.1.3 and later write while open and when they leave; earlier builds write only when opened (their documents
    /// are merged into, never replaced, so their last online, version and phone stay as they were).
    var reportsMinutes: Bool { version.compare("1.1.3", options: .numeric) != .orderedAscending }
    var platformLabel: String { platform == "ios" ? "iPhone" : "Android" }
    var totalMinutes: Int { days.values.reduce(0, +) }
    var daysActive: Int { days.values.filter { $0 > 0 }.count }
}

extension AppModel {
    static var deviceModel: String {
        var u = utsname(); uname(&u)
        return withUnsafePointer(to: &u.machine) { $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) } }
    }

    static let presenceBeat: Double = 300
    static let presenceLeaveDelay: Double = 20

    /// `opened` counts a new open; `minutes` are added to today's activity; `at` is when (ms), now if nil.
    func setPresence(_ online: Bool, opened: Bool = false, minutes: Int = 0, at: Int64? = nil) async {
        guard !demo, phase == .ready, !uid.isEmpty else { return }
        var data: Doc = [
            "uid": uid, "name": profile?.name ?? authName, "platform": "ios", "version": Self.appVersion,
            "build": Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "", "device": Self.deviceModel,
            "os": UIDevice.current.systemVersion, "push": pushAllowed, "online": online, "lastSeen": at ?? nowMs,
        ]
        if opened { data["opens"] = FieldValue.increment(Int64(1)) }
        if minutes > 0 { data["days"] = [Day.iso(): FieldValue.increment(Int64(minutes))] }
        try? await db.document("presence/\(uid)").setData(data, merge: true)
    }

    /// Time open since the last write, in seconds, carried until it makes whole minutes.
    private func takePresenceMinutes(rounding: Bool = false) -> Int {
        if let since = presenceSince { presenceCarry += Date().timeIntervalSince(since); presenceSince = presenceBeatTask == nil ? nil : Date() }
        let m = rounding ? Int((presenceCarry / 60).rounded()) : Int(presenceCarry / 60)
        presenceCarry = max(0, presenceCarry - Double(m) * 60)
        if rounding { presenceCarry = 0 }
        return m
    }

    /// The scene became active.
    func presenceActive() {
        guard !demo, phase == .ready, !uid.isEmpty else { return }
        if let leave = presenceLeaveTask {
            // Back before the goodbye was written: the same visit goes on, and nothing needs writing.
            leave.cancel(); presenceLeaveTask = nil
        } else if presenceBeatTask != nil {
            return // only inactive (Control Center, a system sheet), never left
        } else {
            Task { await setPresence(true, opened: true) }
        }
        presenceSince = Date()
        presenceBeatTask = Task { [weak self] in
            while true {
                try? await Task.sleep(for: .seconds(Self.presenceBeat))
                guard !Task.isCancelled, let self else { return }
                await self.setPresence(true, minutes: self.takePresenceMinutes())
            }
        }
    }

    /// The scene went to the background: say goodbye a little later, unless the app is back first.
    func presenceBackground() {
        guard let beat = presenceBeatTask else { return }
        beat.cancel(); presenceBeatTask = nil
        if let since = presenceSince { presenceCarry += Date().timeIntervalSince(since); presenceSince = nil }
        let leftAt = nowMs
        var bg = UIBackgroundTaskIdentifier.invalid
        bg = UIApplication.shared.beginBackgroundTask(withName: "presence") {
            UIApplication.shared.endBackgroundTask(bg); bg = .invalid
        }
        presenceLeaveTask = Task { [weak self] in
            defer { if bg != .invalid { UIApplication.shared.endBackgroundTask(bg) } }
            try? await Task.sleep(for: .seconds(Self.presenceLeaveDelay))
            guard !Task.isCancelled, let self else { return }
            self.presenceLeaveTask = nil
            await self.setPresence(false, minutes: self.takePresenceMinutes(rounding: true), at: leftAt)
        }
    }

    /// Signing out or deleting the account: stop, and (signing out) say goodbye now.
    func presenceEnd(write: Bool) async {
        presenceBeatTask?.cancel(); presenceBeatTask = nil
        presenceLeaveTask?.cancel(); presenceLeaveTask = nil
        let m = takePresenceMinutes(rounding: true)
        presenceSince = nil
        if write { await setPresence(false, minutes: m) }
    }

    /// The two owners only, and only while a page that shows it is open: everyone's presence, newest first.
    /// Each page calls this on appear and `dropPresence` on disappear; the listener goes a minute after the last one
    /// leaves, so stepping into a person and back doesn't read every document again.
    func wantPresence() {
        presenceDrop?.cancel(); presenceDrop = nil
        presenceWatchers += 1
        guard isOwner, phase == .ready, lazyRegs["presence"] == nil else { return }
        lazyRegs["presence"] = db.collection("presence").addSnapshotListener { [weak self] snap, _ in
            MainActor.assumeIsolated {
                self?.presence = (snap?.documents ?? []).map { PresenceEntry(id: $0.documentID, $0.data()) }.sorted { $0.lastSeen > $1.lastSeen }
                self?.loaded.insert("presence")
            }
        }
    }

    func dropPresence() {
        presenceWatchers = max(0, presenceWatchers - 1)
        guard presenceWatchers == 0 else { return }
        presenceDrop?.cancel()
        presenceDrop = Task { [weak self] in
            try? await Task.sleep(for: .seconds(60))
            guard !Task.isCancelled, let self, self.presenceWatchers == 0 else { return }
            self.lazyRegs.removeValue(forKey: "presence")?.remove()
            self.loaded.remove("presence")
        }
    }
}
