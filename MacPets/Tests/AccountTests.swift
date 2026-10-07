import XCTest
@testable import PetKit

@MainActor
final class AccountTests: XCTestCase {
    var backend: MockBackend!
    var defaults: UserDefaults!
    var account: Account!

    override func setUp() async throws {
        backend = MockBackend()
        defaults = scratchDefaults()
        account = Account(backend: backend, defaults: defaults)
    }

    /// Email, then code, as far as the username step.
    func signIn() async {
        await account.sendCode(to: "  mochi@example.com ")
        await account.verify(code: "123 456")
    }

    // MARK: Signing in

    func testNewAccountGoesEmailCodeUsername() async {
        XCTAssertEqual(account.state, .signedOut)
        await account.sendCode(to: "  mochi@example.com ")
        XCTAssertEqual(account.state, .codeSent(email: "mochi@example.com"))
        XCTAssertEqual(backend.calls, [.sendCode("mochi@example.com")])

        await account.verify(code: "123 456")
        XCTAssertEqual(backend.calls.last, .profile)
        XCTAssertEqual(account.state, .needsUsername, "a new account has no username")
        XCTAssertEqual(account.session?.userID, backend.userID)
        XCTAssertTrue(backend.calls.contains(.verify("mochi@example.com", "123456")), "spaces are dropped")

        let claimed = await account.claim(username: "  Biscuit_99 ")
        XCTAssertTrue(claimed)
        XCTAssertEqual(backend.calls.last, .claim("biscuit_99"), "lowercased as the server stores it")
        XCTAssertEqual(account.state, .signedIn)
        XCTAssertEqual(account.username, "biscuit_99")
        XCTAssertNil(account.error)
    }

    func testReturningAccountSkipsTheUsername() async {
        backend.username = "biscuit"
        await signIn()
        XCTAssertEqual(account.state, .signedIn)
        XCTAssertEqual(account.username, "biscuit")
    }

    func testBadEmailAndCodeStayPut() async {
        await account.sendCode(to: "not an email")
        XCTAssertEqual(account.state, .signedOut)
        XCTAssertEqual(account.error, CloudError.invalidEmail.message)
        XCTAssertEqual(backend.calls, [], "caught before the server")

        await account.sendCode(to: "mochi@example.com")
        XCTAssertNil(account.error, "the next step clears the error")
        await account.verify(code: "12345")
        XCTAssertEqual(account.error, CloudError.invalidCode.message)

        backend.failing[.verify] = .invalidCode
        await account.verify(code: "654321")
        XCTAssertEqual(account.state, .codeSent(email: "mochi@example.com"))
        XCTAssertEqual(account.error, CloudError.invalidCode.message)
        XCTAssertNil(account.session)
    }

    func testOfflineSendStaysSignedOut() async {
        backend.failing[.sendCode] = .offline
        await account.sendCode(to: "mochi@example.com")
        XCTAssertEqual(account.state, .signedOut)
        XCTAssertEqual(account.error, CloudError.offline.message)
        XCTAssertFalse(account.working)
    }

    func testChangeEmailAndResend() async {
        await account.sendCode(to: "mochi@example.com")
        await account.resendCode()
        XCTAssertEqual(backend.calls, [.sendCode("mochi@example.com"), .sendCode("mochi@example.com")])
        account.changeEmail()
        XCTAssertEqual(account.state, .signedOut)
    }

    func testProfileMissingAfterVerifyStillSignsIn() async {
        backend.failing[.profile] = .offline
        await signIn()
        XCTAssertEqual(account.state, .signedIn)
        XCTAssertTrue(account.needsProfile)
        backend.failing = [:]
        await account.refreshProfile()
        XCTAssertEqual(account.state, .needsUsername)
        XCTAssertFalse(account.needsProfile)
    }

    // MARK: Usernames

    func testUsernameErrorsAreFriendly() async {
        await signIn()
        let cases: [(CloudError, String)] = [
            (.usernameTaken, "That username is taken. Try another."),
            (.usernameReserved, "That username is reserved. Try another."),
            (.usernameInvalid, "Use 3 to 20 letters or numbers, with at most one underscore (not first or last)."),
            (.usernameInappropriate, "That username isn't allowed on Mac Pets. Try another."),
            (.usernamePrivate, "Usernames can't include phone numbers or other personal info."),
        ]
        for (failure, words) in cases {
            backend.failing[.claim] = failure
            let claimed = await account.claim(username: "mochi")
            XCTAssertFalse(claimed)
            XCTAssertEqual(account.error, words)
            XCTAssertEqual(account.state, .needsUsername)
        }
    }

    func testUsernameRuleIsCheckedBeforeTheServer() async {
        await signIn()
        let calls = backend.calls.count
        for bad in ["ab", "thisnameisfartoolong21", "no spaces", "émile", "dash-y", "two_under_scores", "_lead", "trail_"] {
            let claimed = await account.claim(username: bad)
            XCTAssertFalse(claimed, bad)
            XCTAssertEqual(account.error, CloudError.usernameInvalid.message)
        }
        XCTAssertEqual(backend.calls.count, calls)
        XCTAssertTrue(Account.isValidUsername("abc"))
        XCTAssertTrue(Account.isValidUsername("averylongname_20char"))
        XCTAssertFalse(Account.isValidUsername("a_very_long_name_20c"), "one underscore at most")
        XCTAssertFalse(Account.isValidUsername("ABC"), "uppercase is lowered before the check")
    }

    func testRenameKeepsYouSignedIn() async {
        backend.username = "biscuit"
        await signIn()
        backend.failing[.claim] = .usernameTaken
        let renamed = await account.claim(username: "mochi")
        XCTAssertFalse(renamed)
        XCTAssertEqual(account.state, .signedIn)
        XCTAssertEqual(account.username, "biscuit")
        backend.failing = [:]
        let again = await account.claim(username: "pudding")
        XCTAssertTrue(again)
        XCTAssertEqual(account.username, "pudding")
    }

    func testARemovedUsernameAsksForANewOneAndSaysWhy() async {
        backend.usernameRemoved = true
        await account.sendCode(to: "mochi@example.com")
        await account.verify(code: "123456")
        XCTAssertEqual(account.state, .needsUsername)
        XCTAssertTrue(account.usernameRemoved, "the username step says why")

        backend.usernameRemoved = false
        let claimed = await account.claim(username: "kind_name")
        XCTAssertTrue(claimed)
        XCTAssertFalse(account.usernameRemoved, "a new name clears it")
        XCTAssertEqual(account.state, .signedIn)
    }

    func testAProfileWithoutTheRemovedFlagDecodes() throws {
        let json = #"{"id":"7C6D2F1E-5B4A-4C3D-9E8F-0A1B2C3D4E5F","username":"maya","pet_slots":1}"#
        let profile = try JSONDecoder().decode(Profile.self, from: Data(json.utf8))
        XCTAssertEqual(profile.username, "maya")
        XCTAssertFalse(profile.usernameRemoved)
        let removed = #"{"id":"7C6D2F1E-5B4A-4C3D-9E8F-0A1B2C3D4E5F","username":null,"pet_slots":1,"username_removed":true}"#
        XCTAssertTrue(try JSONDecoder().decode(Profile.self, from: Data(removed.utf8)).usernameRemoved)
    }

    func testServerErrorCodesMapToFriendlyErrors() {
        XCTAssertEqual(CloudError(serverMessage: "username_taken"), .usernameTaken)
        XCTAssertEqual(CloudError(serverMessage: "username_invalid"), .usernameInvalid)
        XCTAssertEqual(CloudError(serverMessage: "username_reserved"), .usernameReserved)
        XCTAssertEqual(CloudError(serverMessage: "username_inappropriate"), .usernameInappropriate)
        XCTAssertEqual(CloudError(serverMessage: "username_private"), .usernamePrivate)
        XCTAssertEqual(CloudError(serverMessage: "cant_report_yourself"), .cantReportYourself)
        XCTAssertEqual(CloudError(serverMessage: "too_many_reports"), .tooManyReports)
        XCTAssertEqual(CloudError(serverMessage: "not_your_pet"), .notYourPet)
        XCTAssertEqual(CloudError(serverMessage: "too_many_pets"), .tooManyPets)
        XCTAssertEqual(CloudError(serverMessage: "boom"), .server("boom"))
        XCTAssertEqual(CloudError.from(URLError(.notConnectedToInternet)), .offline)
        XCTAssertEqual(CloudError.from(CloudError.usernameTaken), .usernameTaken)
        XCTAssertFalse(CloudError.server("boom").message.contains("boom"), "server details stay out of sight")
    }

    // MARK: Launch, sign out, delete

    func testSavedSessionRestoresWithoutTheNetwork() async {
        backend.username = "biscuit"
        await signIn()

        // Next launch, offline.
        let relaunched = Account(backend: backend, defaults: defaults)
        backend.failing[.profile] = .offline
        let checking = relaunched.restore()
        XCTAssertEqual(relaunched.state, .signedIn, "signed in before any request")
        XCTAssertEqual(relaunched.username, "biscuit", "under the username last seen")
        await checking?.value
        XCTAssertEqual(relaunched.state, .signedIn, "offline keeps it signed in")
    }

    func testNoSavedSessionMeansSignIn() {
        XCTAssertNil(account.restore())
        XCTAssertEqual(account.state, .signedOut)
    }

    func testSignOut() async {
        backend.username = "biscuit"
        await signIn()
        await account.signOut()
        XCTAssertEqual(account.state, .signedOut)
        XCTAssertNil(account.session)
        XCTAssertNil(account.username)
        XCTAssertEqual(backend.calls.last, .signOut)
    }

    func testServerEndingTheSessionSignsOut() async {
        backend.username = "biscuit"
        await signIn()
        backend.onSessionEnded?()
        XCTAssertEqual(account.state, .signedOut)
    }

    func testARefusedRequestOnlySignsOutOnceTheSessionIsGone() async {
        backend.username = "biscuit"
        await signIn()
        backend.failing[.claim] = .notSignedIn
        let claimed = await account.claim(username: "pudding")
        XCTAssertFalse(claimed)
        XCTAssertEqual(account.state, .signedIn, "a token refreshed too late isn't the end of the session")
        XCTAssertEqual(account.error, CloudError.notSignedIn.message)

        backend.savedSession = nil // the SDK gave up on it
        backend.failing[.profile] = .notSignedIn
        await account.refreshProfile()
        XCTAssertEqual(account.state, .signedOut)
    }

    func testDeleteAccount() async {
        backend.username = "biscuit"
        await signIn()
        backend.failing[.deleteAccount] = .offline
        let failed = await account.deleteAccount()
        XCTAssertFalse(failed)
        XCTAssertEqual(account.state, .signedIn, "still here if it didn't go through")
        XCTAssertEqual(account.error, CloudError.offline.message)

        backend.failing = [:]
        let deleted = await account.deleteAccount()
        XCTAssertTrue(deleted)
        XCTAssertEqual(account.state, .signedOut)
        XCTAssertNil(defaults.string(forKey: Account.usernameKey(backend.userID)))
    }
}
