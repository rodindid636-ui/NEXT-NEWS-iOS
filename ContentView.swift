
import SwiftUI

struct ContentView: View {
    @Environment(AppState.self) private var state
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var bindableState = state
        let isLg = state.preferences.preferredLanguage == .luganda

        Group {
            if state.isOwnerSessionUnlocked && state.isAuthorizedOwnerIPhone {
                VStack(spacing: 0) {
                    if state.isTransmittingExternalAI {
                        HStack(spacing: 8) {
                            Text("📡")
                            Text(
                                isLg
                                    ? "Okuweereza ebikwata ku kusaba kwo eri AI / News Service..."
                                    : "Transmitting request to external AI / news verification service..."
                            )
                            .font(.caption.weight(.medium))
                            Spacer()
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color(red: 0.11, green: 0.13, blue: 0.17))
                        .foregroundStyle(Color(red: 0.96, green: 0.62, blue: 0.04))
                    }

                    TabView(selection: $bindableState.selectedTab) {
                        NewsroomDashboardView()
                            .tabItem {
                                Text("\(RootTab.news.emoji) \(RootTab.news.title(for: state.preferences.preferredLanguage))")
                            }
                            .tag(RootTab.news)

                        BookmarksView()
                            .tabItem {
                                Text("\(RootTab.bookmarks.emoji) \(RootTab.bookmarks.title(for: state.preferences.preferredLanguage))")
                            }
                            .tag(RootTab.bookmarks)

                        AssistantView()
                            .tabItem {
                                Text("\(RootTab.assistant.emoji) \(RootTab.assistant.title(for: state.preferences.preferredLanguage))"
                                )
                            }
                            .tag(RootTab.assistant)

                        SocialStudioView()
                            .tabItem {
                                Text("\(RootTab.studio.emoji) \(RootTab.studio.title(for: state.preferences.preferredLanguage))")
                            }
                            .tag(RootTab.studio)

                        VideoCreatorView()
                            .tabItem {
                                Label(
                                    isLg ? "Video" : "Video Creator",
                                    systemImage: "video"
                                )
                            }
                            .tag(RootTab.video)

                        RemindersView()
                            .tabItem {
                                Text("\(RootTab.reminders.emoji) \(RootTab.reminders.title(for: state.preferences.preferredLanguage))")
                            }
                            .tag(RootTab.reminders)

                        PrivacySettingsView()
                            .tabItem {
                                Text("\(RootTab.privacy.emoji) \(RootTab.privacy.title(for: state.preferences.preferredLanguage))")
                            }
                            .tag(RootTab.privacy)
                    }
                    .tint(Color(red: 0.86, green: 0.15, blue: 0.15))
                }
            } else {
                OwnerDeviceLockGateView()
            }
        }
        .background(Color(red: 0.035, green: 0.043, blue: 0.055))
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background {
                state.lockOwnerSession()
            } else if newPhase == .active {
                state.consumePendingShortcutTab()
                if !state.isOwnerSessionUnlocked {
                    Task { await state.unlockOwnerSession() }
                }
            }
        }
    }
}

private struct OwnerDeviceLockGateView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let isLg = state.preferences.preferredLanguage == .luganda

        VStack(spacing: 20) {
            Spacer()

            Text("🔒")
                .font(.system(size: 56))

            Text("NEXT NEWS")
                .font(.title.weight(.bold))
                .foregroundStyle(.white)

            Text(
                isLg
                    ? "App eno ekola ku iPhone y'omukozesa eyakakasibwa yokka. Kakasa ne Face ID oba Passcode okuggulawo eby'ekyama."
                    : "Restricted to the owner’s authorized iPhone. Authenticate with Face ID, Touch ID, or device passcode to unlock private newsroom data."
            )
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 28)

            if let msg = state.deviceAuthorizationMessage {
                Text("⚠️ \(msg)")
                    .font(.caption)
                    .foregroundStyle(Color(red: 0.99, green: 0.65, blue: 0.65))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }

            Button {
                Task { await state.unlockOwnerSession() }
            } label: {
                Text(
                    state.isAuthenticatingOwner
                        ? (isLg ? "⏳ Okukebera..." : "⏳ Verifying...")
                        : (isLg ? "🔓 Ggulawo ne Face ID / Passcode" : "🔓 Unlock Authorized iPhone")
                )
                .font(.headline)
                .frame(maxWidth: 280)
                .padding(.vertical, 14)
                .background(Color(red: 0.86, green: 0.15, blue: 0.15))
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .disabled(state.isAuthenticatingOwner)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.035, green: 0.043, blue: 0.055))
    }
}
