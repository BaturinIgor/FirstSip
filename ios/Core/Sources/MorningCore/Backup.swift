import Foundation

/// Everything the user entered, as one file they keep where they choose. Fields are only ever added.
public struct BackupFile: Equatable, Codable, Sendable {
    public static let format = "morgentakt-backup"
    public static let currentVersion = 1

    public struct Settings: Equatable, Codable, Sendable {
        public var country: String
        public var doseHour: Int
        public var doseMinute: Int
        public var evening: Bool
        public var foodWait: Int?
        public var coffeeWait: Int?
        public var mineralsWait: Int?
        public var bloodTestDay: String?
        public var takesBiotin: Bool

        public init(country: String, doseHour: Int, doseMinute: Int, evening: Bool, foodWait: Int?, coffeeWait: Int?, mineralsWait: Int?,
                    bloodTestDay: String?, takesBiotin: Bool) {
            self.country = country
            self.doseHour = doseHour
            self.doseMinute = doseMinute
            self.evening = evening
            self.foodWait = foodWait
            self.coffeeWait = coffeeWait
            self.mineralsWait = mineralsWait
            self.bloodTestDay = bloodTestDay
            self.takesBiotin = takesBiotin
        }
    }

    public struct Day: Equatable, Codable, Sendable {
        public var day: String
        public var takenAt: Date?
        public var skipped: Bool
        public var mineralsAt: Date?

        public init(day: String, takenAt: Date?, skipped: Bool, mineralsAt: Date?) {
            self.day = day
            self.takenAt = takenAt
            self.skipped = skipped
            self.mineralsAt = mineralsAt
        }
    }

    public struct Dose: Equatable, Codable, Sendable {
        public var period: DosePeriod
        public var maker: String

        public init(period: DosePeriod, maker: String) {
            self.period = period
            self.maker = maker
        }
    }

    public struct Question: Equatable, Codable, Sendable {
        public var text: String
        public var createdAt: Date
        public var done: Bool

        public init(text: String, createdAt: Date, done: Bool) {
            self.text = text
            self.createdAt = createdAt
            self.done = done
        }
    }

    public var format: String
    public var version: Int
    public var exportedAt: Date
    public var settings: Settings
    public var days: [Day]
    public var doses: [Dose]
    public var labs: [LabValue]
    public var checkIns: [CheckIn]
    public var questions: [Question]
    public var stock: [StockPack]

    public init(exportedAt: Date, settings: Settings, days: [Day], doses: [Dose], labs: [LabValue], checkIns: [CheckIn],
                questions: [Question], stock: [StockPack]) {
        format = Self.format
        version = Self.currentVersion
        self.exportedAt = exportedAt
        self.settings = settings
        self.days = days
        self.doses = doses
        self.labs = labs
        self.checkIns = checkIns
        self.questions = questions
        self.stock = stock
    }

    public enum Problem: Error, Equatable { case notABackup, newerVersion }

    public func data() throws -> Data {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys, .prettyPrinted]
        return try e.encode(self)
    }

    public static func read(_ data: Data) throws -> BackupFile {
        struct Head: Decodable { let format: String?; let version: Int? }
        guard let head = try? JSONDecoder().decode(Head.self, from: data), head.format == format, let v = head.version else { throw Problem.notABackup }
        guard v <= currentVersion else { throw Problem.newerVersion }
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        guard let file = try? d.decode(BackupFile.self, from: data) else { throw Problem.notABackup }
        return file
    }
}
