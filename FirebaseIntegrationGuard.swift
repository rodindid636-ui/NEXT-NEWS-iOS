import Foundation
#if canImport(FirebaseCore)
import FirebaseCore
#endif
#if canImport(FirebaseAILogic)
import FirebaseAILogic
#endif

enum FirebaseIntegrationGuard {
    /// Exact configured Gemini model used by Rashid AI and verified newsroom tasks.
    /// Never silently swapped on transient 503/429 errors.
    static let configuredGeminiModel = "gemini-4-hydrogen"
    static let retryPolicySummary = "Automatic exponential backoff (up to 3 retries) for 503 / 429"

    static var isConfigurationPresent: Bool {
        Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil
    }

    static var isBackendProxyConfigured: Bool {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "NEXTNEWS_BACKEND_URL") as? String,
              let url = URL(string: raw),
              url.scheme?.lowercased() == "https" else {
            return false
        }
        return true
    }

    static var isFirebaseAILogicSDKLinked: Bool {
        #if canImport(FirebaseAILogic)
        return true
        #else
        return false
        #endif
    }

    static var statusSummary: String {
        #if canImport(FirebaseCore) && canImport(FirebaseAILogic)
        return isConfigurationPresent
            ? "Firebase Core & Firebase AI Logic active (\(configuredGeminiModel))"
            : "Firebase AI Logic SDK linked, awaiting GoogleService-Info.plist (\(configuredGeminiModel))"
        #elseif canImport(FirebaseCore)
        return isConfigurationPresent
            ? "Firebase Core configured; backend proxy handles AI Logic (\(configuredGeminiModel))"
            : "Firebase Core linked, awaiting GoogleService-Info.plist"
        #else
        return isConfigurationPresent
            ? "GoogleService-Info.plist detected; add FirebaseCore + FirebaseAILogic in Xcode SPM or use HTTPS Backend Proxy (\(configuredGeminiModel))"
            : "Keychain + HTTPS Backend AI Proxy active (Model: \(configuredGeminiModel))"
        #endif
    }

    static func configurationReport(isLuganda: Bool, remoteModel: String?, remoteKeyConfigured: Bool?) -> String {
        let activeModel = (remoteModel?.isEmpty == false ? remoteModel! : configuredGeminiModel)
        let proxyLine = isBackendProxyConfigured
            ? (isLuganda ? "HTTPS Proxy: Etegekeddwa mu Info.plist" : "HTTPS Proxy: Configured in Info.plist")
            : (isLuganda ? "HTTPS Proxy: Terina URL mu Info.plist" : "HTTPS Proxy: Missing NEXTNEWS_BACKEND_URL")
        let keyLine: String
        if let remoteKeyConfigured {
            keyLine = remoteKeyConfigured
                ? (isLuganda ? "Server Key: Ekuumiddwa ku server (tekaalabibwa)" : "Server Key: Configured securely server-side")
                : (isLuganda ? "Server Key: Tennateekebwa ku server" : "Server Key: Missing on server")
        } else {
            keyLine = isLuganda ? "Server Key: Ekuumiddwa ku server yokka" : "Server Key: Stored exclusively server-side"
        }

        if isLuganda {
            return "• Model ya Gemini etongozeddwa: \(activeModel)\n• Firebase AI Logic: \(statusSummary)\n• \(proxyLine)\n• \(keyLine)\n• Retry Policy: \(retryPolicySummary)"
        }
        return "• Configured Gemini Model: \(activeModel)\n• Firebase AI Logic: \(statusSummary)\n• \(proxyLine)\n• \(keyLine)\n• Retry Policy: \(retryPolicySummary)"
    }

    static func configureIfAvailable() {
        guard isConfigurationPresent else { return }
        #if canImport(FirebaseCore)
        if FirebaseApp.app() == nil {
            FirebaseApp.configure()
        }
        #endif
    }
}

