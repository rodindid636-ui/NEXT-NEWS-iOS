import SwiftUI

struct AssistantView: View {
    @Environment(AppState.self) private var state
    @State private var inputText = ""

    private let quickCommands: [(label: String, prompt: String)] = [
        ("📰 Summarize Uganda News", "Summarize the top verified Uganda news stories right now."),
        ("🇺🇬 Nsomesa mu Luganda", "Nnyonnyola amawulire agasinga obukulu leero mu Luganda."),
        ("📱 Open Social Studio", "Open Social Studio so I can review unpublished drafts.")
    ]

    var body: some View {
        let isLg = state.preferences.preferredLanguage == .luganda

        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Text("🔒")
                    Text(
                        isLg
                            ? "Rashid AI · Ekifo ky'Omukozesa Eky'ekyama · Tekifulumya Kyokka"
                            : "Rashid AI · Private Owner Workspace · Never Auto-Publishes"
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color(red: 0.06, green: 0.73, blue: 0.51))
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color(red: 0.07, green: 0.08, blue: 0.11))

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(quickCommands, id: \.label) { cmd in
                            Button(cmd.label) {
                                Task { await state.sendPrivateAssistantMessage(cmd.prompt) }
                            }
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color(red: 0.11, green: 0.13, blue: 0.17))
                            .foregroundStyle(state.isProcessingAssistant ? .secondary : .white)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .disabled(state.isProcessingAssistant)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if state.messages.isEmpty {
                            Text(
                                isLg
                                    ? "Yogera oba wandiika ebiragiro eri Rashid AI mu Luganda oba Olungereza. Saba okusomesa amawulire, okunoonya, okuggulawo ebitundu, oba okutegeka drafts ez'ekyama."
                                    : "Speak or type commands to Rashid AI in English or Luganda. Ask to summarize news, search topics, open tabs, or prepare private drafts."
                            )
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(12)
                        }

                        ForEach(state.messages) { msg in
                            HStack {
                                if msg.isOwner { Spacer(minLength: 40) }
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(msg.text)
                                        .font(.subheadline)
                                        .foregroundStyle(.white)
                                    if msg.sentToExternalAI {
                                        Text(isLg ? "📡 Rashid AI · Ekyaddiddwamu okuva mu AI" : "📡 Rashid AI · External AI response")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .padding(12)
                                .background(
                                    msg.isOwner
                                        ? Color(red: 0.86, green: 0.15, blue: 0.15)
                                        : Color(red: 0.11, green: 0.13, blue: 0.17)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                if !msg.isOwner { Spacer(minLength: 40) }
                            }
                        }

                        if state.isProcessingAssistant {
                            HStack(alignment: .top, spacing: 10) {
                                ProgressView()
                                    .tint(.white)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(
                                        isLg
                                            ? "Rashid AI ategeseza eky'okuddamu..."
                                            : "Rashid AI is responding..."
                                    )
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)

                                    if let detail = state.assistantStatusDetail {
                                        Text(detail)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(red: 0.11, green: 0.13, blue: 0.17))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }
                    .padding(16)
                }

                VStack(spacing: 10) {
                    Text(state.voiceService.statusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if !state.voiceService.liveTranscript.isEmpty {
                        Text(state.voiceService.liveTranscript)
                            .font(.subheadline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(Color(red: 0.10, green: 0.12, blue: 0.15))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }

                    HStack(spacing: 10) {
                        Button {
                            Task {
                                if state.voiceService.isListening {
                                    let spoken = state.voiceService.liveTranscript
                                    state.voiceService.stopListening()
                                    state.voiceService.clearTranscript()
                                    if !spoken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                                       !state.isProcessingAssistant {
                                        await state.sendPrivateAssistantMessage(spoken)
                                    }
                                } else if !state.isProcessingAssistant {
                                    await state.voiceService.startListening()
                                }
                            }
                        } label: {
                            Text(
                                state.voiceService.isListening
                                    ? (isLg ? "⏹️ Yimiriza" : "⏹️ Stop")
                                    : (isLg ? "🎙️ Yogera" : "🎙️ Speak")
                            )
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(
                                state.voiceService.isListening
                                    ? Color(red: 0.86, green: 0.15, blue: 0.15)
                                    : Color(red: 0.15, green: 0.18, blue: 0.23)
                            )
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                        .disabled(state.isProcessingAssistant && !state.voiceService.isListening)

                        TextField(
                            isLg ? "Ekiragiro mu Luganda oba Olungereza..." : "Command in English or Luganda...",
                            text: $inputText
                        )
                        .textFieldStyle(.roundedBorder)
                        .disabled(state.isProcessingAssistant)

                        Button(isLg ? "Weereza" : "Send") {
                            let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !text.isEmpty, !state.isProcessingAssistant else { return }
                            inputText = ""
                            Task { await state.sendPrivateAssistantMessage(text) }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(
                            state.isProcessingAssistant
                                || inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        )
                    }
                }
                .padding(16)
                .background(Color(red: 0.07, green: 0.08, blue: 0.11))
            }
            .background(Color(red: 0.035, green: 0.043, blue: 0.055))
            .navigationTitle(isLg ? "🎙️ Rashid AI" : "🎙️ Rashid AI")
        }
    }
}
