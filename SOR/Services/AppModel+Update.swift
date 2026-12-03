import Foundation
import FirebaseFirestore

/// "Require an update": one of the two owners names the version people must be on (one for iPhone, one for Android).
/// Anyone below it can't use the app until they update. Lives in settings/updateRequest; only the owners can write it.
struct UpdateRequest {
    var active = false
    var minIos = ""
    var minAndroid = ""
    var message = ""
    var iosUrl = ""
    var androidUrl = ""
    var byName = ""
    var at = 0.0
    init() {}
    init(_ d: Doc) {
        active = d.bool("active"); minIos = d.str("minIos"); minAndroid = d.str("minAndroid"); message = d.str("message")
        iosUrl = d.str("iosUrl"); androidUrl = d.str("androidUrl"); byName = d.str("byName"); at = d.num("at")
    }
}

enum AppVersion {
    /// 1.0.10 > 1.0.9; missing parts count as 0.
    static func isOlder(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
            if p != q { return p < q }
        }
        return false
    }
}

extension AppModel {
    /// Where the Update button goes unless an owner types another link.
    static let appStoreURL = "https://apps.apple.com/app/id6838974108"
    static let apkURL = "https://github.com/arnan-bajaj/SOR-Android/releases/latest/download/sor-team.apk"

    /// Only the two team owners may ask everyone to update. Matches isOwner() in firestore.rules.
    var isOwner: Bool { !demo && Self.ownerEmails.contains(authEmail) }

    static var appVersion: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "" }

    var updateRequest: UpdateRequest { settings["updateRequest"].map(UpdateRequest.init) ?? UpdateRequest() }

    /// True when an update was requested and this copy is older than the version asked for.
    var updateRequired: Bool {
        guard !demo else { return false }
        let r = updateRequest
        return r.active && !r.minIos.isEmpty && AppVersion.isOlder(Self.appVersion, than: r.minIos)
    }

    func requestUpdate(minIos: String, minAndroid: String, message: String, iosUrl: String, androidUrl: String) async throws {
        guard isOwner else { return }
        try await db.document("settings/updateRequest").setData([
            "active": true, "minIos": minIos, "minAndroid": minAndroid, "message": message, "iosUrl": iosUrl, "androidUrl": androidUrl,
            "by": uid, "byName": profile?.name ?? authName, "at": nowMs,
        ])
    }

    func clearUpdateRequest() async {
        guard isOwner else { return }
        do { try await db.document("settings/updateRequest").setData(["active": false, "by": uid, "byName": profile?.name ?? authName, "at": nowMs], merge: true) }
        catch { toast = Self.friendly(error) }
    }
}
