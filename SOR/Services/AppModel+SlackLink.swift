import Foundation
import FirebaseFirestore

/// Link your Slack (the website's openSlackLink): meeting signups happen in Slack, so the bot has to know whose
/// Slack account is whose. The bot links everyone whose Slack email is their board email by itself and sets
/// users/{uid}.slackId (slack-bot lib/slack-link.mjs). Anyone still without one is held on this screen once they're
/// approved: the app makes a one-time code (slackLinkCodes/{CODE}, 15 minutes), they send `/tasks link CODE` in
/// Slack, and the screen closes by itself when the bot sets slackId. Everyone links, parents too (no skipping, 2026-12-06). An admin can set
/// settings/slackLink { required: false } on the website and nobody is held.
extension AppModel {
    static let slackLinkCodeMs = 15 * 60 * 1000
    private static let codeChars = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789") // no 0/O or 1/I

    var needsSlackLink: Bool {
        guard !demo, phase == .ready, loaded.contains("settings"), let p = profile, p.onboardedAt > 0, !slackLinkSkipped else { return false }
        if settings["slackLink"]?["required"] as? Bool == false { return false }
        return p.slackId.isEmpty
    }

    static func newSlackLinkCode() -> String {
        String((0..<8).map { _ in codeChars[Int.random(in: 0..<codeChars.count)] })
    }

    /// Saves the code for the bot to find. The rules want whole-number milliseconds and at most 16 minutes out.
    func saveSlackLinkCode(_ code: String, at: Int) async throws {
        try await db.document("slackLinkCodes/\(code)").setData(["uid": uid, "createdAt": at, "exp": at + Self.slackLinkCodeMs])
    }
}
