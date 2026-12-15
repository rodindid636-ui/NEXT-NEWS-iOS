import Foundation

enum AppLanguage: String, Codable, CaseIterable, Identifiable, Sendable {
    case english = "en"
    case luganda = "lg"
    case bilingual = "both"

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .english: return "EN"
        case .luganda: return "Luganda"
        case .bilingual: return "EN + LG"
        }
    }
}

struct BilingualText: Codable, Hashable, Sendable {
    var en: String
    var lg: String

    func value(for language: AppLanguage) -> String {
        switch language {
        case .english: return en
        case .luganda: return lg
        case .bilingual: return "\(en)\n\n\(lg)"
        }
    }
}

enum NewsCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case all = "All"
    case government = "Government"
    case politics = "Politics"
    case economy = "Economy"
    case health = "Health"
    case education = "Education"
    case sports = "Sports"
    case world = "World"

    var id: String { rawValue }

    var emoji: String {
        switch self {
        case .all: return "📰"
        case .government: return "🏛️"
        case .politics: return "🗳️"
        case .economy: return "📈"
        case .health: return "🏥"
        case .education: return "🎓"
        case .sports: return "⚽"
        case .world: return "🌍"
        }
    }

    func title(for language: AppLanguage) -> String {
        guard language == .luganda else { return rawValue }
        switch self {
        case .all: return "Byonna"
        case .government: return "Gavumenti"
        case .politics: return "Ebyobufuzi"
        case .economy: return "Ebyenfuna"
        case .health: return "Ebyobulamu"
        case .education: return "Ebyenjigiriza"
        case .sports: return "Emizannyo"
        case .world: return "Ensi Yonna"
        }
    }
}

enum VerificationStatus: String, Codable, Sendable {
    case confirmedFact = "confirmed"
    case developingClaim = "developing"

    var emoji: String {
        switch self {
        case .confirmedFact: return "✅"
        case .developingClaim: return "⚠️"
        }
    }

    var label: BilingualText {
        switch self {
        case .confirmedFact:
            return BilingualText(en: "Confirmed Fact", lg: "Amawulire Amakakafu")
        case .developingClaim:
            return BilingualText(en: "Developing / Unverified", lg: "Ebigambibwa / Bikyanoonyerezebwa")
        }
    }
}

struct ArticleComment: Identifiable, Codable, Hashable, Sendable {
    let id: String
    var author: String
    var originalLanguage: String
    var text: BilingualText
    var createdAt: Date
    var isFlagged: Bool
    var moderationReason: String?
}

struct NewsArticle: Identifiable, Codable, Hashable, Sendable {
    let id: String
    var category: NewsCategory
    var verification: VerificationStatus
    var sourceName: String
    var sourceURL: String
    var publishedAt: Date
    var region: String
    var headline: BilingualText
    var summary: BilingualText
    var body: BilingualText
    var comments: [ArticleComment]
}

enum SocialPlatform: String, Codable, CaseIterable, Identifiable, Sendable {
    case tiktok = "TikTok"
    case facebook = "Facebook"

    var id: String { rawValue }

    var emoji: String {
        switch self {
        case .tiktok: return "🎵"
        case .facebook: return "📘"
        }
    }
}

enum PublishState: String, Codable, Sendable {
    case privateDraft = "Private Draft"
    case awaitingOwnerApproval = "Awaiting Owner Approval"
    case publishedWithApproval = "Published (Owner Approved)"

    func label(for language: AppLanguage) -> String {
        guard language == .luganda else { return rawValue }
        switch self {
        case .privateDraft: return "Entegeka Ey'ekyama"
        case .awaitingOwnerApproval: return "Erindirira Olukusa Lw'Omukozesa"
        case .publishedWithApproval: return "Kifulumiziddwa (N'olukusa)"
        }
    }
}

struct SocialDraft: Identifiable, Codable, Hashable, Sendable {
    let id: String
    var articleID: String
    var platform: SocialPlatform
    var headline: BilingualText
    var caption: BilingualText
    var hashtags: [String]
    var publishState: PublishState
    var createdAt: Date
    var approvedAt: Date?
    var remotePostID: String?
}

struct SocialAccountConnection: Codable, Hashable, Sendable {
    var platform: SocialPlatform
    var accountHandle: String
    var isConnected: Bool
    var connectedAt: Date?
}

enum ReminderKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case wake = "Wake Up"
    case prayer = "Prayer Time"
    case meal = "Meal Time"
    case rest = "Rest Break"
    case sleep = "Sleep Time"
    case custom = "Custom"

    var id: String { rawValue }

    var emoji: String {
        switch self {
        case .wake: return "☀️"
        case .prayer: return "🙏"
        case .meal: return "🍽️"
        case .rest: return "🛋️"
        case .sleep: return "🌙"
        case .custom: return "⏰"
        }
    }
}

struct DailyReminder: Identifiable, Codable, Hashable, Sendable {
    let id: String
    var kind: ReminderKind
    var title: BilingualText
    var hour: Int
    var minute: Int
    var isEnabled: Bool
}

struct VoiceMessage: Identifiable, Codable, Hashable, Sendable {
    let id: String
    var isOwner: Bool
    var text: String
    var sentToExternalAI: Bool
    var timestamp: Date
}

struct UserPreferences: Codable, Sendable {
    var preferredLanguage: AppLanguage = .bilingual
    var breakingAlertsEnabled: Bool = true
    var externalAIEnabled: Bool = true
    var spokenRepliesEnabled: Bool = true
    var ownerInstructions: String = "Keep names, dates, locations, and figures exact across English and Luganda. Never publish publicly without explicit owner approval."
}
