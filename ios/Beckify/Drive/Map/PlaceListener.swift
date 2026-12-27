import AVFoundation
import BeckifyMath
import Speech

/// Listens for one place name or address, then stops by itself. The words are
/// written out on the phone when it can, otherwise by Apple. The sound is not
/// kept.
@MainActor
final class PlaceListener {
    enum Access { case allowed, notAsked, denied }

    enum Failure: Error { case unavailable }

    /// The app must say why it uses the microphone before it may ask, and the
    /// CarPlay voice screen is open to driving-task apps from iOS 26.4.
    static let isSupported: Bool = {
        guard #available(iOS 26.4, *) else { return false }
        return ["NSMicrophoneUsageDescription", "NSSpeechRecognitionUsageDescription"]
            .allSatisfy { Bundle.main.object(forInfoDictionaryKey: $0) != nil }
    }()

    static var access: Access {
        let microphone = AVAudioApplication.shared.recordPermission
        let speech = SFSpeechRecognizer.authorizationStatus()
        if microphone == .denied || speech == .denied || speech == .restricted { return .denied }
        return microphone == .granted && speech == .authorized ? .allowed : .notAsked
    }

    /// Both questions appear on the iPhone, never on the car's screen.
    static func requestAccess() async -> Access {
        guard await AVAudioApplication.requestRecordPermission() else { return access }
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            SFSpeechRecognizer.requestAuthorization { _ in done.resume() }
        }
        return access
    }

    private let audio = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var heard = ""
    private var heardAt: Date?
    private var ended = false
    private var turn = 0

    /// What was said, or "" for silence.
    func listen() async throws -> String {
        guard let recognizer = SFSpeechRecognizer(), recognizer.isAvailable else { throw Failure.unavailable }
        heard = ""
        heardAt = nil
        ended = false
        turn += 1
        let thisTurn = turn
        let session = AVAudioSession.sharedInstance()
        let before = (category: session.category, mode: session.mode, options: session.categoryOptions)
        defer {
            stop()
            // Directions leave a recording session alone, so give back the
            // one they had or they would play the wrong way from now on.
            try? session.setCategory(before.category, mode: before.mode, options: before.options)
        }
        try session.setCategory(.playAndRecord, mode: .default, options: [.duckOthers])
        try session.setActive(true)

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.taskHint = .search
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        self.request = request

        let input = audio.inputNode
        let format = input.outputFormat(forBus: 0)
        // Installing a tap with no microphone attached stops the app.
        guard format.sampleRate > 0, format.channelCount > 0 else { throw Failure.unavailable }
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in request.append(buffer) }
        audio.prepare()
        try audio.start()

        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let isLast = error != nil || result?.isFinal == true
            Task { @MainActor in
                // A cancelled turn can still deliver its last words.
                guard let self, self.turn == thisTurn else { return }
                if let text, !text.isEmpty, text != self.heard {
                    self.heard = text
                    self.heardAt = Date()
                }
                if isLast { self.ended = true }
            }
        }

        let started = Date()
        while !ended, !SpokenPlace.isFinished(
            elapsed: Date().timeIntervalSince(started), sinceLastWord: heardAt.map { Date().timeIntervalSince($0) }
        ) {
            try await Task.sleep(for: .milliseconds(100))
        }
        return heard
    }

    private func stop() {
        audio.stop()
        audio.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        turn += 1
        task?.cancel()
        task = nil
        request = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
