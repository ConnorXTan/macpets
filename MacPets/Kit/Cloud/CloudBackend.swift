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

    public init(id: UUID, username: String?, petSlots: Int = 1) {
        self.id = id
        self.username = username
        self.petSlots = petSlots
    }

    enum CodingKeys: String, CodingKey {
        case id, username
        case petSlots = "pet_slots"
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

    public var level: Level { Level(xp: xp) }

    public init(id: UUID, kind: Kind, name: String, species: Species = .unknown, isCutout: Bool = true,
                imagePath: String? = nil, xp: Int64 = 0) {
        self.id = id
        self.kind = kind
        self.name = name
        self.species = species
        self.isCutout = isCutout
        self.imagePath = imagePath
        self.xp = xp
    }

    enum CodingKeys: String, CodingKey {
        case id, kind, name, species, xp
        case isCutout = "is_cutout"
        case imagePath = "image_path"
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
}
