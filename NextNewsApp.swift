import SwiftUI
import BackgroundTasks

@main
struct NextNewsApp: App {
    @State private var appState = AppState()

    init() {
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: "com.nextnews.ios.refresh",
            using: nil
        ) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            NotificationService.handleBackgroundRefresh(task: refreshTask)
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(appState)
                .preferredColorScheme(.dark)
                .task {
                    await appState.bootstrap()
                }
        }
    }
}
