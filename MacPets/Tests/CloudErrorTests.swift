import Auth
import XCTest
@testable import PetKit

@MainActor
final class CloudErrorTests: XCTestCase {
    /// GoTrue (v2.197.0) answers both waits with over_email_send_rate_limit;
    /// only the words tell them apart.
    func testEmailRateLimits() throws {
        let response = try XCTUnwrap(HTTPURLResponse(url: URL(string: "http://127.0.0.1:54321/auth/v1/otp")!,
                                                     statusCode: 429, httpVersion: nil, headerFields: nil))
        func limited(_ message: String) -> CloudError {
            SupabaseBackend.cloudError(AuthError.api(message: message, errorCode: .overEmailSendRateLimit,
                                                     underlyingData: Data(), underlyingResponse: response))
        }
        XCTAssertEqual(limited("For security purposes, you can only request this after 42 seconds."), .tooManyCodes,
                       "this address asked again too soon")
        XCTAssertEqual(limited("email rate limit exceeded"), .signInBusy, "the hour's sign-in emails are used up")
    }
}
