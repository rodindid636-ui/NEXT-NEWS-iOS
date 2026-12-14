import SwiftUI

struct SocialStudioView: View {
    @Environment(AppState.self) private var state
    @State private var confirmDraft: SocialDraft?
    @State private var feedbackMessage: String?

    var body: some View {
        let isLg = state.preferences.preferredLanguage == .luganda

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    oauthConnectionPanel

                    if let feedbackMessage {
                        Text(feedbackMessage)
                            .font(.caption)
                            .foregroundStyle(Color(red: 0.96, green: 0.62, blue: 0.04))
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(red: 0.10, green: 0.12, blue: 0.15))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }

                    if state.drafts.isEmpty {
                        Text(
                            isLg
                                ? "Tewannabaawo ntegeka za social media. Ggulawo amawulire onyige Draft TikTok oba Draft Facebook."
                                : "No social drafts yet. Open a verified story and tap Draft TikTok or Draft Facebook."
                        )
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.top, 12)
                    }

                    ForEach(state.drafts) { draft in
                        let isPublished = draft.publishState == .publishedWithApproval

                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("\(draft.platform.emoji) \(draft.platform.rawValue)")
                                    .font(.caption.weight(.bold))
                                Spacer()
                                Text(draft.publishState.label(for: state.preferences.preferredLanguage))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(
                                        isPublished
                                            ? Color(red: 0.06, green: 0.73, blue: 0.51)
                                            : Color(red: 0.96, green: 0.62, blue: 0.04)
                                    )
                            }

                            Text(draft.headline.value(for: state.preferences.preferredLanguage))
                                .font(.headline)
                                .foregroundStyle(.white)

                            VStack(alignment: .leading, spacing: 4) {
                                Text(isLg ? "Ebigambo mu Lungereza (English Caption)" : "English Caption")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                TextEditor(text: Binding(
                                    get: { draft.caption.en },
                                    set: { state.updateDraftCaption(draftID: draft.id, isLuganda: false, text: $0) }
                                ))
                                .disabled(isPublished)
                                .frame(minHeight: 68)
                                .scrollContentBackground(.hidden)
                                .padding(8)
                                .background(Color(red: 0.04, green: 0.05, blue: 0.07))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                Text(isLg ? "Ebigambo mu Luganda (Luganda Caption)" : "Luganda Caption")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                TextEditor(text: Binding(
                                    get: { draft.caption.lg },
                                    set: { state.updateDraftCaption(draftID: draft.id, isLuganda: true, text: $0) }
                                ))
                                .disabled(isPublished)
                                .frame(minHeight: 68)
                                .scrollContentBackground(.hidden)
                                .padding(8)
                                .background(Color(red: 0.04, green: 0.05, blue: 0.07))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            }

                            Text(draft.hashtags.joined(separator: " "))
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            HStack(spacing: 10) {
                                Button(role: .destructive) {
                                    state.deleteDraft(draft.id)
                                } label: {
                                    Text(isLg ? "🗑️ Ggyawo" : "🗑️ Delete")
                                        .font(.caption.weight(.semibold))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 10)
                                        .background(Color(red: 0.11, green: 0.13, blue: 0.17))
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                }

                                if !isPublished {
                                    Button {
                                        confirmDraft = draft
                                    } label: {
                                        Text(
                                            isLg
                                                ? "✅ Kebera & Kakasa Okufulumya"
                                                : "✅ Review & Approve Publish"
                                        )
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                        .background(Color(red: 0.86, green: 0.15, blue: 0.15))
                                        .foregroundStyle(.white)
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                    }
                                }
                            }
                        }
                        .padding(16)
                        .background(Color(red: 0.07, green: 0.08, blue: 0.11))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                }
                .padding(16)
            }
            .background(Color(red: 0.035, green: 0.043, blue: 0.055))
            .navigationTitle(isLg ? "📱 Situdiya ya Social" : "📱 Social Studio")
            .alert(
                isLg
                    ? "Olukusa Lw'Omukozesa Lwetaagisa"
                    : "Explicit Owner Approval Required",
                isPresented: Binding(
                    get: { confirmDraft != nil },
                    set: { if !$0 { confirmDraft = nil } }
                )
            ) {
                Button(isLg ? "Sazaamu" : "Cancel", role: .cancel) {
                    confirmDraft = nil
                }
                Button(isLg ? "Kakasa ne Face ID" : "Verify Face ID & Publish") {
                    if let target = confirmDraft {
                        Task {
                            let result = await state.approveAndPublishDraft(target.id)
                            feedbackMessage = result.message
                        }
                    }
                    confirmDraft = nil
                }
            } message: {
                Text(
                    isLg
                        ? "Kakasa okufulumya amawulire gano ku \(confirmDraft?.platform.rawValue ?? "Social"). Ebiragiro by'eddoboozi tebiyinza kufulumya byokka."
                        : "Confirm public release to \(confirmDraft?.platform.rawValue ?? "Social Platform"). Voice commands never auto-publish."
                )
            }
        }
    }

    private var oauthConnectionPanel: some View {
        let isLg = state.preferences.preferredLanguage == .luganda

        return VStack(alignment: .leading, spacing: 10) {
            Text(
                isLg
                    ? "OAuth Entongole eya Platform (Ekuumibwa mu Keychain)"
                    : "Official Platform OAuth (Keychain Protected)"
            )
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                ForEach(SocialPlatform.allCases) { platform in
                    let connected = state.socialConnections[platform]?.isConnected ?? false
                    Button {
                        Task {
                            if connected {
                                state.socialService.disconnectPlatform(platform)
                                state.socialConnections[platform] = SocialAccountConnection(
                                    platform: platform,
                                    accountHandle: "Not Connected",
                                    isConnected: false,
                                    connectedAt: nil
                                )
                            } else {
                                do {
                                    let conn = try await state.socialService.connectPlatform(platform)
                                    state.socialConnections[platform] = conn
                                    feedbackMessage = "\(platform.rawValue) connected via Keychain."
                                } catch {
                                    feedbackMessage = error.localizedDescription
                                }
                            }
                        }
                    } label: {
                        let actionLabel = connected
                            ? (isLg ? "Ggyaako" : "Disconnect")
                            : (isLg ? "Yunga" : "Connect")
                        Text("\(platform.emoji) \(actionLabel) \(platform.rawValue)")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color(red: 0.11, green: 0.13, blue: 0.17))
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
        .padding(14)
        .background(Color(red: 0.07, green: 0.08, blue: 0.11))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}
