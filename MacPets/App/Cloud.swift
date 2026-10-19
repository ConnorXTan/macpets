import AppKit
import Combine
import PetKit

/// The account side of the app, and the gate the pet waits behind.
///
/// Signed in (a saved session counts, even offline) the pet shows, the
/// library syncs, and petting earns XP. Otherwise the pet is hidden and the
/// sign-in window shows: email, code, then a username if there isn't one.
@MainActor
final class Cloud {
    let account: Account
    let sync: PetSync
    let xp: XPReporter
    let friends: Friends

    /// How often to retry what didn't get through (sync changes owed, a
    /// profile that couldn't be read at launch) and look for new friend
    /// requests.
    static let retryInterval: TimeInterval = 120

    private let model: PetModel
    private var window: NotchWindow?
    private var watching: AnyCancellable?
    private var heartbeat: Timer?
    private var live: AnyCancellable?
    /// The sign-in window was needed this run, so a sign-in now is someone
    /// signing in by hand rather than a saved session coming back.
    private var signingIn = false

    init(model: PetModel) {
        let config = CloudConfig.current()
        let backend: CloudBackend = config.map { SupabaseBackend(config: $0) } ?? UnconfiguredBackend()
        let sync = PetSync(backend: backend, store: model.store)
        // A pet back from the server may be the one on screen.
        sync.onPetsChanged = { [weak model] in model?.accountChanged() }
        let xp = XPReporter(backend: backend) { [weak model, weak sync] in
            sync?.reportableIDs(forActivePet: model?.activePetID) ?? []
        }
        xp.isEnabled = false
        xp.onReport = { [weak sync] in sync?.apply($0) }
        xp.onGain = { [weak model] in model?.earned($0) }
        model.sync = sync
        model.xp = xp
        self.model = model
        self.sync = sync
        self.xp = xp
        account = Account(backend: backend)
        friends = Friends(backend: backend, cache: .standard)
        if config == nil { account.error = CloudError.notConfigured.message }
        live = xp.$liveXP.sink { [weak sync] in sync?.liveXP = $0 }
    }

    /// Picks up a saved session (or not) and follows the account from then on.
    func start(window: NotchWindow) {
        self.window = window
        // Restore first, so a signed-in launch never flashes the sign-in window.
        account.restore()
        watching = account.$state.removeDuplicates().receive(on: DispatchQueue.main).sink { [weak self] state in
            self?.follow(state)
        }
        heartbeat = Timer.scheduledTimer(withTimeInterval: Self.retryInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.retry() }
        }
    }

    private func follow(_ state: Account.State) {
        if state == .signedIn, let owner = account.session?.userID {
            SignInWindow.close()
            // Only this account's pets from here on.
            model.store.owner = owner
            model.accountChanged()
            model.start()
            window?.show()
            xp.isEnabled = true
            friends.start(account: owner)
            sync.activeChanged(model.activePetID)
            Task { await sync.start(owner: owner) }
            Task { await friends.refresh() }
            // A first sign-in on this Mac learns how to pet.
            if signingIn { PettingGuideWindow.showOnce(model) }
            signingIn = false
        } else {
            signingIn = true
            PettingGuideWindow.close()
            window?.hide()
            model.stop()
            xp.isEnabled = false
            sync.stop()
            friends.stop()
            model.store.owner = nil
            SettingsWindow.close()
            SignInWindow.show(account)
        }
    }

    private func retry() {
        guard account.session != nil else { return }
        Task {
            if account.needsProfile { await account.refreshProfile() }
            if account.state == .signedIn {
                await sync.retry()
                // Keeps the count of friend requests waiting current, and
                // the board when someone answered one.
                await friends.poll()
            }
        }
    }
}
