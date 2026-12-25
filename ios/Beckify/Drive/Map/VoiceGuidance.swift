import AVFoundation

/// Spoken guidance prompts. Uses the voice-prompt audio mode so prompts
/// duck music and podcasts instead of talking over them at full volume,
/// and each new prompt interrupts the previous one — a maneuver now always
/// wins over a distance announcement still being read.
final class VoiceGuidance: NSObject, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private var sessionConfigured = false

    override init() {
        super.init()
        synthesizer.delegate = self
    }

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
        deactivateSession()
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        if !synthesizer.isSpeaking {
            deactivateSession()
        }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        // A replacement prompt may already be speaking; only release the
        // session once nothing is left in the queue.
        if !synthesizer.isSpeaking {
            deactivateSession()
        }
    }

    private func configureSessionIfNeeded() {
        let session = AVAudioSession.sharedInstance()
        if !sessionConfigured {
            sessionConfigured = true
            try? session.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers])
        }
        try? session.setActive(true)
    }

    private func deactivateSession() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
