import Foundation
import Security
import LocalAuthentication
import UIKit

struct OwnerAuthorizationProof: Sendable {
    let deviceVendorID: String
    let authenticatedAt: Date

    fileprivate init(deviceVendorID: String, authenticatedAt: Date) {
        self.deviceVendorID = deviceVendorID
        self.authenticatedAt = authenticatedAt
    }
}

struct OwnerAuthResult: Sendable {
    let authenticated: Bool
    let proof: OwnerAuthorizationProof?
    let errorMessage: String?
}

final class KeychainStore: Sendable {
    static let shared = KeychainStore()
    private let service = "com.nextnews.ios.securevault"
    private let enrolledDeviceKey = "owner.authorized.iphone.vendor_id"

    private init() {}

    @discardableResult
    func saveData(_ data: Data, forKey key: String) -> Bool {
        delete(forKey: key)

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            kSecValueData as String: data
        ]
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    func loadData(forKey key: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var item: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess else { return nil }
        return item as? Data
    }

    @discardableResult
    func saveCodable<T: Encodable>(_ value: T, forKey key: String) -> Bool {
        guard let data = try? JSONEncoder().encode(value) else { return false }
        return saveData(data, forKey: key)
    }

    func loadCodable<T: Decodable>(_ type: T.Type, forKey key: String) -> T? {
        guard let data = loadData(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    @discardableResult
    func saveString(_ string: String, forKey key: String) -> Bool {
        guard let data = string.data(using: .utf8) else { return false }
        return saveData(data, forKey: key)
    }

    func loadString(forKey key: String) -> String? {
        guard let data = loadData(forKey: key) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func delete(forKey key: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(query as CFDictionary)
    }

    func wipeAllSecrets() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service
        ]
        SecItemDelete(query as CFDictionary)
    }

    @MainActor
    func currentIPhoneDeviceState() -> (isIPhone: Bool, currentVendorID: String?, enrolledVendorID: String?) {
        let isPhone = UIDevice.current.userInterfaceIdiom == .phone
        let currentID = UIDevice.current.identifierForVendor?.uuidString
        let enrolledID = loadString(forKey: enrolledDeviceKey)
        return (isPhone, currentID, enrolledID)
    }

    func authenticateOwner(reason: String, cancelTitle: String = "Cancel") async -> OwnerAuthResult {
        let deviceState = await currentIPhoneDeviceState()
        guard deviceState.isIPhone, let currentVendorID = deviceState.currentVendorID, !currentVendorID.isEmpty else {
            return OwnerAuthResult(
                authenticated: false,
                proof: nil,
                errorMessage: "NEXT NEWS is restricted strictly to an authorized iPhone."
            )
        }

        if let enrolled = deviceState.enrolledVendorID, enrolled != currentVendorID {
            return OwnerAuthResult(
                authenticated: false,
                proof: nil,
                errorMessage: "This device does not match the authorized owner iPhone bound in Keychain."
            )
        }

        let context = LAContext()
        context.localizedCancelTitle = cancelTitle
        var authError: NSError?

        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &authError) else {
            return OwnerAuthResult(
                authenticated: false,
                proof: nil,
                errorMessage: authError?.localizedDescription ?? "iPhone Face ID, Touch ID, or device passcode is required."
            )
        }

        let policySucceeded: (Bool, String?) = await withCheckedContinuation { continuation in
            context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, error in
                continuation.resume(returning: (success, error?.localizedDescription))
            }
        }

        guard policySucceeded.0 else {
            return OwnerAuthResult(
                authenticated: false,
                proof: nil,
                errorMessage: policySucceeded.1 ?? "Owner authentication cancelled."
            )
        }

        if deviceState.enrolledVendorID == nil {
            _ = saveString(currentVendorID, forKey: enrolledDeviceKey)
        }

        return OwnerAuthResult(
            authenticated: true,
            proof: OwnerAuthorizationProof(deviceVendorID: currentVendorID, authenticatedAt: Date()),
            errorMessage: nil
        )
    }
}
