import SwiftUI
import AVKit

struct VideoCreatorView: View {
    @State private var headline = ""
    @State private var englishScript = ""
    @State private var lugandaScript = ""
    @State private var selectedLanguage = "English"
    @State private var selectedPlatform = "TikTok"
    @State private var statusMessage = ""

    private let languages = ["English", "Luganda"]
    private let platforms = ["TikTok", "Facebook"]

    var body: some View {
        NavigationStack {
            Form {
                Section("AI VIDEO CREATOR") {
                    TextField("Video headline", text: $headline)

                    Picker("Language", selection: $selectedLanguage) {
                        ForEach(languages, id: \.self) {
                            Text($0)
                        }
                    }

                    Picker("Publishing destination", selection: $selectedPlatform) {
                        ForEach(platforms, id: \.self) {
                            Text($0)
                        }
                    }
                }

                Section("ENGLISH SCRIPT") {
                    TextEditor(text: $englishScript)
                        .frame(minHeight: 130)
                }

                Section("LUGANDA SCRIPT") {
                    TextEditor(text: $lugandaScript)
                        .frame(minHeight: 130)
                }

                Section("VIDEO PROJECT") {
                    Label("Presenter selection", systemImage: "person.crop.rectangle")
                    Label("Voice and subtitles", systemImage: "captions.bubble")
                    Label("AI video rendering connection required",
                          systemImage: "video.badge.waveform")
                }

                Section {
                    Button("Save Private Video Draft") {
                        saveDraft()
                    }
                    .disabled(headline.isEmpty)

                    Text(statusMessage)
                        .foregroundStyle(.secondary)
                }

                Section {
                    Text("Videos remain private drafts. Public publishing requires separate owner approval.")
                        .font(.footnote)
                }
            }
            .navigationTitle("Rashid AI Video")
        }
    }

    private func saveDraft() {
        let draft = [
            "headline": headline,
            "englishScript": englishScript,
            "lugandaScript": lugandaScript,
            "language": selectedLanguage,
            "platform": selectedPlatform
        ]

        do {
            let data = try JSONSerialization.data(
                withJSONObject: draft,
                options: [.prettyPrinted]
            )

            let url = FileManager.default
                .urls(for: .documentDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("VideoDraft.json")

            try data.write(to: url)
            statusMessage = "Private draft saved."
        } catch {
            statusMessage = "Could not save draft."
        }
    }
}

#Preview {
    VideoCreatorView()
}
