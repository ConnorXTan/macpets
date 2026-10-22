import Foundation
import Supabase

/// The real server: Supabase auth (email and a 6-digit code), the
/// `profiles` and `pets` tables, the `pets` storage bucket, the phase 1
/// functions `claim_username` and `report_petting`, the phase 2 friends and
/// leaderboard functions, and the `delete-account` Edge Function.
@MainActor
public final class SupabaseBackend: CloudBackend {
    public var onSessionEnded: (() -> Void)?

    /// Internal so the end-to-end tests can try what a modified app could.
    let client: SupabaseClient
    private var listening: Task<Void, Never>?

    public convenience init(config: CloudConfig) {
        self.init(config: config, storage: SessionStorage.makeDefault())
    }

    init(config: CloudConfig, storage: any AuthLocalStorage) {
        client = SupabaseClient(
            supabaseURL: config.url, supabaseKey: config.key,
            options: SupabaseClientOptions(
                auth: .init(
                    storage: storage,
                    // Codes, not links: nothing ever comes back through a URL.
                    flowType: .implicit,
                    emitLocalSessionAsInitialSession: true
                ),
                global: .init(session: Self.session)
            )
        )
        let auth = client.auth
        listening = Task { [weak self] in
            for await (event, _) in auth.authStateChanges where event == .signedOut || event == .userDeleted {
                self?.onSessionEnded?()
            }
        }
    }

    deinit {
        listening?.cancel()
    }

    /// Requests with no URL cache. Storage answers a picture with an hour's
    /// max-age, and the shared cache would keep friends' pictures on disk and
    /// hand one out again after the friendship (and the server's yes) is gone.
    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()

    public var savedSession: CloudSession? {
        client.auth.currentSession.map { CloudSession(userID: $0.user.id, email: $0.user.email) }
    }

    // MARK: Signing in

    public func sendCode(to email: String) async throws {
        try await mapped { try await client.auth.signInWithOTP(email: email, shouldCreateUser: true) }
    }

    public func verify(email: String, code: String) async throws -> CloudSession {
        try await mapped {
            let response = try await client.auth.verifyOTP(email: email, token: code, type: .email)
            guard let session = response.session else { throw CloudError.invalidCode }
            return CloudSession(userID: session.user.id, email: session.user.email)
        }
    }

    public func signOut() async {
        // Clears the session here first, then tells the server; offline,
        // the second half just doesn't happen.
        try? await client.auth.signOut(scope: .local)
    }

    public func profile() async throws -> Profile {
        let id = try userID()
        return try await mapped {
            try await client.from("profiles").select("id,username,pet_slots,username_removed")
                .eq("id", value: id.uuidString.lowercased()).single().execute().value
        }
    }

    public func claimUsername(_ name: String) async throws -> Profile {
        do {
            let data = try await mapped { try await client.rpc("claim_username", params: ["name": name]).execute().data }
            return try Self.decodeOne(Profile.self, from: data)
        } catch CloudError.alreadyExists {
            // Two people claiming the same name at once: the unique index wins.
            throw CloudError.usernameTaken
        }
    }

    public func deleteAccount() async throws {
        // The function removes the pictures (through the Storage API, so the
        // files go too) and then the auth user. The token is passed by hand
        // so it's a fresh one even if no refresh has been announced yet.
        try await mapped {
            let token = try await client.auth.session.accessToken
            try await client.functions.invoke(
                "delete-account",
                options: FunctionInvokeOptions(method: .post, headers: ["Authorization": "Bearer \(token)"]))
        }
        await signOut()
    }

    // MARK: Pets

    public func pets() async throws -> [ServerPet] {
        let id = try userID()
        return try await mapped {
            try await client.from("pets").select(ServerPet.columns)
                .eq("owner_id", value: id.uuidString.lowercased())
                .order("created_at").execute().value
        }
    }

    public func insertPet(_ row: PetRow) async throws {
        do {
            try await mapped { _ = try await client.from("pets").insert(row, returning: .minimal).execute() }
        } catch CloudError.alreadyExists {
            // A retry of our own insert, or an id another account already
            // holds: RLS hides theirs, so the update quietly matches nothing.
            let updated: [UpdatedRow] = try await mapped {
                try await client.from("pets").update(row.changes, returning: .representation)
                    .eq("id", value: row.id.uuidString.lowercased()).select("id").execute().value
            }
            guard !updated.isEmpty else { throw CloudError.notYourPet }
        }
    }

    private struct UpdatedRow: Decodable {
        let id: UUID
    }

    public func updatePet(_ id: UUID, _ changes: PetChanges) async throws {
        try await mapped {
            _ = try await client.from("pets").update(changes, returning: .minimal)
                .eq("id", value: id.uuidString.lowercased()).execute()
        }
    }

    public func deletePet(_ id: UUID) async throws {
        try await mapped {
            _ = try await client.from("pets").delete(returning: .minimal)
                .eq("id", value: id.uuidString.lowercased()).execute()
        }
    }

    public func uploadPicture(_ png: Data, to path: String) async throws {
        try await mapped {
            _ = try await client.storage.from("pets")
                .upload(path, data: png, options: FileOptions(contentType: "image/png", upsert: true))
        }
    }

    public func removePicture(at path: String) async throws {
        try await mapped { _ = try await client.storage.from("pets").remove(paths: [path]) }
    }

    // MARK: XP

    private struct PettingReport: Encodable {
        let petIDs: [UUID]
        let seconds: Int

        enum CodingKeys: String, CodingKey {
            case seconds
            case petIDs = "pet_ids"
        }
    }

    public func reportPetting(petIDs: [UUID], seconds: Int) async throws -> [PettingResult] {
        try await mapped {
            try await client.rpc("report_petting", params: PettingReport(petIDs: petIDs, seconds: seconds))
                .execute().value
        }
    }

    // MARK: Friends

    public func friends() async throws -> [FriendEntry] {
        try await mapped { try await client.rpc("friends").execute().value }
    }

    public func sendFriendRequest(to username: String) async throws -> FriendRequestOutcome {
        let data = try await mapped {
            try await client.rpc("send_friend_request", params: ["username": username]).execute().data
        }
        // A function returning text comes back as a JSON string.
        guard let word = try? JSONDecoder().decode(String.self, from: data),
              let outcome = FriendRequestOutcome(rawValue: word) else {
            throw CloudError.server("unexpected reply to send_friend_request")
        }
        return outcome
    }

    private struct Response: Encodable {
        let requester: UUID
        let accept: Bool
    }

    public func respondToFriendRequest(from requester: UUID, accept: Bool) async throws {
        try await mapped {
            _ = try await client.rpc("respond_friend_request", params: Response(requester: requester, accept: accept))
                .execute()
        }
    }

    public func removeFriend(_ other: UUID) async throws {
        try await mapped { _ = try await client.rpc("remove_friend", params: ["other": other]).execute() }
    }

    public func block(_ other: UUID) async throws {
        try await mapped { _ = try await client.rpc("block_user", params: ["other": other]).execute() }
    }

    public func unblock(_ other: UUID) async throws {
        try await mapped { _ = try await client.rpc("unblock_user", params: ["other": other]).execute() }
    }

    public func setActivePet(_ id: UUID?) async throws {
        struct Params: Encodable { let pet: UUID? }
        try await mapped { _ = try await client.rpc("set_active_pet", params: Params(pet: id)).execute() }
    }

    public func reportUsername(_ username: String) async throws {
        try await mapped { _ = try await client.rpc("report_username", params: ["username": username]).execute() }
    }

    public func friendPets(_ friend: UUID) async throws -> [ServerPet] {
        try await mapped { try await client.rpc("friend_pets", params: ["friend": friend]).execute().value }
    }

    private struct BoardQuery: Encodable {
        let scope: String
        let kind: String
        let maxRows: Int

        enum CodingKeys: String, CodingKey {
            case scope, kind
            case maxRows = "max_rows"
        }
    }

    public func leaderboard(_ board: Board, scope: BoardScope, maxRows: Int) async throws -> [BoardRow] {
        let query = BoardQuery(scope: scope.rawValue, kind: board.rawValue, maxRows: maxRows)
        return try await mapped { try await client.rpc("leaderboard", params: query).execute().value }
    }

    public func downloadPicture(at path: String) async throws -> Data {
        try await mapped { try await client.storage.from("pets").download(path: path) }
    }

    // MARK: Helpers

    private func userID() throws -> UUID {
        guard let id = client.auth.currentUser?.id else { throw CloudError.notSignedIn }
        return id
    }

    /// Runs `work`, turning whatever it throws into a `CloudError`.
    private func mapped<T>(_ work: () async throws -> T) async throws -> T {
        do {
            return try await work()
        } catch {
            throw Self.cloudError(error)
        }
    }

    /// The SDK's errors as `CloudError`s.
    static func cloudError(_ error: Error) -> CloudError {
        switch error {
        case let error as PostgrestError:
            switch error.code {
            case "23505": return .alreadyExists
            case "PGRST301", "PGRST303": return .notSignedIn
            default: return CloudError(serverMessage: error.message)
            }
        case let error as AuthError:
            switch error.errorCode {
            case .otpExpired: return .invalidCode
            // One code for two waits: this address asking again within a
            // minute ("For security purposes, you can only request this after
            // N seconds"), or every sign-in email this hour used up.
            case .overEmailSendRateLimit:
                return error.message.contains("security purposes") ? .tooManyCodes : .signInBusy
            case .overRequestRateLimit: return .tooManyCodes
            case ErrorCode("email_address_invalid"), .validationFailed: return .invalidEmail
            case .sessionNotFound, .refreshTokenNotFound, .userNotFound: return .notSignedIn
            default:
                if case .sessionMissing = error { return .notSignedIn }
                return .server(error.message)
            }
        case let error as StorageError:
            return .server(error.message)
        case let error as FunctionsError:
            switch error {
            case .httpError(code: 401, _): return .notSignedIn
            case .httpError(let code, let data):
                // The function answers {"error": "<code>"}.
                let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
                return CloudError(serverMessage: body?["error"] as? String ?? "HTTP \(code)")
            case .relayError:
                return .server("relay error")
            }
        case let error as HTTPError:
            return .server("HTTP \(error.response.statusCode)")
        default:
            return CloudError.from(error)
        }
    }

    /// A function returning one row comes back as an object; be ready for a
    /// one-row array too.
    static func decodeOne<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        let decoder = PostgrestClient.Configuration.jsonDecoder
        do {
            if let one = try? decoder.decode(T.self, from: data) { return one }
            guard let first = try decoder.decode([T].self, from: data).first else {
                throw CloudError.server("empty reply")
            }
            return first
        } catch let error as CloudError {
            throw error
        } catch {
            throw CloudError.from(error)
        }
    }
}
