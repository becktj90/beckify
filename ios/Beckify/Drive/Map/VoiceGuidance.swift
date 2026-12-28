import AVFoundation
import BeckifyMath

/// The recorded voices shipped with the app: each folder in `VoicePacks` with a
/// readable `pack.json`. Adding a voice means adding a folder.
enum NavVoiceLibrary {
    static let systemID = "system"
    static let defaultID = "ray-delgado"

    static let packs: [(pack: NavVoicePack, folder: URL)] = {
        guard let root = Bundle.main.url(forResource: "VoicePacks", withExtension: nil),
              let folders = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        else { return [] }
        return folders.compactMap { folder in
            guard let data = try? Data(contentsOf: folder.appendingPathComponent("pack.json")),
                  let pack = try? JSONDecoder().decode(NavVoicePack.self, from: data),
                  pack.formatVersion == NavVoicePack.supportedFormat
            else { return nil }
            return (pack, folder)
        }
        .sorted { $0.pack.name < $1.pack.name }
    }()
}

/// The installed system voice for prompts no recording covers.
/// Chosen once and kept until iOS says the installed voices changed.
/// Used on the main thread only, like `VoiceGuidance`.
final class SystemGuidanceVoice {
    static let shared = SystemGuidanceVoice()

    /// Only American English gets a chosen voice. Elsewhere iOS picks one
    /// with the driver's own accent, so advice to download these would mislead.
    static var isUsed: Bool { Locale.preferredLanguages.first?.hasPrefix("en-US") == true }

    private var chosen: NavSystemVoice??
    private var observer: NSObjectProtocol?

    private init() {
        observer = NotificationCenter.default.addObserver(
            forName: AVSpeechSynthesizer.availableVoicesDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.chosen = nil }
    }

    /// Nil when only standard voices are installed: iOS then uses its own default.
    var best: NavSystemVoice? {
        if let chosen { return chosen }
        let found = NavSystemVoice.best(of: AVSpeechSynthesisVoice.speechVoices().map(NavSystemVoice.init))
        chosen = .some(found)
        #if DEBUG
        NSLog("NavVoice system voice: %@", found.map { "\($0.name), \($0.tier)" } ?? "system default, nothing better installed")
        #endif
        return found
    }

    var voice: AVSpeechSynthesisVoice? {
        best.flatMap { AVSpeechSynthesisVoice(identifier: $0.id) }
    }
}

private extension NavSystemVoice {
    init(_ voice: AVSpeechSynthesisVoice) {
        let tier: Tier
        switch voice.quality {
        case .premium: tier = .premium
        case .enhanced: tier = .enhanced
        default: tier = .standard
        }
        self.init(
            id: voice.identifier, name: voice.name, language: voice.language, tier: tier, isMale: voice.gender == .male,
            isNoveltyOrPersonal: !voice.voiceTraits.isDisjoint(with: [.isNoveltyVoice, .isPersonalVoice])
        )
    }
}

/// Spoken guidance prompts. Uses the voice-prompt audio mode so prompts
/// duck music and podcasts instead of talking over them at full volume,
/// and `NavVoicePriority` decides whether a new prompt cuts off the one being
/// read or waits: "turn left" now always wins, and is never cut off by the
/// distance notice for the turn after it.
///
/// A prompt is played from the chosen voice pack when every word of it is
/// recorded. Ray leaves street names to the screen, because in a second
/// voice they did not sound like one person. Otherwise, or if playback
/// fails, the system voice reads the whole prompt.
final class VoiceGuidance: NSObject, AVSpeechSynthesizerDelegate {
    private enum Step {
        case audio(AVAudioPCMBuffer)
        case speech(String)
    }

    private struct Job {
        var steps: [Step]
        /// The whole prompt, for when recordings cannot be played.
        var text: String
        var priority: NavVoicePriority
    }

    private let synthesizer = AVSpeechSynthesizer()
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var playerAttached = false
    /// Lets the app pause its microphone meters while a prompt plays. They
    /// record without output, which would make the prompt silent.
    static var onSpeakingChange: ((Bool) -> Void)?
    private var holdsAudio = false
    private var current: Job?
    private var waiting: [Job] = []
    /// Changes whenever a step starts or is abandoned, so late callbacks are ignored.
    private var token = 0
    private var utterance: AVSpeechUtterance?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    /// - Parameters:
    ///   - text: what the system voice says.
    ///   - announcement: the same prompt, for a recorded voice.
    func speak(_ text: String, priority: NavVoicePriority, as announcement: NavAnnouncement? = nil) {
        guard !text.isEmpty else { return }
        let steps = announcement.flatMap(recordedSteps) ?? [.speech(text)]
        let job = Job(steps: steps, text: text, priority: priority)
        guard let current else {
            start(job)
            return
        }
        let highest = ([current] + waiting).map(\.priority).max { $0.rawValue < $1.rawValue } ?? current.priority
        if priority.interrupts(highest) {
            #if DEBUG
            if current.priority == .chatter { NSLog("CoDriver cut off by: %@", text) }
            #endif
            waiting = []
            abandonStep()
            start(job)
        } else {
            waiting.append(job)
        }
    }

    /// Nothing is being said and nothing is waiting.
    var isFree: Bool { current == nil && waiting.isEmpty }

    /// The chosen voice, when it is recorded and speaks the phone's language.
    var coDriverPack: NavVoicePack? { chosenVoice?.pack }

    /// Plays a recorded remark if nothing else is being said. Remarks never
    /// wait their turn: a late one would no longer be about the drive.
    func chat(_ line: NavVoicePack.Line) {
        guard isFree, let voice = chosenVoice,
              // Crew Talk or a call has the microphone open.
              AVAudioSession.sharedInstance().category != .playAndRecord,
              let clip = Self.load(voice.folder.appendingPathComponent(line.file))
        else { return }
        start(Job(steps: [.audio(clip)], text: "", priority: .chatter))
    }

    func stop() {
        waiting = []
        current = nil
        abandonStep()
        engine.stop()
        deactivateSession()
    }

    // MARK: Playing

    private func start(_ job: Job) {
        configureSessionIfNeeded()
        current = job
        advance()
    }

    private func advance() {
        guard var job = current else { return }
        guard !job.steps.isEmpty else {
            current = nil
            if waiting.isEmpty {
                engine.stop()
                deactivateSession()
            } else {
                start(waiting.removeFirst())
            }
            return
        }
        let step = job.steps.removeFirst()
        current = job
        token += 1
        switch step {
        case .audio(let buffer):
            play(buffer)
        case .speech(let text):
            say(text)
        }
    }

    private static func utterance(_ text: String) -> AVSpeechUtterance {
        // Prompts are in the phone's language; the voice and the
        // abbreviations are for English.
        let language = Locale.preferredLanguages.first ?? ""
        let utterance = AVSpeechUtterance(string: language.hasPrefix("en") ? SpokenRoad.text(text) : text)
        if SystemGuidanceVoice.isUsed, let voice = SystemGuidanceVoice.shared.voice { utterance.voice = voice }
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        return utterance
    }

    private func say(_ text: String) {
        #if DEBUG
        NSLog("NavVoice system: %@", text)
        #endif
        let next = Self.utterance(text)
        utterance = next
        synthesizer.speak(next)
        // A lost callback must not leave later prompts waiting forever.
        watch(seconds: 8 + Double(text.count) / 6) { [weak self] in
            guard let self else { return }
            // Invalidate first: stopSpeaking delivers a late didCancel for
            // this utterance, and finished() must not accept it as the end
            // of the step the watchdog is about to start.
            self.utterance = nil
            self.synthesizer.stopSpeaking(at: .immediate)
            self.advance()
        }
    }

    private func play(_ buffer: AVAudioPCMBuffer) {
        if !playerAttached {
            engine.attach(player)
            playerAttached = true
        }
        engine.connect(player, to: engine.mainMixerNode, format: buffer.format)
        #if DEBUG
        installCapture()
        #endif
        do {
            if !engine.isRunning { try engine.start() }
        } catch {
            fallBack()
            return
        }
        let started = token
        player.scheduleBuffer(buffer, at: nil, options: [], completionCallbackType: .dataPlayedBack) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.token == started else { return }
                self.advance()
            }
        }
        player.play()
        // A route change or interruption can stop the engine without a callback.
        watch(seconds: Double(buffer.frameLength) / buffer.format.sampleRate + 2) { [weak self] in
            self?.fallBack()
        }
    }

    #if DEBUG
    private var capture: AVAudioFile?

    /// `-BeckifyNavVoiceCapture YES` writes what the recorded voice played to
    /// Documents/navvoice.caf. The system voice does not pass through here.
    private func installCapture() {
        guard capture == nil, UserDefaults.standard.bool(forKey: "BeckifyNavVoiceCapture") else { return }
        let format = engine.mainMixerNode.outputFormat(forBus: 0)
        let url = URL.documentsDirectory.appendingPathComponent("navvoice.caf")
        guard let file = try? AVAudioFile(forWriting: url, settings: format.settings) else { return }
        capture = file
        engine.mainMixerNode.installTap(onBus: 0, bufferSize: 4_096, format: format) { buffer, _ in
            try? file.write(from: buffer)
        }
    }
    #endif

    private func watch(seconds: Double, then act: @escaping () -> Void) {
        let started = token
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            if self?.token == started { act() }
        }
    }

    /// The recording could not be played: say the whole prompt instead.
    private func fallBack() {
        guard let job = current else { return }
        abandonStep()
        // A remark is only ever the recording.
        current = Job(steps: job.priority == .chatter ? [] : [.speech(job.text)], text: job.text, priority: job.priority)
        advance()
    }

    private func abandonStep() {
        token += 1
        utterance = nil
        synthesizer.stopSpeaking(at: .immediate)
        if playerAttached { player.stop() }
    }

    // MARK: Recordings

    private var chosenVoice: (pack: NavVoicePack, folder: URL)? {
        let choice = DashboardPreferences.shared.navigationVoice
        return NavVoiceLibrary.packs.first {
            // Directions and names come in the phone's language.
            $0.pack.id == choice && $0.pack.speaks(Locale.preferredLanguages.first)
        }
    }

    private func recordedSteps(_ announcement: NavAnnouncement) -> [Step]? {
        guard let voice = chosenVoice,
              let pieces = NavVoicePlanner.pieces(for: announcement, pack: voice.pack, variation: variation(for: announcement, in: voice.pack))
        else { return nil }
        #if DEBUG
        NSLog("NavVoice pack: %@", pieces.map { "\($0)" }.joined(separator: " | "))
        #endif
        var steps: [Step] = []
        var clips: [AVAudioPCMBuffer] = []
        func flush() -> Bool {
            guard !clips.isEmpty else { return true }
            guard let joined = Self.joined(clips) else { return false }
            steps.append(.audio(joined))
            clips = []
            return true
        }
        for piece in pieces {
            switch piece {
            case .clip(let file):
                guard let buffer = Self.load(voice.folder.appendingPathComponent(file)) else { return nil }
                clips.append(buffer)
            case .speech(let text):
                guard flush() else { return nil }
                steps.append(.speech(text))
            }
        }
        return flush() ? steps : nil
    }

    /// Takes the next alternate each time a line is used, across launches.
    private func variation(for announcement: NavAnnouncement, in pack: NavVoicePack) -> Int {
        guard let name = NavVoicePlanner.lineKey(for: announcement, pack: pack) else { return 0 }
        let key = "beckify.drive.navigationVoice.\(name)"
        let count = UserDefaults.standard.integer(forKey: key)
        UserDefaults.standard.set(count + 1, forKey: key)
        return count
    }

    private static func load(_ url: URL) -> AVAudioPCMBuffer? {
        guard let file = try? AVAudioFile(forReading: url), file.length > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buffer)) != nil
        else { return nil }
        return buffer
    }

    /// One buffer, so words run together with no scheduling gap. The clips
    /// were trimmed and matched in loudness when they were rendered.
    private static func joined(_ clips: [AVAudioPCMBuffer]) -> AVAudioPCMBuffer? {
        guard let format = clips.first?.format,
              clips.allSatisfy({ $0.format == format }),
              let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: clips.reduce(0) { $0 + $1.frameLength }),
              let target = out.floatChannelData
        else { return nil }
        for clip in clips {
            guard let source = clip.floatChannelData else { return nil }
            for channel in 0..<Int(format.channelCount) {
                (target[channel] + Int(out.frameLength)).update(from: source[channel], count: Int(clip.frameLength))
            }
            out.frameLength += clip.frameLength
        }
        return out
    }

    // MARK: Speech callbacks

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        finished(utterance)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        finished(utterance)
    }

    private func finished(_ ended: AVSpeechUtterance) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.utterance === ended else { return }
            self.utterance = nil
            self.advance()
        }
    }

    // MARK: Session

    private func configureSessionIfNeeded() {
        let session = AVAudioSession.sharedInstance()
        if !holdsAudio {
            holdsAudio = true
            Self.onSpeakingChange?(true)
        }
        // Checked for every prompt: other tools change the shared session.
        // A live conversation (.playAndRecord) can already play the prompt.
        if session.category != .playAndRecord, session.category != .playback || session.mode != .voicePrompt {
            try? session.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers])
        }
        try? session.setActive(true)
    }

    private func deactivateSession() {
        guard holdsAudio else { return }
        holdsAudio = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        Self.onSpeakingChange?(false)
    }
}
