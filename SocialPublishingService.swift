import Foundation
import AuthenticationServices
import CryptoKit
import UIKit

enum SocialAuthError: LocalizedError, Sendable {
    case missingClientConfig(SocialPlatform)
    case oauthDenied(String)
    case invalidState
    case cancelled
    case missingToken
    case exchangeFailed(String)
    case publishFailed(String)

    var errorDescription: String? {
        switch self {
        case .missingClientConfig(let platform):
            return "\(platform.rawValue) OAuth Client ID is not yet set in Info.plist. Configure your official \(platform.rawValue) developer app ID to enable live OAuth."
        case .oauthDenied(let detail):
            return "OAuth sign-in denied: \(detail)"
        case .invalidState:
            return "OAuth CSRF state validation failed."
        case .cancelled:
            return "Sign-in cancelled."
        case .missingToken:
            return "No OAuth access token stored in Keychain for this platform."
        case .exchangeFailed(let detail):
            return "Token exchange failed: \(detail)"
        case .publishFailed(let msg):
            return msg
        }
    }
}

@MainActor
final class SocialPublishingService: NSObject, ASWebAuthenticationPresentationContextProviding {
    private let callbackScheme = "nextnews"
    private let redirectURI = "nextnews://oauth-callback"

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first?.windows.first { $0.isKeyWindow } ?? ASPresentationAnchor()
    }

    func connectPlatform(_ platform: SocialPlatform) async throws -> SocialAccountConnection {
        let keyName = platform == .tiktok ? "TIKTOK_CLIENT_KEY" : "FACEBOOK_APP_ID"
        guard let clientID = Bundle.main.object(forInfoDictionaryKey: keyName) as? String,
              !clientID.isEmpty else {
            throw SocialAuthError.missingClientConfig(platform)
        }

        let state = UUID().uuidString
        let verifier = generateCodeVerifier()
        let challenge = generateCodeChallenge(from: verifier)

        guard let authURL = buildAuthorizeURL(
            platform: platform,
            clientID: clientID,
            state: state,
            codeChallenge: challenge
        ) else {
            throw SocialAuthError.missingClientConfig(platform)
        }

        let callbackURL: URL = try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: authURL, callbackURLScheme: callbackScheme) { url, error in
                if let url {
                    continuation.resume(returning: url)
                } else {
                    continuation.resume(throwing: error ?? SocialAuthError.cancelled)
                }
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            session.start()
        }

        let params = extractCallbackParameters(from: callbackURL)

        if let oauthErr = params["error_description"] ?? params["error"], !oauthErr.isEmpty {
            throw SocialAuthError.oauthDenied(oauthErr)
        }

        guard params["state"] == state else {
            throw SocialAuthError.invalidState
        }

        if let accessToken = params["access_token"], !accessToken.isEmpty {
            KeychainStore.shared.saveString(accessToken, forKey: "oauth.token.\(platform.rawValue)")
        } else if let code = params["code"], !code.isEmpty {
            let exchanged = try await exchangeCodeWithBackend(
                platform: platform,
                code: code,
                verifier: verifier
            )
            KeychainStore.shared.saveString(exchanged.accessToken, forKey: "oauth.token.\(platform.rawValue)")
            if let refresh = exchanged.refreshToken, !refresh.isEmpty {
                KeychainStore.shared.saveString(refresh, forKey: "oauth.refresh.\(platform.rawValue)")
            }
        } else {
            throw SocialAuthError.missingToken
        }

        let connection = SocialAccountConnection(
            platform: platform,
            accountHandle: "\(platform.rawValue) Authorized Account",
            isConnected: true,
            connectedAt: Date()
        )
        KeychainStore.shared.saveCodable(connection, forKey: "oauth.connection.\(platform.rawValue)")
        return connection
    }

    func disconnectPlatform(_ platform: SocialPlatform) {
        KeychainStore.shared.delete(forKey: "oauth.token.\(platform.rawValue)")
        KeychainStore.shared.delete(forKey: "oauth.refresh.\(platform.rawValue)")
        KeychainStore.shared.delete(forKey: "oauth.connection.\(platform.rawValue)")
    }

    func publishApprovedDraft(
        _ draft: SocialDraft,
        language: AppLanguage,
        ownerProof: OwnerAuthorizationProof
    ) async throws -> String {
        guard !ownerProof.deviceVendorID.isEmpty,
              Date().timeIntervalSince(ownerProof.authenticatedAt) <= 120 else {
            throw SocialAuthError.publishFailed("Fresh Face ID or device passcode authorization is required.")
        }
        guard draft.publishState == .awaitingOwnerApproval else {
            throw SocialAuthError.publishFailed("Only explicitly reviewed unpublished drafts can be published.")
        }
        guard let token = KeychainStore.shared.loadString(forKey: "oauth.token.\(draft.platform.rawValue)"),
              !token.isEmpty else {
            throw SocialAuthError.missingToken
        }

        let caption = draft.caption.value(for: language) + " " + draft.hashtags.joined(separator: " ")

        switch draft.platform {
        case .facebook:
            guard let url = URL(string: "https://graph.facebook.com/v20.0/me/feed") else {
                throw SocialAuthError.publishFailed("Invalid Graph API endpoint")
            }
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(["message": caption])

            let (_, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                throw SocialAuthError.publishFailed("Facebook Graph API rejected the request. Verify pages_manage_posts OAuth token.")
            }
            return "fb-\(Int(Date().timeIntervalSince1970))"

        case .tiktok:
            guard let url = URL(string: "https://open.tiktokapis.com/v2/post/publish/content/init/") else {
                throw SocialAuthError.publishFailed("Invalid TikTok API endpoint")
            }
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json; charset=UTF-8", forHTTPHeaderField: "Content-Type")
            let body: [String: String] = ["post_mode": "DIRECT_POST", "title": caption]
            request.httpBody = try JSONEncoder().encode(body)

            let (_, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                throw SocialAuthError.publishFailed("TikTok Content Posting API rejected the request. Verify video.publish OAuth scope.")
            }
            return "tt-\(Int(Date().timeIntervalSince1970))"
        }
    }

    private func buildAuthorizeURL(
        platform: SocialPlatform,
        clientID: String,
        state: String,
        codeChallenge: String
    ) -> URL? {
        var components = URLComponents()
        components.scheme = "https"

        switch platform {
        case .tiktok:
            components.host = "www.tiktok.com"
            components.path = "/v2/auth/authorize/"
            components.queryItems = [
                URLQueryItem(name: "client_key", value: clientID),
                URLQueryItem(name: "scope", value: "user.info.basic,video.publish"),
                URLQueryItem(name: "response_type", value: "code"),
                URLQueryItem(name: "redirect_uri", value: redirectURI),
                URLQueryItem(name: "state", value: state),
                URLQueryItem(name: "code_challenge", value: codeChallenge),
                URLQueryItem(name: "code_challenge_method", value: "S256")
            ]
        case .facebook:
            components.host = "www.facebook.com"
            components.path = "/v20.0/dialog/oauth"
            components.queryItems = [
                URLQueryItem(name: "client_id", value: clientID),
                URLQueryItem(name: "redirect_uri", value: redirectURI),
                URLQueryItem(name: "response_type", value: "code"),
                URLQueryItem(name: "scope", value: "pages_manage_posts,pages_read_engagement"),
                URLQueryItem(name: "state", value: state),
                URLQueryItem(name: "code_challenge", value: codeChallenge),
                URLQueryItem(name: "code_challenge_method", value: "S256")
            ]
        }
        return components.url
    }

    func extractCallbackParameters(from url: URL) -> [String: String] {
        var result: [String: String] = [:]
        if let components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            for item in components.queryItems ?? [] {
                if let val = item.value {
                    result[item.name] = val
                }
            }
            if let fragment = components.fragment, !fragment.isEmpty {
                var fragComp = URLComponents()
                fragComp.query = fragment
                for item in fragComp.queryItems ?? [] {
                    if let val = item.value {
                        result[item.name] = val
                    }
                }
            }
        }
        return result
    }

    private func exchangeCodeWithBackend(
        platform: SocialPlatform,
        code: String,
        verifier: String
    ) async throws -> (accessToken: String, refreshToken: String?) {
        guard let backendString = Bundle.main.object(forInfoDictionaryKey: "NEXTNEWS_BACKEND_URL") as? String,
              let backendURL = URL(string: backendString),
              backendURL.scheme?.lowercased() == "https" else {
            throw SocialAuthError.exchangeFailed("NEXTNEWS_BACKEND_URL missing or not HTTPS.")
        }

        let endpoint = backendURL.appendingPathComponent("api/oauth/exchange")
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode([
            "platform": platform.rawValue,
            "code": code,
            "codeVerifier": verifier,
            "redirectURI": redirectURI
        ])

        let (data, response) = try await URLSession.shared.data(for: request)
        struct TokenResponse: Codable {
            let accessToken: String?
            let refreshToken: String?
            let error: String?
        }

        let decoded = try? JSONDecoder().decode(TokenResponse.self, from: data)
        guard let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode),
              let token = decoded?.accessToken,
              !token.isEmpty else {
            throw SocialAuthError.exchangeFailed(decoded?.error ?? "Backend returned an error during token exchange.")
        }
        return (token, decoded?.refreshToken)
    }

    private func generateCodeVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private func generateCodeChallenge(from verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return Data(digest).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
