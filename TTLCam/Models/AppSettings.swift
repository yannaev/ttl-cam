import Foundation
import Observation

enum TTLPreset: String, CaseIterable, Identifiable, Codable {
    case fifteenMinutes = "15m"
    case oneHour = "1h"
    case twentyFourHours = "24h"
    case sevenDays = "7d"
    case thirtyDays = "30d"
    case oneYear = "365d"

    var id: String { rawValue }

    var duration: TimeInterval {
        switch self {
        case .fifteenMinutes: return 15 * 60
        case .oneHour: return 60 * 60
        case .twentyFourHours: return 24 * 60 * 60
        case .sevenDays: return 7 * 24 * 60 * 60
        case .thirtyDays: return 30 * 24 * 60 * 60
        case .oneYear: return 365 * 24 * 60 * 60
        }
    }

    var localizedTitle: String {
        switch self {
        case .fifteenMinutes: return String(localized: "ttl.15m")
        case .oneHour: return String(localized: "ttl.1h")
        case .twentyFourHours: return String(localized: "ttl.24h")
        case .sevenDays: return String(localized: "ttl.7d")
        case .thirtyDays: return String(localized: "ttl.30d")
        case .oneYear: return String(localized: "ttl.365d")
        }
    }
}

enum ImageQuality: String, CaseIterable, Identifiable, Codable {
    case original = "original"
    case standard2048 = "2048"
    case compact1280 = "1280"

    var id: String { rawValue }

    var maxPixelDimension: CGFloat? {
        switch self {
        case .original: return nil
        case .standard2048: return 2048
        case .compact1280: return 1280
        }
    }

    var jpegCompressionQuality: CGFloat {
        switch self {
        case .original: return 0.92
        case .standard2048: return 0.85
        case .compact1280: return 0.82
        }
    }

    var localizedTitle: String {
        switch self {
        case .original: return String(localized: "quality.original")
        case .standard2048: return String(localized: "quality.2048")
        case .compact1280: return String(localized: "quality.1280")
        }
    }

    var localizedSubtitle: String {
        switch self {
        case .original: return String(localized: "quality.original.subtitle")
        case .standard2048: return String(localized: "quality.2048.subtitle")
        case .compact1280: return String(localized: "quality.1280.subtitle")
        }
    }
}

@MainActor
@Observable
final class AppSettings {
    private enum Keys {
        static let ttlPreset = "ttlcam.ttlPreset"
        static let imageQuality = "ttlcam.imageQuality"
        static let autoCopyOnCapture = "ttlcam.autoCopyOnCapture"
        static let expireClipboardWithTTL = "ttlcam.expireClipboardWithTTL"
    }

    private let defaults: UserDefaults

    var ttlPreset: TTLPreset {
        didSet {
            defaults.set(ttlPreset.rawValue, forKey: Keys.ttlPreset)
        }
    }

    var imageQuality: ImageQuality {
        didSet {
            defaults.set(imageQuality.rawValue, forKey: Keys.imageQuality)
        }
    }

    var autoCopyOnCapture: Bool {
        didSet {
            defaults.set(autoCopyOnCapture, forKey: Keys.autoCopyOnCapture)
        }
    }

    var expireClipboardWithTTL: Bool {
        didSet {
            defaults.set(expireClipboardWithTTL, forKey: Keys.expireClipboardWithTTL)
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        if let rawTTL = defaults.string(forKey: Keys.ttlPreset),
           let parsedTTL = TTLPreset(rawValue: rawTTL) {
            self.ttlPreset = parsedTTL
        } else {
            self.ttlPreset = .oneHour
        }

        if let rawQuality = defaults.string(forKey: Keys.imageQuality),
           let parsedQuality = ImageQuality(rawValue: rawQuality) {
            self.imageQuality = parsedQuality
        } else {
            self.imageQuality = .standard2048
        }

        if defaults.object(forKey: Keys.autoCopyOnCapture) != nil {
            self.autoCopyOnCapture = defaults.bool(forKey: Keys.autoCopyOnCapture)
        } else {
            self.autoCopyOnCapture = true
        }

        if defaults.object(forKey: Keys.expireClipboardWithTTL) != nil {
            self.expireClipboardWithTTL = defaults.bool(forKey: Keys.expireClipboardWithTTL)
        } else {
            self.expireClipboardWithTTL = false
        }
    }
}
