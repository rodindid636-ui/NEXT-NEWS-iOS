import Foundation
import Speech
import AVFoundation

private final class SpeechRequestBox: @unchecked Sendable {
    let request: SFSpeechAudioBufferRecognitionRequest
    init(_ request: SFSpeechAudioBufferRecognitionRequest) {
        self.request = request
    }
}

@MainActor
@Observable
final class VoiceAssistantService {
    var isListening = false
    var liveTranscript = ""
    var microphoneAuthorized = false
    var speechAuthorized = false
    var statusMessage = "Tap Speak to issue an English or Luganda command. Never listens in the background."

    private let audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-UG")) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private let synthesizer = AVSpeechSynthesizer()

    func requestPermissions() async -> Bool {
        let micGranted = await AVAudioApplication.requestRecordPermission()
        microphoneAuthorized = micGranted

        let speechStatus = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
        speechAuthorized = (speechStatus == .authorized)

        if !micGranted || !speechAuthorized {
            statusMessage = "Microphone or Speech Recognition permission denied. Update in iPhone Settings."
            return false
        }
        statusMessage = "Voice permissions ready."
        return true
    }

    func startListening() async {
        if !microphoneAuthorized || !speechAuthorized {
            let granted = await requestPermissions()
            guard granted else { return }
        }

        guard let recognizer = speechRecognizer, recognizer.isAvailable else {
            statusMessage = "Apple Speech Recognition is currently unavailable on this device."
            return
        }

        stopListening()
        liveTranscript = ""

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            recognitionRequest = request

            let box = SpeechRequestBox(request)
            let inputNode = audioEngine.inputNode
            let format = inputNode.outputFormat(forBus: 0)
            inputNode.removeTap(onBus: 0)
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                box.request.append(buffer)
            }

            audioEngine.prepare()
            try audioEngine.start()
            isListening = true
            statusMessage = "Listening (English / Luganda)..."

            recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
                let transcript = result?.bestTranscription.formattedString
                let isFinal = result?.isFinal ?? false
                let hasError = (error != nil)
                Task { @MainActor in
                    guard let self else { return }
                    if let transcript {
                        self.liveTranscript = transcript
                    }
                    if hasError || isFinal {
                        self.stopListening()
                    }
                }
            }
        } catch {
            statusMessage = "Unable to start microphone: \(error.localizedDescription)"
            stopListening()
        }
    }

    func clearTranscript() {
        liveTranscript = ""
    }

    func stopListening(resetStatus: Bool = true) {
        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
        isListening = false
        if resetStatus {
            statusMessage = "Tap Speak to issue an English or Luganda command. Never listens in the background."
        }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func speak(_ text: String, language: AppLanguage) {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)

        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: language == .luganda ? "en-GB" : "en-US")
        utterance.rate = 0.49
        synthesizer.speak(utterance)
    }
}
