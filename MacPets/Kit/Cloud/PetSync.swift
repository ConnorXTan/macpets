import CoreGraphics
import Foundation

/// Keeps the account's pets on the server in step with the pet library on
/// this Mac, and holds their XP.
///
/// A pet's server id is its local folder's UUID. Mochi, drawn in code, is
/// the account's `default` pet, so "no imported pet chosen"
/// (`Preferences.activePet == nil`) means that row.
///
/// Imports, renames and deletes are queued per pet and sent in the
/// background; offline, the queue waits (on disk) for `retry`. Only names,
/// pictures and the like travel this way, never XP. Pets of another account
/// on this Mac stay out of it (`PetStore.owner`).
///
/// The server's list is what the account has; the folders on this Mac are
/// its copy. A pet missing here (a new Mac, files deleted by hand or by a
/// cleaner app) comes back from the server's picture. Only a pet imported in
/// the app goes up (its `create` is queued then): a folder added by hand is
/// never uploaded or shown (`PetStore.synced`), so it can't get a picture
/// past the import's checks.
@MainActor
public final class PetSync: ObservableObject {
    /// What a pet still owes the server.
    public enum Change: String, Codable {
        /// Add the row, then upload the picture.
        case create
        /// Send the name.
        case update
        /// Remove the row and the picture.
        case delete
    }

    /// Give up on a change the server keeps refusing after this many tries
    /// (being offline doesn't count).
    static let maxAttempts = 5
    /// The `pets` bucket takes PNGs up to 2 MiB.
    static let maxPictureBytes = 2 * 1024 * 1024

    /// The account's pets on the server, with their XP; the last list seen
    /// until a fresh one arrives.
    @Published public private(set) var pets: [ServerPet] = []
    /// Changes not yet on the server, by pet.
    @Published public private(set) var pending: [UUID: Change] = [:]
    /// Pets came back from the server, or the ones shown changed: the pet on
    /// screen may need drawing again.
    public var onPetsChanged: (() -> Void)?

    private let backend: CloudBackend
    private let store: PetStore
    private let defaults: UserDefaults
    /// The signed-in account; nil when signed out.
    private(set) var owner: UUID?
    /// Bumped on every local change to a pet, so a send that finishes after
    /// a newer change doesn't mark the newer one done.
    private var revisions: [UUID: Int] = [:]
    private var attempts: [UUID: Int] = [:]
    private var flushing = false
    private var flushAgain = false
    /// The pets have been fetched since signing in.
    private var fetched = false
    /// The local pet on screen (nil for Mochi), and what the server was last
    /// told (`set_active_pet`), so friends' boards show the right one.
    private var active: UUID?
    private var toldActive: UUID??

    public init(backend: CloudBackend, store: PetStore, defaults: UserDefaults = .standard) {
        self.backend = backend
        self.store = store
        self.defaults = defaults
    }

    // MARK: Ids and levels

    /// The account's Mochi.
    public var defaultPetID: UUID? { pets.first { $0.kind == .default }?.id }

    /// The server id of the local pet `active` (nil for Mochi).
    public func serverID(forActivePet active: UUID?) -> UUID? {
        active ?? defaultPetID
    }

    public func pet(_ serverID: UUID?) -> ServerPet? {
        guard let serverID else { return nil }
        return pets.first { $0.id == serverID }
    }

    /// The pets on screen as `report_petting` wants them: the active pet's
    /// server id, once the server has that pet (one still uploading would
    /// only be refused).
    public func reportableIDs(forActivePet active: UUID?) -> [UUID] {
        pet(serverID(forActivePet: active)).map { [$0.id] } ?? []
    }

    /// XP the pet on screen has earned that the server hasn't confirmed
    /// yet (`XPReporter.liveXP`), so its level climbs as it's petted.
    @Published public var liveXP: Double = 0

    /// The level of the local pet `active` (nil for Mochi), if the server
    /// has it, counting the XP not yet confirmed.
    public func level(forActivePet active: UUID?) -> Level? {
        pet(serverID(forActivePet: active)).map { Level(xp: $0.xp + Int64(liveXP)) }
    }

    /// Where a pet's picture lives in the `pets` bucket. Lowercase, the way
    /// Postgres prints a uuid, so the storage policy's
    /// `foldername = auth.uid()::text` matches.
    public static func picturePath(owner: UUID, pet: UUID) -> String {
        "\(owner.uuidString.lowercased())/\(pet.uuidString.lowercased()).png"
    }

    // MARK: Signing in and out

    /// Starts syncing for `owner`: picks up changes still owed from last
    /// time and the pets last seen, then refreshes.
    public func start(owner: UUID) async {
        if self.owner != owner {
            self.owner = owner
            pending = loadPending()
            pets = loadPets()
            revisions = [:]
            attempts = [:]
            fetched = false
            toldActive = nil
            // Offline, the pets last seen decide what's shown until the server answers.
            if !pets.isEmpty { showSynced() }
        }
        await refresh()
    }

    /// Signed out: forget the account's pets. Changes still owed stay on
    /// disk for the next time this account signs in.
    public func stop() {
        owner = nil
        store.synced = nil
        pets = []
        pending = [:]
        revisions = [:]
        attempts = [:]
        fetched = false
        toldActive = nil
    }

    // MARK: The pet on screen

    /// The pet on screen changed (nil: Mochi). The server hears once it has
    /// the pet (a new one is uploaded first).
    public func activeChanged(_ local: UUID?) {
        active = local
        Task { await tellActive() }
    }

    private func tellActive() async {
        guard owner != nil, fetched else { return }
        let target = active
        if let target, !pets.contains(where: { $0.id == target }) { return }
        if let told = toldActive, told == target { return }
        do {
            try await backend.setActivePet(target)
            if active == target { toldActive = .some(target) }
        } catch {
            // Said again after the next sync.
        }
    }

    /// Fetches the pets and their XP, brings back any missing from this Mac,
    /// and sends what's owed. Offline, the pets last seen stay.
    public func refresh() async {
        guard let owner else { return }
        do {
            let fetched = try await backend.pets()
            guard self.owner == owner else { return }
            pets = fetched
            self.fetched = true
            savePets()
        } catch {
            return
        }
        // The server's pets already on this Mac (perhaps as another
        // account's) are this account's too.
        let known = Set(pets.map(\.id))
        try? store.claim(store.allPets.map(\.id).filter(known.contains), for: owner)
        await restore(owner: owner)
        guard self.owner == owner else { return }
        showSynced()
        await flush()
    }

    /// The account's photo pets that aren't on this Mac, written back from
    /// the server's pictures. A picture that isn't a plain PNG is left out;
    /// a pet still owed a delete stays gone.
    private func restore(owner: UUID) async {
        let here = Set(store.allPets.map(\.id))
        var restored: [(pet: Pet, image: CGImage)] = []
        for pet in pets where pet.kind == .photo && !here.contains(pet.id) && pending[pet.id] != .delete {
            guard let path = pet.imagePath, let data = try? await backend.downloadPicture(at: path) else { continue }
            guard self.owner == owner else { return }
            let image = await Task.detached(priority: .utility) {
                FriendPicture.image(from: data, maxPixelSize: FriendPicture.maxSide)
            }.value
            guard let image, self.owner == owner else { continue }
            restored.append((Pet(id: pet.id, name: pet.name, isCutout: pet.isCutout, species: pet.species,
                                 owners: [owner]), image))
        }
        guard !restored.isEmpty else { return }
        try? store.restore(restored)
        onPetsChanged?()
    }

    /// Shows the pets the server has and the ones on their way to it, and
    /// nothing else in the folder.
    private func showSynced() {
        let shown = Set(pets.map(\.id)).union(pending.filter { $0.value == .create }.map(\.key))
        guard store.synced != shown else { return }
        store.synced = shown
        onPetsChanged?()
    }

    /// Tries again: refreshes if the pets haven't been fetched since
    /// signing in (it was offline), else just sends what's owed. For a timer.
    public func retry() async {
        if fetched { await flush() } else { await refresh() }
    }

    // MARK: Local changes

    public func added(_ id: UUID) {
        guard owner != nil else { return }
        enqueue(.create, for: id)
        Task { await flush() }
    }

    public func renamed(_ id: UUID) {
        guard owner != nil else { return }
        // A pet not yet created gets its new name when it is.
        enqueue(pending[id] == .create ? .create : .update, for: id)
        Task { await flush() }
    }

    public func deleted(_ id: UUID) {
        guard owner != nil else { return }
        pets.removeAll { $0.id == id }
        savePets()
        enqueue(.delete, for: id)
        Task { await flush() }
    }

    /// XP from a petting report.
    public func apply(_ results: [PettingResult]) {
        var changed = false
        for result in results {
            if let i = pets.firstIndex(where: { $0.id == result.petID }), pets[i].xp != result.xp {
                pets[i].xp = result.xp
                changed = true
            }
        }
        if changed { savePets() }
    }

    // MARK: Sending

    /// Sends every change owed, one pet at a time. Stops at the first sign
    /// of being offline; `retry` picks up from there.
    public func flush() async {
        guard let owner else { return }
        guard !flushing else {
            flushAgain = true
            return
        }
        flushing = true
        defer { flushing = false }
        repeat {
            flushAgain = false
            for id in pending.keys.sorted(by: { $0.uuidString < $1.uuidString }) {
                guard self.owner == owner, let change = pending[id] else { continue }
                let revision = revisions[id, default: 0]
                do {
                    try await send(change, for: id, owner: owner)
                    guard self.owner == owner else { return }
                    attempts[id] = nil
                    if revisions[id, default: 0] == revision {
                        pending[id] = nil
                    } else if change == .create, pending[id] == .create {
                        // Renamed while it was being created: the row is
                        // there now, so only the name is still owed.
                        pending[id] = .update
                    }
                } catch let error as CloudError where error.isTransient || error == .notSignedIn {
                    savePending()
                    return
                } catch {
                    attempts[id, default: 0] += 1
                    if attempts[id, default: 0] >= Self.maxAttempts {
                        pending[id] = nil
                        attempts[id] = nil
                    }
                }
            }
            savePending()
        } while flushAgain && self.owner == owner
        await tellActive()
    }

    private func send(_ change: Change, for id: UUID, owner: UUID) async throws {
        let path = Self.picturePath(owner: owner, pet: id)
        switch change {
        case .create:
            // Gone from this Mac since: its delete is queued behind this.
            guard let pet = store.pet(id), let png = picture(for: id) else { return }
            // The row first: the bucket only takes a picture for a pet that's
            // already there, at its image_path. A retry after a failed upload
            // finds the row and updates it instead.
            let row = PetRow(id: id, ownerID: owner, name: Self.serverName(pet.name), species: pet.species,
                             isCutout: pet.isCutout, imagePath: path)
            try await backend.insertPet(row)
            try await backend.uploadPicture(png, to: path)
            if !pets.contains(where: { $0.id == id }) {
                pets.append(ServerPet(id: id, kind: .photo, name: row.name, species: row.species,
                                      isCutout: row.isCutout, imagePath: path))
                savePets()
            }
        case .update:
            guard let pet = store.pet(id) else { return }
            try await backend.updatePet(id, PetChanges(name: Self.serverName(pet.name)))
            if let i = pets.firstIndex(where: { $0.id == id }) { pets[i].name = Self.serverName(pet.name) }
        case .delete:
            try await backend.deletePet(id)
            try await backend.removePicture(at: path)
            pets.removeAll { $0.id == id }
        }
    }

    /// The name as the server takes it: at most 40 characters, none of the
    /// control, zero-width or bidi characters it refuses (`pets_name_clean`),
    /// no spaces at either end, and never empty.
    static func serverName(_ name: String) -> String {
        let kept = String(String.UnicodeScalarView(name.unicodeScalars.filter { !refusedInNames.contains($0) }))
        let trimmed = kept.trimmingCharacters(in: .whitespacesAndNewlines)
        let short = String(trimmed.prefix(40)).trimmingCharacters(in: .whitespacesAndNewlines)
        return short.isEmpty ? "Pet" : short
    }

    /// The characters `pets_name_clean` refuses. ZWJ (U+200D) isn't one:
    /// emoji like the black cat are built with it.
    static let refusedInNames: Set<Unicode.Scalar> = {
        let ranges: [ClosedRange<UInt32>] = [
            0x01...0x1F, 0x7F...0x9F, 0xAD...0xAD, 0x61C...0x61C, 0x180E...0x180E,
            0x200B...0x200C, 0x200E...0x200F, 0x2028...0x202E, 0x2060...0x2064,
            0x2066...0x2069, 0xFEFF...0xFEFF,
        ]
        return Set(ranges.flatMap { $0 }.compactMap(Unicode.Scalar.init))
    }()

    /// The pet's `image.png`, shrunk if it's over the bucket's limit (only
    /// pets imported before pictures were capped at `PetCutout.maxSide`).
    private func picture(for id: UUID) -> Data? {
        guard let data = try? Data(contentsOf: store.imageURL(for: id)) else { return nil }
        guard data.count > Self.maxPictureBytes, let image = store.image(for: id) else { return data }
        return LibraryFolder.pngData(PetCutout.scaled(image, maxSide: PetCutout.maxSide))
    }

    private func enqueue(_ change: Change, for id: UUID) {
        pending[id] = change
        revisions[id, default: 0] += 1
        attempts[id] = nil
        savePending()
    }

    // MARK: On disk, per account

    private func savePending() {
        guard let owner else { return }
        let raw = Dictionary(uniqueKeysWithValues: pending.map { ($0.key.uuidString, $0.value.rawValue) })
        defaults.set(raw, forKey: Self.pendingKey(owner))
    }

    private func loadPending() -> [UUID: Change] {
        guard let owner, let raw = defaults.dictionary(forKey: Self.pendingKey(owner)) as? [String: String] else {
            return [:]
        }
        return Dictionary(uniqueKeysWithValues: raw.compactMap { key, value in
            UUID(uuidString: key).flatMap { id in Change(rawValue: value).map { (id, $0) } }
        })
    }

    private func savePets() {
        guard let owner, let data = try? JSONEncoder().encode(pets) else { return }
        defaults.set(data, forKey: Self.petsKey(owner))
    }

    private func loadPets() -> [ServerPet] {
        guard let owner, let data = defaults.data(forKey: Self.petsKey(owner)) else { return [] }
        return (try? JSONDecoder().decode([ServerPet].self, from: data)) ?? []
    }

    static func pendingKey(_ owner: UUID) -> String { "cloud.pending.\(owner.uuidString)" }
    static func petsKey(_ owner: UUID) -> String { "cloud.pets.\(owner.uuidString)" }
}
