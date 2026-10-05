import Foundation

/// Where the NotchPet server is, and the key the app shows it.
///
/// Debug builds talk to the local Supabase stack (`supabase start` from the
/// repo root). Release builds read `SupabaseURL` and `SupabaseKey` from
/// Info.plist. Either can be pointed elsewhere with `NOTCHPET_SUPABASE_URL`
/// and `NOTCHPET_SUPABASE_KEY`.
public struct CloudConfig: Equatable {
    public var url: URL
    /// The project's publishable key. Public by design: row-level security,
    /// not this key, is what keeps one account out of another.
    public var key: String

    public init(url: URL, key: String) {
        self.url = url
        self.key = key
    }

    public static let urlVariable = "NOTCHPET_SUPABASE_URL"
    public static let keyVariable = "NOTCHPET_SUPABASE_KEY"
    public static let urlInfoKey = "SupabaseURL"
    public static let keyInfoKey = "SupabaseKey"
    /// How Info.plist marks a value still to be filled in.
    static let placeholderPrefix = "REPLACE_ME"

    /// The local stack. This is the standard local-development key every
    /// Supabase CLI prints (`supabase status`); it only opens a stack on
    /// 127.0.0.1, so it is safe to commit.
    public static let local = CloudConfig(url: URL(string: "http://127.0.0.1:54321")!,
                                          key: "sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH")

    /// The server this build talks to, or nil for a release build whose
    /// Info.plist still holds the placeholders.
    public static func current(environment: [String: String] = ProcessInfo.processInfo.environment,
                               info: [String: Any]? = Bundle.main.infoDictionary) -> CloudConfig? {
        #if DEBUG
        let base: CloudConfig? = .local
        #else
        let base = fromInfo(info)
        #endif
        return overridden(base, by: environment)
    }

    /// `SupabaseURL` and `SupabaseKey` from an Info.plist, unless either is
    /// missing or still a placeholder.
    static func fromInfo(_ info: [String: Any]?) -> CloudConfig? {
        guard let url = usable(info?[urlInfoKey] as? String).flatMap(URL.init(string:)),
              let key = usable(info?[keyInfoKey] as? String) else { return nil }
        return CloudConfig(url: url, key: key)
    }

    /// `base` with whichever of the two environment variables are set.
    static func overridden(_ base: CloudConfig?, by environment: [String: String]) -> CloudConfig? {
        let url = usable(environment[urlVariable]).flatMap(URL.init(string:)) ?? base?.url
        let key = usable(environment[keyVariable]) ?? base?.key
        guard let url, let key else { return nil }
        return CloudConfig(url: url, key: key)
    }

    private static func usable(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty || trimmed.hasPrefix(placeholderPrefix) ? nil : trimmed
    }
}
