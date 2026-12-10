import Foundation
import FirebaseFirestore
import UIKit

/// Team reminders (Action Items › Reminders), promoting action items to tasks, and task photos.
extension AppModel {
    // MARK: Team reminders

    func wantTeamReminders() {
        guard !demo, phase == .ready, canEdit, lazyRegs["teamReminders"] == nil else { return }
        lazyRegs["teamReminders"] = db.collection("teamReminders").addSnapshotListener { [weak self] snap, _ in
            MainActor.assumeIsolated {
                self?.teamReminders = (snap?.documents ?? []).map { TeamReminder(id: $0.documentID, $0.data()) }
                self?.loaded.insert("teamReminders")
            }
        }
    }

    /// The Slack channel a track's reminders go to (subteams/{board|buildcom}.slackChannel).
    func reminderChannel(_ track: Track) -> String {
        let id = track == .board ? "board" : "buildcom"
        return (subteamDocs[id]?.str("slackChannel") ?? "").trimmingCharacters(in: .whitespaces)
    }

    func addTeamReminder(text: String, track: Track, at date: Date) async throws {
        let sendAt = Int64(date.timeIntervalSince1970 * 1000)
        guard Double(sendAt) > Date().timeIntervalSince1970 * 1000 + 60_000 else { throw AppError("Pick a day and time that haven't passed yet.") }
        let time = date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
        let data: Doc = ["text": text.trimmingCharacters(in: .whitespacesAndNewlines), "track": track.rawValue, "date": Day.iso(date), "time": time,
                         "sendAt": sendAt, "createdBy": uid, "createdAt": nowMs]
        if demo { teamReminders.append(TeamReminder(id: UUID().uuidString, data)); return }
        try await db.collection("teamReminders").addDocument(data: data)
    }

    /// Defer: move a reminder to another day at the same time (deferNote in index.html). A sent one posts again then,
    /// since the bot posts whenever sentFor isn't the current sendAt. The rules let only date, time and sendAt change.
    func deferTeamReminder(_ r: TeamReminder, to day: String) {
        let time = r.time.isEmpty ? "09:00" : r.time
        let hm = time.split(separator: ":").compactMap { Int($0) }
        guard let base = Day.date(day),
              let at = Calendar.current.date(bySettingHour: hm.first ?? 9, minute: hm.count > 1 ? hm[1] : 0, second: 0, of: base) else { return }
        guard at.timeIntervalSinceNow > 60 else { toast = "Pick a day that hasn't passed yet."; return }
        let sendAt = Int64(at.timeIntervalSince1970 * 1000)
        let patch: Doc = ["date": day, "time": time, "sendAt": sendAt]
        let msg = "The bot will post it \(at.formatted(.dateTime.weekday(.wide).month().day().hour().minute()))."
        if demo {
            if let i = teamReminders.firstIndex(where: { $0.id == r.id }) { teamReminders[i].date = day; teamReminders[i].time = time; teamReminders[i].sendAt = Double(sendAt) }
            toast = msg; return
        }
        db.document("teamReminders/\(r.id)").updateData(patch) { [weak self] err in
            MainActor.assumeIsolated { self?.toast = err.map { Self.friendly($0) } ?? msg }
        }
    }

    /// The days Defer offers (openDeferPop in index.html): Tomorrow, In 3 days… count from today, and only the ones
    /// after the reminder's own day are offered. One further out than all of them gets the steps from its day ("1 week later").
    func deferChoices(_ r: TeamReminder) -> [(label: String, day: String)] {
        let today = Day.iso()
        let after = r.sent || r.date < today ? today : r.date
        let steps: [(Int, String, String)] = [(1, "Tomorrow", "1 day later"), (3, "In 3 days", "3 days later"), (7, "In a week", "1 week later"), (14, "In 2 weeks", "2 weeks later")]
        func plus(_ iso: String, _ n: Int) -> String { Day.date(iso).flatMap { Calendar.current.date(byAdding: .day, value: n, to: $0) }.map { Day.iso($0) } ?? iso }
        let fromToday = steps.map { (label: $0.1, day: plus(today, $0.0)) }.filter { $0.day > after }
        return fromToday.isEmpty ? steps.map { (label: $0.2, day: plus(after, $0.0)) } : fromToday
    }

    func deleteTeamReminder(_ r: TeamReminder) {
        if demo { teamReminders.removeAll { $0.id == r.id }; return }
        db.document("teamReminders/\(r.id)").delete { [weak self] err in
            MainActor.assumeIsolated { if let err { self?.toast = Self.friendly(err) } }
        }
    }

    // MARK: Action items → tasks (promoteAI in mod-views)

    func promote(_ a: ActionItem) async throws -> String {
        let owner = a.ownerUids.first.flatMap(person)
        let boardIds = Set(boards.map(\.id))
        let subteamId = owner?.subteamIds.first { boardIds.contains($0) } ?? profile?.subteamIds.first { boardIds.contains($0) } ?? boards.first?.id ?? ""
        let ev = events.first { $0.id == a.meetingId }
        let id = try await createTask(title: a.text, description: ev.map { "From meeting: \($0.title) (\(Day.pretty($0.dayKey)))" } ?? "",
                                      subteamId: subteamId, columnId: nil, assignees: a.ownerUids, dueDate: a.dueDate, priority: .med)
        patch(a, ["promotedTaskId": id])
        return id
    }

    // MARK: Task photos (photos/{id}: JPEG bytes, ≤900 KB, 14 days unless kept)

    func photo(_ id: String) async -> UIImage? {
        if let img = photoCache[id] { return img }
        guard !demo, let d = try? await db.document("photos/\(id)").getDocument().data(), let bytes = d["data"] as? Data, let img = UIImage(data: bytes) else { return nil }
        photoCache[id] = img
        return img
    }

    /// Scales to at most 1920 px and ≤900 KB as JPEG (fitPhoto in mod-util), then saves it like the website.
    func addPhoto(_ t: TaskItem, _ image: UIImage) async throws {
        guard t.photos.filter({ $0.exp > Date().timeIntervalSince1970 * 1000 }).count < 8 else { throw AppError("A task holds up to 8 photos. Remove one first.") }
        let scale = min(1, 1920 / max(image.size.width, image.size.height))
        let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        let small = UIGraphicsImageRenderer(size: size, format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }()).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        var q: CGFloat = 0.82
        var data = small.jpegData(compressionQuality: q) ?? Data()
        while data.count > 900_000 && q > 0.3 { q -= 0.12; data = small.jpegData(compressionQuality: q) ?? data }
        guard data.count <= 900_000 else { throw AppError("That photo is too big.") }
        let now = nowMs
        let exp = now + 14 * 86_400_000
        let ref = db.collection("photos").document()
        let batch = db.batch()
        batch.setData(["taskId": t.id, "data": data, "type": "image/jpeg", "w": Int(size.width), "h": Int(size.height), "size": data.count,
                       "createdBy": uid, "createdAt": now, "expiresAt": Date(timeIntervalSince1970: Double(exp) / 1000)], forDocument: ref)
        let cur = task(t.id) ?? t
        let list: [Doc] = cur.photos.map { ["id": $0.id, "by": $0.by, "exp": $0.exp] } + [["id": ref.documentID, "by": uid, "at": now, "exp": exp, "w": Int(size.width), "h": Int(size.height)]]
        batch.updateData(["photos": list], forDocument: db.document("tasks/\(t.id)"))
        try await batch.commit()
        photoCache[ref.documentID] = small
    }

    func removePhoto(_ t: TaskItem, _ pid: String) async {
        let cur = task(t.id) ?? t
        let batch = db.batch()
        batch.deleteDocument(db.document("photos/\(pid)"))
        batch.updateData(["photos": cur.photos.filter { $0.id != pid }.map { ["id": $0.id, "by": $0.by, "exp": $0.exp] as Doc }], forDocument: db.document("tasks/\(t.id)"))
        do { try await batch.commit() } catch { toast = Self.friendly(error) }
    }
}
