import XCTest
@testable import PetKit

final class DeviceReportTests: XCTestCase {
    func testTheReportReadsLikeANote() {
        let report = DeviceReport(
            version: "0.13", build: "13", model: "Mac17,2", chip: "Apple M5",
            system: "Version 26.6.2 (Build 25G83)",
            screens: [
                .init(name: "Built-in Retina Display", width: 1512, height: 982, scale: 2,
                      builtIn: true, notch: 32, main: true),
                .init(name: "DELL U2720Q", width: 2560, height: 1440, scale: 1, builtIn: false, notch: 0, main: false),
            ],
            lidClosed: false, sensor: "Cover the sensor to pet", sensorTrouble: nil,
            lux: 84, room: 85.4, coverSensor: true, pointer: false,
            username: "connortan", sensorTest: "8 of 8 steps right")
        XCTAssertEqual(report.text, """
            Mac Pets 0.13 (13)
            Mac: Mac17,2, Apple M5
            macOS: Version 26.6.2 (Build 25G83)
            Lid: open
            Screens: 2
              Built-in Retina Display, 1512×982 pt @2x, built-in, notch 32 pt, menu bar
              DELL U2720Q, 2560×1440 pt @1x
            Light sensor: Cover the sensor to pet
              now 84 lux, room 85.4 lux
            Ways to pet: cover the sensor on, pointer off
            Sensor test: 8 of 8 steps right
            Account: @connortan
            """)
    }

    func testTroubleAndNoUsername() {
        let report = DeviceReport(
            version: "development", build: "1", model: "Mac14,2", chip: "Apple M2", system: "Version 14.6",
            screens: [], lidClosed: true, sensor: "No light sensor", sensorTrouble: "no ALS service",
            lux: 0, room: 0, coverSensor: true, pointer: true, username: nil, sensorTest: nil)
        XCTAssertTrue(report.text.contains("Lid: closed"))
        XCTAssertTrue(report.text.contains("Light sensor: No light sensor (no ALS service)"))
        XCTAssertTrue(report.text.hasSuffix("Account: no username"))
        XCTAssertFalse(report.text.contains("Sensor test"))
    }
}
