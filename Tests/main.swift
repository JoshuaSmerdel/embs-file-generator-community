import Foundation

struct FlatFileTests {

    // Fictional values for testing the file format.
    private let exampleSettings = BillingSettings(
        medicaid: "000000000000", lastName: "Sampl", firstInitial: "m",
        contract: "0000000", serviceCode: "tst", units: "1", groupSize: "01",
        county: "00", rate: "12345", staffSize: "1", email: ""
    )

    func testWeeklyFileMatchesExactBytes() throws {
        let file = try FlatFile(settings: exampleSettings, now: date("2026-11-12T12:00:00Z"))
        let expected = (2...8).map { day in
            "11261112262000000000000Samplm00000000\(day)tst   1      000100  12345          1\r\n"
        }.joined()

        expectEqual(file.filename, "m0000000_20261112.txt")
        expectEqual(file.data, Data(expected.utf8))
        expectEqual(file.data.count, 539)
        expectEqual(file.records.count, 7)
        expect(!file.data.suffix(4).elementsEqual([13, 10, 13, 10]))
    }

    func testEasternMondayBoundaryAndYearRollover() throws {
        let before = try FlatFile(settings: exampleSettings, now: date("2027-01-04T04:59:59Z"))
        let after = try FlatFile(settings: exampleSettings, now: date("2027-01-04T05:00:00Z"))

        expectEqual(before.filename, "m0000000_20270103.txt")
        expectEqual(after.filename, "m0000000_20270104.txt")
        expectEqual(after.records.map { String($0.prefix(11)) }, [
            "12260104272", "12260104272", "12260104272", "12260104272",
            "01270104272", "01270104272", "01270104272"
        ])
        expectEqual(after.records.map { String($0.dropFirst(36).prefix(2)) },
                       ["28", "29", "30", "31", "01", "02", "03"])
        expectEqual(BillingDates.period(before.serviceDays), "Dec 21, 2026 – Dec 27, 2026")
    }

    func testDaylightSavingWeekAndEditedSettings() throws {
        var settings = exampleSettings
        settings.lastName = "Li"
        settings.contract = "0012345"
        settings.units = "42"
        settings.email = ""
        let file = try FlatFile(settings: settings, now: date("2026-03-09T04:01:00Z"))
        expectEqual(BillingDates.period(file.serviceDays), "Mar 2, 2026 – Mar 8, 2026")
        expectEqual(file.filename, "m0012345_20260309.txt")
        expect(file.records[0].contains("Li   m001234502tst  42"))
    }

    func testRejectsInvalidSettingsAndMalformedBytes() throws {
        let now = date("2026-11-12T12:00:00Z")
        expectError(try FlatFile(settings: BillingSettings(), now: now))
        var settings = exampleSettings
        settings.lastName = "é"
        expectError(try FlatFile(settings: settings, now: now))
        settings.lastName = "abcde"
        settings.units = "12345"
        expectError(try FlatFile(settings: settings, now: now))
        settings.units = "1"
        settings.email = "one@example.com\ntwo@example.com"
        expectError(try FlatFile(settings: settings, now: now))

        let file = try FlatFile(settings: exampleSettings, now: now)
        var damaged = file.data
        damaged[75] = 32
        expectError(try FlatFile.validate(damaged))
        expectError(try FlatFile.validate(file.data + Data([13, 10])))
    }

    private func expect(_ condition: Bool, line: UInt = #line) {
        guard condition else { fatalError("Assertion failed at line \(line)") }
    }

    private func expectEqual<T: Equatable>(_ actual: T, _ expected: T, line: UInt = #line) {
        expect(actual == expected, line: line)
    }

    private func expectError<T>(_ expression: @autoclosure () throws -> T, line: UInt = #line) {
        do {
            _ = try expression()
            fatalError("Expected an error at line \(line)")
        } catch {
            return
        }
    }

    private func date(_ value: String) -> Date {
        ISO8601DateFormatter().date(from: value)!
    }
}

let tests = FlatFileTests()
try tests.testWeeklyFileMatchesExactBytes()
try tests.testEasternMondayBoundaryAndYearRollover()
try tests.testDaylightSavingWeekAndEditedSettings()
try tests.testRejectsInvalidSettingsAndMalformedBytes()
print("Passed all four flat-file checks.")
