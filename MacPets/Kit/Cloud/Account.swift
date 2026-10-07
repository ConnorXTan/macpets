import Foundation

/// Who is signed in, and the steps of signing in: an email, then the 6-digit
/// code sent to it, then a username if the account has none yet.
///
///     signedOut → codeSent → needsUsername → signedIn
///
/// A session saved from last time goes straight to `signedIn` without the
/// network (`restore`), so the pet works offline. Signing out, deleting the
/// account, or the server ending the session goes back to `signedOut`.
@MainActor
public final class Account: ObservableObject {
    public enum State: Equatable {
        case signedOut
        /// A code is on its way to `email`.
        case codeSent(email: String)
        /// Signed in, but no username claimed yet.
        case needsUsername
        case signedIn
    }

    @Published public private(set) var state: State = .signedOut
    @Published public private(set) var session: CloudSession?
    /// Nil until claimed, or until the profile has been read once.
    @Published public private(set) var username: String?
    /// The last username was removed for breaking the rules: the username
    /// step says so.
    @Published public private(set) var usernameRemoved = false
    /// The last thing that went wrong, in words for people. Cleared when the
    /// next step starts.
    @Published public var error: String?
    /// A request is on its way; buttons wait for it.
    @Published public private(set) var working = false

    public let backend: CloudBackend
    private let defaults: UserDefaults
    /// The profile has been read from the server since signing in.
    private var profileLoaded = false

    public init(backend: CloudBackend, defaults: UserDefaults = .standard) {
        self.backend = backend
        self.defaults = defaults
        backend.onSessionEnded = { [weak self] in self?.sessionEnded() }
    }

    public var email: String? { session?.email }

    /// The profile hasn't been read since signing in (it was offline), so
    /// the username shown may be stale or missing.
    public var needsProfile: Bool { session != nil && !profileLoaded }

    // MARK: Launch

    /// Picks up the session saved on this Mac, with no network: signed in
    /// straight away under the username last seen. The profile is then
    /// checked in the background (the returned task, nil when there was no
    /// session).
    @discardableResult
    public func restore() -> Task<Void, Never>? {
        guard let saved = backend.savedSession else {
            clear()
            return nil
        }
        session = saved
        username = cachedUsername(for: saved.userID)
        state = .signedIn
        return Task { await refreshProfile() }
    }

    // MARK: Signing in

    /// Emails a code to `email`.
    public func sendCode(to email: String) async {
        let email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.isPlausibleEmail(email) else {
            error = CloudError.invalidEmail.message
            return
        }
        await run {
            try await self.backend.sendCode(to: email)
            self.state = .codeSent(email: email)
        }
    }

    /// Sends another code to the same address.
    public func resendCode() async {
        guard case .codeSent(let email) = state else { return }
        await sendCode(to: email)
    }

    /// Back to the email step, to use a different address.
    public func changeEmail() {
        guard case .codeSent = state else { return }
        error = nil
        state = .signedOut
    }

    /// Signs in with the code from the email, then reads the profile to see
    /// whether a username is still to be picked.
    public func verify(code: String) async {
        guard case .codeSent(let email) = state else { return }
        let digits = code.filter(\.isNumber)
        guard digits.count == 6 else {
            error = CloudError.invalidCode.message
            return
        }
        await run {
            let session = try await self.backend.verify(email: email, code: digits)
            self.session = session
            self.username = self.cachedUsername(for: session.userID)
            self.profileLoaded = false
            do {
                self.apply(try await self.backend.profile())
            } catch {
                // Signed in, but the profile didn't come back: carry on, and
                // pick the username up on the next refresh.
                self.state = .signedIn
            }
        }
    }

    // MARK: The username

    /// Claims `name` as the username, or renames to it. Returns whether it
    /// worked; `error` says why not.
    @discardableResult
    public func claim(username name: String) async -> Bool {
        guard session != nil else { return false }
        let name = Self.normalized(name)
        guard Self.isValidUsername(name) else {
            error = CloudError.usernameInvalid.message
            return false
        }
        return await run { self.apply(try await self.backend.claimUsername(name)) }
    }

    /// Reads the profile again. Offline, the username last seen stays.
    public func refreshProfile() async {
        guard session != nil else { return }
        do {
            apply(try await backend.profile())
        } catch CloudError.notSignedIn {
            sessionRefused()
        } catch {
            // Offline or a hiccup; `needsProfile` says to try again later.
        }
    }

    // MARK: Leaving

    public func signOut() async {
        await backend.signOut()
        clear()
    }

    /// Deletes the account and everything of it on the server, then signs
    /// out. Pets on this Mac stay. Returns whether it worked.
    @discardableResult
    public func deleteAccount() async -> Bool {
        let id = session?.userID
        let deleted = await run { try await self.backend.deleteAccount() }
        if deleted {
            if let id { defaults.removeObject(forKey: Self.usernameKey(id)) }
            clear()
        }
        return deleted
    }

    // MARK: Rules

    /// Usernames are 3–20 of `a-z 0-9`, with at most one underscore and
    /// never first or last: the same rule as the server's. (Whether a name
    /// is allowed is the server's to say.)
    public static func isValidUsername(_ name: String) -> Bool {
        (3...20).contains(name.count)
            && name.allSatisfy { ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "_" }
            && name.filter { $0 == "_" }.count <= 1
            && name.first != "_" && name.last != "_"
    }

    /// How a typed username is sent: trimmed and lowercased, as the server
    /// stores it.
    public static func normalized(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Enough of an email address to be worth sending a code to; the
    /// server has the final say.
    public static func isPlausibleEmail(_ email: String) -> Bool {
        let parts = email.split(separator: "@", omittingEmptySubsequences: false)
        return parts.count == 2 && !parts[0].isEmpty && parts[1].contains(".")
            && !parts[1].hasPrefix(".") && !parts[1].hasSuffix(".") && !email.contains(" ")
    }

    // MARK: Internals

    /// Runs one request with `working` set and `error` cleared, keeping the
    /// error's words if it fails. Returns whether it worked.
    @discardableResult
    private func run(_ work: @escaping () async throws -> Void) async -> Bool {
        error = nil
        working = true
        defer { working = false }
        do {
            try await work()
            return true
        } catch {
            let failure = CloudError.from(error)
            if failure == .notSignedIn { sessionRefused() }
            self.error = failure.message
            return false
        }
    }

    private func apply(_ profile: Profile) {
        guard let session, profile.id == session.userID else { return }
        profileLoaded = true
        username = profile.username
        usernameRemoved = profile.usernameRemoved
        defaults.set(profile.username, forKey: Self.usernameKey(session.userID))
        state = profile.username == nil ? .needsUsername : .signedIn
    }

    /// A request came back "not signed in" (`not_authenticated`). If the SDK
    /// has dropped the session too, it's over. If it still holds one, the
    /// token just wasn't refreshed in time (the request went out without
    /// it), so stay signed in and let the next request try again.
    private func sessionRefused() {
        if session != nil, backend.savedSession == nil { clear() }
    }

    /// The server ended the session (or we did, and this is the echo).
    private func sessionEnded() {
        guard session != nil else { return }
        clear()
    }

    private func clear() {
        session = nil
        username = nil
        usernameRemoved = false
        profileLoaded = false
        state = .signedOut
    }

    private func cachedUsername(for id: UUID) -> String? {
        defaults.string(forKey: Self.usernameKey(id))
    }

    static func usernameKey(_ id: UUID) -> String { "cloud.username.\(id.uuidString)" }
}
