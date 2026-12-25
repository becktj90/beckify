import AVFoundation
import BeckifyMath

/// Spoken guidance prompts. Uses the voice-prompt audio mode so prompts
/// duck music and podcasts instead of talking over them at full volume,
/// and `NavVoicePriority` decides whether a new prompt cuts off the one being
/// read or waits: "turn left" now always wins, and is never cut off by the
/// distance notice for the turn after it.
final class VoiceGuidance: NSObject, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private var sessionConfigured = false
    /// The most important prompt being read or waiting.
    private var speaking: NavVoicePriority?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func speak(_ text: String, priority: NavVoicePriority) {
        guard !text.isEmpty else { return }
        configureSessionIfNeeded()
        if !synthesizer.isSpeaking { speaking = nil }
        if let current = speaking {
            if priority.interrupts(current) {
                synthesizer.stopSpeaking(at: .immediate)
                speaking = priority
            } else if priority.rawValue > current.rawValue {
                speaking = priority
            }
        } else {
            speaking = priority
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        synthesizer.speak(utterance)
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        speaking = nil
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
