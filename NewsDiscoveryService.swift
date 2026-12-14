import Foundation

struct AssistantReplyPayload: Codable, Sendable {
    let replyEn: String
    let replyLg: String
    let targetTab: String?
    let searchQuery: String?
    let draftPlatform: String?
    let requiresExplicitApproval: Bool
    let model: String?
}

struct AIConfigStatusPayload: Codable, Sendable {
    struct RetryPolicy: Codable, Sendable {
        let maxRetries: Int
        let baseDelayMs: Int
        let maxDelayMs: Int
        let retryableStatusCodes: [Int]
    }

    let provider: String
    let model: String
    let apiKeyConfigured: Bool
    let retryPolicy: RetryPolicy
}

struct CommentModerationPayload: Codable, Sendable {
    let detectedLanguage: String
    let en: String
    let lg: String
    let isFlagged: Bool
    let moderationReason: String?
}

struct SocialDraftPayload: Codable, Sendable {
    let headlineEn: String
    let headlineLg: String
    let captionEn: String
    let captionLg: String
    let hashtags: [String]
}

enum NewsServiceError: LocalizedError, Sendable {
    case invalidEndpoint
    case externalAIDisabled
    case temporarilyUnavailable(statusCode: Int, messageEn: String, messageLg: String)
    case serverError(String)

    func localizedMessage(for language: AppLanguage) -> String {
        switch self {
        case .invalidEndpoint:
            return language == .luganda
                ? "Endagiriro ya server ya NEXT NEWS tennateekebwa mu Info.plist."
                : "News backend URL is not configured in Info.plist."
        case .externalAIDisabled:
            return language == .luganda
                ? "Okukozesa AI ey'ebweru kwayimirizibwa mu Privacy Settings."
                : "External AI & news sync is paused in Privacy Settings."
        case .temporarilyUnavailable(_, let messageEn, let messageLg):
            switch language {
            case .english:
                return messageEn
            case .luganda:
                return messageLg
            case .bilingual:
                return "\(messageEn)\n\n\(messageLg)"
            }
        case .serverError(let detail):
            return detail
        }
    }

    var errorDescription: String? {
        localizedMessage(for: .english)
    }
}

final class NewsDiscoveryService: Sendable {
    private let baseURL: URL?

    init() {
        let configured = Bundle.main.object(forInfoDictionaryKey: "NEXTNEWS_BACKEND_URL") as? String
        if let configured,
           let url = URL(string: configured),
           url.scheme?.lowercased() == "https" {
            self.baseURL = url
        } else {
            self.baseURL = nil
        }
    }

    func fetchAIConfiguration() async -> AIConfigStatusPayload? {
        guard let baseURL else { return nil }
        let endpoint = baseURL.appendingPathComponent("api/ai/config")
        var request = URLRequest(url: endpoint)
        request.httpMethod = "GET"
        request.timeoutInterval = 12
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else {
            return nil
        }
        return try? JSONDecoder().decode(AIConfigStatusPayload.self, from: data)
    }

    func fetchLiveVerifiedNews(category: NewsCategory, query: String) async throws -> [NewsArticle] {
        if let baseURL {
            do {
                let endpoint = baseURL.appendingPathComponent("api/news/discover")
                var request = URLRequest(url: endpoint)
                request.httpMethod = "POST"
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.timeoutInterval = 25

                let body: [String: String] = [
                    "category": category.rawValue,
                    "query": query
                ]
                request.httpBody = try JSONEncoder().encode(body)

                let (data, _) = try await performRequestWithRetry(request, maxRetries: 2, baseDelayMs: 600)
                struct BackendArticle: Codable {
                    let id: String
                    let category: String
                    let verification: String
                    let sourceName: String
                    let sourceURL: String
                    let publishedAt: String
                    let region: String
                    let headline: BilingualText
                    let summary: BilingualText
                    let body: BilingualText
                }

                struct Wrapper: Codable {
                    let articles: [BackendArticle]
                }

                let decoded = try JSONDecoder().decode(Wrapper.self, from: data)
                let iso = ISO8601DateFormatter()

                let mapped = decoded.articles.compactMap { item -> NewsArticle? in
                    guard let verifiedURL = URL(string: item.sourceURL),
                          verifiedURL.scheme?.lowercased() == "https" || verifiedURL.scheme?.lowercased() == "http" else {
                        return nil
                    }
                    return NewsArticle(
                        id: item.id,
                        category: NewsCategory(rawValue: item.category) ?? .world,
                        verification: item.verification == "developing" ? .developingClaim : .confirmedFact,
                        sourceName: item.sourceName,
                        sourceURL: verifiedURL.absoluteString,
                        publishedAt: iso.date(from: item.publishedAt) ?? Date(),
                        region: item.region,
                        headline: item.headline,
                        summary: item.summary,
                        body: item.body,
                        comments: []
                    )
                }
                if !mapped.isEmpty {
                    return mapped
                }
            } catch {
                // Fall through cleanly to direct HTTPS RSS verification
            }
        }

        return try await fetchDirectRSSFallback(category: category, query: query)
    }

    func fetchDirectRSSFallback(category: NewsCategory, query: String = "") async throws -> [NewsArticle] {
        let feedSpecs: [(url: String, source: String, region: String, cat: NewsCategory)] = [
            ("https://feeds.bbci.co.uk/news/world/africa/rss.xml", "BBC Africa", "Uganda & Africa", .world),
            ("https://news.un.org/feed/subscribe/en/news/region/africa/feed/rss.xml", "UN News Africa", "World", .government),
            ("https://feeds.bbci.co.uk/news/health/rss.xml", "BBC Health", "World", .health),
            ("https://feeds.bbci.co.uk/news/business/rss.xml", "BBC Business", "World", .economy)
        ]

        var collected: [NewsArticle] = []
        for spec in feedSpecs {
            guard let url = URL(string: spec.url), url.scheme == "https" else { continue }
            guard let (data, response) = try? await URLSession.shared.data(from: url),
                  let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode) else { continue }

            let items = RSSXMLParser.parse(
                data: data,
                sourceName: spec.source,
                sourceDomain: url.host ?? spec.source,
                region: spec.region,
                category: spec.cat
            )
            collected.append(contentsOf: items.prefix(5))
        }

        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return collected.filter { article in
            let catOK = (category == .all || article.category == category)
            let queryOK = trimmed.isEmpty
                || article.headline.en.lowercased().contains(trimmed)
                || article.summary.en.lowercased().contains(trimmed)
                || article.sourceName.lowercased().contains(trimmed)
            return catOK && queryOK
        }
    }

    func askPrivateAssistant(
        message: String,
        preferredLanguage: AppLanguage,
        ownerInstructions: String,
        articlesContext: [NewsArticle],
        conversationHistory: [VoiceMessage] = [],
        onRetryStatus: (@Sendable (Int, Int) -> Void)? = nil
    ) async throws -> AssistantReplyPayload {
        guard let baseURL else { throw NewsServiceError.invalidEndpoint }
        let endpoint = baseURL.appendingPathComponent("api/assistant")

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 30

        struct ContextItem: Codable {
            let id: String
            let verification: String
            let sourceName: String
            let headline: BilingualText
        }

        struct HistoryTurn: Codable {
            let isOwner: Bool
            let text: String
        }

        struct RequestPayload: Codable {
            let message: String
            let preferredLanguage: String
            let ownerInstructions: String
            let articlesContext: [ContextItem]
            let conversationHistory: [HistoryTurn]
        }

        let payload = RequestPayload(
            message: message,
            preferredLanguage: preferredLanguage.rawValue,
            ownerInstructions: ownerInstructions,
            articlesContext: articlesContext.prefix(6).map {
                ContextItem(
                    id: $0.id,
                    verification: $0.verification.rawValue,
                    sourceName: $0.sourceName,
                    headline: $0.headline
                )
            },
            conversationHistory: conversationHistory.suffix(8).map {
                HistoryTurn(isOwner: $0.isOwner, text: String($0.text.prefix(400)))
            }
        )
        request.httpBody = try JSONEncoder().encode(payload)

        let (data, _) = try await performRequestWithRetry(
            request,
            maxRetries: 3,
            baseDelayMs: 600,
            onRetry: onRetryStatus
        )
        return try JSONDecoder().decode(AssistantReplyPayload.self, from: data)
    }

    func generateSocialDraft(article: NewsArticle, platform: SocialPlatform) async throws -> SocialDraft {
        guard let baseURL else { throw NewsServiceError.invalidEndpoint }
        let endpoint = baseURL.appendingPathComponent("api/social/generate")

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 30

        let body: [String: String] = [
            "platform": platform.rawValue,
            "headlineEn": article.headline.en,
            "headlineLg": article.headline.lg,
            "summaryEn": article.summary.en,
            "summaryLg": article.summary.lg,
            "sourceName": article.sourceName
        ]
        request.httpBody = try JSONEncoder().encode(body)

        let (data, _) = try await performRequestWithRetry(request, maxRetries: 3, baseDelayMs: 600)
        let draft = try JSONDecoder().decode(SocialDraftPayload.self, from: data)
        return SocialDraft(
            id: UUID().uuidString,
            articleID: article.id,
            platform: platform,
            headline: BilingualText(en: draft.headlineEn, lg: draft.headlineLg),
            caption: BilingualText(en: draft.captionEn, lg: draft.captionLg),
            hashtags: draft.hashtags,
            publishState: .awaitingOwnerApproval,
            createdAt: Date(),
            approvedAt: nil,
            remotePostID: nil
        )
    }

    func moderateAndTranslateComment(_ text: String) async throws -> CommentModerationPayload {
        guard let baseURL else { throw NewsServiceError.invalidEndpoint }
        let endpoint = baseURL.appendingPathComponent("api/comments/moderate-translate")

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 15
        request.httpBody = try JSONEncoder().encode(["text": text])

        let (data, _) = try await performRequestWithRetry(request, maxRetries: 2, baseDelayMs: 500)
        return try JSONDecoder().decode(CommentModerationPayload.self, from: data)
    }

    private func performRequestWithRetry(
        _ request: URLRequest,
        maxRetries: Int = 3,
        baseDelayMs: Int = 600,
        onRetry: (@Sendable (Int, Int) -> Void)? = nil
    ) async throws -> (Data, HTTPURLResponse) {
        struct BackendErrorPayload: Codable {
            let error: String?
            let errorLg: String?
            let errorCode: String?
            let retryable: Bool?
        }

        let retryableStatusCodes: Set<Int> = [429, 502, 503, 504]
        let retryableURLErrorCodes: Set<URLError.Code> = [
            .timedOut,
            .networkConnectionLost,
            .cannotConnectToHost,
            .notConnectedToInternet
        ]

        var lastError: Error = NewsServiceError.temporarilyUnavailable(
            statusCode: 503,
            messageEn: "Rashid AI is temporarily unavailable. Please try again in a moment.",
            messageLg: "Rashid AI talabika kati. Gezaako nate mu kaseera katono."
        )

        for attempt in 0...maxRetries {
            try Task.checkCancellation()

            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                guard let http = response as? HTTPURLResponse else {
                    throw NewsServiceError.serverError("Invalid server response.")
                }

                if (200...299).contains(http.statusCode) {
                    return (data, http)
                }

                let decodedErr = try? JSONDecoder().decode(BackendErrorPayload.self, from: data)
                let fallbackEn = http.statusCode == 429
                    ? "Rashid AI is receiving too many requests right now (429). Your conversation history is saved—please wait a moment and try again."
                    : "Rashid AI is temporarily unavailable right now because the AI service is busy (\(http.statusCode)). Your conversation history is saved—please try again in a moment."
                let fallbackLg = http.statusCode == 429
                    ? "Rashid AI afunye okusaba kungi kati (429). Emboozi yo eterekeddwa bulungi—lindaako akaseera katono ogezeeko nate."
                    : "Rashid AI talabika kati kubanga obuweereza bwa AI bulimu emirimu mingi (\(http.statusCode)). Emboozi yo eterekeddwa bulungi—gezaako nate mu kaseera katono."

                if retryableStatusCodes.contains(http.statusCode) {
                    lastError = NewsServiceError.temporarilyUnavailable(
                        statusCode: http.statusCode,
                        messageEn: decodedErr?.error ?? fallbackEn,
                        messageLg: decodedErr?.errorLg ?? fallbackLg
                    )

                    if attempt < maxRetries {
                        var retryDelayMs = min(6000, baseDelayMs * (1 << attempt) + Int.random(in: 0...250))
                        if let retryAfterHeader = http.value(forHTTPHeaderField: "Retry-After"),
                           let retrySeconds = Double(retryAfterHeader),
                           retrySeconds > 0 {
                            retryDelayMs = max(retryDelayMs, min(8000, Int(retrySeconds * 1000)))
                        }
                        onRetry?(attempt + 1, retryDelayMs)
                        try await Task.sleep(for: .milliseconds(retryDelayMs))
                        continue
                    }
                    throw lastError
                }

                throw NewsServiceError.serverError(
                    decodedErr?.error ?? "The service returned HTTP \(http.statusCode). Please try again."
                )
            } catch let urlErr as URLError where retryableURLErrorCodes.contains(urlErr.code) {
                lastError = NewsServiceError.temporarilyUnavailable(
                    statusCode: 503,
                    messageEn: "Temporary network interruption reaching Rashid AI. Your conversation history is saved—please try again.",
                    messageLg: "Wabaddewo okutataaganyizibwa kw'omutimbagano nga tufuna Rashid AI. Emboozi yo eterekeddwa—gezaako nate."
                )
                if attempt < maxRetries {
                    let retryDelayMs = min(6000, baseDelayMs * (1 << attempt) + Int.random(in: 0...250))
                    onRetry?(attempt + 1, retryDelayMs)
                    try await Task.sleep(for: .milliseconds(retryDelayMs))
                    continue
                }
                throw lastError
            }
        }

        throw lastError
    }
}

private final class RSSXMLParser: NSObject, XMLParserDelegate {
    private var articles: [NewsArticle] = []
    private var currentElement = ""
    private var currentTitle = ""
    private var currentLink = ""
    private var currentDescription = ""
    private var currentPubDate = ""
    private var insideEntry = false

    private let sourceName: String
    private let sourceDomain: String
    private let region: String
    private let category: NewsCategory

    private let rfc2822Formatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"
        return df
    }()

    private init(sourceName: String, sourceDomain: String, region: String, category: NewsCategory) {
        self.sourceName = sourceName
        self.sourceDomain = sourceDomain
        self.region = region
        self.category = category
    }

    static func parse(
        data: Data,
        sourceName: String,
        sourceDomain: String,
        region: String,
        category: NewsCategory
    ) -> [NewsArticle] {
        let delegate = RSSXMLParser(
            sourceName: sourceName,
            sourceDomain: sourceDomain,
            region: region,
            category: category
        )
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.articles
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        currentElement = elementName
        if elementName == "item" || elementName == "entry" {
            insideEntry = true
            currentTitle = ""
            currentLink = ""
            currentDescription = ""
            currentPubDate = ""
        } else if insideEntry, elementName == "link", let href = attributeDict["href"], !href.isEmpty {
            currentLink = href
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard insideEntry else { return }
        switch currentElement {
        case "title": currentTitle += string
        case "link": currentLink += string
        case "description", "summary", "content": currentDescription += string
        case "pubDate", "published", "updated": currentPubDate += string
        default: break
        }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        if elementName == "item" || elementName == "entry" {
            insideEntry = false
            let title = cleanHTML(currentTitle)
            let summary = cleanHTML(currentDescription)
            let linkCandidate = currentLink.trimmingCharacters(in: .whitespacesAndNewlines)

            guard !title.isEmpty,
                  let validURL = URL(string: linkCandidate),
                  let scheme = validURL.scheme?.lowercased(),
                  scheme == "https" || scheme == "http" else {
                return
            }

            let parsedDate = rfc2822Formatter.date(from: currentPubDate.trimmingCharacters(in: .whitespacesAndNewlines))
                ?? ISO8601DateFormatter().date(from: currentPubDate.trimmingCharacters(in: .whitespacesAndNewlines))
                ?? Date()

            let combinedLower = "\(title) \(summary)".lowercased()
            let speculativeSignals = ["unconfirmed", "rumour", "rumor", "alleged", "developing", "claims", "reportedly", "sources say"]
            let isDeveloping = speculativeSignals.contains { combinedLower.contains($0) }

            let attributedSource = "\(sourceName) (\(sourceDomain))"
            articles.append(
                NewsArticle(
                    id: validURL.absoluteString,
                    category: category,
                    verification: isDeveloping ? .developingClaim : .confirmedFact,
                    sourceName: attributedSource,
                    sourceURL: validURL.absoluteString,
                    publishedAt: parsedDate,
                    region: region,
                    headline: BilingualText(en: title, lg: title),
                    summary: BilingualText(en: summary, lg: summary),
                    body: BilingualText(en: summary, lg: summary),
                    comments: []
                )
            )
        }
    }

    private func cleanHTML(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
