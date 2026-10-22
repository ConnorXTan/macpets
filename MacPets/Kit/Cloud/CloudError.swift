import Foundation

/// What can go wrong talking to the server, worded for people by `message`.
/// Every `CloudBackend` method throws one of these.
///
/// The server's own errors arrive as the exception message
/// (`raise exception 'username_taken'`, see docs/BACKEND_PLAN.md) and are
/// matched by `init(serverMessage:)`.
public enum CloudError: Error, Equatable {
    /// No connection, or the server didn't answer.
    case offline
    /// This build has no server to talk to (a release Info.plist still
    /// holding its placeholders).
    case notConfigured
    /// There is no session, or the server ended it.
    case notSignedIn
    case invalidEmail
    /// The 6-digit code was wrong or has expired.
    case invalidCode
    /// Too many codes asked for; the server makes you wait.
    case tooManyCodes
    /// The server has sent all the sign-in emails it can this hour.
    case signInBusy
    case usernameTaken
    case usernameInvalid
    case usernameReserved
    /// Swearing, sexual, hateful, drugs and the like, however it's spelled.
    case usernameInappropriate
    /// Looks like personal info (a phone number).
    case usernamePrivate
    case cantReportYourself
    /// 20 reports a day at most.
    case tooManyReports
    case notYourPet
    case tooManyPets
    /// The account holds as many photo pets as it can (50).
    case tooManySavedPets
    /// A petting report came too soon after the last one; nothing was
    /// counted, so its seconds can go with the next.
    case tooSoon
    /// Friends need a username of your own first.
    case usernameNeeded
    /// Nobody has that username.
    case userNotFound
    case cantFriendYourself
    case alreadyFriends
    /// One of you has as many friends as an account can (200).
    case tooManyFriends
    /// 50 requests sent are still waiting.
    case tooManyRequests
    /// The friend request answered isn't there any more.
    case noRequest
    /// Their pets are for friends, and you aren't (any more).
    case notFriends
    /// The row is already there (a unique key clash).
    case alreadyExists
    /// Anything else, with the server's words for the log.
    case server(String)

    public var message: String {
        switch self {
        case .offline: return "Can't reach Mac Pets right now. Check your connection and try again."
        case .notConfigured: return "This build of Mac Pets doesn't know where its server is yet."
        case .notSignedIn: return "Couldn't confirm your sign-in. Try again in a moment."
        case .invalidEmail: return "That doesn't look like an email address."
        case .invalidCode: return "That code didn't work. Check it, or send a new one."
        case .tooManyCodes: return "Too many tries for now. Wait a minute, then send a new code."
        case .signInBusy: return "Lots of people are signing in right now. Try again in a little while."
        case .usernameTaken: return "That username is taken. Try another."
        case .usernameInvalid: return "Use 3 to 20 letters or numbers, with at most one underscore (not first or last)."
        case .usernameReserved: return "That username is reserved. Try another."
        case .usernameInappropriate: return "That username isn't allowed on Mac Pets. Try another."
        case .usernamePrivate: return "Usernames can't include phone numbers or other personal info."
        case .cantReportYourself: return "That's your own username."
        case .tooManyReports: return "That's a lot of reports for one day. Try again tomorrow."
        case .notYourPet: return "That pet belongs to another account."
        case .tooManyPets: return "More pets on screen than your pet slots allow."
        case .tooManySavedPets: return "Your account holds 50 pets at most. Delete one to add another."
        case .tooSoon: return "Too soon since the last report. Try again in a few seconds."
        case .usernameNeeded: return "Pick a username first, so friends can find you."
        case .userNotFound: return "Nobody has that username. Check the spelling?"
        case .cantFriendYourself: return "That's you! Try a friend's username."
        case .alreadyFriends: return "You're already friends."
        case .tooManyFriends: return "One of you already has 200 friends, the most an account can have."
        case .tooManyRequests: return "50 of your requests are still waiting. Take some back to send more."
        case .noRequest: return "That request isn't there any more."
        case .notFriends: return "You're not friends any more."
        case .alreadyExists: return "That's already on your account."
        case .server: return "Something went wrong on our side. Try again in a moment."
        }
    }

    /// Worth trying again later without anything changing.
    public var isTransient: Bool {
        self == .offline
    }

    /// The error code a server function raised, or `.server` for one this
    /// app doesn't know.
    public init(serverMessage: String) {
        switch serverMessage.trimmingCharacters(in: .whitespacesAndNewlines) {
        case "username_taken": self = .usernameTaken
        case "username_invalid": self = .usernameInvalid
        case "username_reserved": self = .usernameReserved
        case "username_inappropriate": self = .usernameInappropriate
        case "username_private": self = .usernamePrivate
        case "cant_report_yourself": self = .cantReportYourself
        case "too_many_reports": self = .tooManyReports
        case "not_your_pet": self = .notYourPet
        case "too_many_pets": self = .tooManyPets
        case "too_many_saved_pets": self = .tooManySavedPets
        case "too_soon": self = .tooSoon
        case "not_authenticated": self = .notSignedIn
        case "username_needed": self = .usernameNeeded
        case "user_not_found": self = .userNotFound
        case "cant_friend_yourself": self = .cantFriendYourself
        case "already_friends": self = .alreadyFriends
        case "too_many_friends": self = .tooManyFriends
        case "too_many_requests": self = .tooManyRequests
        case "no_request": self = .noRequest
        case "not_friends": self = .notFriends
        default: self = .server(serverMessage)
        }
    }

    /// Any error from the network or the SDK as a `CloudError`. The SDK's
    /// own error types are mapped by `SupabaseBackend`; this covers the
    /// rest.
    public static func from(_ error: Error) -> CloudError {
        switch error {
        case let error as CloudError: return error
        case is URLError: return .offline
        case is DecodingError: return .server("unexpected reply: \(error)")
        default: return .server(String(describing: error))
        }
    }
}
