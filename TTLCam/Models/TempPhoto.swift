import Foundation

struct TempPhoto: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    let filename: String
    let thumbFilename: String
    let createdAt: Date
    let expiresAt: Date
    let byteSize: Int64
    let pixelWidth: Int
    let pixelHeight: Int

    func isExpired(at date: Date = Date()) -> Bool {
        expiresAt <= date
    }

    func remainingInterval(from date: Date = Date()) -> TimeInterval {
        max(0, expiresAt.timeIntervalSince(date))
    }

    var isExpiringSoon: Bool {
        remainingInterval() < 15 * 60
    }

    func formattedRemainingTime(from now: Date = Date()) -> String {
        let remaining = remainingInterval(from: now)
        if remaining < 60 {
            return String(localized: "remaining.less_than_minute")
        }

        let totalMinutes = Int(ceil(remaining / 60))
        if totalMinutes < 60 {
            return String(format: String(localized: "remaining.minutes"), totalMinutes)
        }

        let totalHours = Int(ceil(remaining / 3600))
        if totalHours < 24 {
            return String(format: String(localized: "remaining.hours"), totalHours)
        }

        let days = Int(ceil(remaining / 86_400))
        return String(format: String(localized: "remaining.days"), days)
    }

    var formattedDimensions: String {
        "\(pixelWidth)×\(pixelHeight)"
    }

    var formattedFileSize: String {
        ByteCountFormatter.string(fromByteCount: byteSize, countStyle: .file)
    }
}
