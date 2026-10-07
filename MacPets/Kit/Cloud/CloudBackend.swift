import Foundation

/// Everything the app asks of the server. `SupabaseBackend` is the real one;
/// the tests use a mock. Every method throws `CloudError`.
///
/// The shapes follow docs/BACKEND_PLAN.md, "Phase 1 contract".
@MainActor
public protocol CloudBackend: AnyObject {
    /// The session saved on this Mac from last time, read without the
    /// network, so a saved sign-in works offline.
    var savedSession: CloudSession? { get }
    /// Called when the server ends the session on its own: the account was
    /// deleted elsewhere, or the sign-in was revoked.
    var onSessionEnded: (() -> Void)? { get set }

    // MARK: Signing in

    /// Emails a 6-digit code, making the account if there isn't one.
    func sendCode(to email: String) async throws
    /// Trades the emailed code for a session, which is saved.
    func verify(email: String, code: String) async throws -> CloudSession
    /// Forgets the session here. Never fails: offline, it is still gone
    /// from this Mac.
    func signOut() async
    func profile() async throws -> Profile
    /// `claim_username(name)`: claims a username, or renames to it.
    func claimUsername(_ name: String) async throws -> Profile
    /// The `delete-account` Edge Function (pictures, then the account),
    /// then forgets the session.
    func deleteAccount() async throws

    // MARK: Pets

    /// The account's own pets, oldest first.
    func pets() async throws -> [ServerPet]
    /// Adds a photo pet with the local pet's id. A row that is already
    /// there (an earlier try got that far) is updated instead.
    func insertPet(_ row: PetRow) async throws
    func updatePet(_ id: UUID, _ changes: PetChanges) async throws
    /// Deletes a photo pet; one that's already gone is fine.
    func deletePet(_ id: UUID) async throws
    /// Puts a PNG in the `pets` bucket at `path`, replacing what's there.
    func uploadPicture(_ png: Data, to path: String) async throws
    func removePicture(at path: String) async throws

    // MARK: XP

    /// `report_petting(pet_ids, seconds)`: what each pet earned.
    func reportPetting(petIDs: [UUID], seconds: Int) async throws -> [PettingResult]

    // MARK: Friends

    /// `friends()`: friends, requests both ways, and people blocked.
    func friends() async throws -> [FriendEntry]
    /// `send_friend_request(username)`: asks them, or says yes if they
    /// already asked.
    func sendFriendRequest(to username: String) async throws -> FriendRequestOutcome
    /// `respond_friend_request(requester, accept)`.
    func respondToFriendRequest(from requester: UUID, accept: Bool) async throws
    /// `remove_friend(other)`: ends a friendship, or takes back a request.
    func removeFriend(_ other: UUID) async throws
    func block(_ other: UUID) async throws
    func unblock(_ other: UUID) async throws
    /// `friend_pets(friend)`: a friend's pets, most XP first.
    func friendPets(_ friend: UUID) async throws -> [ServerPet]
    /// `leaderboard(scope, kind, max_rows)`.
    func leaderboard(_ board: Board, scope: BoardScope, maxRows: Int) async throws -> [BoardRow]
    /// `report_username(username)`: flags someone's username for review.
    func reportUsername(_ username: String) async throws
    /// `set_active_pet(pet)`: the pet on screen now, nil for the account's
    /// Mochi, so friends' boards can show it.
    func setActivePet(_ id: UUID?) async throws
    /// A picture from the `pets` bucket: yours, or a friend's pet's.
    func downloadPicture(at path: String) async throws -> Data
}

/// Who is signed in.
public struct CloudSession: Equatable {
    public var userID: UUID
    public var email: String?

    public init(userID: UUID, email: String?) {
        self.userID = userID
        self.email = email
    }
}

/// The account's row in `profiles`.
public struct Profile: Codable, Equatable {
    public var id: UUID
    /// Nil until one is claimed.
    public var username: String?
    public var petSlots: Int
    /// The owner removed the last username for breaking the rules; claiming
    /// a new one clears it.
    public var usernameRemoved: Bool

    public init(id: UUID, username: String?, petSlots: Int = 1, usernameRemoved: Bool = false) {
        self.id = id
        self.username = username
        self.petSlots = petSlots
        self.usernameRemoved = usernameRemoved
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        username = try c.decodeIfPresent(String.self, forKey: .username)
        petSlots = try c.decode(Int.self, forKey: .petSlots)
        usernameRemoved = try c.decodeIfPresent(Bool.self, forKey: .usernameRemoved) ?? false
    }

    enum CodingKeys: String, CodingKey {
        case id, username
        case petSlots = "pet_slots"
        case usernameRemoved = "username_removed"
    }
}

/// A row in `pets`, as much of it as the app reads.
public struct ServerPet: Codable, Equatable, Identifiable {
    public enum Kind: String, Codable {
        /// The pet every account starts with: Mochi, drawn in code. The app
        /// shows it when no imported pet is chosen.
        case `default`
        /// An imported photo, under the local pet's id.
        case photo
    }

    public var id: UUID
    public var kind: Kind
    public var name: String
    public var species: Species
    public var isCutout: Bool
    /// `<owner_id>/<pet_id>.png` in the `pets` bucket; nil for the default pet.
    public var imagePath: String?
    public var xp: Int64
    /// Which picture is at `imagePath` (it's overwritten when the picture
    /// changes): only `friend_pets` says, so friends' pictures can be kept
    /// on disk. Nil when there's no picture yet.
    public var imageVersion: String?

    public var level: Level { Level(xp: xp) }

    public init(id: UUID, kind: Kind, name: String, species: Species = .unknown, isCutout: Bool = true,
                imagePath: String? = nil, xp: Int64 = 0, imageVersion: String? = nil) {
        self.id = id
        self.kind = kind
        self.name = name
        self.species = species
        self.isCutout = isCutout
        self.imagePath = imagePath
        self.xp = xp
        self.imageVersion = imageVersion
    }

    enum CodingKeys: String, CodingKey {
        case id, kind, name, species, xp
        case isCutout = "is_cutout"
        case imagePath = "image_path"
        case imageVersion = "image_version"
    }

    /// The columns `CodingKeys` reads, for a select.
    static let columns = "id,kind,name,species,is_cutout,image_path,xp"
}

/// A new photo pet's row. Sent with the owner and kind spelled out; row
/// level security checks both.
public struct PetRow: Encodable, Equatable {
    public var id: UUID
    public var ownerID: UUID
    public var kind = ServerPet.Kind.photo
    public var name: String
    public var species: Species
    public var isCutout: Bool
    public var imagePath: String

    public init(id: UUID, ownerID: UUID, name: String, species: Species, isCutout: Bool, imagePath: String) {
        self.id = id
        self.ownerID = ownerID
        self.name = name
        self.species = species
        self.isCutout = isCutout
        self.imagePath = imagePath
    }

    /// The columns a client may change on a pet that already exists.
    public var changes: PetChanges {
        PetChanges(name: name, species: species, isCutout: isCutout, imagePath: imagePath)
    }

    /// `ownerID` and `kind` stay off the wire: the server fills them in
    /// (`auth.uid()` and `'photo'`) and refuses an insert that names them.
    enum CodingKeys: String, CodingKey {
        case id, name, species
        case isCutout = "is_cutout"
        case imagePath = "image_path"
    }
}

/// The columns a client may update on its pets; nil ones are left alone.
public struct PetChanges: Encodable, Equatable {
    public var name: String?
    public var species: Species?
    public var isCutout: Bool?
    public var imagePath: String?

    public init(name: String? = nil, species: Species? = nil, isCutout: Bool? = nil, imagePath: String? = nil) {
        self.name = name
        self.species = species
        self.isCutout = isCutout
        self.imagePath = imagePath
    }

    enum CodingKeys: String, CodingKey {
        case name, species
        case isCutout = "is_cutout"
        case imagePath = "image_path"
    }
}

/// One row of `report_petting`'s result.
public struct PettingResult: Codable, Equatable {
    public var petID: UUID
    /// What this report added.
    public var xpGained: Int
    /// The pet's XP now.
    public var xp: Int64
    /// The server's `level_for_xp(xp)`.
    public var level: Int

    public init(petID: UUID, xpGained: Int, xp: Int64, level: Int) {
        self.petID = petID
        self.xpGained = xpGained
        self.xp = xp
        self.level = level
    }

    enum CodingKeys: String, CodingKey {
        case xp, level
        case petID = "pet_id"
        case xpGained = "xp_gained"
    }
}

/// Someone in your lists, a row of `friends()`.
public struct FriendEntry: Codable, Equatable, Identifiable {
    public enum Status: String, Codable {
        case friend
        /// They asked you.
        case incoming
        /// You asked them, and they haven't said yes (or said no; you can't
        /// tell which).
        case outgoing
        /// You blocked them.
        case blocked
    }

    public var userID: UUID
    /// Nil only for an account that has never picked one.
    public var username: String?
    public var status: Status
    /// Friends since, asked at, or blocked at.
    public var since: Date?

    public var id: UUID { userID }

    public init(userID: UUID, username: String?, status: Status, since: Date? = nil) {
        self.userID = userID
        self.username = username
        self.status = status
        self.since = since
    }

    enum CodingKeys: String, CodingKey {
        case username, status, since
        case userID = "user_id"
    }
}

/// What `send_friend_request` did.
public enum FriendRequestOutcome: String, Codable {
    /// Asked; waiting for them.
    case pending
    /// They had already asked you, so now you're friends.
    case accepted
}

/// What a leaderboard ranks.
public enum Board: String, CaseIterable, Codable {
    /// This UTC week's XP, Monday to Sunday.
    case weeklyXP = "weekly_xp"
    /// Each player's pet with the most XP, of all time.
    case topPet = "top_pet_level"
}

/// Whose names are on a leaderboard.
public enum BoardScope: String, CaseIterable, Codable {
    /// You and your friends, all of them.
    case friends
    /// Everyone with something on the board.
    case global
}

/// One row of `leaderboard()`. Strangers come with only a rank, a username
/// and numbers; ids and pet names are for you and your friends.
public struct BoardRow: Codable, Equatable {
    /// Ties share a rank. Nil for your own row on a global board you're
    /// not on yet.
    public var rank: Int?
    public var userID: UUID?
    public var username: String?
    public var isMe: Bool
    /// The week's XP, or the top pet's.
    public var xp: Int64
    /// The top pet's level (top pet board only).
    public var level: Int?
    public var petID: UUID?
    public var petName: String?
    /// The pet they have on screen now, shown beside their name: its kind
    /// (Mochi is drawn here), species, and picture with its version. Only
    /// for you and your friends.
    public var avatarKind: ServerPet.Kind?
    public var avatarSpecies: Species?
    public var avatarPath: String?
    public var avatarVersion: String?

    public init(rank: Int?, userID: UUID? = nil, username: String?, isMe: Bool = false, xp: Int64,
                level: Int? = nil, petID: UUID? = nil, petName: String? = nil,
                avatarKind: ServerPet.Kind? = nil, avatarSpecies: Species? = nil,
                avatarPath: String? = nil, avatarVersion: String? = nil) {
        self.rank = rank
        self.userID = userID
        self.username = username
        self.isMe = isMe
        self.xp = xp
        self.level = level
        self.petID = petID
        self.petName = petName
        self.avatarKind = avatarKind
        self.avatarSpecies = avatarSpecies
        self.avatarPath = avatarPath
        self.avatarVersion = avatarVersion
    }

    /// The current pet's picture, as `Friends.loadPicture` wants it.
    public var avatarPet: ServerPet? {
        guard avatarKind == .photo, let avatarPath else { return nil }
        return ServerPet(id: userID ?? UUID(), kind: .photo, name: "", imagePath: avatarPath, imageVersion: avatarVersion)
    }

    enum CodingKeys: String, CodingKey {
        case rank, username, xp, level
        case userID = "user_id"
        case isMe = "is_me"
        case petID = "pet_id"
        case petName = "pet_name"
        case avatarKind = "avatar_kind"
        case avatarSpecies = "avatar_species"
        case avatarPath = "avatar_path"
        case avatarVersion = "avatar_version"
    }
}

/// The backend for a build with no server configured: nobody is signed in,
/// and every request says so.
@MainActor
public final class UnconfiguredBackend: CloudBackend {
    public var savedSession: CloudSession? { nil }
    public var onSessionEnded: (() -> Void)?

    public init() {}

    public func sendCode(to email: String) async throws { throw CloudError.notConfigured }
    public func verify(email: String, code: String) async throws -> CloudSession { throw CloudError.notConfigured }
    public func signOut() async {}
    public func profile() async throws -> Profile { throw CloudError.notConfigured }
    public func claimUsername(_ name: String) async throws -> Profile { throw CloudError.notConfigured }
    public func deleteAccount() async throws { throw CloudError.notConfigured }
    public func pets() async throws -> [ServerPet] { throw CloudError.notConfigured }
    public func insertPet(_ row: PetRow) async throws { throw CloudError.notConfigured }
    public func updatePet(_ id: UUID, _ changes: PetChanges) async throws { throw CloudError.notConfigured }
    public func deletePet(_ id: UUID) async throws { throw CloudError.notConfigured }
    public func uploadPicture(_ png: Data, to path: String) async throws { throw CloudError.notConfigured }
    public func removePicture(at path: String) async throws { throw CloudError.notConfigured }
    public func reportPetting(petIDs: [UUID], seconds: Int) async throws -> [PettingResult] {
        throw CloudError.notConfigured
    }
    public func friends() async throws -> [FriendEntry] { throw CloudError.notConfigured }
    public func sendFriendRequest(to username: String) async throws -> FriendRequestOutcome {
        throw CloudError.notConfigured
    }
    public func respondToFriendRequest(from requester: UUID, accept: Bool) async throws {
        throw CloudError.notConfigured
    }
    public func removeFriend(_ other: UUID) async throws { throw CloudError.notConfigured }
    public func block(_ other: UUID) async throws { throw CloudError.notConfigured }
    public func unblock(_ other: UUID) async throws { throw CloudError.notConfigured }
    public func friendPets(_ friend: UUID) async throws -> [ServerPet] { throw CloudError.notConfigured }
    public func leaderboard(_ board: Board, scope: BoardScope, maxRows: Int) async throws -> [BoardRow] {
        throw CloudError.notConfigured
    }
    public func reportUsername(_ username: String) async throws { throw CloudError.notConfigured }
    public func setActivePet(_ id: UUID?) async throws { throw CloudError.notConfigured }
    public func downloadPicture(at path: String) async throws -> Data { throw CloudError.notConfigured }
}
