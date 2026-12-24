import AVFoundation

/// Spoken guidance prompts. Uses the voice-prompt audio mode so prompts
/// duck music and podcasts instead of talking over them at full volume,
/// and each new prompt interrupts the previous one — a maneuver now always
/// wins over a distance announcement still being read.
final class VoiceGuidance {
    private let synthesizer = AVSpeechSynthesizer()
    private var sessionConfigured = false

    func speak(_ text: String) {
        guard !text.isEmpty else { return }
        configureSessionIfNeeded()
        synthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        synthesizer.speak(utterance)
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
    }

    private func configureSessionIfNeeded() {
        guard !sessionConfigured else { return }
        sessionConfigured = true
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers])
        try? session.setActive(true)
    }
}
