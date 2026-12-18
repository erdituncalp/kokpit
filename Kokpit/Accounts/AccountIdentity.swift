import Foundation

/// Claude Code'un kendi kaydından okunan, hesabın kime ait olduğu bilgisi. Yalnızca gösterilir; saklanmaz, loglanmaz.
struct AccountIdentity: Equatable, Sendable {
    var email: String?
    var organization: String?
    /// "Max 5x" gibi plan adı; tanınmıyorsa `nil`.
    var plan: String?

    /// Varsayılan hesabın kaydı `~/.claude.json`, diğerlerininki yapılandırma klasörünün içindedir.
    static func read(configDir: String?, home: URL) -> AccountIdentity? {
        localUsage(configDir: configDir, home: home).identity
    }

    /// Kimlik ve limit aynı dosya sürümünden gelmeli.
    static func localUsage(configDir: String?, home: URL) -> (identity: AccountIdentity?, owner: String?, limit: LimitSnapshot?) {
        let file = configDir.map { URL(filePath: $0).appending(path: ".claude.json") } ?? home.appending(path: ".claude.json")
        guard let data = try? Data(contentsOf: file),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let account = root["oauthAccount"] as? [String: Any] else { return (nil, nil, nil) }
        let identity = AccountIdentity(email: account["emailAddress"] as? String, organization: account["organizationName"] as? String,
                               plan: UsageFormat.plan(tier: account["userRateLimitTier"] as? String))
        return (identity, account["accountUuid"] as? String, LimitSnapshot.parse(root))
    }
}
