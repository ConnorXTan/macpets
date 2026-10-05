import XCTest
@testable import PetKit

final class CloudConfigTests: XCTestCase {
    func testDebugBuildsUseTheLocalStack() {
        XCTAssertEqual(CloudConfig.current(environment: [:], info: nil), .local)
        XCTAssertEqual(CloudConfig.local.url.absoluteString, "http://127.0.0.1:54321")
    }

    func testEnvironmentOverrides() {
        let env = [CloudConfig.urlVariable: "https://example.supabase.co", CloudConfig.keyVariable: "sb_publishable_x"]
        XCTAssertEqual(CloudConfig.current(environment: env, info: nil),
                       CloudConfig(url: URL(string: "https://example.supabase.co")!, key: "sb_publishable_x"))
        let urlOnly = CloudConfig.overridden(.local, by: [CloudConfig.urlVariable: "http://10.0.0.2:54321"])
        XCTAssertEqual(urlOnly?.key, CloudConfig.local.key, "one variable leaves the other alone")
        XCTAssertNil(CloudConfig.overridden(nil, by: [CloudConfig.urlVariable: "http://10.0.0.2:54321"]),
                     "a URL alone isn't enough")
    }

    func testInfoPlistPlaceholdersAreNoServer() {
        XCTAssertNil(CloudConfig.fromInfo(nil))
        XCTAssertNil(CloudConfig.fromInfo([CloudConfig.urlInfoKey: "REPLACE_ME_SUPABASE_URL",
                                           CloudConfig.keyInfoKey: "REPLACE_ME_SUPABASE_KEY"]))
        XCTAssertEqual(CloudConfig.fromInfo([CloudConfig.urlInfoKey: "https://example.supabase.co",
                                             CloudConfig.keyInfoKey: "sb_publishable_x"])?.key, "sb_publishable_x")
    }

    func testTheShippedInfoPlistHoldsPlaceholders() throws {
        let plist = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Info.plist")
        let info = try XCTUnwrap(NSDictionary(contentsOf: plist) as? [String: Any])
        XCTAssertNotNil(info[CloudConfig.urlInfoKey])
        XCTAssertNotNil(info[CloudConfig.keyInfoKey])
    }

    func testSessionFilesAreOwnerOnly() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("session-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let storage = FileSessionStorage(directory: dir)
        XCTAssertNil(try storage.retrieve(key: "sb-127-auth-token"))
        try storage.store(key: "sb-127-auth-token", value: Data("secret".utf8))
        XCTAssertEqual(try storage.retrieve(key: "sb-127-auth-token"), Data("secret".utf8))
        let file = storage.url(for: "sb-127-auth-token")
        let mode = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int
        XCTAssertEqual(mode, 0o600)
        let dirMode = try FileManager.default.attributesOfItem(atPath: dir.path)[.posixPermissions] as? Int
        XCTAssertEqual(dirMode, 0o700)
        try storage.remove(key: "sb-127-auth-token")
        XCTAssertNil(try storage.retrieve(key: "sb-127-auth-token"))
        XCTAssertNoThrow(try storage.remove(key: "sb-127-auth-token"), "removing nothing is fine")
    }
}
