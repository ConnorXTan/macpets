import Foundation
@testable import PetKit

/// A server in memory: records every call, answers from its fields, and
/// fails whatever `failing` names.
@MainActor
final class MockBackend: CloudBackend {
    enum Call: Equatable {
        case sendCode(String)
        case verify(String, String)
        case signOut
        case profile
        case claim(String)
        case deleteAccount
        case pets
        case insert(PetRow)
        case update(UUID, PetChanges)
        case delete(UUID)
        case upload(String)
        case remove(String)
        case report([UUID], Int)
    }

    /// Which call fails, and how.
    enum Failable: Hashable {
        case sendCode, verify, profile, claim, deleteAccount, pets, insert, update, delete, upload, remove, report
    }

    var savedSession: CloudSession?
    var onSessionEnded: (() -> Void)?

    var calls: [Call] = []
    var failing: [Failable: CloudError] = [:]

    var userID = UUID()
    var email = "mochi@example.com"
    var username: String?
    var serverPets: [ServerPet] = []
    var uploads: [String: Data] = [:]
    /// XP each pet has on the server, raised by reports.
    var xp: [UUID: Int64] = [:]
    /// The day's XP cap is reached: reports earn nothing.
    var capped = false

    private func check(_ call: Failable) throws {
        if let error = failing[call] { throw error }
    }

    func sendCode(to email: String) async throws {
        calls.append(.sendCode(email))
        try check(.sendCode)
    }

    func verify(email: String, code: String) async throws -> CloudSession {
        calls.append(.verify(email, code))
        try check(.verify)
        let session = CloudSession(userID: userID, email: email)
        savedSession = session
        return session
    }

    func signOut() async {
        calls.append(.signOut)
        savedSession = nil
    }

    func profile() async throws -> Profile {
        calls.append(.profile)
        try check(.profile)
        return Profile(id: userID, username: username)
    }

    func claimUsername(_ name: String) async throws -> Profile {
        calls.append(.claim(name))
        try check(.claim)
        username = name
        return Profile(id: userID, username: name)
    }

    func deleteAccount() async throws {
        calls.append(.deleteAccount)
        try check(.deleteAccount)
        savedSession = nil
    }

    func pets() async throws -> [ServerPet] {
        calls.append(.pets)
        try check(.pets)
        return serverPets
    }

    func insertPet(_ row: PetRow) async throws {
        calls.append(.insert(row))
        try check(.insert)
        if let i = serverPets.firstIndex(where: { $0.id == row.id }) {
            serverPets[i].name = row.name
        } else {
            serverPets.append(ServerPet(id: row.id, kind: row.kind, name: row.name, species: row.species,
                                        isCutout: row.isCutout, imagePath: row.imagePath))
        }
    }

    func updatePet(_ id: UUID, _ changes: PetChanges) async throws {
        calls.append(.update(id, changes))
        try check(.update)
        if let i = serverPets.firstIndex(where: { $0.id == id }), let name = changes.name {
            serverPets[i].name = name
        }
    }

    func deletePet(_ id: UUID) async throws {
        calls.append(.delete(id))
        try check(.delete)
        serverPets.removeAll { $0.id == id }
    }

    func uploadPicture(_ png: Data, to path: String) async throws {
        calls.append(.upload(path))
        try check(.upload)
        uploads[path] = png
    }

    func removePicture(at path: String) async throws {
        calls.append(.remove(path))
        try check(.remove)
        uploads[path] = nil
    }

    func reportPetting(petIDs: [UUID], seconds: Int) async throws -> [PettingResult] {
        calls.append(.report(petIDs, seconds))
        try check(.report)
        return petIDs.map { id in
            let gained = capped ? 0 : seconds
            xp[id, default: 0] += Int64(gained)
            let total = xp[id, default: 0]
            return PettingResult(petID: id, xpGained: gained, xp: total, level: Level.number(forXP: total))
        }
    }

    /// The seconds of every report sent, in order.
    var reportedSeconds: [Int] {
        calls.compactMap { if case .report(_, let seconds) = $0 { return seconds } else { return nil } }
    }
}

/// A UserDefaults of its own for each test.
func scratchDefaults() -> UserDefaults {
    let name = "macpets-tests-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
}
