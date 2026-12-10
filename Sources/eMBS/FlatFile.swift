import Foundation

struct BillingSettings: Codable, Equatable {
    var medicaid = ""
    var lastName = ""
    var firstInitial = ""
    var contract = ""
    var serviceCode = ""
    var units = ""
    var groupSize = ""
    var county = ""
    var rate = ""
    var staffSize = ""
    var email = ""

    static let storageKey = "billingSettings"

    static func load() -> Self {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let settings = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return settings
    }

    func save() throws {
        UserDefaults.standard.set(try JSONEncoder().encode(self), forKey: Self.storageKey)
    }

    func validate() throws {
        try check(medicaid, label: "Medicaid number", count: 12...12, alphabet: Self.digits)
        try check(lastName, label: "Last name prefix", count: 1...5, alphabet: Self.letters)
        try check(firstInitial, label: "First initial", count: 1...1, alphabet: Self.letters)
        try check(contract, label: "Contract number", count: 7...7, alphabet: Self.digits)
        try check(serviceCode, label: "Service code", count: 3...3, alphabet: Self.letters)
        try check(units, label: "Units", count: 1...4, alphabet: Self.digits)
        try check(groupSize, label: "Group size", count: 2...2, alphabet: Self.digits)
        try check(county, label: "County", count: 2...2, alphabet: Self.digits)
        try check(rate, label: "UCR", count: 1...7, alphabet: Self.digits)
        try check(staffSize, label: "Staff size", count: 1...2, alphabet: Self.digits)
        guard ![units, groupSize, staffSize].contains(where: { Int($0) == 0 }) else {
            throw FileIssue("Units, group size and staff size must be greater than zero.")
        }
        if !email.isEmpty {
            guard email.range(of: #"^[A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$"#,
                              options: .regularExpression) == email.startIndex..<email.endIndex else {
                throw FileIssue("Enter one email address or leave the recipient empty.")
            }
        }
    }

    private static let digits = Set("0123456789".utf8)
    private static let letters = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ".utf8)

    private func check(_ value: String, label: String, count: ClosedRange<Int>, alphabet: Set<UInt8>) throws {
        guard count.contains(value.utf8.count), value.utf8.allSatisfy(alphabet.contains) else {
            let length = count.lowerBound == count.upperBound
                ? String(count.lowerBound)
                : "\(count.lowerBound)–\(count.upperBound)"
            let kind = alphabet == Self.digits ? "digits" : "ASCII letters"
            throw FileIssue("\(label) requires \(length) \(kind).")
        }
    }
}

struct FileIssue: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

enum BillingDates {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        calendar.firstWeekday = 2
        return calendar
    }

    static func serviceDays(before date: Date) -> [Date] {
        let calendar = calendar
        let today = calendar.startOfDay(for: date)
        let daysSinceMonday = (calendar.component(.weekday, from: today) + 5) % 7
        return (0..<7).map {
            calendar.date(byAdding: .day, value: $0 - 7 - daysSinceMonday, to: today)!
        }
    }

    static func format(_ date: Date, as pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }

    static func period(_ days: [Date]) -> String {
        "\(format(days[0], as: "MMM d, yyyy")) – \(format(days[6], as: "MMM d, yyyy"))"
    }
}

struct FlatFile {
    let filename: String
    let generationDate: Date
    let serviceDays: [Date]
    let records: [String]
    let data: Data

    init(settings: BillingSettings, now: Date) throws {
        try settings.validate()
        generationDate = now
        serviceDays = BillingDates.serviceDays(before: now)
        filename = "m\(settings.contract)_\(BillingDates.format(now, as: "yyyyMMdd")).txt"
        let currentDate = BillingDates.format(now, as: "MMddyy")

        records = serviceDays.map { day in
            let fields = [
                BillingDates.format(day, as: "MMyy"), currentDate, "2",
                settings.medicaid, settings.lastName.padding(toLength: 5, withPad: " ", startingAt: 0),
                settings.firstInitial, settings.contract, BillingDates.format(day, as: "dd"),
                settings.serviceCode, Self.rightAlign(settings.units, width: 4),
                " ", "     00", settings.groupSize, settings.county,
                Self.rightAlign(settings.rate, width: 7), String(repeating: " ", count: 9),
                Self.rightAlign(settings.staffSize, width: 2)
            ]
            return fields.joined()
        }
        data = Data(records.map { $0 + "\r\n" }.joined().utf8)
        try Self.validate(data)
    }

    static func validate(_ data: Data) throws {
        let bytes = Array(data)
        guard bytes.count == 7 * 77 else {
            throw FileIssue("Expected seven 75-byte records with CRLF line endings.")
        }
        for start in stride(from: 0, to: bytes.count, by: 77) {
            guard bytes[start..<(start + 75)].allSatisfy({ (32...126).contains($0) }),
                  bytes[start + 75] == 13, bytes[start + 76] == 10 else {
                throw FileIssue("Each record must contain 75 printable ASCII bytes followed by CRLF.")
            }
        }
    }

    private static func rightAlign(_ value: String, width: Int) -> String {
        String(repeating: " ", count: width - value.utf8.count) + value
    }
}
