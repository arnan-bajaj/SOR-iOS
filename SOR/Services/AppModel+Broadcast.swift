import Foundation
import FirebaseFirestore

/// A notification one of the two owners sent from the app: broadcasts/{id}. The app only writes the request; the website server
/// (site-server/lib/push.mjs) pushes it to the phones and writes back how many it reached. Only the owners can write or read these.
struct Broadcast: Identifiable, Hashable {
    let id: String
    var title: String
    var body: String
    /// Empty = everyone approved
    var uids: [String]
    var byName: String
    var at: Double
    var status: String // new | sending | sent | expired
    var phones: Int
    init(id: String, _ d: Doc) {
        self.id = id; title = d.str("title"); body = d.str("body"); uids = d.strs("uids"); byName = d.str("byName")
        at = d.num("at"); status = d.str("status"); phones = Int(d.num("phones"))
    }
    var statusLabel: String {
        switch status {
        case "sent": phones == 1 ? "Sent to 1 phone" : "Sent to \(phones) phones"
        case "expired": "Not sent (the server was off)"
        default: "Waiting to send"
        }
    }
}

extension AppModel {
    /// Everyone approved, by name: who can get a notification.
    var notifiablePeople: [Person] {
        users.filter { $0.role.rank >= Role.viewer.rank }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func sendBroadcast(title: String, body: String, uids: [String]) async throws {
        guard isOwner else { return }
        try await db.collection("broadcasts").addDocument(data: [
            "title": title, "body": body, "uids": uids, "by": uid, "byName": profile?.name ?? authName, "at": nowMs, "status": "new",
        ])
    }

    /// The last 20 sent, newest first (owners only).
    func wantBroadcasts() {
        guard isOwner, phase == .ready, lazyRegs["broadcasts"] == nil else { return }
        lazyRegs["broadcasts"] = db.collection("broadcasts").order(by: "at", descending: true).limit(to: 20).addSnapshotListener { [weak self] snap, _ in
            MainActor.assumeIsolated { self?.broadcasts = (snap?.documents ?? []).map { Broadcast(id: $0.documentID, $0.data()) } }
        }
    }

    /// An owner changing one kind of notification for someone else. The rules allow it because owners are admins.
    func setPush(_ kind: PushKind, _ on: Bool, for person: Person) {
        guard isOwner else { return }
        db.document("users/\(person.id)").updateData(["push.\(kind.rawValue)": on]) { [weak self] err in
            MainActor.assumeIsolated { if let err { self?.toast = Self.friendly(err) } }
        }
    }
}
