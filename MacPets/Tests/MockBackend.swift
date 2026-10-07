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
        case friends
        case request(String)
        case respond(UUID, Bool)
        case removeFriend(UUID)
        case block(UUID)
        case unblock(UUID)
        case friendPets(UUID)
        case leaderboard(Board, BoardScope, Int)
        case download(String)
        case reportUsername(String)
        case setActivePet(UUID?)
    }

    /// Which call fails, and how.
    enum Failable: Hashable {
        case sendCode, verify, profile, claim, deleteAccount, pets, insert, update, delete, upload, remove, report
        case friends, request, respond, removeFriend, block, unblock, friendPets, leaderboard, download
        case reportUsername, setActivePet
    }

    var savedSession: CloudSession?
    var onSessionEnded: (() -> Void)?

    var calls: [Call] = []
    var failing: [Failable: CloudError] = [:]

    var userID = UUID()
    var email = "mochi@example.com"
    var username: String?
    /// What `profile()` says about a removed username.
    var usernameRemoved = false
    var serverPets: [ServerPet] = []
    var uploads: [String: Data] = [:]
    /// XP each pet has on the server, raised by reports.
    var xp: [UUID: Int64] = [:]
    /// The day's XP cap is reached: reports earn nothing.
    var capped = false
    /// What `friends()` answers.
    var people: [FriendEntry] = []
    /// What `send_friend_request` answers.
    var requestOutcome = FriendRequestOutcome.pending
    /// Each friend's pets.
    var petsOf: [UUID: [ServerPet]] = [:]
    /// Each board's rows.
    var boardRows: [Board: [BoardScope: [BoardRow]]] = [:]
    /// Pictures in the bucket, by path.
    var pictures: [String: Data] = [:]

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
        return Profile(id: userID, username: username, usernameRemoved: usernameRemoved)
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

    func friends() async throws -> [FriendEntry] {
        calls.append(.friends)
        try check(.friends)
        return people
    }

    func sendFriendRequest(to username: String) async throws -> FriendRequestOutcome {
        calls.append(.request(username))
        try check(.request)
        return requestOutcome
    }

    func respondToFriendRequest(from requester: UUID, accept: Bool) async throws {
        calls.append(.respond(requester, accept))
        try check(.respond)
        if let i = people.firstIndex(where: { $0.userID == requester && $0.status == .incoming }) {
            if accept { people[i].status = .friend } else { people.remove(at: i) }
        }
    }

    func removeFriend(_ other: UUID) async throws {
        calls.append(.removeFriend(other))
        try check(.removeFriend)
        people.removeAll { $0.userID == other && ($0.status == .friend || $0.status == .outgoing) }
    }

    func block(_ other: UUID) async throws {
        calls.append(.block(other))
        try check(.block)
        let name = people.first { $0.userID == other }?.username
        people.removeAll { $0.userID == other }
        people.append(FriendEntry(userID: other, username: name, status: .blocked))
    }

    func unblock(_ other: UUID) async throws {
        calls.append(.unblock(other))
        try check(.unblock)
        people.removeAll { $0.userID == other && $0.status == .blocked }
    }

    func setActivePet(_ id: UUID?) async throws {
        calls.append(.setActivePet(id))
        try check(.setActivePet)
    }

    func reportUsername(_ username: String) async throws {
        calls.append(.reportUsername(username))
        try check(.reportUsername)
    }

    func friendPets(_ friend: UUID) async throws -> [ServerPet] {
        calls.append(.friendPets(friend))
        try check(.friendPets)
        guard people.contains(where: { $0.userID == friend && $0.status == .friend }) else {
            throw CloudError.notFriends
        }
        return petsOf[friend] ?? []
    }

    func leaderboard(_ board: Board, scope: BoardScope, maxRows: Int) async throws -> [BoardRow] {
        calls.append(.leaderboard(board, scope, maxRows))
        try check(.leaderboard)
        return boardRows[board]?[scope] ?? []
    }

    func downloadPicture(at path: String) async throws -> Data {
        calls.append(.download(path))
        try check(.download)
        guard let data = pictures[path] else { throw CloudError.server("not found") }
        return data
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
