
import Foundation
import SwiftUI

enum RootTab: String, CaseIterable, Identifiable, Sendable {
    case news
    case bookmarks
    case assistant
    case studio
    case video
    case reminders
    case privacy

    var id: String { rawValue }

    var emoji: String {
        switch self {
        case .news: return "📰"
        case .bookmarks: return "🔖"
        case .assistant: return "🎙️"
        case .studio: return "📱"
        case .video: return "🎬"
        case .reminders: return "⏰"
        case .privacy: return "🛡️"
        }
    }

    func title(for language: AppLanguage) -> String {
        switch (self, language) {
        case (.news, .luganda): return "Amawulire"
        case (.news, _): return "News"
        case (.bookmarks, .luganda): return "Ebiterekeddwa"
        case (.bookmarks, _): return "Saved"
        case (.assistant, .luganda): return "Omuyambi"
        case (.assistant, _): return "Assistant"
        case (.studio, .luganda): return "Social"
        case (.studio, _): return "Studio"
        case (.video, .luganda): return "Vidiyo"
        case (.video, _): return "Video Creator"
        case (.reminders, .luganda): return "Ebijjukizo"
        case (.reminders, _): return "Wellness"
        case (.privacy, .luganda): return "Obukuumi"
        case (.privacy, _): return "Privacy"
        }
    }
}

@MainActor
@Observable
final class AppState {
    var selectedTab: RootTab = .news
    var selectedCategory: NewsCategory = .all
    var searchQuery: String = ""

    var articles: [NewsArticle] = []
    var bookmarkedIDs: Set<String> = []
    var drafts: [SocialDraft] = []
    var reminders: [DailyReminder] = []
    var messages: [VoiceMessage] = []
    var preferences: UserPreferences = UserPreferences()
    var socialConnections: [SocialPlatform: SocialAccountConnection] = [:]

    var isLoadingNews = false
    var isProcessingAssistant = false
    var isTransmittingExternalAI = false
    var assistantStatusDetail: String?
    var aiConfigStatus: AIConfigStatusPayload?
    var statusBanner: String?

    var isOwnerSessionUnlocked = false
    var isAuthorizedOwnerIPhone = false
    var isAuthenticatingOwner = false
    var deviceAuthorizationMessage: String?

    let newsService = NewsDiscoveryService()
    let voiceService = VoiceAssistantService()
    let socialService = SocialPublishingService()

    private var lastSubmittedAssistantText: String = ""
    private var lastSubmittedAssistantAt: Date = .distantPast

    private let legacyPrefsKey = "nextnews.prefs.v2"
    private let legacyRemindersKey = "nextnews.reminders.v2"
    private let prefsKeychain = "nextnews.keychain.prefs.v2"
    private let remindersKeychain = "nextnews.keychain.reminders.v2"
    private let bookmarksKey = "nextnews.bookmarks.v2"
    private let draftsKeychain = "nextnews.keychain.drafts.v2"
    private let messagesKeychain = "nextnews.keychain.messages.v2"

    var filteredArticles: [NewsArticle] {
        articles.filter { article in
            let matchesCat = selectedCategory == .all || article.category == selectedCategory
            let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let matchesSearch = q.isEmpty
                || article.headline.en.lowercased().contains(q)
                || article.headline.lg.lowercased().contains(q)
                || article.summary.en.lowercased().contains(q)
                || article.summary.lg.lowercased().contains(q)
                || article.sourceName.lowercased().contains(q)
            return matchesCat && matchesSearch
        }
    }

    var bookmarkedArticles: [NewsArticle] {
        articles.filter { bookmarkedIDs.contains($0.id) }
    }

    func bootstrap() async {
        FirebaseIntegrationGuard.configureIfAvailable()
        loadPreferences()
        loadReminders()
        loadBookmarks()
        loadKeychainPrivateData()
        consumePendingShortcutTab()

        if articles.isEmpty {
            articles = SeedData.initialArticles
        }

        NotificationService.scheduleBackgroundRefresh()
        await unlockOwnerSession()
        await refreshAIConfigStatus()
    }

    func refreshAIConfigStatus() async {
        aiConfigStatus = await newsService.fetchAIConfiguration()
    }

    func unlockOwnerSession() async {
        guard !isAuthenticatingOwner else { return }
        isAuthenticatingOwner = true
        defer { isAuthenticatingOwner = false }

        let reason = preferences.preferredLanguage == .luganda
            ? "Kakasa nti ono ye nnannyini ssimu ya iPhone eyakakasibwa okuggulawo NEXT NEWS."
            : "Authorize the owner’s enrolled iPhone to unlock private NEXT NEWS workspace."
        let cancelTitle = preferences.preferredLanguage == .luganda ? "Sazaamu" : "Cancel"

        let result = await KeychainStore.shared.authenticateOwner(reason: reason, cancelTitle: cancelTitle)
        if result.authenticated, result.proof != nil {
            isAuthorizedOwnerIPhone = true
            isOwnerSessionUnlocked = true
            deviceAuthorizationMessage = nil
        } else {
            isAuthorizedOwnerIPhone = false
            isOwnerSessionUnlocked = false
            deviceAuthorizationMessage = result.errorMessage
        }
    }

    func lockOwnerSession() {
        voiceService.stopListening()
        isOwnerSessionUnlocked = false
    }

    func consumePendingShortcutTab() {
        if let pending = UserDefaults.standard.string(forKey: "nextnews.pendingTab"),
           let tab = RootTab(rawValue: pending) {
            selectedTab = tab
            UserDefaults.standard.removeObject(forKey: "nextnews.pendingTab")
        }
    }

    func refreshNews() async {
        guard preferences.externalAIEnabled else {
            statusBanner = "External AI & News Sync is paused in Privacy Settings."
            return
        }
        isLoadingNews = true
        isTransmittingExternalAI = true
        defer {
            isLoadingNews = false
            isTransmittingExternalAI = false
        }

        do {
            let live = try await newsService.fetchLiveVerifiedNews(category: selectedCategory, query: searchQuery)
            if !live.isEmpty {
                articles = live
                statusBanner = nil
            }
        } catch {
            statusBanner = "Live sync unavailable: \(error.localizedDescription)"
        }
    }

    func toggleBookmark(_ articleID: String) {
        if bookmarkedIDs.contains(articleID) {
            bookmarkedIDs.remove(articleID)
        } else {
            bookmarkedIDs.insert(articleID)
        }
        if let data = try? JSONEncoder().encode(Array(bookmarkedIDs)) {
            UserDefaults.standard.set(data, forKey: bookmarksKey)
        }
    }

    func addComment(to articleID: String, comment: ArticleComment) {
        guard let idx = articles.firstIndex(where: { $0.id == articleID }) else { return }
        articles[idx].comments.insert(comment, at: 0)
    }

    func toggleCommentFlag(articleID: String, commentID: String) {
        guard let aIdx = articles.firstIndex(where: { $0.id == articleID }),
              let cIdx = articles[aIdx].comments.firstIndex(where: { $0.id == commentID }) else { return }
        articles[aIdx].comments[cIdx].isFlagged.toggle()
    }

    func sendPrivateAssistantMessage(_ rawText: String) async {
        guard isOwnerSessionUnlocked, isAuthorizedOwnerIPhone else { return }
        guard !isProcessingAssistant else { return }

        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let now = Date()
        if trimmed == lastSubmittedAssistantText && now.timeIntervalSince(lastSubmittedAssistantAt) < 1.5 {
            return
        }
        lastSubmittedAssistantText = trimmed
        lastSubmittedAssistantAt = now

        isProcessingAssistant = true
        let isLg = preferences.preferredLanguage == .luganda
        assistantStatusDetail = isLg
            ? "Rashid AI asoma ekiragiro kyo..."
            : "Rashid AI is reviewing your command..."

        let historySnapshot = Array(messages.suffix(8))

        messages.append(
            VoiceMessage(
                id: UUID().uuidString,
                isOwner: true,
                text: trimmed,
                sentToExternalAI: false,
                timestamp: Date()
            )
        )
        saveMessagesToKeychain()

        guard preferences.externalAIEnabled else {
            messages.append(
                VoiceMessage(
                    id: UUID().uuidString,
                    isOwner: false,
                    text: isLg
                        ? "Okukozesa AI ey'ebweru kwayimirizibwa mu Privacy Settings."
                        : "External AI transmission is paused in Privacy Settings.",
                    sentToExternalAI: false,
                    timestamp: Date()
                )
            )
            saveMessagesToKeychain()
            isProcessingAssistant = false
            assistantStatusDetail = nil
            return
        }

        isTransmittingExternalAI = true
        defer {
            isProcessingAssistant = false
            isTransmittingExternalAI = false
            assistantStatusDetail = nil
        }

        do {
            let reply = try await newsService.askPrivateAssistant(
                message: trimmed,
                preferredLanguage: preferences.preferredLanguage,
                ownerInstructions: preferences.ownerInstructions,
                articlesContext: articles,
                conversationHistory: historySnapshot,
                onRetryStatus: { [weak self] attempt, delayMs in
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        let retryInSeconds = max(1, (delayMs + 500) / 1000)
                        let luganda = self.preferences.preferredLanguage == .luganda
                        self.assistantStatusDetail = luganda
                            ? "Rashid AI alina emirimu mingi (503/429) — tuddamu okugezaako ogwa \(attempt) mu sikonda ~\(retryInSeconds)..."
                            : "Rashid AI is temporarily busy (503/429) — automatic retry #\(attempt) in ~\(retryInSeconds)s..."
                    }
                }
            )

            let formatted = preferences.preferredLanguage == .luganda
                ? reply.replyLg
                : (preferences.preferredLanguage == .english ? reply.replyEn : "\(reply.replyEn)\n\n\(reply.replyLg)")

            messages.append(
                VoiceMessage(
                    id: UUID().uuidString,
                    isOwner: false,
                    text: formatted,
                    sentToExternalAI: true,
                    timestamp: Date()
                )
            )
            saveMessagesToKeychain()

            if preferences.spokenRepliesEnabled {
                voiceService.speak(
                    preferences.preferredLanguage == .luganda ? reply.replyLg : reply.replyEn,
                    language: preferences.preferredLanguage
                )
            }

            if let tabRaw = reply.targetTab, let tab = RootTab(rawValue: tabRaw) {
                selectedTab = tab
            }
            if let q = reply.searchQuery, !q.isEmpty {
                searchQuery = q
                selectedTab = .news
            }
            if let platformRaw = reply.draftPlatform,
               let platform = SocialPlatform(rawValue: platformRaw),
               let first = filteredArticles.first ?? articles.first {
                await createDraft(from: first, platform: platform)
            }
        } catch let serviceErr as NewsServiceError {
            let friendly = serviceErr.localizedMessage(for: preferences.preferredLanguage)
            messages.append(
                VoiceMessage(
                    id: UUID().uuidString,
                    isOwner: false,
                    text: "⏳ \(friendly)",
                    sentToExternalAI: false,
                    timestamp: Date()
                )
            )
            saveMessagesToKeychain()
            if preferences.spokenRepliesEnabled {
                voiceService.speak(
                    isLg
                        ? "Rashid AI talabika kati. Emboozi yo eterekeddwa bulungi."
                        : "Rashid AI is temporarily unavailable. Your conversation history is saved.",
                    language: preferences.preferredLanguage
                )
            }
        } catch {
            let fallbackText = isLg
                ? "⏳ Rashid AI talabika kati olw'ekizibu ky'omutimbagano oba obuweereza. Emboozi yo eterekeddwa—gezaako nate mu kaseera katono."
                : "⏳ Rashid AI is temporarily unavailable right now. Your message and conversation history are saved—please try again in a moment."
            messages.append(
                VoiceMessage(
                    id: UUID().uuidString,
                    isOwner: false,
                    text: fallbackText,
                    sentToExternalAI: false,
                    timestamp: Date()
                )
            )
            saveMessagesToKeychain()
        }
    }

    func createDraft(from article: NewsArticle, platform: SocialPlatform) async {
        guard preferences.externalAIEnabled else {
            statusBanner = "Enable External AI in Privacy Settings to generate bilingual drafts."
            return
        }
        isTransmittingExternalAI = true
        defer { isTransmittingExternalAI = false }

        do {
            let draft = try await newsService.generateSocialDraft(article: article, platform: platform)
            drafts.insert(draft, at: 0)
            saveDraftsToKeychain()
            selectedTab = .studio
        } catch {
            statusBanner = "Draft error: \(error.localizedDescription)"
        }
    }

    func updateDraftCaption(draftID: String, isLuganda: Bool, text: String) {
        guard let idx = drafts.firstIndex(where: { $0.id == draftID }),
              drafts[idx].publishState != .publishedWithApproval else { return }
        if isLuganda {
            drafts[idx].caption.lg = text
        } else {
            drafts[idx].caption.en = text
        }
        saveDraftsToKeychain()
    }

    func deleteDraft(_ draftID: String) {
        drafts.removeAll { $0.id == draftID }
        saveDraftsToKeychain()
    }

    func approveAndPublishDraft(_ draftID: String) async -> (ok: Bool, message: String) {
        guard isOwnerSessionUnlocked, isAuthorizedOwnerIPhone else {
            return (false, "Authorized owner iPhone session is locked.")
        }

        let authReason = preferences.preferredLanguage == .luganda
            ? "Kakasa okufulumya amawulire gano mu lujjudde ku TikTok oba Facebook."
            : "Approve publishing this post publicly to TikTok or Facebook."
        let authResult = await KeychainStore.shared.authenticateOwner(reason: authReason)
        guard authResult.authenticated, let proof = authResult.proof else {
            return (false, authResult.errorMessage ?? "Owner authentication cancelled or failed.")
        }

        guard let index = drafts.firstIndex(where: { $0.id == draftID }) else {
            return (false, "Draft not found.")
        }

        do {
            let remoteID = try await socialService.publishApprovedDraft(
                drafts[index],
                language: preferences.preferredLanguage,
                ownerProof: proof
            )
            drafts[index].publishState = .publishedWithApproval
            drafts[index].approvedAt = Date()
            drafts[index].remotePostID = remoteID
            saveDraftsToKeychain()
            return (true, "Published to \(drafts[index].platform.rawValue) with owner approval.")
        } catch {
            return (false, error.localizedDescription)
        }
    }

    func savePreferences() {
        KeychainStore.shared.saveCodable(preferences, forKey: prefsKeychain)
    }

    func saveReminders() {
        KeychainStore.shared.saveCodable(reminders, forKey: remindersKeychain)
        Task {
            await NotificationService.syncDailyReminders(reminders, preferredLanguage: preferences.preferredLanguage)
        }
    }

    func deleteReminders(at offsets: IndexSet) {
        reminders.remove(atOffsets: offsets)
        saveReminders()
    }

    func clearPrivateWorkspace() {
        messages.removeAll()
        drafts.removeAll { $0.publishState != .publishedWithApproval }
        saveMessagesToKeychain()
        saveDraftsToKeychain()
    }

    func resetAllPreferences() {
        KeychainStore.shared.wipeAllSecrets()
        UserDefaults.standard.removeObject(forKey: legacyPrefsKey)
        UserDefaults.standard.removeObject(forKey: legacyRemindersKey)
        preferences = UserPreferences()
        savePreferences()
        reminders = SeedData.defaultReminders
        saveReminders()
        for platform in SocialPlatform.allCases {
            socialConnections[platform] = SocialAccountConnection(
                platform: platform,
                accountHandle: "Not Connected",
                isConnected: false,
                connectedAt: nil
            )
        }
        isOwnerSessionUnlocked = false
        isAuthorizedOwnerIPhone = false
    }

    private func loadPreferences() {
        if let decoded = KeychainStore.shared.loadCodable(UserPreferences.self, forKey: prefsKeychain) {
            preferences = decoded
            return
        }
        if let data = UserDefaults.standard.data(forKey: legacyPrefsKey),
           let decoded = try? JSONDecoder().decode(UserPreferences.self, from: data) {
            preferences = decoded
            KeychainStore.shared.saveCodable(decoded, forKey: prefsKeychain)
            UserDefaults.standard.removeObject(forKey: legacyPrefsKey)
        }
    }

    private func loadReminders() {
        if let decoded = KeychainStore.shared.loadCodable([DailyReminder].self, forKey: remindersKeychain) {
            reminders = decoded
            return
        }
        if let data = UserDefaults.standard.data(forKey: legacyRemindersKey),
           let decoded = try? JSONDecoder().decode([DailyReminder].self, from: data) {
            reminders = decoded
            KeychainStore.shared.saveCodable(decoded, forKey: remindersKeychain)
            UserDefaults.standard.removeObject(forKey: legacyRemindersKey)
            return
        }
        reminders = SeedData.defaultReminders
    }

    private func loadBookmarks() {
        if let data = UserDefaults.standard.data(forKey: bookmarksKey),
           let ids = try? JSONDecoder().decode([String].self, from: data) {
            bookmarkedIDs = Set(ids)
        }
    }

    private func loadKeychainPrivateData() {
        if let storedDrafts = KeychainStore.shared.loadCodable([SocialDraft].self, forKey: draftsKeychain) {
            drafts = storedDrafts
        }
        if let storedMsgs = KeychainStore.shared.loadCodable([VoiceMessage].self, forKey: messagesKeychain) {
            messages = storedMsgs
        }
        for platform in SocialPlatform.allCases {
            let hasToken = KeychainStore.shared.loadString(forKey: "oauth.token.\(platform.rawValue)") != nil
            let storedConn = KeychainStore.shared.loadCodable(SocialAccountConnection.self, forKey: "oauth.connection.\(platform.rawValue)")
            socialConnections[platform] = storedConn ?? SocialAccountConnection(
                platform: platform,
                accountHandle: hasToken ? "\(platform.rawValue) Connected" : "Not Connected",
                isConnected: hasToken,
                connectedAt: nil
            )
        }
    }

    private func saveDraftsToKeychain() {
        KeychainStore.shared.saveCodable(drafts, forKey: draftsKeychain)
    }

    private func saveMessagesToKeychain() {
        KeychainStore.shared.saveCodable(messages, forKey: messagesKeychain)
    }
}

enum SeedData {
    static let initialArticles: [NewsArticle] = [
        NewsArticle(
            id: "seed-ug-1",
            category: .economy,
            verification: .confirmedFact,
            sourceName: "Bank of Uganda & Monitor",
            sourceURL: "https://www.bou.or.ug",
            publishedAt: Date().addingTimeInterval(-1800),
            region: "Uganda",
            headline: BilingualText(
                en: "Kampala Digital Trade & Cross-Border Infrastructure Corridor Expands 24-Hour Operations",
                lg: "Kampala Eyongera ku Maanyi mu Busuubuzi bwa Digito n'Okutambuza Ebyamaguzi Essaawa 24"
            ),
            summary: BilingualText(
                en: "Uganda's trade agencies confirmed round-the-clock customs clearance and upgraded urban power corridors serving Kampala exporters.",
                lg: "Ebitongole by'obusuubuzi mu Uganda bikakasizza nti emirimu gy'okwekenneenya ebyamaguzi ku nsalo gikola essaawa 24 okuyamba abasuubuzi."
            ),
            body: BilingualText(
                en: "Officials in Kampala announced automated digital customs gates and expanded power distribution lines across key transport corridors to reduce transit delays for regional agricultural exports.",
                lg: "Abakulembeze mu Kampala bategeezezza nti emiryango gya digito egikebera ebyamaguzi kati gikola essaawa 24 ku nguudo enkulu okukendeeza ku biseera ebyonooneka nga batwala emmere mu mawanga g'Obubuga bwa East Africa."
            ),
            comments: []
        ),
        NewsArticle(
            id: "seed-ug-2",
            category: .health,
            verification: .confirmedFact,
            sourceName: "Ministry of Health Uganda",
            sourceURL: "https://www.health.go.ug",
            publishedAt: Date().addingTimeInterval(-5400),
            region: "Uganda",
            headline: BilingualText(
                en: "Digital Diagnostic Tablets Deployed to 120 District Health Centres",
                lg: "Obutimbe bwa Digito Buweereddwa Amalwaliro 120 mu Disitulikiti Okwanguya Alipoota"
            ),
            summary: BilingualText(
                en: "Regional clinics are adopting synchronized digital patient charts to speed up maternal care and laboratory reporting.",
                lg: "Abasawo mu malwaliro ga disitulikiti batandise okukozesa enkola ya digito okutambuza alipoota z'abalwadde mu budde obutuufu."
            ),
            body: BilingualText(
                en: "Clinicians in Mulago, Jinja, and Mbarara reported faster laboratory turnaround times after rolling out encrypted medical tablets protected under strict access controls.",
                lg: "Abasawo e Mulago, Jinja ne Mbarara baagambye nti enkola empya eyanguyiza okufuna ebivudde mu kukeberebwa kw'omusaayi ng'ebikwata ku balwadde bikuumibwa mu kyama."
            ),
            comments: []
        ),
        NewsArticle(
            id: "seed-world-4",
            category: .world,
            verification: .developingClaim,
            sourceName: "Global Climate & Education Wire",
            sourceURL: "https://news.un.org",
            publishedAt: Date().addingTimeInterval(-7200),
            region: "World",
            headline: BilingualText(
                en: "Developing Report: East African Universities Review Joint AI & Language Technology Curriculum",
                lg: "Ebigambibwa: Yunivasite za East Africa Ziteesa ku Kusomesa Tekinologiya wa AI n'Ennimi z'Ekinnansi"
            ),
            summary: BilingualText(
                en: "Preliminary draft proposals aim to expand Luganda and Swahili speech datasets, pending final Senate ratification.",
                lg: "Ebiwandiiko ebisooka biraga nti abakulu ba yunivasite banoonya engeri y'okwongera Oluganda n'Oluswayiri mu tekinologiya wa kompyuta, nga bakyalinda okukakasibwa."
            ),
            body: BilingualText(
                en: "Early reports from an inter-university working session indicate plans for open research grants supporting African-language voice recognition. Final funding figures have not yet been formally ratified.",
                lg: "Amawulire agakyanoonyerezebwa okuva mu lukiiko lwa yunivasite galaga nti waliwo enteekateeka y'okuwagira okunoonyereza ku maloboozi g'Oluganda mu kompyuta, kyokka omuwendo gw'ensimbi tegunnakakasibwa."
            ),
            comments: []
        )
    ]

    static let defaultReminders: [DailyReminder] = [
        DailyReminder(id: "wake", kind: .wake, title: BilingualText(en: "Morning Wake Up", lg: "Okuzuukuka Enkya"), hour: 6, minute: 0, isEnabled: true),
        DailyReminder(id: "prayer", kind: .prayer, title: BilingualText(en: "Morning Prayer", lg: "Essaala y'Enkya"), hour: 6, minute: 30, isEnabled: true),
        DailyReminder(id: "meal", kind: .meal, title: BilingualText(en: "Lunch & Hydration", lg: "Emmere y'Omusana n'Amazzi"), hour: 13, minute: 0, isEnabled: true),
        DailyReminder(id: "rest", kind: .rest, title: BilingualText(en: "Afternoon Rest Break", lg: "Okuwummulamu Olweggulo"), hour: 16, minute: 0, isEnabled: true),
        DailyReminder(id: "sleep", kind: .sleep, title: BilingualText(en: "Sleep & Wind Down", lg: "Essaawa y'Okwebaka"), hour: 22, minute: 30, isEnabled: true)
    ]
}
