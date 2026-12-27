import SwiftUI
import AVFoundation
import Speech
import Translation
import NaturalLanguage
import BeckifyMath
import UniformTypeIdentifiers
import UIKit

/// Toolkit → Reference: Crew Talk. English ↔ Spanish, English ↔ Canadian French, or Auto-detect, spoken by the person you pick.
/// Person, line, and Speak. Dialect rewrite is a short helper. Clean/Jobsite toggle controls profanity across every helper.
struct SpanishTranslatorView: View {
    @Environment(\.scenePhase) private var scenePhase

    @StateObject private var engine = SpanishTranslatorEngine()
    @AppStorage(SpanishVoiceMode.storageKey) private var voiceModeRaw = SpanishVoiceMode.jobsite.rawValue
    @AppStorage(SpanishTranslateDirection.storageKey) private var directionRaw = SpanishTranslateDirection.englishToSpanish.rawValue
    @AppStorage(CrewTalkMember.storageKey) private var crewRaw = CrewTalkMember.titoSolano.rawValue
    /// Auto-detect: which language English comes out in, and one remembered helper per output language.
    @AppStorage(CrewTalkPartnerLanguage.storageKey) private var partnerRaw = CrewTalkPartnerLanguage.spanish.rawValue
    @AppStorage(CrewTalkAutoRosterState.englishStorageKey) private var autoEnglishCrewRaw = CrewTalkMember.bodieHale.rawValue
    @AppStorage(CrewTalkAutoRosterState.spanishStorageKey) private var autoSpanishCrewRaw = CrewTalkMember.titoSolano.rawValue
    @AppStorage(CrewTalkAutoRosterState.frenchStorageKey) private var autoFrenchCrewRaw = CrewTalkMember.mathieuTremblay.rawValue
    @State private var typedLine = ""
    /// Set when Auto-detect (not a tap) moved the partner toggle, so the toggle's own reset does not run.
    @State private var partnerChangeIsDetected = false
    @State private var customEndpoint = ""
    @State private var apiToken = ""
    @State private var showAdvanced = false
    /// Whether words may go to the online translator. Asked once, before the first one does.
    @AppStorage(CrewTalkOnlineConsent.storageKey) private var onlineRaw = CrewTalkOnlineConsent.notAsked.rawValue
    @State private var asksOnline = false
    @State private var afterOnlineAnswer: (() -> Void)?
    @State private var lastTestPhrase = ""
    @State private var lastAttentionPhrase = ""
    @FocusState private var composerFocused: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Height of this destination above the tab bar. Only used to decide when the header goes compact.
    @State private var layoutHeight: CGFloat = 900
    /// Video clip of the current line (pixel character + voice). Built only when asked.
    @State private var clipBusy = false
    @State private var clipNotice: String?
    @State private var clipNoticeIsError = false
    @State private var clipShare: CrewClipShare?
    @State private var clipTask: Task<Void, Never>?
    /// Determinate render progress; the bar shows only after `CrewClipProgress.showAfter`.
    @State private var clipProgress: CrewClipProgress?
    @State private var clipShowsBar = false
    /// Picking a new helper re-runs the current line in that helper's voice (debounced).
    @State private var helperSwitch = CrewHelperSwitchState(crew: .titoSolano)
    @State private var helperSwitchTask: Task<Void, Never>?
    @ScaledMetric(relativeTo: .body) private var actionDiameter: CGFloat = 52

    private var voiceMode: SpanishVoiceMode {
        get { SpanishVoiceMode.parse(voiceModeRaw) }
        nonmutating set { voiceModeRaw = newValue.rawValue }
    }

    private var direction: SpanishTranslateDirection {
        get { SpanishTranslateDirection.parse(directionRaw) }
        nonmutating set { directionRaw = newValue.rawValue }
    }

    private var partnerLanguage: CrewTalkPartnerLanguage {
        get { CrewTalkPartnerLanguage.parse(partnerRaw) }
        nonmutating set { partnerRaw = newValue.rawValue }
    }

    private var autoRoster: CrewTalkAutoRosterState {
        get {
            CrewTalkAutoRosterState(
                englishRaw: autoEnglishCrewRaw,
                spanishRaw: autoSpanishCrewRaw,
                frenchRaw: autoFrenchCrewRaw
            )
        }
        nonmutating set {
            autoEnglishCrewRaw = newValue.english.rawValue
            autoSpanishCrewRaw = newValue.spanish.rawValue
            autoFrenchCrewRaw = newValue.french.rawValue
        }
    }

    /// The concrete direction on screen. Manual directions are themselves; Auto is the last
    /// resolved direction, or English → the partner language before anything has been heard.
    private var activeDirection: SpanishTranslateDirection {
        direction.isAuto ? (engine.resolvedDirection ?? partnerLanguage.englishDirection) : direction
    }

    /// The person on screen. In Auto it is the remembered helper for the language that comes out.
    private var crew: CrewTalkMember {
        get {
            if direction.isAuto {
                return autoRoster.member(for: activeDirection, partnerLanguage: partnerLanguage)
            }
            return CrewTalkMember.parse(crewRaw)
        }
        nonmutating set { selectCrew(newValue) }
    }

    /// A pick is remembered under its own language; manual directions also keep the single stored helper.
    private func selectCrew(_ member: CrewTalkMember) {
        var roster = autoRoster
        roster.remember(member)
        autoRoster = roster
        if !direction.isAuto { crewRaw = member.rawValue }
    }

    private func syncAutoContext() {
        engine.applyAutoContext(partner: partnerLanguage, roster: autoRoster)
    }

    var body: some View {
        ToolScaffold(
            toolID: .spanishTranslator,
            stickyAnswer: nil,
            copyText: copyText,
            disclaimer: .designAidExtra(SpanishTranslatorAPI.disclaimer(direction: direction)),
            showsIdentityHeader: false,
            showsRelatedTools: false,
            showsKeyboardToolbar: false
        ) {
            answerCard
            quickPhrasesCard
            if showAdvanced {
                advancedCard
            } else {
                Button("Advanced") {
                    showAdvanced = true
                }
                .font(Theme.TypeRole.help)
                .foregroundStyle(Theme.muted)
                .frame(minHeight: Theme.touchTarget, alignment: .leading)
            }
            if let err = engine.errorMessage, !err.isEmpty {
                Text(err)
                    .font(Theme.TypeRole.help)
                    .foregroundStyle(Theme.warn)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("spanishTranslator.error")
            }
        }
        .spanishOnDeviceTranslation(
            requestID: engine.onDeviceRequestID,
            sourceText: engine.pendingOnDeviceSource,
            direction: engine.onDeviceDirection
        ) { result in
            engine.handleOnDeviceResult(result)
        }
        .sheet(item: $clipShare) { item in
            ActivityShareSheet(items: [item.url])
                .presentationDetents([.medium, .large])
        }
        .crewTalkOnlineQuestion(isPresented: $asksOnline) {
            let next = afterOnlineAnswer
            afterOnlineAnswer = nil
            next?()
        }
        .onChange(of: engine.translatedAudioURL) { _, _ in
            clipNotice = nil
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                engine.invalidateOutdatedWork(markCancelled: true)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            crewHelperBar
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            composerDock
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    composerFocused = false
                    UIApplication.shared.sendAction(
                        #selector(UIResponder.resignFirstResponder),
                        to: nil,
                        from: nil,
                        for: nil
                    )
                }
                .accessibilityIdentifier("keyboardDone")
            }
        }
        .onAppear {
            if !direction.isAuto {
                var roster = autoRoster
                roster.remember(CrewTalkMember.parse(crewRaw), for: direction)
                autoRoster = roster
            }
            syncAutoContext()
            alignCrewWithDirectionRoster()
            engine.applyVoiceMode(voiceMode, invalidateInFlight: false)
            engine.setDirection(direction)
            engine.applyCrew(crew, invalidateInFlight: false)
            helperSwitch.reset(crew: engine.crew)
        }
        .onChange(of: voiceModeRaw) { _, raw in
            let source = heardLine
            let hasResult = !dockSpeakLine.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || engine.phase == .translating
            engine.applyVoiceMode(SpanishVoiceMode.parse(raw), invalidateInFlight: true)
            cancelClip(clearNotice: true)
            if hasResult, !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                translate(source)
            }
        }
        .onChange(of: crew) { _, next in
            syncAutoContext()
            if direction.isAuto, next == engine.crew {
                // Auto-detect already adopted this helper for the language it just resolved. Nothing to re-run.
                helperSwitch.reset(crew: next)
                return
            }
            let source = heardLine
            let hasResult = !dockSpeakLine.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || engine.phase == .translating
            engine.applyCrew(next, invalidateInFlight: true)
            cancelClip(clearNotice: true)
            switch helperSwitch.helperChanged(to: engine.crew, source: source, hasResult: hasResult) {
            case .none:
                break
            case .cancelAndSchedule(let token):
                helperSwitchTask?.cancel()
                helperSwitchTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: UInt64(CrewHelperSwitchState.debounce * 1_000_000_000))
                    guard !Task.isCancelled, let line = helperSwitch.fire(token: token) else { return }
                    translate(line)
                }
            }
        }
        .onChange(of: directionRaw) { _, raw in
            typedLine = ""
            lastTestPhrase = ""
            lastAttentionPhrase = ""
            let next = SpanishTranslateDirection.parse(raw)
            alignCrewWithDirectionRoster(next)
            syncAutoContext()
            engine.setDirection(next)
            engine.applyCrew(crew, invalidateInFlight: true)
            helperSwitchTask?.cancel()
            helperSwitch.reset(crew: engine.crew)
            cancelClip(clearNotice: true)
        }
        .onChange(of: partnerRaw) { _, raw in
            // Detection moves the partner on its own; only a tap on the toggle resets the Auto result.
            if partnerChangeIsDetected {
                partnerChangeIsDetected = false
                return
            }
            guard direction.isAuto, !raw.isEmpty else { return }
            syncAutoContext()
            helperSwitchTask?.cancel()
            engine.resetAutoResolution()
            helperSwitch.reset(crew: crew)
            cancelClip(clearNotice: true)
        }
        .onChange(of: engine.autoResolutionID) { _, _ in
            // The language the server (or Apple on-device ID) heard decides the partner and the helper on screen.
            if let partner = engine.autoResolvedPartner, partnerRaw != partner.rawValue {
                partnerChangeIsDetected = true
                partnerRaw = partner.rawValue
            }
            var roster = autoRoster
            roster.remember(engine.crew)
            autoRoster = roster
            helperSwitchTask?.cancel()
            helperSwitch.reset(crew: engine.crew)
        }
        .onDisappear {
            helperSwitchTask?.cancel()
            cancelClip(clearNotice: true)
            engine.invalidateOutdatedWork(markCancelled: true)
        }
        .background {
            GeometryReader { proxy in
                Color.clear.preference(key: CrewTalkLayoutHeightKey.self, value: proxy.size.height)
            }
        }
        .onPreferenceChange(CrewTalkLayoutHeightKey.self) { newValue in
            guard newValue > 1, abs(layoutHeight - newValue) > 0.5 else { return }
            layoutHeight = newValue
        }
    }

    /// The pinned header shrinks when the keyboard is up, at accessibility text sizes, and on short screens,
    /// so it never squeezes the answer and Quick Lines out of view.
    private var crewIsCompact: Bool {
        CrewTalkScreenLayout.headerIsCompact(
            keyboardUp: composerFocused,
            accessibilityTextSize: dynamicTypeSize.isAccessibilitySize,
            availableHeight: Double(layoutHeight)
        )
    }

    /// Typing on a very short screen hides the chip row; the picked helper's name stays visible.
    private var showsHelperChips: Bool {
        CrewTalkScreenLayout.showsHelperChips(keyboardUp: composerFocused, availableHeight: Double(layoutHeight))
    }

    /// D1: the picker and stored helper stay on this direction's roster.
    /// English → Spanish is Tito, Lupita, and Humberto. Spanish → English is Bodie, Junie, Pearl, Sloane.
    private func alignCrewWithDirectionRoster(_ next: SpanishTranslateDirection? = nil) {
        let way = next ?? direction
        // Auto keeps one remembered helper per language, always on its own roster.
        if way.isAuto { return }
        let roster = CrewTalkMember.roster(for: way)
        if !roster.contains(CrewTalkMember.parse(crewRaw)) {
            crewRaw = autoRoster.member(for: way).rawValue
        }
    }

    /// Copy the dock Speak string — the other-language line on screen, without laugh tags.
    private var copyText: String {
        SpanishTranslatorAPI.displayText(dockSpokenAnswer)
    }

    /// English / Spanish slots for dock + dialect. Typed input wins for the listen side.
    private var dockEnglishSpanish: (english: String, spanish: String, fallback: String) {
        let typed = typedLine.trimmingCharacters(in: .whitespacesAndNewlines)
        let heardEnglish = engine.englishText.trimmingCharacters(in: .whitespacesAndNewlines)
        let heardSpanish = engine.spanishText.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = SpanishTranslatorAPI.dockFallbackLine(crew: crew, typed: typed)
        if activeDirection.listensInOtherLanguage {
            return (heardEnglish, typed.isEmpty ? heardSpanish : typed, fallback)
        }
        return (typed.isEmpty ? heardEnglish : typed, heardSpanish, fallback)
    }

    /// Other-language line Speak plays. Tito's rewrite is the Spanish result.
    private var dockSpokenAnswer: String {
        let pair = dockEnglishSpanish
        return SpanishTranslatorAPI.spokenAnswerForDock(
            crew: crew,
            direction: activeDirection,
            english: pair.english,
            spanish: pair.spanish,
            fallback: pair.fallback
        )
    }

    /// Short dialect flavor under the answer. Empty for Tito.
    private var dockDialectHelper: String {
        let pair = dockEnglishSpanish
        return SpanishTranslatorAPI.dialectHelperLine(
            crew: crew,
            direction: activeDirection,
            english: pair.english,
            spanish: pair.spanish,
            fallback: pair.fallback
        )
    }

    /// Make clip: short video of the character saying this line, then copy or share it.
    private var clipMenu: some View {
        Menu {
            Button {
                makeClip(share: false)
            } label: {
                Label("Copy video clip", systemImage: "doc.on.doc")
            }
            Button {
                makeClip(share: true)
            } label: {
                Label("Share video clip", systemImage: "square.and.arrow.up")
            }
        } label: {
            CrewActionLabel(title: "Clip", systemImage: "film", diameter: actionDiameter,
                            style: .secondary, busy: clipBusy)
        }
        .disabled(clipBusy || speakLineEmpty)
        .accessibilityLabel("Make clip")
        .accessibilityHint("Video of \(crew.firstName) saying this line, for Messages")
        .accessibilityIdentifier("spanishTranslator.makeClip")
    }

    private var speakLineEmpty: Bool {
        dockSpeakLine.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func makeClip(share: Bool) {
        let line = dockSpeakLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty else {
            clipNoticeIsError = true
            clipNotice = CrewTalkClipError.noLine.errorDescription
            return
        }
        let who = crew
        clipTask?.cancel()
        clipBusy = true
        clipNoticeIsError = false
        clipNotice = "Making clip…"
        clipProgress = CrewClipProgress(framesDone: 0, totalFrames: 0)
        clipShowsBar = false
        let started = Date()
        clipTask = Task { @MainActor in
            // Reveal the bar + Cancel only when the job runs past ~1 s.
            let reveal = Task { @MainActor in
                try? await Task.sleep(nanoseconds: UInt64(CrewClipProgress.showAfter * 1_000_000_000))
                if !Task.isCancelled, clipBusy {
                    clipShowsBar = CrewClipProgress.shouldShowBar(elapsed: Date().timeIntervalSince(started), finished: false)
                }
            }
            defer {
                reveal.cancel()
                clipBusy = false
                clipShowsBar = false
                clipProgress = nil
            }
            do {
                clipNotice = "Getting \(who.firstName)’s voice…"
                let audioURL = try await engine.clipAudioURL(line: line, crew: who)
                try Task.checkCancellation()
                clipNotice = "Making clip…"
                let url = try await CrewTalkClipBuilder.shared.clip(crew: who, line: line, audioURL: audioURL) { p in
                    Task { @MainActor in
                        if clipBusy { clipProgress = p }
                    }
                }
                try Task.checkCancellation()
                if share {
                    clipNotice = nil
                    clipShare = CrewClipShare(url: url)
                } else {
                    try CrewTalkClipBuilder.copyToPasteboard(url)
                    clipNotice = "Clip copied. Open Messages and paste."
                }
            } catch is CancellationError {
                clipNotice = nil
            } catch {
                if Task.isCancelled { clipNotice = nil; return }
                clipNoticeIsError = true
                clipNotice = (error as? LocalizedError)?.errorDescription ?? "Couldn’t make the clip. Try again."
            }
        }
    }

    private func cancelClip(clearNotice: Bool) {
        clipTask?.cancel()
        clipTask = nil
        clipBusy = false
        clipShowsBar = false
        clipProgress = nil
        if clearNotice { clipNotice = nil; clipNoticeIsError = false }
    }

    /// Speak string: dialect / other-language / rewrite on screen, never the raw field.
    private var dockSpeakLine: String {
        let pair = dockEnglishSpanish
        return SpanishTranslatorAPI.lineToSpeak(
            crew: crew,
            direction: activeDirection,
            english: pair.english,
            spanish: pair.spanish,
            fallback: pair.fallback
        )
    }

    private var dockSpeakLanguage: String {
        // Each helper speaks only their own language. Tito is Spanish; the English roster is English.
        crew.speakLanguage
    }

    // MARK: - Layout

    /// Runs `action` once the person has said whether words may leave the phone.
    private func onceAnswered(_ action: @escaping () -> Void) {
        guard CrewTalkOnlineConsent.parse(onlineRaw).needsQuestion else { return action() }
        composerFocused = false
        afterOnlineAnswer = action
        asksOnline = true
    }

    private func translate(_ phrase: String) {
        guard !phrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return startTranslation(phrase) }
        onceAnswered { startTranslation(phrase) }
    }

    private func startTranslation(_ phrase: String) {
        helperSwitch.reset(crew: engine.crew)
        cancelClip(clearNotice: true)
        engine.applyVoiceMode(voiceMode, invalidateInFlight: false)
        syncAutoContext()
        engine.setDirection(direction)
        engine.translateText(phrase, customEndpoint: customEndpoint, token: apiToken)
    }

    private var statusTone: Color {
        switch engine.phase {
        case .listening: return Theme.good
        case .finishingTranscript, .translating, .preparingVoice: return Theme.copper
        case .playing: return Theme.warn
        case .failed, .cancelled: return Theme.warn
        case .ready:
            if engine.statusLabel == SpanishTranslatorAPI.statusViaBeckifyAI
                || engine.statusLabel == SpanishTranslatorAPI.statusOnDevice {
                return Theme.good
            }
            return Theme.muted
        }
    }

    private var showsActionBusyChrome: Bool {
        switch engine.phase {
        case .finishingTranscript, .translating, .preparingVoice:
            return true
        case .ready, .listening, .playing, .cancelled, .failed:
            return false
        }
    }

    private var speakAgainDisabled: Bool {
        dockSpeakLine.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || engine.phase == .listening
            || engine.phase == .finishingTranscript
            || engine.phase == .translating
    }

    private var quickPhrases: [String] {
        SpanishTranslatorAPI.quickPhrases(direction: direction)
    }

    private var typedTrimmed: String {
        typedLine.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// What the person said or typed, shown small above the answer.
    private var heardLine: String {
        if direction.isAuto {
            return engine.autoSourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let heard = direction.listensInOtherLanguage ? engine.spanishText : engine.englishText
        return heard.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Equal-size round buttons with short labels. One row when it fits, two rows at large
    /// Dynamic Type. Cancel/Stop is a real icon button, never a squeezed text pill.
    @ViewBuilder
    private var actionRow: some View {
        let items = actionItems
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 10) {
                ForEach(items) { $0.view }
            }
            .frame(maxWidth: .infinity)
            VStack(spacing: 10) {
                let split = (items.count + 1) / 2
                HStack(alignment: .top, spacing: 12) {
                    ForEach(items.prefix(split)) { $0.view }
                }
                HStack(alignment: .top, spacing: 12) {
                    ForEach(items.dropFirst(split)) { $0.view }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var actionItems: [CrewActionItem] {
        var items: [CrewActionItem] = []
        if engine.canCancelInFlight {
            let stopping = engine.phase == .playing
            items.append(CrewActionItem(id: "cancel", view: AnyView(
                Button {
                    helperSwitchTask?.cancel()
                    engine.cancelInFlightWork()
                } label: {
                    CrewActionLabel(title: stopping ? "Stop" : SpanishTranslatorAPI.cancelActionTitle,
                                    systemImage: stopping ? "stop.fill" : "xmark",
                                    diameter: actionDiameter, style: .destructive)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(stopping ? "Stop playback" : "Cancel translation")
                .accessibilityIdentifier("spanishTranslator.cancel")
            )))
        }
        items.append(CrewActionItem(id: "speak", view: AnyView(
            Button {
                engine.applyVoiceMode(voiceMode, invalidateInFlight: false)
                engine.speakDockAnswer(dockSpeakLine, language: dockSpeakLanguage)
            } label: {
                CrewActionLabel(title: "Speak", systemImage: "speaker.wave.3.fill",
                                diameter: actionDiameter, style: .primary)
            }
            .buttonStyle(.plain)
            .disabled(speakAgainDisabled)
            .opacity(speakAgainDisabled ? 0.45 : 1)
            .accessibilityLabel("Speak")
            .accessibilityIdentifier("spanishTranslator.speakAgain")
        )))
        let audioURL = engine.translatedAudioURL
        items.append(CrewActionItem(id: "copy", view: AnyView(
            Button {
                engine.copyTranslatedAudio()
            } label: {
                CrewActionLabel(title: "Copy", systemImage: "doc.on.doc",
                                diameter: actionDiameter, style: .secondary)
            }
            .buttonStyle(.plain)
            .disabled(audioURL == nil)
            .opacity(audioURL == nil ? 0.45 : 1)
            .accessibilityLabel("Copy audio")
            .accessibilityIdentifier("spanishTranslator.copyAudio")
        )))
        items.append(CrewActionItem(id: "share", view: AnyView(
            Group {
                if let audioURL {
                    ShareLink(item: audioURL) {
                        CrewActionLabel(title: "Share", systemImage: "square.and.arrow.up",
                                        diameter: actionDiameter, style: .secondary)
                    }
                } else {
                    CrewActionLabel(title: "Share", systemImage: "square.and.arrow.up",
                                    diameter: actionDiameter, style: .secondary)
                        .opacity(0.45)
                }
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Share audio")
            .accessibilityIdentifier("spanishTranslator.shareAudio")
        )))
        items.append(CrewActionItem(id: "clip", view: AnyView(clipMenu.buttonStyle(.plain))))
        return items
    }

    /// The translated line, its status, and Speak. Lives at the top of the scroll area, so the
    /// result is the first thing seen and nothing pinned covers it.
    private var answerCard: some View {
        let answer = SpanishTranslatorAPI.displayText(dockSpokenAnswer)
        let helper = SpanishTranslatorAPI.displayText(dockDialectHelper)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                if showsActionBusyChrome {
                    ProgressView()
                }
                Text(engine.actionFeedbackLabel)
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .foregroundStyle(statusTone)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("spanishTranslator.phase")
            }
            if let badge = engine.detectedBadge {
                Text(badge)
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(Theme.accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule(style: .continuous).fill(Theme.accent.opacity(0.16)))
                    .overlay(Capsule(style: .continuous).stroke(Theme.accent.opacity(0.4), lineWidth: 1))
                    .accessibilityLabel(badge)
                    .accessibilityIdentifier(CrewTalkAccessibilityID.detectedDirection)
            }
            if !heardLine.isEmpty {
                Text("“\(heardLine)”")
                    .font(Theme.TypeRole.help)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("spanishTranslator.heard")
            }
            Text(answer.isEmpty ? "Tap the mic or type a line. The translation shows here." : answer)
                .font(.system(answer.isEmpty ? .callout : .title2, design: .rounded, weight: .semibold))
                .foregroundStyle(answer.isEmpty ? Theme.muted : Theme.foreground)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
                .accessibilityIdentifier(CrewTalkAccessibilityID.answer)
            if !helper.isEmpty {
                Text(helper)
                    .font(.system(.footnote, design: .rounded, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("spanishTranslator.dialectHelper")
            }
            actionRow
            if engine.phase == .preparingVoice, engine.canSpeakWithDeviceVoice {
                Button {
                    engine.speakNowWithDeviceVoice()
                } label: {
                    Label(SpanishTranslatorAPI.speakNowDeviceVoiceTitle, systemImage: "iphone.and.arrow.forward")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: Theme.touchTarget)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("spanishTranslator.speakDeviceNow")
            }
            if let notice = engine.audioCopyNotice {
                Text(notice)
                    .font(.footnote)
                    .foregroundStyle(Theme.warn)
            }
            if clipBusy, clipShowsBar, let progress = clipProgress {
                HStack(spacing: 10) {
                    ProgressView(value: progress.fraction)
                        .tint(Theme.accent)
                        .accessibilityLabel("Making clip")
                        .accessibilityValue(progress.percentLabel)
                        .accessibilityIdentifier("spanishTranslator.clipProgress")
                    Text(progress.percentLabel)
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(Theme.muted)
                        .fixedSize()
                    Button {
                        cancelClip(clearNotice: true)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3)
                            .frame(width: Theme.touchTarget, height: Theme.touchTarget)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.warn)
                    .accessibilityLabel("Cancel clip")
                    .accessibilityIdentifier("spanishTranslator.clipCancel")
                }
            }
            if let clipNotice {
                Text(clipNotice)
                    .font(.footnote)
                    .foregroundStyle(clipNoticeIsError ? Theme.warn : Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("spanishTranslator.clipNotice")
            }
        }
        .padding(Theme.Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Theme.surfaceRaised)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Theme.border, lineWidth: 1)
        )
    }

    /// Two columns of full chips. Nothing is clipped or hidden behind a sideways scroll.
    private var quickPhrasesCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("QUICK LINES")
                .font(.caption.weight(.semibold))
                .tracking(0.8)
                .foregroundStyle(Theme.muted)
                .accessibilityAddTraits(.isHeader)
            if !CrewTalkScreenLayout.showsAttentionButton(direction: direction) {
                Text(SpanishTranslatorAPI.reverseAttentionHelp)
                    .font(Theme.TypeRole.help)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier(CrewTalkAccessibilityID.reverseAttentionHelp)
            }
            LazyVGrid(
                columns: Array(
                    repeating: GridItem(.flexible(), spacing: 8),
                    count: CrewTalkScreenLayout.quickLineColumns(accessibilityTextSize: dynamicTypeSize.isAccessibilitySize)
                ),
                spacing: 8
            ) {
                if CrewTalkScreenLayout.showsAttentionButton(direction: direction) {
                    Button {
                        let phrase = SpanishTranslatorAPI.nextAttentionCallPhrase(excluding: lastAttentionPhrase)
                        lastAttentionPhrase = phrase
                        typedLine = phrase
                        translate(phrase)
                    } label: {
                        Label(SpanishTranslatorAPI.attentionButtonTitle, systemImage: "hand.wave.fill")
                            .font(.system(.callout, design: .rounded, weight: .bold))
                            .foregroundStyle(Theme.accent)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(Theme.accent.opacity(0.16))
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(engine.isBusyForNewInput)
                    .accessibilityIdentifier(CrewTalkAccessibilityID.attention)
                    .accessibilityLabel(SpanishTranslatorAPI.attentionButtonAccessibilityLabel)
                }
                ForEach(Array(quickPhrases.enumerated()), id: \.offset) { index, phrase in
                    Button {
                        typedLine = phrase
                        translate(phrase)
                    } label: {
                        Text(phrase)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold))
                            .foregroundStyle(Theme.foreground)
                            .multilineTextAlignment(.center)
                            .lineLimit(CrewTalkScreenLayout.quickLineLineLimit(accessibilityTextSize: dynamicTypeSize.isAccessibilitySize))
                            .minimumScaleFactor(0.85)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(Theme.surfaceRaised)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(Theme.border, lineWidth: 1)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(engine.isBusyForNewInput)
                    .accessibilityIdentifier(CrewTalkAccessibilityID.quickPhrase(index))
                    .accessibilityLabel("Quick translate: \(phrase)")
                }
            }
        }
    }

    private var primaryIsStop: Bool {
        engine.phase == .listening || engine.phase == .playing || engine.phase == .preparingVoice
    }

    private var primarySymbol: String {
        if primaryIsStop { return "stop.fill" }
        if !typedTrimmed.isEmpty { return "arrow.up" }
        return "mic.fill"
    }

    private var primaryLabel: String {
        if primaryIsStop { return SpanishTranslatorAPI.stopActionTitle }
        if !typedTrimmed.isEmpty { return "Translate" }
        return "Record"
    }

    private func primaryTapped() {
        if engine.phase == .listening {
            engine.stopListening(translateAfter: true)
        } else if engine.phase == .playing || engine.phase == .preparingVoice {
            engine.stopPlayback()
        } else if !typedTrimmed.isEmpty {
            submitTypedLine()
        } else {
            onceAnswered {
                engine.applyVoiceMode(voiceMode, invalidateInFlight: false)
                syncAutoContext()
                engine.setDirection(direction)
                engine.startListening(customEndpoint: customEndpoint, token: apiToken)
            }
        }
    }

    /// One field and one button, like a messaging app. The button is Record when the field is empty,
    /// Translate when it has text, and Stop while the mic or voice is running. The dock is opaque, so
    /// scrolled content never shows through it, and it sits directly above the tab bar.
    private var composerDock: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField(SpanishTranslatorAPI.typedPlaceholder(direction: direction), text: $typedLine, axis: .vertical)
                .lineLimit(1...3)
                .focused($composerFocused)
                .submitLabel(.send)
                .onSubmit { submitTypedLine() }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Theme.background)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(Theme.border, lineWidth: 1)
                )
                .accessibilityIdentifier(CrewTalkAccessibilityID.composer)
            Button(action: primaryTapped) {
                Image(systemName: primarySymbol)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Theme.background)
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(primaryIsStop ? Theme.warn : Theme.accent))
            }
            .buttonStyle(.plain)
            .disabled(engine.isBusyForNewInput && engine.phase != .listening)
            .opacity(engine.isBusyForNewInput && engine.phase != .listening ? 0.5 : 1)
            .accessibilityLabel(primaryLabel)
            .accessibilityIdentifier(CrewTalkAccessibilityID.record)
        }
        .padding(.horizontal, Theme.Space.lg)
        .padding(.vertical, 10)
        // Not `ignoresSafeArea`: that painted the plate through the tab bar band (WP-0B root cause).
        // The plate stops at the top of the floating tab bar.
        .background(Theme.surfaceRaised, ignoresSafeAreaEdges: [])
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Theme.border)
                .frame(height: 1)
        }
    }

    private func submitTypedLine() {
        composerFocused = false
        translate(typedLine)
    }

    /// Direction, Conversation, and the person on screen. One compact block, so the answer and
    /// Quick Lines keep most of the screen. The sprite shrinks while the keyboard is up.
    private var crewHelperBar: some View {
        VStack(alignment: .leading, spacing: crewIsCompact ? 6 : 8) {
            HStack(spacing: 8) {
                directionPicker
                NavigationLink {
                    CrewTalkConversationView()
                } label: {
                    // A fixed size, so it stays inside its circle at the largest text sizes.
                    Image(systemName: "person.2.wave.2.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                        .frame(width: Theme.touchTarget, height: Theme.touchTarget)
                        .background(Circle().fill(Theme.accent.opacity(0.16)))
                }
                .accessibilityLabel("Conversation")
                .accessibilityHint("Two people take turns, or link two phones")
                .accessibilityIdentifier(CrewTalkAccessibilityID.conversation)
            }
            if direction.isAuto {
                partnerLanguageRow
            }
            HStack(spacing: 12) {
                CrewTalkSprite(
                    crew: crew,
                    isTalking: engine.phase == .playing,
                    height: crewIsCompact ? 44 : 64
                )
                .frame(width: crewIsCompact ? 64 : 92, height: crewIsCompact ? 48 : 70)
                VStack(alignment: .leading, spacing: 4) {
                    if dynamicTypeSize.isAccessibilitySize {
                        Text(crew.firstName)
                            .font(.system(crewIsCompact ? .headline : .title3, design: .rounded, weight: .bold))
                            .foregroundStyle(Theme.foreground)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .accessibilityIdentifier(CrewTalkAccessibilityID.helperName)
                        voiceModePicker
                    } else {
                        HStack(spacing: 8) {
                            Text(crew.firstName)
                                .font(.system(crewIsCompact ? .headline : .title3, design: .rounded, weight: .bold))
                                .foregroundStyle(Theme.foreground)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .accessibilityIdentifier(CrewTalkAccessibilityID.helperName)
                            Spacer(minLength: 4)
                            voiceModePicker
                        }
                    }
                    if !crewIsCompact {
                        Text(crew.blurb)
                            .font(Theme.TypeRole.help)
                            .foregroundStyle(Theme.muted)
                            .lineLimit(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if showsHelperChips {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(CrewTalkMember.roster(for: activeDirection), id: \.rawValue) { member in
                            Button {
                                selectCrew(member)
                            } label: {
                                Text(member.firstName)
                                    .font(.system(.callout, design: .rounded, weight: .bold))
                                    .foregroundStyle(member == crew ? Theme.background : Theme.foreground)
                                    .lineLimit(1)
                                    .fixedSize()
                                    .frame(minWidth: Theme.touchTarget, minHeight: 40)
                                    .padding(.horizontal, 12)
                                    .background(
                                        Capsule(style: .continuous)
                                            .fill(member == crew ? Theme.accent : Theme.surfaceRaised)
                                    )
                                    .overlay(
                                        Capsule(style: .continuous)
                                            .stroke(Theme.border, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(member.displayName)
                            .accessibilityAddTraits(member == crew ? .isSelected : [])
                            .accessibilityIdentifier(CrewTalkAccessibilityID.crewChip(member))
                        }
                    }
                }
                .accessibilityIdentifier(CrewTalkAccessibilityID.crewRow)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(CrewTalkAccessibilityID.header)
        .padding(.horizontal, Theme.Space.lg)
        .padding(.top, Theme.Space.xs)
        .padding(.bottom, Theme.Space.sm)
        .background(Theme.background)
    }

    /// Five directions. Segmented with tight labels on normal sizes; a menu at accessibility sizes so nothing truncates.
    @ViewBuilder
    private var directionPicker: some View {
        if dynamicTypeSize.isAccessibilitySize {
            Picker("Direction", selection: $directionRaw) {
                ForEach(SpanishTranslateDirection.allCases, id: \.rawValue) { way in
                    Text(way.uiLabel).tag(way.rawValue)
                }
            }
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier(CrewTalkAccessibilityID.direction)
        } else {
            Picker("Direction", selection: $directionRaw) {
                ForEach(SpanishTranslateDirection.allCases, id: \.rawValue) { way in
                    Text(way.compactLabel.replacingOccurrences(of: " ", with: ""))
                        .tag(way.rawValue)
                        .accessibilityLabel(way.uiLabel)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier(CrewTalkAccessibilityID.direction)
        }
    }

    /// Auto-detect only: whether English comes out in Spanish or Canadian French.
    /// Hearing Spanish or French moves this to that language on its own.
    /// Clean vs. Jobsite register toggle applied to every Crew Talk helper.
    private var voiceModePicker: some View {
        Picker("Voice register", selection: $voiceModeRaw) {
            ForEach([SpanishVoiceMode.clean, SpanishVoiceMode.jobsite], id: \.rawValue) { mode in
                Text(mode.uiLabel).tag(mode.rawValue)
            }
        }
        .pickerStyle(.segmented)
        .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : 156)
        .accessibilityLabel("Voice register")
        .accessibilityHint("Switch between Clean and Jobsite language")
        .accessibilityIdentifier(CrewTalkAccessibilityID.voiceMode)
    }

    private var partnerLanguageRow: some View {
        HStack(spacing: 8) {
            Text("English →")
                .font(.system(.footnote, design: .rounded, weight: .semibold))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
                .fixedSize()
            Picker("English comes out in", selection: $partnerRaw) {
                ForEach(CrewTalkPartnerLanguage.allCases, id: \.rawValue) { language in
                    Text(language.compactLabel).tag(language.rawValue)
                        .accessibilityLabel(language.uiLabel)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 140)
            .accessibilityIdentifier(CrewTalkAccessibilityID.partnerLanguage)
            Spacer(minLength: 0)
        }
    }

    private var advancedCard: some View {
        ResultCard(title: "Advanced") {
            CrewTalkOnlineToggle()
            Text(endpointHint)
                .font(Theme.TypeRole.help)
                .foregroundStyle(Theme.muted)
            TextField("Your own translation server (https://…)", text: $customEndpoint)
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
            SecureField("Token for that server", text: $apiToken)
                .textFieldStyle(.roundedBorder)
            Text("Most people leave these blank. The token goes only to the server you enter, never to Beckify.")
                .font(Theme.TypeRole.help)
                .foregroundStyle(Theme.muted)
            Button {
                let phrase = SpanishTranslatorAPI.nextRandomTestPhrase(
                    direction: direction,
                    excluding: lastTestPhrase
                )
                lastTestPhrase = phrase
                typedLine = phrase
                translate(phrase)
            } label: {
                Label("Test with a random phrase", systemImage: "shuffle")
                    .frame(maxWidth: .infinity, minHeight: Theme.touchTarget)
            }
            .buttonStyle(.bordered)
            .disabled(engine.isBusyForNewInput)
            .accessibilityIdentifier("spanishTranslator.testRandom")
        }
    }

    private var endpointHint: String {
        if CrewTalkOnlineConsent.parse(onlineRaw) == .declined {
            return CrewTalkOnlineConsent.switchHelp
        }
        if SpanishTranslatorAPI.translateURL(customEndpoint: customEndpoint) != nil,
           BeckifyVisionAPI.httpsBase(customEndpoint) != nil {
            return "Lines go to the server you entered."
        }
        return "Lines go to api.beckify.com, then to OpenAI to translate and ElevenLabs to say out loud. Apple’s translation and the phone’s own voice take over if it is out of reach."
    }
}

private struct CrewTalkLayoutHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

// MARK: - On-device Translation (iOS 18+)

extension View {
    /// Triggers Apple TranslationSession when `requestID` increments (API fallback path).
    @ViewBuilder
    func spanishOnDeviceTranslation(
        requestID: UInt64,
        sourceText: String,
        direction: SpanishTranslateDirection,
        onResult: @escaping (Result<(text: String, sourceLanguageID: String, targetLanguageID: String), Error>) -> Void
    ) -> some View {
        if #available(iOS 18.0, *) {
            modifier(
                SpanishOnDeviceTranslationModifier(
                    requestID: requestID,
                    sourceText: sourceText,
                    direction: direction,
                    onResult: onResult
                )
            )
        } else {
            self
        }
    }
}

@available(iOS 18.0, *)
private struct SpanishOnDeviceTranslationModifier: ViewModifier {
    let requestID: UInt64
    let sourceText: String
    let direction: SpanishTranslateDirection
    let onResult: (Result<(text: String, sourceLanguageID: String, targetLanguageID: String), Error>) -> Void

    @State private var configuration: TranslationSession.Configuration?
    @State private var activeSourceID = "en"
    @State private var activeTargetID = "es"

    func body(content: Content) -> some View {
        content
            .translationTask(configuration) { session in
                let source = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !source.isEmpty else { return }
                let sourceID = activeSourceID
                let targetID = activeTargetID
                let emptyNoun = Self.languageNoun(targetID)
                do {
                    try await session.prepareTranslation()
                    let response = try await session.translate(source)
                    let translated = response.targetText.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !translated.isEmpty else {
                        await MainActor.run {
                            onResult(.failure(
                                NSError(
                                    domain: "BeckifySpanishTranslator",
                                    code: 1,
                                    userInfo: [NSLocalizedDescriptionKey: "On-device translation returned empty \(emptyNoun)."]
                                )
                            ))
                        }
                        return
                    }
                    await MainActor.run {
                        onResult(.success((text: translated, sourceLanguageID: sourceID, targetLanguageID: targetID)))
                    }
                } catch {
                    await MainActor.run {
                        onResult(.failure(error))
                    }
                }
            }
            .onChange(of: requestID) { _, newID in
                guard newID > 0 else { return }
                let armedDirection = direction
                Task { @MainActor in
                    await armConfiguration(direction: armedDirection)
                }
            }
    }

    /// "English", "French", or "Spanish" for error text.
    private static func languageNoun(_ targetID: String) -> String {
        let folded = targetID.lowercased()
        if folded.hasPrefix("en") { return "English" }
        if folded.hasPrefix("fr") { return "French" }
        return "Spanish"
    }

    @MainActor
    private func armConfiguration(direction: SpanishTranslateDirection) async {
        let pair = await Self.preferredPair(direction: direction)
        activeSourceID = pair.sourceID
        activeTargetID = pair.targetID
        let source = Locale.Language(identifier: pair.sourceID)
        let target = Locale.Language(identifier: pair.targetID)
        if var config = configuration {
            config.source = source
            config.target = target
            config.invalidate()
            configuration = config
        } else {
            configuration = TranslationSession.Configuration(source: source, target: target)
        }
    }

    /// Prefer an installed pair for this direction. English → Spanish stays en → es-*.
    /// Spanish → English tries es-US / es-MX / es → en-US / en. French → English tries fr-CA / fr → en-US / en.
    private static func preferredPair(direction: SpanishTranslateDirection) async -> (sourceID: String, targetID: String) {
        let availability = LanguageAvailability()
        let candidates = SpanishTranslatorAPI.appleTranslationCandidates(direction: direction)
        for sourceID in candidates.sources {
            for targetID in candidates.targets {
                let status = await availability.status(
                    from: Locale.Language(identifier: sourceID),
                    to: Locale.Language(identifier: targetID)
                )
                switch status {
                case .installed, .supported:
                    return (sourceID, targetID)
                default:
                    continue
                }
            }
        }
        return (candidates.sources.first ?? "en", candidates.targets.first ?? "es")
    }
}

// MARK: - Engine

@MainActor
final class SpanishTranslatorEngine: NSObject, ObservableObject {
    /// Distinct visible phases (PR1). Never label `.playing` before audio actually starts.
    enum Phase: Equatable {
        case ready
        case listening
        case finishingTranscript
        case translating
        case preparingVoice
        case playing
        case cancelled
        case failed
    }

    @Published var phase: Phase = .ready
    @Published var englishText = ""
    @Published var spanishText = ""
    @Published var dialectLabel = ""
    @Published var engineLabel = ""
    @Published var voiceNote = ""
    @Published private(set) var translatedAudioURL: URL?
    /// Helper + line the saved recording belongs to, so Make clip never pairs one helper's
    /// sprite with another's voice.
    private(set) var translatedAudioCrew: CrewTalkMember?
    private(set) var translatedAudioLine: String?
    private var pendingSpeakLine: String?
    @Published private(set) var audioCopyNotice: String?

    func copyTranslatedAudio() {
        guard let url = translatedAudioURL else { return }
        do {
            let data = try Data(contentsOf: url)
            UIPasteboard.general.setItems([[(UTType(filenameExtension: url.pathExtension) ?? .audio).identifier: data]])
            audioCopyNotice = "Audio copied. Open Messages and paste. If Paste isn’t available, use Share Audio."
        } catch {
            audioCopyNotice = "Couldn’t copy the recording. Try Speak again to generate a new recording."
        }
    }
    /// True only while preparing neural/device voice — not while Playing.
    @Published var isPreparingSpeak = false
    /// Elapsed seconds in `.preparingVoice` for “Still preparing…” copy.
    @Published var preparingElapsedSeconds: Int = 0
    @Published var errorMessage: String?
    @Published var statusLabel = SpanishTranslatorAPI.statusReady
    /// Incremented to ask the view for an on-device TranslationSession pass.
    @Published var onDeviceRequestID: UInt64 = 0
    /// Source snapshot for the in-flight on-device request (English or Spanish).
    @Published var pendingOnDeviceSource = ""
    /// Direction captured when the on-device request was armed.
    @Published var onDeviceDirection: SpanishTranslateDirection = .englishToSpanish
    /// Active Clean / Jobsite register for translate wording (set from the view).
    private(set) var voiceMode: SpanishVoiceMode = .jobsite
    /// Person on screen. Their ElevenLabs voice speaks.
    private(set) var crew: CrewTalkMember = .titoSolano
    /// English → Spanish by default. Recreated speech recognizer follows this.
    private(set) var direction: SpanishTranslateDirection = .englishToSpanish

    // MARK: Auto-detect state
    /// Which language English comes out in. Hearing Spanish or French moves it.
    private(set) var partnerLanguage: CrewTalkPartnerLanguage = .spanish
    /// Remembered helper per output language, sent as englishCrew / spanishCrew / frenchCrew.
    private(set) var autoRoster = CrewTalkAutoRosterState()
    /// The concrete direction the last Auto-detect turn resolved to. Nil until something is heard.
    @Published private(set) var resolvedDirection: SpanishTranslateDirection?
    /// "Detected: FR → EN" for the last Auto-detect result.
    @Published private(set) var detectedBadge: String?
    /// What was said or typed in Auto, before its language is known.
    @Published private(set) var autoSourceText = ""
    /// Bumped each time Auto-detect resolves a language, so the view can follow the partner and helper.
    @Published private(set) var autoResolutionID: UInt64 = 0
    private(set) var autoResolvedPartner: CrewTalkPartnerLanguage?
    private var autoRecorder: AVAudioRecorder?
    private var autoRecordingURL: URL?
    private var autoTimeoutTask: Task<Void, Never>?
    private var autoTranscribeTask: Task<Void, Never>?
    private var pendingAutoOffline: (detected: String, direction: SpanishTranslateDirection)?

    /// The direction text slots, dock lines, and voices follow: the manual direction, or Auto's resolved one.
    var effectiveDirection: SpanishTranslateDirection {
        direction.isAuto ? (resolvedDirection ?? partnerLanguage.englishDirection) : direction
    }

    private var speechRecognizer: SFSpeechRecognizer?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let audioEngine = AVAudioEngine()
    private let synthesizer = AVSpeechSynthesizer()
    private var audioExporter: TranslatorAudioExporter?
    private var audioPlayer: AVAudioPlayer?
    private var activePlayerID: ObjectIdentifier?
    private var selectedVoice: AVSpeechSynthesisVoice?
    private var pendingCustomEndpoint = ""
    private var pendingToken = ""
    private var lastSuccessStatus = ""
    private var speakGeneration: UInt64 = 0
    private var speakTask: Task<Void, Never>?
    private var translateTask: Task<Void, Never>?
    private var preparingTicker: Task<Void, Never>?
    private var lastTTSModel = CrewTalkMember.speakModel
    private var lastTTSVoice = CrewTalkMember.titoSolano.voiceID
    private var lastAPIError: String?
    private var translateGeneration: UInt64 = 0
    private var onDeviceGeneration: UInt64 = 0
    /// Bumped when direction changes or a new listen starts so a late recognition
    /// callback cannot write text for the wrong locale.
    private var listenToken: UInt64 = 0
    /// Whole-turn identity. Snapshot mode/direction at start of each turn.
    private var turnID: UInt64 = 0
    private var turnDirection: SpanishTranslateDirection = .englishToSpanish
    private var turnVoiceMode: SpanishVoiceMode = .jobsite
    private var turnCrew: CrewTalkMember = .titoSolano
    /// When false, cancelled cloud speak must not fall through to Apple TTS.
    private var allowAppleSpeakFallback = true

    var isBusyForNewInput: Bool {
        switch phase {
        case .listening, .finishingTranscript, .translating:
            return true
        case .ready, .preparingVoice, .playing, .cancelled, .failed:
            return false
        }
    }

    var canCancelInFlight: Bool {
        switch phase {
        case .finishingTranscript, .translating, .preparingVoice, .playing:
            return true
        case .ready, .listening, .cancelled, .failed:
            return false
        }
    }

    var canSpeakWithDeviceVoice: Bool {
        !resultText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && phase == .preparingVoice
    }

    /// Feedback beside primary actions (spinner row).
    var actionFeedbackLabel: String {
        switch phase {
        case .listening:
            return statusLabel
        case .finishingTranscript:
            return SpanishTranslatorAPI.statusFinishingTranscript
        case .translating:
            return statusLabel
        case .preparingVoice:
            return SpanishTranslatorAPI.preparingVoiceStatus(elapsedSeconds: preparingElapsedSeconds)
        case .playing:
            return SpanishTranslatorAPI.statusPlaying
        case .cancelled:
            return SpanishTranslatorAPI.statusCancelled
        case .failed:
            return statusLabel
        case .ready:
            return statusLabel
        }
    }

    override init() {
        super.init()
        synthesizer.delegate = self
        rebuildSpeechRecognizer()
        snapCrewToRoster()
        refreshVoice()
    }

    /// Tito is not offered on Spanish → English, and English helpers are not offered the other way.
    private func snapCrewToRoster() {
        // Auto keeps a helper per language; the view always hands a valid one.
        guard !direction.isAuto else { return }
        let roster = CrewTalkMember.roster(for: direction)
        if !roster.contains(crew) {
            crew = CrewTalkMember.defaultMember(for: direction)
        }
    }

    func applyVoiceMode(_ newMode: SpanishVoiceMode, invalidateInFlight: Bool) {
        let changed = voiceMode != newMode
        voiceMode = newMode
        if changed, invalidateInFlight {
            invalidateOutdatedWork(markCancelled: true)
        }
    }

    func applyCrew(_ newCrew: CrewTalkMember, invalidateInFlight: Bool) {
        let resolved: CrewTalkMember
        if direction.isAuto {
            resolved = newCrew
        } else {
            let roster = CrewTalkMember.roster(for: direction)
            resolved = roster.contains(newCrew) ? newCrew : CrewTalkMember.defaultMember(for: direction)
        }
        let changed = crew != resolved
        crew = resolved
        refreshVoice()
        if changed, invalidateInFlight {
            invalidateOutdatedWork(markCancelled: true)
        }
    }

    func applyAutoContext(partner: CrewTalkPartnerLanguage, roster: CrewTalkAutoRosterState) {
        partnerLanguage = partner
        autoRoster = roster
    }

    /// The person flipped English → ES/FR. Drop the last Auto result so the screen follows the new partner.
    func resetAutoResolution() {
        guard direction.isAuto else { return }
        invalidateOutdatedWork(markCancelled: true)
        resolvedDirection = nil
        detectedBadge = nil
        autoSourceText = ""
        pendingAutoOffline = nil
        englishText = ""
        spanishText = ""
        dialectLabel = ""
        engineLabel = ""
        errorMessage = nil
        lastSuccessStatus = ""
        lastAPIError = nil
        phase = .ready
        statusLabel = SpanishTranslatorAPI.statusReady
        refreshVoice()
    }

    /// Switch direction. Stops the mic and any in-flight translate/speak so a flip
    /// cannot finish against the previous locale.
    func setDirection(_ newDirection: SpanishTranslateDirection) {
        if direction == newDirection {
            snapCrewToRoster()
            return
        }
        invalidateOutdatedWork(markCancelled: true)
        pendingOnDeviceSource = ""
        direction = newDirection
        resolvedDirection = nil
        detectedBadge = nil
        autoSourceText = ""
        pendingAutoOffline = nil
        englishText = ""
        spanishText = ""
        dialectLabel = ""
        engineLabel = ""
        errorMessage = nil
        lastSuccessStatus = ""
        lastAPIError = nil
        phase = .ready
        statusLabel = SpanishTranslatorAPI.statusReady
        rebuildSpeechRecognizer()
        snapCrewToRoster()
        refreshVoice()
    }

    /// Cancel translate + speak for leave/background/mode flip/new turn.
    /// Never triggers Apple fallback speech.
    func invalidateOutdatedWork(markCancelled: Bool) {
        allowAppleSpeakFallback = false
        beginNewTurn(snapshotFromCurrent: true)
        stopListeningInternal()
        cancelSpeakPipeline(silence: true)
        translateTask?.cancel()
        translateTask = nil
        pendingOnDeviceSource = ""
        onDeviceGeneration = 0
        stopPreparingTicker()
        isPreparingSpeak = false
        preparingElapsedSeconds = 0
        if markCancelled {
            switch phase {
            case .listening, .finishingTranscript, .translating, .preparingVoice, .playing:
                phase = .cancelled
                statusLabel = SpanishTranslatorAPI.statusCancelled
            default:
                break
            }
        }
    }

    /// User Cancel — abort in-flight work without Apple fallback.
    func cancelInFlightWork() {
        allowAppleSpeakFallback = false
        beginNewTurn(snapshotFromCurrent: true)
        stopListeningInternal()
        cancelSpeakPipeline(silence: true)
        translateTask?.cancel()
        translateTask = nil
        pendingOnDeviceSource = ""
        onDeviceGeneration = 0
        stopPreparingTicker()
        isPreparingSpeak = false
        preparingElapsedSeconds = 0
        phase = .cancelled
        statusLabel = SpanishTranslatorAPI.statusCancelled
        errorMessage = nil
    }

    /// Stop silences playback / prep promptly (no Apple fallback).
    func stopPlayback() {
        allowAppleSpeakFallback = false
        cancelSpeakPipeline(silence: true)
        stopPreparingTicker()
        isPreparingSpeak = false
        preparingElapsedSeconds = 0
        if phase == .preparingVoice || phase == .playing {
            phase = .ready
            statusLabel = lastSuccessStatus.isEmpty ? SpanishTranslatorAPI.statusReady : lastSuccessStatus
        }
    }

    func startListening(customEndpoint: String = "", token: String = "") {
        pendingCustomEndpoint = customEndpoint
        pendingToken = token
        errorMessage = nil
        allowAppleSpeakFallback = false
        beginNewTurn(snapshotFromCurrent: true)
        cancelSpeakPipeline(silence: true)
        translateTask?.cancel()
        translateTask = nil
        if direction.isAuto {
            // Auto records a short clip for cloud transcription instead of live on-device dictation.
            englishText = ""
            spanishText = ""
            autoSourceText = ""
            detectedBadge = nil
            dialectLabel = ""
            engineLabel = ""
            lastSuccessStatus = ""
            lastAPIError = nil
            requestAutoRecordingPermission()
            return
        }
        if direction.listensInOtherLanguage {
            englishText = ""
        } else {
            spanishText = ""
        }
        dialectLabel = ""
        engineLabel = ""
        lastSuccessStatus = ""
        lastAPIError = nil

        SFSpeechRecognizer.requestAuthorization { [weak self] auth in
            Task { @MainActor in
                guard let self else { return }
                switch auth {
                case .authorized:
                    self.beginRecognition()
                case .denied, .restricted:
                    self.phase = .failed
                    self.statusLabel = "Speech recognition blocked"
                    self.errorMessage = "Enable Speech Recognition for Beckify in Settings."
                case .notDetermined:
                    self.phase = .failed
                    self.statusLabel = "Speech recognition needed"
                    self.errorMessage = "Allow Speech Recognition when prompted."
                @unknown default:
                    self.phase = .failed
                    self.statusLabel = "Speech recognition unavailable"
                }
            }
        }
    }

    func stopListening(translateAfter: Bool) {
        if direction.isAuto, autoRecorder != nil {
            finishAutoRecording(translateAfter: translateAfter)
            return
        }
        let source = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        stopListeningInternal()
        if translateAfter, !source.isEmpty {
            phase = .finishingTranscript
            statusLabel = SpanishTranslatorAPI.statusFinishingTranscript
            let endpoint = pendingCustomEndpoint
            let token = pendingToken
            // Yield so Finishing transcript can paint before Translating.
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 150_000_000)
                guard self.phase == .finishingTranscript else { return }
                self.translateText(source, customEndpoint: endpoint, token: token)
            }
        } else if phase == .listening || phase == .finishingTranscript {
            phase = .ready
            statusLabel = source.isEmpty ? SpanishTranslatorAPI.statusReady : "Ready to translate"
        }
    }

    func translateText(_ raw: String, customEndpoint: String, token: String) {
        pendingCustomEndpoint = customEndpoint
        pendingToken = token
        let source = SpanishTranslatorAPI.clampSourceText(raw)
        guard !source.isEmpty else {
            errorMessage = SpanishTranslatorAPI.emptySourceMessage(direction: direction)
            return
        }

        allowAppleSpeakFallback = false
        beginNewTurn(snapshotFromCurrent: true)
        cancelSpeakPipeline(silence: true)
        translateTask?.cancel()

        let snapshotDirection = turnDirection
        let snapshotMode = turnVoiceMode
        let snapshotCrew = turnCrew
        let snapshotPartner = partnerLanguage
        let snapshotRoster = autoRoster
        let generation = translateGeneration
        pendingAutoOffline = nil

        if snapshotDirection.isAuto {
            // The language is unknown until the server answers; the answer fills the right slots.
            autoSourceText = source
            detectedBadge = nil
            englishText = ""
            spanishText = ""
        } else if snapshotDirection.listensInOtherLanguage {
            spanishText = source
            englishText = ""
        } else {
            englishText = source
            spanishText = ""
        }
        phase = .translating
        statusLabel = SpanishTranslatorAPI.statusTranslating
        errorMessage = nil
        engineLabel = "Beckify AI…"
        lastAPIError = nil

        guard BeckifyAIClient.crewTalkConsent.allowsUpload else {
            beginOnDeviceFallback(source: source, apiError: "", turn: generation, direction: snapshotDirection)
            return
        }

        translateTask = Task { [weak self] in
            guard let self else { return }
            do {
                let draft = try await Self.postTranslate(
                    text: source,
                    customEndpoint: customEndpoint,
                    token: token,
                    voiceMode: SpanishTranslatorAPI.translateVoiceMode(
                        requested: snapshotMode,
                        crew: snapshotDirection.isAuto
                            ? snapshotRoster.member(for: .auto, partnerLanguage: snapshotPartner)
                            : snapshotCrew
                    ),
                    direction: snapshotDirection,
                    crew: snapshotCrew,
                    partner: snapshotPartner,
                    roster: snapshotRoster
                )
                try Task.checkCancellation()
                guard generation == self.translateGeneration, self.turnID == generation else { return }
                self.finishWithDraft(draft, successStatus: SpanishTranslatorAPI.statusViaBeckifyAI, turn: generation)
            } catch is CancellationError {
                guard generation == self.translateGeneration else { return }
                // Cancel path already set phase when user cancelled.
            } catch {
                guard generation == self.translateGeneration, generation == self.turnID else { return }
                let message = (error as? LocalizedError)?.errorDescription
                    ?? error.localizedDescription
                let status = (error as? VisionHTTPError)?.status ?? 0
                self.lastAPIError = message

                if SpanishTranslatorAPI.shouldAttemptOnDeviceFallback(httpStatus: status) {
                    self.beginOnDeviceFallback(source: source, apiError: message, turn: generation, direction: snapshotDirection)
                } else {
                    self.phase = .failed
                    self.statusLabel = SpanishTranslatorAPI.statusFailed
                    self.engineLabel = ""
                    self.errorMessage = message
                }
            }
        }
    }

    func handleOnDeviceResult(_ result: Result<(text: String, sourceLanguageID: String, targetLanguageID: String), Error>) {
        guard onDeviceGeneration == translateGeneration, onDeviceGeneration != 0, onDeviceGeneration == turnID else { return }
        let turn = onDeviceGeneration
        switch result {
        case .success(let payload):
            var draft = SpanishTranslatorAPI.appleOnDeviceDraft(
                translation: payload.text,
                sourceText: pendingOnDeviceSource.isEmpty ? sourceText : pendingOnDeviceSource,
                targetLanguageID: payload.targetLanguageID,
                sourceLanguageID: payload.sourceLanguageID
            )
            if let auto = pendingAutoOffline {
                // Offline Auto-detect: keep the "Detected: XX → YY" badge from Apple's language ID.
                draft.autoDetected = true
                draft.detectedSource = auto.detected
                draft.resolvedDirection = auto.direction
                pendingAutoOffline = nil
            }
            if let api = lastAPIError, !api.isEmpty {
                errorMessage = "Online translation isn’t available, so this is Apple’s translation. (\(api))"
            } else {
                errorMessage = nil
            }
            finishWithDraft(draft, successStatus: SpanishTranslatorAPI.statusOnDevice, turn: turn)
        case .failure(let error):
            pendingAutoOffline = nil
            phase = .failed
            statusLabel = SpanishTranslatorAPI.statusFailed
            engineLabel = ""
            errorMessage = SpanishTranslatorAPI.bothPathsFailedMessage(
                apiError: lastAPIError,
                onDeviceError: (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            )
            pendingOnDeviceSource = ""
        }
    }

    func speakResultAgain() {
        speakDockAnswer(currentLineToSpeak(), language: currentSpeakLanguage())
    }

    /// Speak the dialect / other-language / rewritten line, never the raw field.
    func speakDockAnswer(_ text: String, language: String? = nil) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        // Snapshot the person on screen. A Speak tap is not a translate turn,
        // and turnCrew would otherwise stay the last translation's helper.
        turnCrew = crew
        turnDirection = effectiveDirection
        turnVoiceMode = voiceMode
        speakResult(trimmed, preferNeural: true, language: language)
    }

    private func currentDockSpokenAnswer() -> String {
        SpanishTranslatorAPI.spokenAnswerForDock(
            crew: crew,
            direction: effectiveDirection,
            english: englishText,
            spanish: spanishText,
            fallback: resultText
        )
    }

    private func currentLineToSpeak() -> String {
        SpanishTranslatorAPI.lineToSpeak(
            crew: crew,
            direction: effectiveDirection,
            english: englishText,
            spanish: spanishText,
            fallback: resultText
        )
    }

    private func currentSpeakLanguage() -> String {
        crew.speakLanguage
    }

    /// Optional: once translation text is ready, cancel cloud speak and use Apple now.
    func speakNowWithDeviceVoice() {
        let text = currentLineToSpeak()
        guard !text.isEmpty else { return }
        allowAppleSpeakFallback = true
        turnCrew = crew
        turnDirection = effectiveDirection
        turnVoiceMode = voiceMode
        cancelSpeakPipeline(silence: true)
        let generation = speakGeneration
        let turn = turnID
        startPreparingTicker(turn: turn)
        phase = .preparingVoice
        isPreparingSpeak = true
        preparingElapsedSeconds = 0
        statusLabel = SpanishTranslatorAPI.statusPreparingVoice
        let apple = SpanishTranslatorAPI.appleVoiceLocale(speakLanguage: currentSpeakLanguage())
        speakWithAppleFallback(SpanishTranslatorAPI.clampSpeakText(text), turn: turn, speakGen: generation, language: apple)
    }

    /// Legacy name used by older call sites; silences without Apple fallback.
    func stopSpeaking() {
        allowAppleSpeakFallback = false
        cancelSpeakPipeline(silence: true)
        stopPreparingTicker()
        isPreparingSpeak = false
        preparingElapsedSeconds = 0
    }

    private func beginNewTurn(snapshotFromCurrent: Bool) {
        translatedAudioURL = nil
        audioCopyNotice = nil
        turnID &+= 1
        translateGeneration = turnID
        listenToken = turnID
        // Speak counter only moves forward (may run ahead of turnID).
        speakGeneration &+= 1
        if snapshotFromCurrent {
            turnDirection = direction
            turnVoiceMode = voiceMode
            turnCrew = crew
        }
    }

    private func stopListeningInternal() {
        autoTranscribeTask?.cancel()
        autoTranscribeTask = nil
        discardAutoRecording()
        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
    }

    private func cancelSpeakPipeline(silence: Bool) {
        speakGeneration &+= 1
        audioExporter?.cancel()
        audioExporter = nil
        speakTask?.cancel()
        speakTask = nil
        if silence {
            if synthesizer.isSpeaking {
                synthesizer.stopSpeaking(at: .immediate)
            }
            if let player = audioPlayer {
                if player.isPlaying { player.stop() }
            }
            audioPlayer = nil
            activePlayerID = nil
        }
    }

    private func beginOnDeviceFallback(
        source: String,
        apiError: String,
        turn: UInt64,
        direction: SpanishTranslateDirection
    ) {
        if #available(iOS 18.0, *) {
            var armedDirection = direction
            if direction.isAuto {
                // Offline Auto-detect: Apple's on-device language ID picks the concrete direction.
                let detected = Self.detectLanguageOffline(source)
                armedDirection = SpanishTranslateDirection.auto.resolvedDirection(
                    detectedSource: detected,
                    partnerLanguage: partnerLanguage
                )
                pendingAutoOffline = (detected: detected, direction: armedDirection)
            }
            phase = .translating
            statusLabel = "Translating on device…"
            engineLabel = "Apple Translation…"
            onDeviceDirection = armedDirection
            pendingOnDeviceSource = source
            onDeviceGeneration = turn
            onDeviceRequestID &+= 1
        } else {
            phase = .failed
            statusLabel = SpanishTranslatorAPI.statusFailed
            engineLabel = ""
            errorMessage = SpanishTranslatorAPI.onDeviceUnavailableMessage(apiError: apiError)
        }
    }

    private func finishWithDraft(_ draft: SpanishTranslationDraft, successStatus: String, turn: UInt64) {
        guard turn == turnID, turn == translateGeneration else { return }
        // Auto-detect: switch to the language it heard, and that language's helper, before anything is spoken.
        if turnDirection.isAuto { adoptAutoResolution(draft) }
        // Show translated text immediately while voice still prepares.
        applyDraft(draft)
        lastSuccessStatus = successStatus
        statusLabel = successStatus
        pendingOnDeviceSource = ""
        // Empty Tito rewrite must not leave phase on .translating.
        // Prefer the dock line, then the API translation, else go ready.
        switch SpanishTranslatorAPI.finishSpeakAfterDraft(
            crew: turnCrew,
            direction: turnDirection,
            english: englishText,
            spanish: spanishText,
            draftTranslation: draft.translation
        ) {
        case .ready:
            phase = .ready
            isPreparingSpeak = false
            preparingElapsedSeconds = 0
        case .speak(let spoken):
            speakResult(spoken, preferNeural: true, language: turnCrew.speakLanguage)
        }
    }

    private var sourceText: String {
        effectiveDirection.listensInOtherLanguage ? spanishText : englishText
    }

    private var resultText: String {
        effectiveDirection.listensInOtherLanguage ? englishText : spanishText
    }

    /// Resolve Auto-detect to a concrete direction and switch the on-screen helper, partner, and voice to it.
    private func adoptAutoResolution(_ draft: SpanishTranslationDraft) {
        let concrete: SpanishTranslateDirection
        if let resolved = draft.resolvedDirection, !resolved.isAuto {
            concrete = resolved
        } else {
            concrete = SpanishTranslateDirection.auto.resolvedDirection(
                detectedSource: draft.detectedSource ?? draft.sourceLanguage,
                partnerLanguage: partnerLanguage
            )
        }
        autoResolvedPartner = CrewTalkPartnerLanguage.fromDetectedSource(concrete.sourceLanguage)
        if let partner = autoResolvedPartner { partnerLanguage = partner }
        let member = autoRoster.member(
            resolvedCrew: draft.resolvedCrew ?? draft.personaCrew,
            direction: concrete,
            partnerLanguage: partnerLanguage
        )
        resolvedDirection = concrete
        turnDirection = concrete
        crew = member
        turnCrew = member
        refreshVoice()
        autoResolutionID &+= 1
    }

    private func applyDraft(_ draft: SpanishTranslationDraft) {
        let targetEnglish = draft.resultLanguageLabel == "English" || turnDirection.listensInOtherLanguage
        detectedBadge = direction.isAuto ? draft.detectedDirectionBadge : nil
        if targetEnglish {
            englishText = SpanishTranslatorAPI.englishResultLine(draft: draft, crew: turnCrew)
            if spanishText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                spanishText = draft.sourceText
            }
        } else {
            // "spanishText" is the other-language slot: Spanish or French (Mathieu / Steve).
            spanishText = draft.translation
            if englishText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                englishText = draft.sourceText
            }
        }
        dialectLabel = draft.displayDialect
        if draft.engine == "apple" {
            engineLabel = "Translated on device · Apple Translation"
        } else if !draft.provider.isEmpty {
            engineLabel = "Translated via Beckify AI · \(draft.provider)"
                + (draft.model.isEmpty ? "" : " · \(draft.model)")
        } else {
            engineLabel = "Translated via Beckify AI"
        }
    }

    private func rebuildSpeechRecognizer() {
        let available = SFSpeechRecognizer.supportedLocales().map(\.identifier)
        guard let id = SpanishTranslatorAPI.bestSpeechLocale(direction: direction, available: available) else {
            speechRecognizer = nil
            return
        }
        speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: id))
    }

    private func beginRecognition() {
        rebuildSpeechRecognizer()
        guard let speechRecognizer, speechRecognizer.isAvailable else {
            phase = .failed
            statusLabel = "Recognizer unavailable"
            errorMessage = SpanishTranslatorAPI.speechUnavailableMessage(direction: direction)
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            // allowBluetoothHFP not in Xcode 16.4 SDK; rename when CI upgrades.
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetooth])
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            try session.overrideOutputAudioPort(.speaker)
        } catch {
            phase = .failed
            statusLabel = "Audio session failed"
            errorMessage = error.localizedDescription
            return
        }

        recognitionTask?.cancel()
        recognitionTask = nil

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if speechRecognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }
        recognitionRequest = request

        let input = audioEngine.inputNode
        let format = input.outputFormat(forBus: 0)
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            self?.recognitionRequest?.append(buffer)
        }

        do {
            audioEngine.prepare()
            try audioEngine.start()
        } catch {
            phase = .failed
            statusLabel = "Mic failed"
            errorMessage = error.localizedDescription
            return
        }

        phase = .listening
        switch direction {
        case .spanishToEnglish: statusLabel = SpanishTranslatorAPI.statusListeningSpanish
        case .frenchToEnglish: statusLabel = SpanishTranslatorAPI.statusListeningFrench
        default: statusLabel = SpanishTranslatorAPI.statusListening
        }
        if direction.listensInOtherLanguage {
            spanishText = ""
        } else {
            englishText = ""
        }
        let token = listenToken
        let listenDirection = turnDirection
        let turn = turnID

        recognitionTask = speechRecognizer.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor in
                guard let self else { return }
                guard self.listenToken == token, self.turnID == turn, self.direction == listenDirection else { return }
                if let result {
                    let heard = result.bestTranscription.formattedString
                    if self.direction.listensInOtherLanguage {
                        self.spanishText = heard
                    } else {
                        self.englishText = heard
                    }
                }
                if let error, self.phase == .listening {
                    let ns = error as NSError
                    if ns.domain == "kAFAssistantErrorDomain", ns.code == 1110 { return }
                    if !self.sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return }
                    self.errorMessage = error.localizedDescription
                }
            }
        }
    }

    // MARK: - Auto-detect recording

    /// Offline language ID for typed Auto-detect text. English is the default; Spanish and French switch the direction.
    private static func detectLanguageOffline(_ text: String) -> String {
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = [.english, .spanish, .french]
        recognizer.processString(text)
        switch recognizer.dominantLanguage {
        case .spanish: return "es"
        case .french: return "fr"
        default: return "en"
        }
    }

    private func requestAutoRecordingPermission() {
        let turn = turnID
        AVAudioApplication.requestRecordPermission { [weak self] granted in
            Task { @MainActor in
                guard let self, self.turnID == turn else { return }
                if granted {
                    self.beginAutoRecording()
                } else {
                    self.phase = .failed
                    self.statusLabel = "Microphone blocked"
                    self.errorMessage = "Enable the Microphone for Beckify in Settings, or type the line."
                }
            }
        }
    }

    /// 16 kHz mono AAC in the temporary directory. The file is deleted as soon as it is read or abandoned.
    private func beginAutoRecording() {
        discardAutoRecording()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("crewtalk-auto-\(UUID().uuidString).m4a")
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 16_000.0,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue,
                AVEncoderBitRateKey: 32_000,
            ]
            let recorder = try AVAudioRecorder(url: url, settings: settings)
            guard recorder.prepareToRecord(), recorder.record() else {
                try? FileManager.default.removeItem(at: url)
                deactivateRecordingSession()
                phase = .failed
                statusLabel = "Mic failed"
                errorMessage = SpanishTranslatorAPI.speechUnavailableMessage(direction: .auto)
                return
            }
            autoRecorder = recorder
            autoRecordingURL = url
        } catch {
            deactivateRecordingSession()
            phase = .failed
            statusLabel = "Audio session failed"
            errorMessage = error.localizedDescription
            return
        }
        phase = .listening
        statusLabel = SpanishTranslatorAPI.statusListeningAuto
        let turn = turnID
        autoTimeoutTask?.cancel()
        autoTimeoutTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(SpanishTranslatorAPI.autoRecordMaxSeconds) * 1_000_000_000)
            guard !Task.isCancelled, let self, self.turnID == turn, self.phase == .listening else { return }
            self.stopListening(translateAfter: true)
        }
    }

    /// Stops the recorder, reads the clip, and deletes the file right away.
    private func takeAutoRecordingClip() -> Data? {
        autoTimeoutTask?.cancel()
        autoTimeoutTask = nil
        let recorder = autoRecorder
        let url = autoRecordingURL
        autoRecorder = nil
        autoRecordingURL = nil
        recorder?.stop()
        deactivateRecordingSession()
        guard let url else { return nil }
        defer { try? FileManager.default.removeItem(at: url) }
        return try? Data(contentsOf: url)
    }

    /// Abandon a recording without sending it.
    private func discardAutoRecording() {
        autoTimeoutTask?.cancel()
        autoTimeoutTask = nil
        guard autoRecorder != nil || autoRecordingURL != nil else { return }
        autoRecorder?.stop()
        autoRecorder = nil
        if let url = autoRecordingURL { try? FileManager.default.removeItem(at: url) }
        autoRecordingURL = nil
        deactivateRecordingSession()
    }

    /// Release the record session so Speak can take the loud playback session back.
    private func deactivateRecordingSession() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func finishAutoRecording(translateAfter: Bool) {
        let clip = takeAutoRecordingClip()
        guard translateAfter else {
            phase = .ready
            statusLabel = SpanishTranslatorAPI.statusReady
            return
        }
        guard let clip, clip.count >= SpanishTranslatorAPI.autoRecordMinBytes else {
            phase = .failed
            statusLabel = SpanishTranslatorAPI.statusTranscribeFailed
            errorMessage = "No speech was heard in the recording." + SpanishTranslatorAPI.autoTranscribeRetryHint
            return
        }
        guard clip.count <= SpanishTranslatorAPI.maxTranscribeAudioBytes else {
            phase = .failed
            statusLabel = SpanishTranslatorAPI.statusTranscribeFailed
            errorMessage = "That recording was too long." + SpanishTranslatorAPI.autoTranscribeRetryHint
            return
        }
        phase = .finishingTranscript
        statusLabel = SpanishTranslatorAPI.statusTranscribing
        let endpoint = pendingCustomEndpoint
        let token = pendingToken
        let turn = turnID
        let partner = partnerLanguage
        let audioBase64 = clip.base64EncodedString()
        autoTranscribeTask?.cancel()
        autoTranscribeTask = Task { [weak self] in
            guard let self else { return }
            do {
                // Without permission this throws before anything is sent, and the phone writes the words out below.
                let text = try await Self.postTranscribe(audioBase64: audioBase64, customEndpoint: endpoint, token: token)
                try Task.checkCancellation()
                guard turn == self.turnID, self.phase == .finishingTranscript else { return }
                self.autoTranscribeTask = nil
                self.translateText(text, customEndpoint: endpoint, token: token)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, turn == self.turnID, self.phase == .finishingTranscript else { return }
                // Cloud transcription failed (offline, timeout, or non-2xx): fall back to on-device
                // SFSpeechRecognizer on the recorded clip, then let translateText handle offline
                // language detection (NLLanguageRecognizer) and Apple Translation.
                if let offlineText = await Self.transcribeClipOnDevice(clip: clip, partner: partner),
                   !Task.isCancelled, turn == self.turnID, self.phase == .finishingTranscript {
                    self.autoTranscribeTask = nil
                    self.translateText(offlineText, customEndpoint: endpoint, token: token)
                    return
                }
                guard !Task.isCancelled, turn == self.turnID, self.phase == .finishingTranscript else { return }
                self.autoTranscribeTask = nil
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                self.phase = .failed
                self.statusLabel = SpanishTranslatorAPI.statusTranscribeFailed
                self.errorMessage = BeckifyAIClient.crewTalkConsent.allowsUpload
                    ? message + SpanishTranslatorAPI.autoTranscribeRetryHint
                    : "This phone couldn’t make out the words." + SpanishTranslatorAPI.autoTranscribeRetryHint
            }
        }
    }

    /// POSTs the short clip to `/api/translate/transcribe`. Nothing is kept server-side or on disk.
    private static func postTranscribe(audioBase64: String, customEndpoint: String, token: String) async throws -> String {
        guard let url = SpanishTranslatorAPI.transcribeURL(customEndpoint: customEndpoint) else {
            throw VisionHTTPError(
                status: 0,
                message: "Transcription needs an HTTPS endpoint. Leave the custom URL blank to use api.beckify.com."
            )
        }
        let body = try SpanishTranslatorAPI.transcribeRequestJSON(audioBase64: audioBase64)
        let auth = SpanishTranslatorAPI.authorizationToken(for: url, customEndpoint: customEndpoint, token: token)
        do {
            let payload = try await BeckifyAIClient.postJSON(url: url, body: body, bearerToken: auth, timeout: 40)
            guard let text = SpanishTranslatorAPI.normalizeTranscribeText(payload) else {
                throw VisionHTTPError(status: 422, message: "No speech was heard in the recording.")
            }
            return text
        } catch let error as VisionHTTPError {
            let message = SpanishTranslatorAPI.formatTranscribeError(
                status: error.status,
                message: error.message,
                endpoint: url.absoluteString
            )
            throw VisionHTTPError(status: error.status, message: message)
        }
    }

    /// On-device fallback when `/api/translate/transcribe` is unavailable or offline.
    /// Runs `SFSpeechURLRecognitionRequest` against the recorded clip for English and the
    /// active partner language, preferring on-device recognition and deleting the temp file right after.
    @MainActor
    private static func transcribeClipOnDevice(clip: Data, partner: CrewTalkPartnerLanguage) async -> String? {
        let status: SFSpeechRecognizerAuthorizationStatus
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized:
            status = .authorized
        case .notDetermined:
            status = await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { result in
                    continuation.resume(returning: result)
                }
            }
        default:
            return nil
        }
        guard status == .authorized, !Task.isCancelled else { return nil }

        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("crewtalk-offline-fallback-\(UUID().uuidString).m4a")
        do {
            try clip.write(to: tempURL, options: .atomic)
        } catch {
            return nil
        }
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let available = SFSpeechRecognizer.supportedLocales().map(\.identifier)
        let partnerDirection: SpanishTranslateDirection = partner == .french ? .frenchToEnglish : .spanishToEnglish
        let candidateDirections: [SpanishTranslateDirection] = [.englishToSpanish, partnerDirection]
        var localeIDs: [String] = []
        for dir in candidateDirections {
            if let id = SpanishTranslatorAPI.bestSpeechLocale(direction: dir, available: available),
               !localeIDs.contains(id) {
                localeIDs.append(id)
            }
        }

        var bestText: String?
        var bestConfidence: Float = -1
        for id in localeIDs {
            guard !Task.isCancelled else { return nil }
            if let candidate = await recognizeFileOnDevice(url: tempURL, localeID: id),
               !candidate.text.isEmpty {
                if bestText == nil || candidate.confidence > bestConfidence {
                    bestText = candidate.text
                    bestConfidence = candidate.confidence
                }
            }
        }
        return bestText
    }

    @MainActor
    private static func recognizeFileOnDevice(url: URL, localeID: String) async -> (text: String, confidence: Float)? {
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: localeID)),
              recognizer.isAvailable else {
            return nil
        }
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.shouldReportPartialResults = false
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }

        final class RecognitionBox: @unchecked Sendable {
            var task: SFSpeechRecognitionTask?
            var timeoutTask: Task<Void, Never>?
            var continuation: CheckedContinuation<(text: String, confidence: Float)?, Never>?
            var finished = false

            @MainActor
            func finish(_ value: (text: String, confidence: Float)?) {
                guard !finished else { return }
                finished = true
                timeoutTask?.cancel()
                timeoutTask = nil
                task?.cancel()
                task = nil
                let cont = continuation
                continuation = nil
                cont?.resume(returning: value)
            }
        }
        let box = RecognitionBox()

        return await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<(text: String, confidence: Float)?, Never>) in
                box.continuation = continuation
                if box.finished || Task.isCancelled {
                    box.finish(nil)
                    return
                }

                box.timeoutTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 10_000_000_000)
                    box.finish(nil)
                }

                box.task = recognizer.recognitionTask(with: request) { result, error in
                    let transcript = result?.bestTranscription.formattedString
                        .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    let isFinal = result?.isFinal ?? false
                    let confidence: Float = {
                        guard let segments = result?.bestTranscription.segments, !segments.isEmpty else { return 0 }
                        let total = segments.reduce(Float(0)) { $0 + $1.confidence }
                        return total / Float(segments.count)
                    }()
                    let hasError = error != nil
                    Task { @MainActor in
                        if isFinal || hasError {
                            box.finish(transcript.isEmpty ? nil : (transcript, confidence))
                        }
                    }
                }
            }
        } onCancel: {
            Task { @MainActor in
                box.finish(nil)
            }
        }
    }

    private func refreshVoice() {
        // Auto speaks whichever language the on-screen helper speaks.
        let family = direction.isAuto ? crew.speakLanguage : SpanishTranslatorAPI.speakLanguageForDirection(direction)
        let wantEnglish = family == "en"
        let wantFrench = family == "fr"
        let preferFemale = crew.prefersFemaleDeviceVoice
        func voiceScore(_ voice: AVSpeechSynthesisVoice, _ genderRaw: Int) -> Int {
            if wantEnglish {
                return SpanishTranslatorAPI.englishPlaybackVoiceScore(language: voice.language, genderRaw: genderRaw, qualityRaw: voice.quality.rawValue)
            }
            if wantFrench {
                return SpanishTranslatorAPI.frenchPlaybackVoiceScore(language: voice.language, genderRaw: genderRaw, qualityRaw: voice.quality.rawValue)
            }
            return SpanishTranslatorAPI.jobsiteVoiceScore(language: voice.language, genderRaw: genderRaw, qualityRaw: voice.quality.rawValue)
        }
        func genderForScore(_ raw: Int) -> Int {
            guard preferFemale else { return raw }
            if raw == 1 { return 2 }
            if raw == 2 { return 1 }
            return raw
        }
        let voices = AVSpeechSynthesisVoice.speechVoices().filter {
            if wantEnglish {
                return SpanishTranslatorAPI.englishVoiceScore(language: $0.language) >= 0
            }
            if wantFrench {
                return SpanishTranslatorAPI.frenchVoiceScore(language: $0.language) >= 0
            }
            return SpanishTranslatorAPI.spanishVoiceScore(language: $0.language) >= 0
        }
        let ranked = voices.sorted { lhs, rhs in
            let l = voiceScore(lhs, genderForScore(lhs.gender.rawValue))
            let r = voiceScore(rhs, genderForScore(rhs.gender.rawValue))
            if l != r { return l > r }
            return lhs.identifier < rhs.identifier
        }
        if wantEnglish {
            selectedVoice = ranked.first
                ?? AVSpeechSynthesisVoice(language: "en-US")
                ?? AVSpeechSynthesisVoice(language: "en-GB")
                ?? AVSpeechSynthesisVoice(language: "en")
        } else if wantFrench {
            selectedVoice = ranked.first
                ?? AVSpeechSynthesisVoice(language: "fr-CA")
                ?? AVSpeechSynthesisVoice(language: "fr-FR")
                ?? AVSpeechSynthesisVoice(language: "fr")
        } else {
            selectedVoice = ranked.first
                ?? AVSpeechSynthesisVoice(language: "es-US")
                ?? AVSpeechSynthesisVoice(language: "es-MX")
                ?? AVSpeechSynthesisVoice(language: "es-ES")
        }

        let genderLabel: String
        if let gender = selectedVoice?.gender {
            switch gender {
            case .male: genderLabel = "male"
            case .female: genderLabel = "female"
            case .unspecified: genderLabel = "unspecified"
            @unknown default: genderLabel = "unspecified"
            }
        } else {
            genderLabel = "unspecified"
        }
        if wantEnglish {
            voiceNote = SpanishTranslatorAPI.englishVoiceFallbackNote(
                selectedLanguage: selectedVoice?.language,
                genderLabel: genderLabel,
                voiceName: selectedVoice?.name
            )
        } else if wantFrench {
            voiceNote = SpanishTranslatorAPI.frenchVoiceFallbackNote(
                selectedLanguage: selectedVoice?.language,
                genderLabel: genderLabel,
                voiceName: selectedVoice?.name
            )
        } else {
            voiceNote = SpanishTranslatorAPI.voiceFallbackNote(
                selectedLanguage: selectedVoice?.language,
                genderLabel: genderLabel,
                voiceName: selectedVoice?.name
            )
        }
    }

    private func speakResult(_ text: String, preferNeural: Bool, language: String? = nil) {
        let trimmed = SpanishTranslatorAPI.clampSpeakText(text)
        guard !trimmed.isEmpty else {
            // Nothing to say after a draft. Exit .translating so the UI cannot hang.
            if phase == .translating {
                phase = .ready
                statusLabel = lastSuccessStatus.isEmpty
                    ? SpanishTranslatorAPI.statusReady
                    : lastSuccessStatus
                isPreparingSpeak = false
                preparingElapsedSeconds = 0
            }
            return
        }
        allowAppleSpeakFallback = preferNeural
        cancelSpeakPipeline(silence: true)
        pendingSpeakLine = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // cancelSpeakPipeline already advanced speakGeneration; never reset it downward.
        let generation = speakGeneration
        let turn = turnID
        let snapshotMode = turnVoiceMode
        let snapshotCrew = turnCrew
        let speakLanguage = language ?? SpanishTranslatorAPI.speakLanguageForDirection(turnDirection)
        let appleLanguage = SpanishTranslatorAPI.appleVoiceLocale(speakLanguage: speakLanguage)

        phase = .preparingVoice
        isPreparingSpeak = true
        preparingElapsedSeconds = 0
        statusLabel = SpanishTranslatorAPI.statusPreparingVoice
        voiceNote = SpanishTranslatorAPI.statusPreparingVoice
        startPreparingTicker(turn: turn)

        guard preferNeural, BeckifyAIClient.crewTalkConsent.allowsUpload else {
            speakWithAppleFallback(trimmed, turn: turn, speakGen: generation, language: appleLanguage)
            return
        }

        speakTask = Task { [weak self] in
            guard let self else { return }
            do {
                let result = try await Self.postSpeak(
                    text: trimmed,
                    customEndpoint: self.pendingCustomEndpoint,
                    token: self.pendingToken,
                    voiceMode: snapshotMode,
                    language: speakLanguage,
                    crew: snapshotCrew
                )
                try Task.checkCancellation()
                guard generation == self.speakGeneration, turn == self.turnID else { return }
                self.lastTTSModel = result.model ?? self.lastTTSModel
                self.lastTTSVoice = result.voice ?? self.lastTTSVoice
                try self.playNeuralAudio(result.data, turn: turn, speakGen: generation)
                self.voiceNote = SpanishTranslatorAPI.neuralVoiceNote(
                    model: self.lastTTSModel,
                    voice: self.lastTTSVoice,
                    voiceMode: snapshotMode,
                    language: speakLanguage,
                    crew: snapshotCrew
                )
            } catch is CancellationError {
                guard generation == self.speakGeneration else { return }
                self.clearPreparingIfCurrent(turn: turn)
                // Cancel must not trigger Apple fallback.
            } catch {
                guard generation == self.speakGeneration, turn == self.turnID else { return }
                self.clearPreparingIfCurrent(turn: turn)
                guard self.allowAppleSpeakFallback else {
                    self.phase = .ready
                    self.statusLabel = self.lastSuccessStatus.isEmpty
                        ? SpanishTranslatorAPI.statusReady
                        : self.lastSuccessStatus
                    return
                }
                let detail = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                if !detail.isEmpty {
                    self.errorMessage = "The online voice isn’t available, so this is the phone’s own voice. (\(detail))"
                }
                self.speakWithAppleFallback(trimmed, turn: turn, speakGen: generation, language: appleLanguage)
            }
        }
    }

    private func startPreparingTicker(turn: UInt64) {
        preparingTicker?.cancel()
        preparingTicker = Task { [weak self] in
            var elapsed = 0
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard !Task.isCancelled else { return }
                guard let self else { return }
                guard self.turnID == turn, self.phase == .preparingVoice else { return }
                elapsed += 1
                self.preparingElapsedSeconds = elapsed
                self.statusLabel = SpanishTranslatorAPI.preparingVoiceStatus(elapsedSeconds: elapsed)
            }
        }
    }

    private func stopPreparingTicker() {
        preparingTicker?.cancel()
        preparingTicker = nil
    }

    private func clearPreparingIfCurrent(turn: UInt64) {
        guard turn == turnID else { return }
        stopPreparingTicker()
        isPreparingSpeak = false
        preparingElapsedSeconds = 0
    }

    private func playNeuralAudio(_ data: Data, turn: UInt64, speakGen: UInt64) throws {
        guard turn == turnID, speakGen == speakGeneration else { return }
        prepareLoudPlaybackSession()
        let player = try AVAudioPlayer(data: data)
        player.delegate = self
        player.volume = 1.0
        player.prepareToPlay()
        audioPlayer = player
        activePlayerID = ObjectIdentifier(player)
        // Only flip to Playing once audio actually starts.
        guard player.play() else {
            activePlayerID = nil
            audioPlayer = nil
            throw VisionHTTPError(status: 0, message: "The audio did not start.")
        }
        // Keep a real MP3 attachment independent of the player's lifetime.
        // A unique filename also prevents an open share sheet from reading a
        // subsequent translation. The OS manages these temporary recordings.
        let audioURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("Beckify-Translation-\(UUID().uuidString).mp3")
        do {
            try data.write(to: audioURL, options: .atomic)
            translatedAudioCrew = turnCrew
            translatedAudioLine = pendingSpeakLine
            translatedAudioURL = audioURL
            audioCopyNotice = nil
        } catch {
            translatedAudioURL = nil
            audioCopyNotice = "Couldn’t save the recording. Try Speak again."
        }
        clearPreparingIfCurrent(turn: turn)
        phase = .playing
        statusLabel = SpanishTranslatorAPI.statusPlaying
    }

    private func speakWithAppleFallback(_ text: String, turn: UInt64, speakGen: UInt64, language: String? = nil) {
        guard turn == turnID, speakGen == speakGeneration else { return }
        refreshVoice()
        prepareLoudPlaybackSession()
        // Apple reads the line a person sees. ElevenLabs still gets the tags.
        let spoken = SpanishTranslatorAPI.displayText(text)
        guard !spoken.isEmpty else { return }

        let utterance = AVSpeechUtterance(string: spoken)
        utterance.voice = language.flatMap { AVSpeechSynthesisVoice(language: $0) } ?? selectedVoice
        utterance.volume = 1.0
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * crew.appleRateFactor
        utterance.pitchMultiplier = crew.applePitchMultiplier
        utterance.preUtteranceDelay = 0
        utterance.postUtteranceDelay = 0.08

        // Stay on Preparing voice until didStart — never label Playing early.
        phase = .preparingVoice
        isPreparingSpeak = true
        statusLabel = SpanishTranslatorAPI.preparingVoiceStatus(elapsedSeconds: preparingElapsedSeconds)
        translatedAudioURL = nil
        audioCopyNotice = nil
        let recordingUtterance = AVSpeechUtterance(string: spoken)
        recordingUtterance.voice = utterance.voice
        recordingUtterance.rate = utterance.rate
        recordingUtterance.pitchMultiplier = utterance.pitchMultiplier
        let exporter = TranslatorAudioExporter()
        audioExporter = exporter
        exporter.start(recordingUtterance) { [weak self] result in
            Task { @MainActor [weak self] in
                guard let self, turn == self.turnID, speakGen == self.speakGeneration else { return }
                switch result {
                case .success(let url):
                    self.translatedAudioCrew = self.turnCrew
                    self.translatedAudioLine = self.pendingSpeakLine
                    self.translatedAudioURL = url
                case .failure: self.audioCopyNotice = "Couldn’t save device audio. Try Speak again."
                }
            }
        }
        synthesizer.speak(utterance)
    }

    private func prepareLoudPlaybackSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            try session.overrideOutputAudioPort(.speaker)
        } catch {
            // Still attempt utterance; route may already be speaker.
        }
    }

    /// Audio for Make clip. Reuses the Speak recording when it matches this helper + line;
    /// otherwise fetches the cloud voice again without playing it.
    func clipAudioURL(line: String, crew clipCrew: CrewTalkMember) async throws -> URL {
        let hasFile = translatedAudioURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
        switch CrewClipAudioSource.resolve(
            hasCachedFile: hasFile, cachedCrew: translatedAudioCrew, crew: clipCrew,
            cachedLine: translatedAudioLine, line: line
        ) {
        case .cached:
            if let url = translatedAudioURL { return url }
        case .fetch:
            break
        }
        let text = SpanishTranslatorAPI.clampSpeakText(line)
        guard !text.isEmpty else { throw CrewTalkClipError.noLine }
        let result = try await Self.postSpeak(
            text: text,
            customEndpoint: pendingCustomEndpoint,
            token: pendingToken,
            voiceMode: voiceMode,
            language: clipCrew.speakLanguage,
            crew: clipCrew
        )
        try Task.checkCancellation()
        guard !result.data.isEmpty else { throw CrewTalkClipError.noAudio }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Beckify-Clip-\(UUID().uuidString).mp3")
        try result.data.write(to: url, options: .atomic)
        return url
    }

    private static func postSpeak(
        text: String,
        customEndpoint: String,
        token: String,
        voiceMode: SpanishVoiceMode,
        language: String,
        crew: CrewTalkMember
    ) async throws -> (data: Data, model: String?, voice: String?) {
        guard let url = SpanishTranslatorAPI.speakURL(customEndpoint: customEndpoint) else {
            throw VisionHTTPError(
                status: 0,
                message: "Speak needs an HTTPS endpoint. Leave the custom URL blank to use api.beckify.com."
            )
        }
        let body = try SpanishTranslatorAPI.speakRequestJSON(
            text: text,
            voiceMode: voiceMode,
            language: language,
            crew: crew
        )
        let auth = SpanishTranslatorAPI.authorizationToken(customEndpoint: customEndpoint, token: token)
        do {
            let result = try await BeckifyAIClient.postAudio(
                url: url,
                body: body,
                bearerToken: auth,
                timeout: 30
            )
            return (result.data, result.model, result.voice)
        } catch let error as VisionHTTPError {
            let message = SpanishTranslatorAPI.formatSpeakError(
                status: error.status,
                message: error.message,
                endpoint: url.absoluteString
            )
            throw VisionHTTPError(status: error.status, message: message)
        }
    }

    private static func postTranslate(
        text: String,
        customEndpoint: String,
        token: String,
        voiceMode: SpanishVoiceMode,
        direction: SpanishTranslateDirection,
        crew: CrewTalkMember,
        partner: CrewTalkPartnerLanguage = .spanish,
        roster: CrewTalkAutoRosterState = CrewTalkAutoRosterState()
    ) async throws -> SpanishTranslationDraft {
        guard let url = SpanishTranslatorAPI.translateURL(customEndpoint: customEndpoint) else {
            throw VisionHTTPError(
                status: 0,
                message: "Translate needs an HTTPS endpoint. Leave the custom URL blank to use api.beckify.com, or enter a https:// URL."
            )
        }
        let body = try SpanishTranslatorAPI.requestJSON(
            text: text,
            sourceLanguage: direction.sourceLanguage,
            targetLanguage: direction.targetLanguage,
            voiceMode: voiceMode,
            crew: direction.isAuto
                ? nil
                : ((direction.listensInOtherLanguage || crew == .humbertoArismendi || crew.speakLanguage == "fr") ? crew : nil),
            partnerLanguage: direction.isAuto ? partner : nil,
            englishCrew: direction.isAuto ? roster.english : nil,
            spanishCrew: direction.isAuto ? roster.spanish : nil,
            frenchCrew: direction.isAuto ? roster.french : nil
        )
        let auth = SpanishTranslatorAPI.authorizationToken(customEndpoint: customEndpoint, token: token)
        do {
            let payload = try await BeckifyAIClient.postJSON(
                url: url,
                body: body,
                bearerToken: auth,
                timeout: 30
            )
            guard let draft = SpanishTranslatorAPI.normalizeDraft(payload, fallbackSource: text) else {
                let noun = direction.isAuto ? "translated" : (direction.listensInOtherLanguage ? "English" : (direction == .englishToFrench ? "French" : "Spanish"))
                throw VisionHTTPError(status: 200, message: "Translate returned no \(noun) text.")
            }
            return draft
        } catch let error as VisionHTTPError {
            let message = SpanishTranslatorAPI.formatTranslateError(
                status: error.status,
                message: error.message,
                endpoint: url.absoluteString
            )
            throw VisionHTTPError(status: error.status, message: message)
        }
    }

}

extension SpanishTranslatorEngine: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        Task { @MainActor in
            // Playing only after Apple audio actually starts.
            if phase == .preparingVoice {
                clearPreparingIfCurrent(turn: turnID)
                phase = .playing
                statusLabel = SpanishTranslatorAPI.statusPlaying
            }
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            clearPreparingIfCurrent(turn: turnID)
            if phase == .playing {
                phase = .ready
                statusLabel = lastSuccessStatus.isEmpty ? SpanishTranslatorAPI.statusReady : lastSuccessStatus
            }
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            clearPreparingIfCurrent(turn: turnID)
            if phase == .playing || phase == .preparingVoice {
                // User stop/cancel already set phase when intended.
                if phase == .playing {
                    phase = .ready
                    statusLabel = lastSuccessStatus.isEmpty ? SpanishTranslatorAPI.statusReady : lastSuccessStatus
                }
            }
        }
    }
}

extension SpanishTranslatorEngine: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            guard ObjectIdentifier(player) == activePlayerID else { return }
            clearPreparingIfCurrent(turn: turnID)
            if phase == .playing {
                phase = .ready
                statusLabel = lastSuccessStatus.isEmpty ? SpanishTranslatorAPI.statusReady : lastSuccessStatus
            }
            if ObjectIdentifier(player) == activePlayerID {
                audioPlayer = nil
                activePlayerID = nil
            }
        }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        Task { @MainActor in
            guard ObjectIdentifier(player) == activePlayerID else { return }
            audioPlayer = nil
            activePlayerID = nil
            guard phase == .preparingVoice || phase == .playing else { return }
            guard allowAppleSpeakFallback else {
                phase = .ready
                statusLabel = lastSuccessStatus.isEmpty ? SpanishTranslatorAPI.statusReady : lastSuccessStatus
                return
            }
            let fallback = resultText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !fallback.isEmpty {
                errorMessage = "Neural audio decode failed — Apple voice."
                speakWithAppleFallback(SpanishTranslatorAPI.clampSpeakText(fallback), turn: turnID, speakGen: speakGeneration)
            } else {
                phase = .ready
                statusLabel = lastSuccessStatus.isEmpty ? SpanishTranslatorAPI.statusReady : lastSuccessStatus
            }
        }
    }
}


/// Writes device speech buffers directly to a shareable M4A file. The callback
/// can run off the main thread; the lock protects the file and cancellation.
private final class TranslatorAudioExporter: @unchecked Sendable {
    private let synthesizer = AVSpeechSynthesizer()
    private let lock = NSLock()
    private var file: AVAudioFile?
    private var finished = false
    private var wroteFrames = false
    private let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("Beckify-Translation-\(UUID().uuidString).m4a")

    func cancel() {
        lock.lock()
        let wasFinished = finished
        finished = true
        file = nil
        lock.unlock()
        synthesizer.stopSpeaking(at: .immediate)
        // Completed files may still be used by a presented share sheet.
        if !wasFinished { try? FileManager.default.removeItem(at: url) }
    }

    func start(_ utterance: AVSpeechUtterance,
               completion: @escaping @Sendable (Result<URL, Error>) -> Void) {
        synthesizer.write(utterance) { [weak self] buffer in
            guard let self, let pcm = buffer as? AVAudioPCMBuffer else { return }
            self.lock.lock()
            guard !self.finished else { self.lock.unlock(); return }
            var result: Result<URL, Error>?
            do {
                if pcm.frameLength == 0 {
                    self.finished = true
                    self.file = nil // Close the file before exposing it to Messages.
                    if self.wroteFrames {
                        result = .success(self.url)
                    } else {
                        throw NSError(domain: "Beckify.AudioExport", code: 1)
                    }
                } else {
                    if self.file == nil {
                        self.file = try AVAudioFile(forWriting: self.url,
                            settings: [
                                AVFormatIDKey: kAudioFormatMPEG4AAC,
                                AVSampleRateKey: pcm.format.sampleRate,
                                AVNumberOfChannelsKey: Int(pcm.format.channelCount),
                                AVEncoderBitRateKey: 64_000,
                            ],
                            commonFormat: pcm.format.commonFormat,
                            interleaved: pcm.format.isInterleaved)
                    }
                    try self.file?.write(from: pcm)
                    self.wroteFrames = true
                }
            } catch {
                self.finished = true
                self.file = nil
                try? FileManager.default.removeItem(at: self.url)
                result = .failure(error)
            }
            self.lock.unlock()
            if let result { completion(result) }
        }
    }
}

/// Finished clip handed to the share sheet.
struct CrewActionItem: Identifiable {
    let id: String
    let view: AnyView
}

/// Round icon + one-line caption. Same size for every action so the row never goes lopsided.
struct CrewActionLabel: View {
    enum Style { case primary, secondary, destructive }
    let title: String
    let systemImage: String
    let diameter: CGFloat
    var style: Style = .secondary
    var busy: Bool = false

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Circle().fill(fill)
                if busy {
                    ProgressView().tint(iconColor)
                } else {
                    Image(systemName: systemImage)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(iconColor)
                }
            }
            .frame(width: diameter, height: diameter)
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .fixedSize(horizontal: true, vertical: false)
        }
        .frame(minWidth: max(diameter, Theme.touchTarget))
        .contentShape(Rectangle())
    }

    private var fill: Color {
        switch style {
        case .primary: return Theme.accent
        case .secondary: return Theme.accent.opacity(0.18)
        case .destructive: return Theme.warn.opacity(0.22)
        }
    }

    private var iconColor: Color {
        switch style {
        case .primary: return Color.black.opacity(0.85)
        case .secondary: return Theme.accent
        case .destructive: return Theme.warn
        }
    }
}

struct CrewClipShare: Identifiable {
    let id = UUID()
    let url: URL
}
