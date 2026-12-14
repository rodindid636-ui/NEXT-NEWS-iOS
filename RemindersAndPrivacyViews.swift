import SwiftUI
import UserNotifications

struct RemindersView: View {
    @Environment(AppState.self) private var state
    @State private var customTitle = ""
    @State private var customDate = Date()
    @State private var notificationStatusText = "Checking..."

    var body: some View {
        @Bindable var bindableState = state
        let isLg = state.preferences.preferredLanguage == .luganda

        NavigationStack {
            List {
                Section(isLg ? "Enteekateeka y'Obulamu obwa Buli Lunaku" : "Daily Wellness Schedule") {
                    ForEach($bindableState.reminders) { $reminder in
                        HStack {
                            Text(reminder.kind.emoji)
                            VStack(alignment: .leading) {
                                Text(reminder.title.value(for: state.preferences.preferredLanguage))
                                    .font(.subheadline.weight(.semibold))
                                Text(String(format: "%02d:%02d", reminder.hour, reminder.minute))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Toggle("", isOn: $reminder.isEnabled)
                                .labelsHidden()
                                .onChange(of: reminder.isEnabled) { _, _ in
                                    state.saveReminders()
                                }
                        }
                    }
                    .onDelete { offsets in
                        state.deleteReminders(at: offsets)
                    }
                }

                Section(isLg ? "Yongerawo Ekijjukizo Ekipya" : "Add Custom Reminder") {
                    TextField(isLg ? "Omutwe (EN / Luganda)" : "Title (EN / Luganda)", text: $customTitle)
                    DatePicker(isLg ? "Essaawa" : "Time", selection: $customDate, displayedComponents: .hourAndMinute)
                    Button(isLg ? "➕ Tereka Ekijjukizo" : "➕ Save Reminder") {
                        let clean = customTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !clean.isEmpty else { return }
                        let comps = Calendar.current.dateComponents([.hour, .minute], from: customDate)
                        state.reminders.append(
                            DailyReminder(
                                id: UUID().uuidString,
                                kind: .custom,
                                title: BilingualText(en: clean, lg: clean),
                                hour: comps.hour ?? 9,
                                minute: comps.minute ?? 0,
                                isEnabled: true
                            )
                        )
                        customTitle = ""
                        state.saveReminders()
                    }
                }

                Section(isLg ? "Olukusa lw'Ebijjukizo" : "Notification Permission") {
                    Text("\(isLg ? "Embeera" : "Status"): \(notificationStatusText)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button(isLg ? "🔔 Kakasa Ebijjukizo bya iPhone" : "🔔 Authorize iPhone Notifications") {
                        Task {
                            _ = await NotificationService.requestPermission()
                            await refreshNotificationStatus()
                            state.saveReminders()
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color(red: 0.035, green: 0.043, blue: 0.055))
            .navigationTitle(isLg ? "⏰ Ebijjukizo" : "⏰ Wellness")
            .task {
                await refreshNotificationStatus()
            }
        }
    }

    private func refreshNotificationStatus() async {
        let status = await NotificationService.currentAuthorizationStatus()
        switch status {
        case .authorized: notificationStatusText = "Authorized"
        case .denied: notificationStatusText = "Denied (Enable in iPhone Settings)"
        case .provisional: notificationStatusText = "Provisional"
        case .ephemeral: notificationStatusText = "Ephemeral"
        case .notDetermined: notificationStatusText = "Not Requested Yet"
        @unknown default: notificationStatusText = "Unknown"
        }
    }
}

struct PrivacySettingsView: View {
    @Environment(AppState.self) private var state
    @State private var confirmationNotice: String?

    var body: some View {
        @Bindable var bindableState = state
        let isLg = state.preferences.preferredLanguage == .luganda

        NavigationStack {
            Form {
                if let confirmationNotice {
                    Section {
                        Text("✅ \(confirmationNotice)")
                            .font(.caption)
                            .foregroundStyle(Color(red: 0.06, green: 0.73, blue: 0.51))
                    }
                }

                Section(isLg ? "Obuweereza bwa AI n'Amawulire" : "External AI & News Service") {
                    Toggle(
                        isLg ? "Kkiriza AI ey'Ebweru n'Amawulire Amapya" : "Allow External AI & Live News Requests",
                        isOn: $bindableState.preferences.externalAIEnabled
                    )
                    Toggle(
                        isLg ? "Okuddamu mu Eddoboozi" : "Spoken Voice Responses",
                        isOn: $bindableState.preferences.spokenRepliesEnabled
                    )
                    Toggle(
                        isLg ? "Ebijjukizo by'Amawulire Amakulu" : "Breaking News Alerts",
                        isOn: $bindableState.preferences.breakingAlertsEnabled
                    )
                }
                .onChange(of: state.preferences.externalAIEnabled) { _, _ in state.savePreferences() }
                .onChange(of: state.preferences.spokenRepliesEnabled) { _, _ in state.savePreferences() }
                .onChange(of: state.preferences.breakingAlertsEnabled) { _, _ in state.savePreferences() }

                Section(isLg ? "Ebiragiro by'Omukozesa Ebiterekeddwa" : "Saved Owner Instructions") {
                    TextEditor(text: $bindableState.preferences.ownerInstructions)
                        .frame(minHeight: 88)
                    Button(isLg ? "💾 Tereka Ebiragiro" : "💾 Save Instructions") {
                        state.savePreferences()
                        confirmationNotice = isLg ? "Ebiragiro byo biterekeddwa." : "Owner instructions saved."
                    }
                }

                Section(isLg ? "Obukuumi bwa Apple, Keychain ne Firebase" : "Apple Privacy, Keychain & Firebase AI Logic") {
                    Text(
                        isLg
                            ? "• App eno ekola ku iPhone y'omukozesa eyakakasibwa mu Keychain yokka (ThisDeviceOnly).\n• Akazindaalo kakola ng'onyize ekisumuluzo kyokka."
                            : "• Bound strictly to the owner’s enrolled iPhone in Keychain (ThisDeviceOnly).\n• Microphone is push-to-talk only (never listens in background)."
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)

                    Text(
                        FirebaseIntegrationGuard.configurationReport(
                            isLuganda: isLg,
                            remoteModel: state.aiConfigStatus?.model,
                            remoteKeyConfigured: state.aiConfigStatus?.apiKeyConfigured
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)

                    Button(isLg ? "🔍 Kebera Model ya Gemini & Firebase" : "🔍 Verify Gemini Model & Firebase Config") {
                        Task {
                            await state.refreshAIConfigStatus()
                            let model = state.aiConfigStatus?.model ?? FirebaseIntegrationGuard.configuredGeminiModel
                            confirmationNotice = isLg
                                ? "Model ekakasiddwa: \(model)"
                                : "Verified configured model: \(model)"
                        }
                    }

                    Button(isLg ? "🔒 Sibira App Kati (Face ID / Passcode)" : "🔒 Lock Owner Session Now") {
                        state.lockOwnerSession()
                    }

                    Button(isLg ? "🎙️ Saba Olukusa lw'Akazindaalo n'Okutegeera Eddoboozi" : "🎙️ Request Microphone & Speech Access") {
                        Task {
                            let ok = await state.voiceService.requestPermissions()
                            confirmationNotice = ok
                                ? (isLg ? "Akazindaalo n'Okutegeera Eddoboozi bikakasiddwa." : "Microphone & Speech Recognition granted.")
                                : (isLg ? "Olukusa lugaaniddwa." : "Permission denied.")
                        }
                    }
                }

                Section(isLg ? "Okufuga Data Yo" : "Data Controls") {
                    Button(isLg ? "🧹 Ggyawo Emboozi z'Ekyama n'Entegeka Ezitannafulumizibwa" : "🧹 Clear Private Voice Chat & Unpublished Drafts") {
                        state.clearPrivateWorkspace()
                        confirmationNotice = isLg ? "Ebikwata ku kifo eky'ekyama bisanguddwa." : "Private workspace cleared."
                    }
                    Button(isLg ? "🗑️ Ddamu Oteekewo Ebyaterekebwa ne Keychain" : "🗑️ Reset Saved Preferences & Keychain", role: .destructive) {
                        state.resetAllPreferences()
                        confirmationNotice = isLg ? "Byonna biddiziddwa ku ntandikwa." : "Preferences and Keychain secrets reset."
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color(red: 0.035, green: 0.043, blue: 0.055))
            .navigationTitle(isLg ? "🛡️ Obukuumi" : "🛡️ Privacy")
            .task {
                await state.refreshAIConfigStatus()
            }
        }
    }
}
