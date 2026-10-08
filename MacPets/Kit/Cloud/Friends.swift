import CoreGraphics
import Foundation

/// Friends and the leaderboards: who's in your lists, the boards, and
/// friends' pets with their pictures.
///
/// Everything here is read from the server when it's wanted (the Friends
/// tab opening, a board being picked, a friend being opened) and kept until
/// the next read, so the tab shows the last of it offline. Every change
/// (asking, answering, removing, blocking) goes to the server and the lists
/// are read again after it, so they never guess.
@MainActor
public final class Friends: ObservableObject {
    /// One leaderboard: what it ranks, among whom.
    public struct BoardKey: Hashable {
        public var board: Board
        public var scope: BoardScope

        public init(_ board: Board, _ scope: BoardScope) {
            self.board = board
            self.scope = scope
        }
    }

    /// Everyone in your lists, as `friends()` orders them.
    @Published public private(set) var people: [FriendEntry] = []
    /// The boards read so far.
    @Published public private(set) var boards: [BoardKey: [BoardRow]] = [:]
    /// Friends' pets read so far, by friend.
    @Published public private(set) var pets: [UUID: [ServerPet]] = [:]
    /// Friends' pet pictures that passed `FriendPicture`, by `image_path`.
    @Published public private(set) var pictures: [String: CGImage] = [:]
    /// The last thing that went wrong, in words for people.
    @Published public var error: String?
    /// The last thing that went right, when it's worth saying ("Asked @maya").
    @Published public var notice: String?
    /// A change is on its way; its buttons wait for it.
    @Published public private(set) var working = false
    /// The lists have come back once since signing in.
    @Published public private(set) var loaded = false

    /// Rows asked of a board: the top 50, plus your own.
    static let boardRows = 50
    /// How often `poll` runs while the Friends tab is open, so a request
    /// answered on the other Mac shows up here within seconds.
    public static let pollInterval: TimeInterval = 10
    /// How long a picture with no version (or a refusal of one) is kept
    /// before it's fetched again, in case the friend changed it. Versioned
    /// pictures are kept until the version changes.
    static let pictureLifetime: TimeInterval = 15 * 60

    private let backend: CloudBackend
    /// Friends' pictures on disk, under `account`.
    private let cache: FriendPictureCache?
    private var account: UUID?
    /// The version of each picture showing (or refused), by `image_path`.
    private var versions: [String: String] = [:]
    /// Bumped on signing in and out, so a read that set off for one account
    /// doesn't land in the next.
    private var generation = 0
    private var signedIn = false
    /// When each picture was last fetched, refused ones included.
    private var fetchedAt: [String: Date] = [:]
    private var fetching: Set<String> = []

    public init(backend: CloudBackend, cache: FriendPictureCache? = nil) {
        self.backend = backend
        self.cache = cache
    }

    public var friends: [FriendEntry] { people.filter { $0.status == .friend } }
    public var incoming: [FriendEntry] { people.filter { $0.status == .incoming } }
    public var outgoing: [FriendEntry] { people.filter { $0.status == .outgoing } }
    public var blocked: [FriendEntry] { people.filter { $0.status == .blocked } }

    public func rows(_ board: Board, _ scope: BoardScope) -> [BoardRow]? {
        boards[BoardKey(board, scope)]
    }

    // MARK: Signing in and out

    /// Signed in as `account`: reads are allowed from now on, and friends'
    /// pictures are kept on disk under it.
    public func start(account: UUID? = nil) {
        guard !signedIn else { return }
        signedIn = true
        self.account = account
        generation += 1
    }

    /// Signed out: forgets everything, and deletes the pictures kept on
    /// disk, so the next account starts clean.
    public func stop() {
        if let cache, let account { cache.remove(account: account) }
        account = nil
        signedIn = false
        generation += 1
        people = []
        boards = [:]
        pets = [:]
        pictures = [:]
        fetchedAt = [:]
        versions = [:]
        fetching = []
        error = nil
        notice = nil
        working = false
        loaded = false
    }

    // MARK: Reading

    /// Reads the lists again. Offline, the last ones stay.
    public func refresh() async {
        guard signedIn else { return }
        let started = generation
        do {
            let people = try await backend.friends()
            guard started == generation else { return }
            self.people = people
            loaded = true
            // Former friends' pets and pictures aren't ours to keep any more.
            let friendIDs = Set(friends.map(\.userID))
            pets = pets.filter { friendIDs.contains($0.key) }
            let folders = Set(friendIDs.map { $0.uuidString.lowercased() })
            let ours = { (path: String) in folders.contains(String(path.prefix { $0 != "/" }).lowercased()) }
            pictures = pictures.filter { ours($0.key) }
            fetchedAt = fetchedAt.filter { ours($0.key) }
            versions = versions.filter { ours($0.key) }
            if let cache, let account {
                await Task.detached(priority: .utility) { cache.keep(friends: friendIDs, account: account) }.value
            }
        } catch {
            guard started == generation else { return }
            if !loaded { self.error = CloudError.from(error).message }
        }
    }

    /// Reads the lists again, and every board read so far if someone became
    /// a friend (or stopped being one) meanwhile, on their Mac: they answered
    /// a request, removed or blocked you.
    public func poll() async {
        // The first read isn't a change; the board is read when it's shown.
        let before = loaded ? Set(friends.map(\.userID)) : nil
        await refresh()
        guard let before, Set(friends.map(\.userID)) != before else { return }
        for key in boards.keys {
            await loadBoard(key.board, key.scope)
        }
    }

    /// Reads one board. Offline, the last copy of it stays.
    public func loadBoard(_ board: Board, _ scope: BoardScope) async {
        guard signedIn else { return }
        let started = generation
        do {
            let rows = try await backend.leaderboard(board, scope: scope, maxRows: Self.boardRows)
            guard started == generation else { return }
            boards[BoardKey(board, scope)] = rows
            // Each friend's pet on screen now, beside their name (kept on
            // disk like their other pictures). Your own is drawn from here.
            await withTaskGroup(of: Void.self) { group in
                for row in rows where !row.isMe {
                    if let pet = row.avatarPet { group.addTask { await self.loadPicture(for: pet) } }
                }
            }
        } catch {
            guard started == generation else { return }
            if rows(board, scope) == nil { self.error = CloudError.from(error).message }
        }
    }

    /// Reads a friend's pets, then fetches their pictures.
    public func loadPets(of friend: UUID) async {
        guard signedIn else { return }
        let started = generation
        do {
            let list = try await backend.friendPets(friend)
            guard started == generation else { return }
            pets[friend] = list
            if let cache, let account {
                let paths = list.compactMap(\.imagePath)
                await Task.detached(priority: .utility) { cache.keep(paths: paths, friend: friend, account: account) }.value
                guard started == generation else { return }
            }
            await withTaskGroup(of: Void.self) { group in
                for pet in list {
                    group.addTask { await self.loadPicture(for: pet) }
                }
            }
        } catch CloudError.notFriends {
            guard started == generation else { return }
            pets[friend] = nil
            await refresh()
        } catch {
            guard started == generation else { return }
            if pets[friend] == nil { self.error = CloudError.from(error).message }
        }
    }

    /// Puts a photo pet's picture in `pictures` if it's a real PNG: the copy
    /// on disk when it's this version, else downloaded (and kept on disk). One
    /// that isn't a real PNG is remembered as refused, and not asked for
    /// again until its version changes (or for a while, with no version).
    public func loadPicture(for pet: ServerPet) async {
        guard signedIn, pet.kind == .photo, let path = pet.imagePath, !fetching.contains(path) else { return }
        let version = pet.imageVersion
        if let version {
            if versions[path] == version { return }
        } else if let last = fetchedAt[path], Date().timeIntervalSince(last) < Self.pictureLifetime {
            return
        }
        let started = generation
        fetching.insert(path)
        defer { if started == generation { fetching.remove(path) } }

        // Where this version would be on disk, when it's kept there.
        let keeper: (cache: FriendPictureCache, account: UUID, version: String)? = {
            guard let cache, let account, let version else { return nil }
            return (cache, account, version)
        }()
        if let keeper {
            let kept = await Task.detached(priority: .utility) {
                keeper.cache.image(account: keeper.account, path: path, version: keeper.version)
            }.value
            guard started == generation else { return }
            if let kept {
                pictures[path] = kept
                versions[path] = version
                return
            }
        }

        guard let data = try? await backend.downloadPicture(at: path), started == generation else { return }
        // Checked and decoded off the main thread: a big picture takes a while.
        let image = await Task.detached(priority: .utility) { FriendPicture.image(from: data) }.value
        guard started == generation else { return }
        fetchedAt[path] = Date()
        pictures[path] = image
        versions[path] = version
        if let keeper, let image {
            await Task.detached(priority: .utility) {
                keeper.cache.store(image, account: keeper.account, path: path, version: keeper.version)
            }.value
        }
    }

    // MARK: Changing

    /// Asks `username` to be friends, or says yes if they already asked.
    /// Returns whether it worked; `notice` or `error` says how it went.
    @discardableResult
    public func add(username typed: String) async -> Bool {
        var name = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.hasPrefix("@") { name.removeFirst() }
        name = Account.normalized(name)
        guard Account.isValidUsername(name) else {
            notice = nil
            error = name.isEmpty ? nil : CloudError.userNotFound.message
            return false
        }
        return await change(boardsToo: true) {
            switch try await self.backend.sendFriendRequest(to: name) {
            case .pending: return "Asked @\(name). They'll show up here once they say yes."
            case .accepted: return "You and @\(name) are friends now!"
            }
        }
    }

    public func accept(_ person: UUID) async {
        await change(boardsToo: true) {
            try await self.backend.respondToFriendRequest(from: person, accept: true)
            return nil
        }
    }

    public func decline(_ person: UUID) async {
        await change {
            try await self.backend.respondToFriendRequest(from: person, accept: false)
            return nil
        }
    }

    /// Ends a friendship, or takes back a request you sent.
    public func remove(_ person: UUID) async {
        await change(boardsToo: true) {
            try await self.backend.removeFriend(person)
            return nil
        }
    }

    public func block(_ person: UUID) async {
        await change(boardsToo: true) {
            try await self.backend.block(person)
            return nil
        }
    }

    public func unblock(_ person: UUID) async {
        await change {
            try await self.backend.unblock(person)
            return nil
        }
    }

    /// Flags someone's username for review. They aren't told who.
    public func report(username: String) async {
        await change {
            try await self.backend.reportUsername(username)
            return "Thanks. We'll take a look at @\(username)."
        }
    }

    /// Runs one change with `working` set, then reads the lists again (and
    /// every board read so far, when who's a friend may have changed: a
    /// global board names friends' pets too). `work` returns the notice to
    /// show, if any. Returns whether it worked.
    @discardableResult
    private func change(boardsToo: Bool = false, _ work: @escaping () async throws -> String?) async -> Bool {
        guard signedIn else { return false }
        let started = generation
        error = nil
        notice = nil
        working = true
        defer { if started == generation { working = false } }
        do {
            let said = try await work()
            guard started == generation else { return false }
            notice = said
        } catch {
            guard started == generation else { return false }
            self.error = CloudError.from(error).message
            // The lists may be stale (a request taken back meanwhile): read
            // them again so what's shown is what's there.
            await refresh()
            return false
        }
        await refresh()
        if boardsToo {
            for key in boards.keys {
                await loadBoard(key.board, key.scope)
            }
        }
        return true
    }
}
