import AppIntents
import Foundation

struct OpenNewsroomIntent: AppIntent {
    static let title: LocalizedStringResource = "Open NEXT NEWS Newsroom"
    static let description = IntentDescription("Opens the live bilingual Uganda and World news feed in NEXT NEWS.")
    static let openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        UserDefaults.standard.set("news", forKey: "nextnews.pendingTab")
        return .result(dialog: "Opening NEXT NEWS.")
    }
}

struct OpenPrivateVoiceAssistantIntent: AppIntent {
    static let title: LocalizedStringResource = "Open NEXT NEWS Voice Assistant"
    static let description = IntentDescription("Opens your private English and Luganda voice assistant inside NEXT NEWS.")
    static let openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        UserDefaults.standard.set("assistant", forKey: "nextnews.pendingTab")
        return .result(dialog: "Opening your private NEXT NEWS assistant.")
    }
}

struct NextNewsShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenNewsroomIntent(),
            phrases: [
                "Open \(.applicationName) news",
                "Check Uganda news in \(.applicationName)"
            ],
            shortTitle: "Newsroom",
            systemImageName: "newspaper"
        )
        AppShortcut(
            intent: OpenPrivateVoiceAssistantIntent(),
            phrases: [
                "Talk to \(.applicationName)",
                "Open \(.applicationName) voice assistant"
            ],
            shortTitle: "Voice Assistant",
            systemImageName: "mic"
        )
    }
}
