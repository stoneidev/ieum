import AppKit
import AVFoundation
import Combine
import Foundation
import IOKit
import CaptionCore

/// Everything the overlay, the menu and the settings show, plus the recognition session that feeds them.
@MainActor
final class AppModel: ObservableObject {
    // MARK: Session state
    @Published private(set) var status: SessionStatus = .idle
    @Published private(set) var finalizedLines: [TranscriptLine] = []
    @Published private(set) var partial = ""
    /// Language ("en" / "ko") of the sentence being spoken.
    @Published private(set) var partialLanguage = ""
    @Published private(set) var partialSpeaker: Speaker?
    /// Finalized text that is still recent enough to belong on the subtitle bar.
    @Published private(set) var barFinalText = ""
    @Published private(set) var scriptFile: URL?
    /// Set when the transcript file can no longer be written; the captions keep working.
    @Published private(set) var transcriptWarning: String?
    /// A mark asked for mid-sentence: it goes to that sentence once it is finished.
    @Published private(set) var markPending = false
    /// When a mark was last set, for the short confirmation on the subtitle bar.
    @Published private(set) var lastMarkAt: Date?
    private var pendingMarkSpeaker: Speaker?

    // MARK: Minutes
    /// Which view the transcript panel shows: the live conversation or the minutes draft of the meeting.
    @Published var panelPage: PanelPage = .conversation
    @Published var minutesState: MinutesState = .idle
    @Published var minutes: MeetingMinutes?
    var minutesEntries: [ScriptEntry] = []
    @Published var minutesFile: URL?
    var minutesTask: Task<Void, Never>?
    /// The reply helper is listening to the microphone: the captions skip what it hears, so a quiet reply is not shown or saved.
    var dictationActive = false
    /// Which minutes run owns the state: a task that was cancelled or replaced must not write its late results.
    var minutesRun = 0
    /// The language the minutes on screen were written in.
    var minutesWrittenIn: SpokenLanguage?
    /// The situation the minutes on screen were written for (it decides their sections).
    var minutesScenario: Scenario?

    // MARK: Support
    @Published var support = Preferences.support
    /// The ask being shown after a meeting (0, 1 or 2), until the person answers or starts the next meeting.
    @Published var coffeeStage: Int?
    @Published var coffeeThanks = false

    // MARK: Pause
    /// The recognizer is handed silence (a private moment, a side conversation); the transcript stays open.
    @Published private(set) var isPaused = false
    let pauseGate = PauseGate()

    // MARK: Meeting app suggestion
    /// A meeting app is in front and the captions are off: the offer on screen, until answered.
    @Published var startSuggestion: MeetingApp?
    @Published var suggestsStart = Preferences.suggestsStart
    var suggestionPolicy = StartSuggestionPolicy(muted: Preferences.mutedMeetingApps)
    var suggestionExpiry: Task<Void, Never>?
    var workspaceObserver: NSObjectProtocol?

    // MARK: Sound check
    /// What the incoming sound says about the setup (muted, too far, too loud), while captions run.
    @Published private(set) var inputAdvice: InputAdvice = .good
    /// 0...1, for the small level meter.
    @Published private(set) var inputLevel: Float = 0

    // MARK: Vocabulary encouragement
    /// Names and jargon heard in the last meeting that are not in the vocabulary yet.
    @Published var vocabularySuggestions: [String] = []
    /// The card offering them is up, until the person answers or starts the next meeting.
    @Published var vocabularyCardOpen = false
    /// How many terms the person added from the card, for the thank-you.
    @Published var vocabularyAdded = 0
    @Published var vocabularyTipDismissed = Preferences.vocabularyTipDismissed

    // MARK: Meeting
    @Published private(set) var scenario = Preferences.scenarioFixingMigration()
    @Published private(set) var setup = Preferences.meetingSetup
    @Published private(set) var englishVariant = Preferences.englishVariant
    @Published private(set) var source = Preferences.source
    @Published private(set) var inputDeviceUID = Preferences.inputDeviceUID
    /// Shown while starting when a language model has to be downloaded first.
    @Published private(set) var startingNote: String?
    @Published private(set) var vocabulary = Preferences.vocabulary

    // MARK: Display
    @Published private(set) var displayMode = Preferences.displayMode
    @Published private(set) var barLines = Preferences.barLines
    @Published private(set) var textSize = Preferences.textSize
    @Published private(set) var background = Preferences.background
    @Published private(set) var backgroundOpacity = Preferences.backgroundOpacity
    @Published private(set) var translationLayout = Preferences.translationLayout
    @Published private(set) var overlayVisible = true

    // MARK: Behavior
    @Published private(set) var showsWordsSooner = Preferences.showsWordsSooner
    /// Result of the first-run test (see `runSelfTest`).
    @Published private(set) var selfTest: SelfTestState = .idle
    private var selfTestActive = false
    private var testVoice: Process?
    /// Set by the app delegate: the overlay's menu opens the windows it owns.
    var openSettings: () -> Void = {}
    /// Set by the app delegate: the reply helper opens beside the overlay and needs to know where it is.
    var openReply: () -> Void = {}
    var overlayFrame: () -> NSRect? = { nil }
    var bringOverlayToFront: () -> Void = {}
    var checkForUpdates: () -> Void = {}
    var overlayIsCovered: () -> Bool = { false }
    var openSetup: () -> Void = {}
    @Published private(set) var clickThrough = Preferences.clickThrough
    @Published private(set) var hidesFromSharing = Preferences.hidesFromSharing
    @Published private(set) var smoothsReplies = Preferences.smoothsReplies
    @Published private(set) var pointerAvoidance = Preferences.pointerAvoidance
    @Published private(set) var keepsOnTop = Preferences.keepsOnTop
    @Published private(set) var showsInDock = Preferences.showsInDock
    @Published private(set) var globalShortcuts = Preferences.globalShortcuts
    @Published private(set) var uiLanguage = Preferences.uiLanguage

    // MARK: Translation
    /// True while a translator is ready, so the translation (not the original) is the main text.
    @Published private(set) var translationActive = false
    /// Why translation cannot be used right now, in words the user can act on.
    @Published private(set) var translationNotice: String?
    /// Latest interim translation of the sentence being spoken.
    @Published private(set) var translatedPartial = ""
    /// Recent sentences' translations for the bar: `confirmed` is final, `tentative` may still change.
    @Published private(set) var barTranslation = (confirmed: "", tentative: "")
    /// The small original-language row above the translation.
    @Published private(set) var showsSecondaryRow = false

    /// How long a finalized sentence stays on the bar after the last speech.
    static let barLinger: TimeInterval = 12
    private static let maxLines = 5000

    private struct BarEntry {
        let id: UUID
        let time: Date
        let text: String
    }

    private enum Feed {
        case interim(String, language: String)
        case final(UUID, String, language: String)
    }

    private var barEntries: [BarEntry] = []
    private var sessionTask: Task<Void, Never>?
    private var engine: (any TranscriberEngine)?
    private var recorder: ScriptRecorder?
    private var stopRequested = false
    private var pruneTask: Task<Void, Never>?
    private var pipelines: [String: TranslationPipeline] = [:]
    private var feed: AsyncStream<Feed>.Continuation?
    private var translationTasks: [Task<Void, Never>] = []
    /// Bumped whenever translation is reconfigured or torn down, so a configure that was suspended while the
    /// translators were prepared can tell it is out of date and must not start anything.
    private var translationGeneration = 0
    var sessionIndex = 0
    /// Coalesces overlapping stop/restart from mid-session settings changes (see `SessionControl`).
    private var sessionControl = SessionControl()
    /// Bumped when a capture task is created; a halt scheduled for an older generation must not stop a replacement.
    private var captureGeneration = 0
    /// True while a setting change or "new conversation" stops the captions only to start them again.
    private var isRestarting = false
    private var isStartingNewConversation = false
    private var showsFailureNotice = false
    /// Finalized sentences handed to the translators whose translation has not come back yet.
    private var awaitingTranslation = Set<UUID>()
    private var autoRestarts: [Date] = []
    private var autoRestartTask: Task<Void, Never>?
    private var corrector = VocabularyCorrector(terms: Preferences.vocabulary)

    var isRunning: Bool { status.isRunning }

    // MARK: Session control

    /// - Parameter continuingMeeting: settings restart — same meeting index and transcript file, new recognizer.
    func start(continuingMeeting: Bool = false) {
        guard sessionControl.requestStart() else { return }
        // A saved mode that needs a newer macOS than this one cannot run; fall back before anything starts.
        if !source.isAvailableOnThisMac {
            source = .microphone
            Preferences.source = .microphone
        }
        if setup.bothWays, !MeetingSetup.bothWaysIsAvailableOnThisMac {
            setup = setup.speakingBothWays(false)
            Preferences.meetingSetup = setup
            updateSecondaryRow()
        }
        stopRequested = false
        if !continuingMeeting { sessionIndex += 1 }
        // Nothing from the previous recognizer may linger on the bar.
        barEntries.removeAll()
        barFinalText = ""
        barTranslation = ("", "")
        translatedPartial = ""
        partial = ""
        status = .starting
        if !continuingMeeting {
            coffeeStage = nil
            coffeeThanks = false
            vocabularyCardOpen = false
            vocabularyAdded = 0
        }
        startingNote = nil
        transcriptWarning = nil
        inputAdvice = .good
        inputLevel = 0
        pauseGate.resume()
        isPaused = false
        let setup = activeSetup
        let locales = setup.recognitionLocales(englishLocale: englishVariant.rawValue)
        let source = self.source
        let vocabulary = self.vocabulary
        let deviceUID = InputDevices.resolve(preferredUID: inputDeviceUID, available: InputDevices.available())
        let continueTranscript = continuingMeeting ? scriptFile : nil
        captureGeneration += 1
        let generation = captureGeneration
        sessionTask = Task { [weak self] in
            await self?.runSession(
                setup: setup, locales: locales, source: source, deviceUID: deviceUID, vocabulary: vocabulary,
                continueTranscript: continueTranscript, generation: generation
            )
        }
        startPruning()
    }

    /// Stops capture and waits until the recognizer has delivered its last results.
    func stop() async {
        // The user asked to stop: an automatic restart that is about to happen must not override that.
        autoRestartTask?.cancel()
        autoRestartTask = nil
        let shouldHalt = sessionControl.requestStop()
        if shouldHalt {
            await haltCapture(
                task: sessionTask, generation: captureGeneration, engine: engine
            )
        } else {
            // A settings restart (or another stop) is already winding the session down; wait for that
            // task — not whatever `sessionTask` points at after a later start. Mark stop so a late
            // restart's halt still ends the session without starting again.
            stopRequested = true
            await waitForCurrentSession()
        }
    }

    /// Changing a setting mid-meeting stops and starts again; that is one meeting, not two.
    /// Prefer `restartIfRunning()` from settings setters so overlapping changes coalesce.
    func restart() async {
        guard sessionControl.requestRestart() else {
            // Already stopping for a prior restart (coalesced), or idle / user-stop in progress.
            await waitForCurrentSession()
            return
        }
        isRestarting = true
        await haltCapture(task: sessionTask, generation: captureGeneration, engine: engine)
        // `runSession` calls `noteSessionEnded` and `start(continuingMeeting:)` when needed; do not wait
        // again here — `sessionTask` would already be the new session and this would hang.
        isRestarting = false
    }

    /// Ends the audio / recognizer for one capture generation. The task and generation are captured by the
    /// caller so a halt scheduled before a replacement starts cannot stop that replacement.
    private func haltCapture(
        task: Task<Void, Never>?,
        generation: Int,
        engine engineToStop: (any TranscriberEngine)?
    ) async {
        guard let task else {
            if sessionControl.noteSessionEnded() { start(continuingMeeting: true) }
            return
        }
        stopRequested = true
        // Only stop the engine that belongs to this generation; a newer start owns a new one.
        if generation == captureGeneration {
            await engineToStop?.stop()
        }
        await task.value
    }

    private func waitForCurrentSession() async {
        // Capture before any await: after the old session ends a restart may have already assigned a new task.
        guard let task = sessionTask else { return }
        await task.value
    }

    /// Not for a call: it reads two inputs inside its own engine.
    var canPause: Bool { status == .listening && source != .call }

    /// Pauses or resumes listening without ending the conversation: nothing said while paused is recognized or written.
    func togglePause() {
        guard canPause || isPaused else { return }
        if isPaused {
            pauseGate.resume()
            isPaused = false
        } else {
            pauseGate.pause()
            isPaused = true
        }
    }

    // MARK: Marks

    /// There is a sentence to mark, or one being said.
    var canMark: Bool { !finalizedLines.isEmpty || (isRunning && !partial.isEmpty) }

    /// ⌃⌥M: "come back to this". Mid-sentence it marks the sentence being said (once it is finished); otherwise the
    /// last finished one, which is what was just read. It only ever marks: unmarking is done on the line in the panel.
    func markMoment() {
        if isRunning, !partial.isEmpty {
            markPending = true
            pendingMarkSpeaker = partialSpeaker
            lastMarkAt = Date()
        } else if let last = finalizedLines.last {
            setMark(last.id, marked: true)
        }
    }

    func toggleMark(_ id: TranscriptLine.ID) {
        guard let line = finalizedLines.first(where: { $0.id == id }) else { return }
        setMark(id, marked: !line.marked)
    }

    /// Shows the mark and writes it to the line's own transcript: the open one, or (after captions stopped, or for a line
    /// of an earlier file still on screen) that file, reopened for one line.
    private func setMark(_ id: TranscriptLine.ID, marked: Bool) {
        guard let index = finalizedLines.firstIndex(where: { $0.id == id }) else { return }
        let line = finalizedLines[index]
        finalizedLines[index].marked = marked
        if marked { lastMarkAt = Date() }
        guard let file = line.file else { return }
        if let recorder, recorder.fileURL == file {
            recorder.appendMark(forSentenceAt: line.time, marked: marked, speaker: line.speaker)
        } else if let reopened = try? ScriptRecorder(continuing: file, tagSpeakers: line.speaker != nil) {
            reopened.appendMark(forSentenceAt: line.time, marked: marked, speaker: line.speaker)
            reopened.close()
        }
    }

    /// There is something on the screen to start over from, or captions are running.
    var canStartNewConversation: Bool { isRunning || !finalizedLines.isEmpty || !partial.isEmpty }

    /// Ends the conversation here and starts a fresh one. What was said stays in its transcript file (closed, with its
    /// translations); the screen is cleared and, when captions were running, they start again into a new file. It is a stop
    /// and a start, so a short gap in listening is the price of a clean file.
    func startNewConversation() {
        Task { @MainActor in
            guard !isStartingNewConversation else { return }
            isStartingNewConversation = true
            defer { isStartingNewConversation = false }
            let wasRunning = isRunning || sessionControl.isActive
            if wasRunning {
                // One conversation ends and the next begins: not a finished meeting (no ask, no wrap-up).
                isRestarting = true
                await stop()
                isRestarting = false
            }
            clearConversation()
            if wasRunning { start() }
        }
    }

    private func clearConversation() {
        finalizedLines.removeAll()
        markPending = false
        pendingMarkSpeaker = nil
        awaitingTranslation.removeAll()
        partial = ""
        translatedPartial = ""
        barEntries.removeAll()
        barFinalText = ""
        barTranslation = ("", "")
        vocabularyCardOpen = false
        vocabularySuggestions = []
        resetMinutes()
    }

    func toggleRunning() {
        if isRunning || sessionControl.isActive { Task { await stop() } } else { start() }
    }

    private func restartIfRunning() {
        // `isRunning` stays true until the session task finishes, so a second settings change during an
        // in-flight restart still reaches `SessionControl.requestRestart` and coalesces — without
        // spawning another halt that could wait on the session the first restart just started.
        guard isRunning || sessionControl.isActive else { return }
        guard sessionControl.requestRestart() else { return }
        let task = sessionTask
        let generation = captureGeneration
        let runningEngine = engine
        Task { @MainActor in
            self.isRestarting = true
            await self.haltCapture(task: task, generation: generation, engine: runningEngine)
            self.isRestarting = false
        }
    }

    // MARK: First-run test

    /// Plays a short English sentence through the speakers and checks that this Mac hears it, recognizes it and translates it.
    /// A new user learns in seconds that everything works, instead of finding out in the middle of a meeting. It runs the
    /// real pipeline (English to Korean, microphone) and then puts the saved mode and source back; nothing is saved.
    func runSelfTest() {
        guard !isRunning, selfTest != .running else { return }
        selfTest = .running
        Task { await performSelfTest() }
    }

    private func performSelfTest() async {
        let savedSetup = setup, savedSource = source
        selfTestActive = true
        setup = MeetingSetup(heard: .english, shown: .korean)
        source = .microphone
        updateSecondaryRow()
        let firstNewLine = finalizedLines.count
        start()

        func wait(upTo seconds: Double, until done: () -> Bool) async {
            var waited = 0.0
            while !done(), waited < seconds {
                try? await Task.sleep(for: .milliseconds(100))
                waited += 0.1
            }
        }

        await wait(upTo: 20) { status != .starting }
        var result: SelfTestState
        if status == .listening {
            // `say` plays through the same speakers the meeting would; AVSpeechSynthesizer stayed silent in this agent-style app.
            let voice = AVSpeechSynthesisVoice(language: "en-US")?.name
            let say = Process()
            say.executableURL = URL(fileURLWithPath: "/usr/bin/say")
            say.arguments = (voice.map { ["-v", $0] } ?? []) + ["-r", "170", "Hello. This is a test. Can you see these words on your screen?"]
            testVoice = (try? say.run()) != nil ? say : nil
            // The sentence takes about four seconds. Stopping flushes the recognizer, so a sentence it was still holding open
            // is delivered and translated (stop waits a moment for the translations of the last sentences).
            await wait(upTo: 14) { !(testVoice?.isRunning ?? false) }
            await wait(upTo: 2.5) { false }
            testVoice?.terminate()
            testVoice = nil
            await stop()
            let lines = Array(finalizedLines.dropFirst(firstNewLine))
            if lines.isEmpty {
                result = .failed(Self.lidIsClosed
                    ? tr("Nothing was heard: the MacBook lid is closed, which turns its built-in microphone off. Open the lid or use an external microphone, then try again.",
                         "아무것도 들리지 않았습니다. MacBook 덮개가 닫혀 있으면 내장 마이크가 꺼집니다. 덮개를 열거나 외장 마이크를 쓴 뒤 다시 시도하세요.")
                    : tr("Nothing was heard. Turn the volume up and take off headphones (the microphone has to hear the speakers), then try again.",
                         "아무것도 들리지 않았습니다. 소리를 키우고 헤드폰을 벗은 뒤(마이크가 스피커 소리를 들어야 합니다) 다시 시도하세요."))
            } else {
                let heard = TextScript.join(lines.map(\.text))
                let translated = TextScript.join(lines.compactMap(\.translation))
                result = .passed(heard: heard, translation: translated.isEmpty ? nil : translated)
            }
        } else if case .error(let message) = status {
            result = .failed(message)
        } else {
            result = .failed(tr("Captions could not start.", "자막을 시작하지 못했습니다."))
        }
        await stop()   // no-op when already stopped
        finalizedLines.removeSubrange(firstNewLine...)
        barEntries.removeAll()
        barFinalText = ""
        barTranslation = ("", "")
        setup = savedSetup
        source = savedSource
        updateSecondaryRow()
        selfTestActive = false
        selfTest = result
    }

    /// A closed MacBook lid (clamshell mode with an external display) switches the built-in microphone off.
    private static var lidIsClosed: Bool {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != 0 else { return false }
        defer { IOObjectRelease(root) }
        let state = IORegistryEntryCreateCFProperty(root, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
        return (state as? Bool) ?? false
    }

    // MARK: Settings: meeting

    /// The language that is recognized. Choosing the language that is shown swaps the two.
    func setHeard(_ language: SpokenLanguage) { apply(setup.hearing(language)) }

    /// The language to read; nil shows captions only. Choosing the language that is heard swaps the two.
    func setShown(_ language: SpokenLanguage?) { apply(setup.showing(language)) }

    /// Hearing one language and reading another (or none), in one step.
    func setRoute(heard: SpokenLanguage, shown: SpokenLanguage?) {
        apply(MeetingSetup(heard: heard, shown: shown, bothWays: setup.bothWays && shown != nil))
    }

    /// The language the person reads by default: their interface language.
    var myLanguage: SpokenLanguage { L10n.isKorean ? .korean : .english }

    /// Translate, or show captions only: one choice instead of picking a language to read and then picking "none".
    func setTranslates(_ on: Bool) { apply(setup.translating(on, preferred: Preferences.lastShownLanguage)) }

    /// Both sides speak: each sentence is recognized in whichever language it was said in and translated into the other.
    func setBothWays(_ on: Bool) {
        guard !on || MeetingSetup.bothWaysIsAvailableOnThisMac else { return }
        apply(setup.speakingBothWays(on))
    }

    /// Manual fallback for the language direction, and a quick correction in any case.
    func swapDirection() { apply(setup.swapped) }

    private func apply(_ new: MeetingSetup) {
        guard new != setup else { return }
        let before = activeSetup
        setup = new
        // In a call each side is tied to a language (the other side to the one you hear, the microphone to the one you
        // read), so swapping them must restart even though the set of languages is the same.
        let carriesOn = activeSetup.runsLike(before) && !(source == .call && (activeSetup.heard != before.heard || activeSetup.shown != before.shown))
        Preferences.meetingSetup = new
        if let shown = new.shown { Preferences.lastShownLanguage = shown }
        updateSecondaryRow()
        if !carriesOn { restartIfRunning() }
    }

    func setEnglishVariant(_ language: Language) {
        guard language != englishVariant, language != .korean else { return }
        englishVariant = language
        Preferences.englishVariant = language
        if setup.recognizesEnglish { restartIfRunning() }
    }

    /// Chooses what is being done. The situation fixes which choices exist (a seminar has no both-sides mode), starts from
    /// its own defaults, and decides the shape of the notes.
    func setScenario(_ new: Scenario) {
        guard new != scenario else { return }
        let sourceBefore = source, setupBefore = activeSetup
        scenario = new
        Preferences.scenario = new
        if !new.allowedSources.contains(source) {
            source = new.defaultSource
            Preferences.source = source
        }
        setup = new.defaultSetup(from: setup, bothWaysAvailable: MeetingSetup.bothWaysIsAvailableOnThisMac)
        Preferences.meetingSetup = setup
        updateSecondaryRow()
        // Only a change the recognizers feel (another source, another set of languages) restarts the captions.
        if source != sourceBefore || !activeSetup.runsLike(setupBefore) { restartIfRunning() }
    }

    func setSource(_ new: Source) {
        guard new != source else { return }
        source = new
        Preferences.source = new
        restartIfRunning()
    }

    func setInputDevice(_ uid: String?) {
        guard uid != inputDeviceUID else { return }
        inputDeviceUID = uid
        Preferences.inputDeviceUID = uid
        if source != .system { restartIfRunning() }
    }

    /// One term per element. Applies to the very next sentence: the correction runs on the text, so no restart.
    func setVocabulary(_ terms: [String]) {
        var seen = Set<String>()
        let cleaned = terms.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
        guard cleaned != vocabulary else { return }
        vocabulary = cleaned
        // A word typed in Settings is no longer worth offering.
        vocabularySuggestions.removeAll { suggestion in seen.contains(suggestion.lowercased()) }
        Preferences.vocabulary = cleaned
        corrector = VocabularyCorrector(terms: cleaned)
    }

    // MARK: Settings: display

    func setDisplayMode(_ new: DisplayMode) {
        displayMode = new
        Preferences.displayMode = new
    }

    func cycleDisplayMode() {
        setDisplayMode(displayMode == .bar ? .panel : .bar)
    }

    func setBarLines(_ lines: Int) {
        barLines = lines
        Preferences.barLines = lines
    }

    func setTextSize(_ size: TextSize) {
        textSize = size
        Preferences.textSize = size
    }

    /// One step smaller or larger; stops at the ends of the scale.
    func stepTextSize(by delta: Int) {
        let all = TextSize.allCases
        guard let index = all.firstIndex(of: textSize), all.indices.contains(index + delta) else { return }
        setTextSize(all[index + delta])
    }

    func setBackground(_ style: BackgroundStyle) {
        background = style
        Preferences.background = style
    }

    func setBackgroundOpacity(_ value: Double) {
        let clamped = min(max(value, Preferences.opacityRange.lowerBound), Preferences.opacityRange.upperBound)
        backgroundOpacity = clamped
        Preferences.backgroundOpacity = clamped
    }

    func setTranslationLayout(_ layout: TranslationLayout) {
        translationLayout = layout
        Preferences.translationLayout = layout
        updateSecondaryRow()
    }

    /// The show/hide shortcut. When the captions can sit behind other windows and one covers them, it brings them forward
    /// instead of hiding what the person is trying to see.
    func toggleOverlayVisible() {
        if overlayVisible, !keepsOnTop, overlayIsCovered() {
            bringOverlayToFront()
            return
        }
        overlayVisible.toggle()
    }

    /// The quit button on the overlay. Captions that are running are ended by the quit, so that one asks first.
    func requestQuit() {
        guard isRunning else { NSApp.terminate(nil); return }
        let alert = NSAlert()
        alert.messageText = tr("Quit Ieum?", "Ieum을 종료할까요?")
        alert.informativeText = tr("Captions are running. Quitting stops them and saves the transcript so far.", "자막이 켜져 있습니다. 종료하면 자막이 멈추고 지금까지의 기록이 저장됩니다.")
        alert.addButton(withTitle: tr("Quit", "종료"))
        alert.addButton(withTitle: tr("Cancel", "취소"))
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn { NSApp.terminate(nil) }
    }

    func setOverlayVisible(_ visible: Bool) { overlayVisible = visible }

    func setShowsInDock(_ on: Bool) {
        showsInDock = on
        Preferences.showsInDock = on
    }

    func setKeepsOnTop(_ on: Bool) {
        keepsOnTop = on
        Preferences.keepsOnTop = on
    }

    // MARK: Settings: behavior

    /// Takes effect the next time captions start.
    func setShowsWordsSooner(_ on: Bool) {
        showsWordsSooner = on
        Preferences.showsWordsSooner = on
    }

    func setSmoothsReplies(_ on: Bool) {
        smoothsReplies = on
        Preferences.smoothsReplies = on
    }

    func setHidesFromSharing(_ on: Bool) {
        hidesFromSharing = on
        Preferences.hidesFromSharing = on
        ScreenShare.refreshAll()
    }

    func setPointerAvoidance(_ new: PointerAvoidance) {
        pointerAvoidance = new
        Preferences.pointerAvoidance = new
    }

    func setClickThrough(_ on: Bool) {
        clickThrough = on
        Preferences.clickThrough = on
    }

    func setGlobalShortcuts(_ on: Bool) {
        globalShortcuts = on
        Preferences.globalShortcuts = on
    }

    func setUILanguage(_ choice: String) {
        uiLanguage = choice
        Preferences.uiLanguage = choice
        L10n.choice = choice
        // Views re-read their text because `uiLanguage` is published.
    }

    func setScriptDirectory(_ url: URL) {
        Preferences.scriptDirectory = url
        objectWillChange.send()
    }

    func transcriptText() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return finalizedLines.map { line in
            let tag = line.speaker.map { "[\($0.rawValue.uppercased())] " } ?? (activeSetup.isConversation && !line.language.isEmpty ? "[\(line.language.uppercased())] " : "")
            var text = "[\(formatter.string(from: line.time))] \(tag)\(line.text)"
            if let translation = line.translation { text += "\n[\(formatter.string(from: line.time))] → \(translation)" }
            if line.marked { text += "\n[\(formatter.string(from: line.time))] \(line.speaker.map { "[\($0.rawValue.uppercased())] " } ?? "")\(ScriptParser.markSymbol)" }
            return text
        }.joined(separator: "\n")
    }

    // MARK: Translation

    private func updateSecondaryRow() {
        let wanted = activeSetup.translates && (translationLayout == .both || translationNotice != nil)
        if wanted != showsSecondaryRow { showsSecondaryRow = wanted }
    }

    /// (Re)builds the translators the current mode needs. Safe to call at any time, also while listening.
    private func configureTranslation() async {
        translationGeneration += 1
        let generation = translationGeneration
        let old = cancelTranslation()
        translationNotice = nil
        showsFailureNotice = false
        for pipeline in old { await pipeline.close() }
        guard generation == translationGeneration else { return }
        guard isRunning, !stopRequested, activeSetup.translates else {
            updateSecondaryRow()
            return
        }
        var ready: [String: (final: any TextTranslator, interim: any TextTranslator)] = [:]
        var failures: [String] = []
        for pair in activeSetup.translationPairs {
            // Sentences that just ended get a translator of their own, so they never wait behind the interim one.
            let finals = await SystemTranslation.makeTranslator(from: pair.source, to: pair.target)
            let interims = await SystemTranslation.makeTranslator(from: pair.source, to: pair.target)
            switch (finals, interims) {
            case (.success(let final), .success(let interim)): ready[pair.source] = (final, interim)
            case (.failure(let reason), _), (_, .failure(let reason)): failures.append(reason.localizedMessage)
            }
            // A newer configure, a stop, or the end of the session may have happened while this one was preparing.
            guard generation == translationGeneration, isRunning, !stopRequested else { return }
        }
        if !ready.isEmpty { startTranslation(ready) }
        translationNotice = failures.first
        updateSecondaryRow()
    }

    private func startTranslation(_ translators: [String: (final: any TextTranslator, interim: any TextTranslator)]) {
        var made: [String: TranslationPipeline] = [:]
        for (language, pair) in translators { made[language] = TranslationPipeline(translator: pair.final, interimTranslator: pair.interim) }
        pipelines = made
        // One consumer feeds the pipelines, so interim and final submissions keep the order they happened in.
        let (stream, continuation) = AsyncStream.makeStream(of: Feed.self, bufferingPolicy: .unbounded)
        feed = continuation
        var tasks: [Task<Void, Never>] = [
            Task {
                for await item in stream {
                    switch item {
                    case .interim(let text, let language): await made[language]?.submitInterim(text)
                    case .final(let id, let text, let language): await made[language]?.submitFinal(id: id, text: text)
                    }
                }
            },
        ]
        for pipeline in made.values {
            tasks.append(Task { [weak self] in
                for await output in pipeline.outputs { self?.handle(output) }
            })
        }
        translationTasks = tasks
        translationActive = true
        // Sentences that were finalized before the translators were ready still get translated.
        for line in finalizedLines where line.translation == nil && line.session == sessionIndex {
            continuation.yield(.final(line.id, line.text, language: line.language))
        }
        if !partial.isEmpty { continuation.yield(.interim(partial, language: partialLanguage)) }
    }

    /// Synchronously detaches the current pipelines (so nothing more reaches the model from them) and returns them to be closed.
    private func cancelTranslation() -> [TranslationPipeline] {
        feed?.finish()
        feed = nil
        translationTasks.forEach { $0.cancel() }
        translationTasks = []
        let old = Array(pipelines.values)
        pipelines = [:]
        awaitingTranslation.removeAll()
        translationActive = false
        translatedPartial = ""
        refreshBar()
        return old
    }

    private func tearDownTranslation() async {
        translationGeneration += 1
        for pipeline in cancelTranslation() { await pipeline.close() }
    }

    private func handle(_ output: TranslationPipeline.Output) {
        switch output {
        case .interim(let source, let translation):
            // Only the sentence being spoken right now may show an interim translation. A result for the previous
            // sentence can still arrive just after the next one began; it does not match the current text.
            guard !partial.isEmpty, partial.hasPrefix(source) else { return }
            translatedPartial = translation
            clearFailureNotice()
            refreshBar()
        case .final(let id, let translation):
            awaitingTranslation.remove(id)
            guard let index = finalizedLines.firstIndex(where: { $0.id == id }) else { return }
            finalizedLines[index].translation = translation
            finalizedLines[index].provisional = nil
            clearFailureNotice()
            let line = finalizedLines[index]
            recorder?.appendTranslation(translation, forSentenceAt: line.time, targetLanguage: activeSetup.translationTarget(forSpeechIn: line.language), speaker: line.speaker)
            refreshBar()
        case .failed(let id, let message):
            // A slow interim translation is just skipped: the next one replaces it. Only a sentence that never got
            // its translation is worth telling the user about.
            guard let id else { return }
            awaitingTranslation.remove(id)
            translationNotice = tr("Translation failed: \(message)", "번역 실패: \(message)")
            showsFailureNotice = true
            updateSecondaryRow()
            if let index = finalizedLines.firstIndex(where: { $0.id == id }) { finalizedLines[index].provisional = nil }
        }
    }

    /// A "translation failed" notice is temporary: it goes away as soon as translation works again.
    private func clearFailureNotice() {
        guard showsFailureNotice else { return }
        showsFailureNotice = false
        translationNotice = nil
        updateSecondaryRow()
    }

    private func showInput(advice: InputAdvice, level: Float) {
        // A late update from a session that has ended must not leave a warning on an idle bar.
        guard isRunning else { return }
        if advice != inputAdvice { inputAdvice = advice }
        inputLevel = level
    }

    // MARK: Session body

    private func runSession(
        setup: MeetingSetup, locales: [String], source: Source, deviceUID: String?, vocabulary: [String],
        continueTranscript: URL?, generation: Int
    ) async {
        // Lead-in silence pads the recognizer timeline so speech that starts at sample 0 (common after a
        // settings restart) is not clipped; see LeadInCapture and docs/TRANSCRIPTION-RESEARCH.md.
        // Keep the SystemAudioCapture instance so its failureMessage is still readable after wrapping.
        let systemCapture: SystemAudioCapture? = source == .microphone ? nil : SystemAudioCapture()
        let raw: any AudioCapture = LeadInCapture(
            source == .microphone ? MicrophoneCapture(deviceUID: deviceUID) : systemCapture!
        )
        let isCall = source == .call
        // A call reads two inputs inside its own engine; the sound check watches the single input of the other sources.
        let capture: any AudioCapture = isCall ? raw : PausableCapture(
            MeteredCapture(raw, monitor: InputLevelMonitor { [weak self] advice, level in
                Task { @MainActor in self?.showInput(advice: advice, level: level) }
            }),
            gate: pauseGate
        )
        var failure: String?
        var recoverable = false
        var localRecorder: ScriptRecorder?
        let missing = await ModernSpeechSupport.uninstalledLocales(locales)
        if !missing.isEmpty, status == .starting {
            let names = missing.compactMap { SpokenLanguage(code: $0)?.name }.joined(separator: ", ")
            startingNote = tr("Downloading the \(names) speech model (one time, needs internet)…", "\(names) 음성 모델을 내려받는 중 (처음 한 번, 인터넷 필요)…")
        }
        do {
            let directory = Preferences.scriptDirectory
            do {
                // The first-run test leaves no transcript behind. A settings restart keeps writing the same file.
                let tagLanguages = setup.isConversation && !isCall
                if selfTestActive {
                    localRecorder = nil
                } else if let continueTranscript,
                          let continued = try? ScriptRecorder(
                            continuing: continueTranscript, tagLanguages: tagLanguages, tagSpeakers: isCall
                          ) {
                    localRecorder = continued
                } else {
                    localRecorder = try ScriptRecorder(
                        directory: directory, locale: isCall ? "call" : (setup.isConversation ? "conversation" : locales[0]),
                        tagLanguages: tagLanguages, tagSpeakers: isCall
                    )
                }
            } catch {
                throw EngineError.captureFailed(
                    tr("Can't save transcripts to \(directory.path). Choose another folder in Settings, then start again.",
                       "\(directory.path)에 기록을 저장할 수 없습니다. 설정에서 다른 폴더를 고른 뒤 다시 시작하세요.")
                )
            }
            localRecorder?.onFailure { [weak self] reason in
                Task { @MainActor in
                    self?.transcriptWarning = tr("The transcript can no longer be saved (\(reason)). Captions keep running.",
                                                 "기록을 더 이상 저장할 수 없습니다(\(reason)). 자막은 계속 나옵니다.")
                }
            }
            recorder = localRecorder
            scriptFile = localRecorder?.fileURL
            if continueTranscript == nil { resetMinutes() }

            var options = EngineOptions(vocabulary: vocabulary)
            options.correctsTranscript = false
            options.showsWordsSooner = showsWordsSooner
            // Closing a sentence at a pause makes the English recognizer mangle the first words of the next sentence
            // (word error rate 7 % became 15 to 20 % on speech with pauses), and on its own it already closes English
            // sentences about 0.9 s after the speaker stops. Korean needs the pause (its sentences stay open for about
            // 2.6 s), and so does conversation mode, whose language decision waits for finished sentences.
            if !setup.isConversation { options.disablePauseFinalizationIfEnglish(locales[0]) }
            let started: (engine: any TranscriberEngine, events: AsyncThrowingStream<TranscriptionEvent, Error>)
            if isCall {
                // Echo cancellation keeps the other side's voice, played through the speakers, out of the microphone. It only
                // works on the default input, so a microphone chosen in Settings is used as it is and EchoGuard filters the leak.
                let call = CallEngine(
                    theirLocale: locale(for: setup.heard), myLocale: locale(for: setup.shown ?? setup.heard),
                    options: options,
                    microphone: LeadInCapture(
                        MicrophoneCapture(voiceProcessing: deviceUID == nil, deviceUID: deviceUID)
                    )
                )
                started = (call, try await call.events(from: capture))
            } else if setup.isConversation {
                started = try await EngineFactory.startConversation(locales: locales, options: options, capture: capture)
            } else {
                started = try await EngineFactory.start(choice: .auto, localeID: locales[0], options: options, capture: capture)
            }
            // A halt for an older generation must not adopt this engine (and later stop the replacement).
            guard generation == captureGeneration else {
                await started.engine.stop()
                if recorder === localRecorder {
                    localRecorder?.close()
                    recorder = nil
                }
                return
            }
            engine = started.engine
            if stopRequested {
                await started.engine.stop()
            } else {
                status = .listening
                listeningSince = Date()
                // Translation is prepared in the background so it never delays the first captions.
                Task { await configureTranslation() }
            }
            for try await event in started.events {
                apply(event)
            }
            // The events ended without the user asking for it: the audio source went away.
            if !stopRequested {
                if let reason = systemCapture?.failureMessage {
                    failure = tr("System audio stopped (\(reason)). It cannot be captured while the display is asleep or its source changed. Start captions again.",
                                 "시스템 소리 입력이 멈췄습니다(\(reason)). 디스플레이가 꺼졌거나 소리 출력이 바뀌면 캡처할 수 없습니다. 자막을 다시 시작하세요.")
                } else {
                    failure = tr("Captions stopped because the audio input ended. Start captions again.",
                                 "소리 입력이 끝나서 자막이 멈췄습니다. 자막을 다시 시작하세요.")
                }
            }
        } catch {
            failure = Self.describe(error)
            // The speech recognizer itself gave up (it does that now and then); starting over fixes it.
            recoverable = (error as NSError).domain == "SFSpeechErrorDomain"
        }
        // The last sentences are only just final: give their translations a moment before the translators close.
        await finishTranslation()
        if recorder === localRecorder {
            localRecorder?.close()
            recorder = nil
            markPending = false
            pendingMarkSpeaker = nil
        }
        if generation == captureGeneration {
            engine = nil
            sessionTask = nil
        }
        pruneTask?.cancel()
        pruneTask = nil
        // A superseded generation (late task after a replacement already started) must not drive lifecycle.
        guard generation == captureGeneration else { return }
        let shouldRestart = sessionControl.noteSessionEnded()
        // A recognizer error while winding down is not worth showing; the user already asked to stop.
        status = failure != nil && !stopRequested ? .error(failure ?? "") : .idle
        // Settings restart keeps the meeting open (`shouldRestart`). "New conversation" uses
        // `isStartingNewConversation` so wrap-up still runs when the user stops during a settings halt.
        if stopRequested, !selfTestActive, !shouldRestart, !isStartingNewConversation { noteMeetingFinished() }
        if status == .idle { partial = "" }
        if shouldRestart {
            start(continuingMeeting: true)
        } else if recoverable, !stopRequested, allowAutoRestart() {
            status = .idle
            autoRestartTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(600))
                guard !Task.isCancelled else { return }
                self?.start()
            }
        }
    }

    /// At most three automatic restarts in two minutes, so a persistent problem is shown instead of looping.
    private func allowAutoRestart() -> Bool {
        let now = Date()
        autoRestarts = autoRestarts.filter { now.timeIntervalSince($0) < 120 }
        guard autoRestarts.count < 3 else { return false }
        autoRestarts.append(now)
        return true
    }

    /// Waits (bounded) for the translations of sentences that just ended, then closes the translators.
    private func finishTranslation() async {
        let deadline = Date().addingTimeInterval(2.5)
        while !awaitingTranslation.isEmpty, pipelines.isEmpty == false, Date() < deadline {
            try? await Task.sleep(for: .milliseconds(50))
        }
        await tearDownTranslation()
    }

    /// Asks for a name for the transcript of the meeting that just ended ("Budget meeting") and renames the file and its exports.
    func renameLastTranscript() {
        guard !isRunning, let url = scriptFile, FileManager.default.fileExists(atPath: url.path) else { return }
        let alert = NSAlert()
        alert.messageText = tr("Name this meeting", "이 회의에 이름 붙이기")
        alert.informativeText = tr("The transcript and the subtitle files made from it take this name.", "기록과 그 기록에서 만든 자막 파일의 이름이 됩니다.")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        field.stringValue = url.deletingPathExtension().lastPathComponent
        alert.accessoryView = field
        alert.addButton(withTitle: tr("Rename", "이름 바꾸기"))
        alert.addButton(withTitle: tr("Cancel", "취소"))
        alert.window.initialFirstResponder = field
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            if let renamed = try TranscriptFiles.rename(url, to: field.stringValue) { transcriptMoved(to: renamed) }
        } catch {
            let failure = NSAlert()
            failure.messageText = tr("Could not rename the transcript", "기록의 이름을 바꾸지 못했습니다")
            failure.informativeText = error.localizedDescription
            failure.runModal()
        }
    }

    func transcriptMoved(to url: URL) {
        let old = scriptFile
        scriptFile = url
        // The minutes file beside the transcript moved with it.
        if let old, let minutesFile {
            let oldBase = old.deletingPathExtension().lastPathComponent
            let tail = minutesFile.deletingPathExtension().lastPathComponent.dropFirst(oldBase.count)
            self.minutesFile = url.deletingLastPathComponent().appendingPathComponent(url.deletingPathExtension().lastPathComponent + tail).appendingPathExtension("md")
        }
    }

    /// Whether what is on screen is being (or was) saved, and where.
    var saveState: TranscriptSaveState {
        TranscriptSaveState.resolve(
            running: isRunning, file: scriptFile,
            fileExists: scriptFile.map { FileManager.default.fileExists(atPath: $0.path) } ?? false,
            hasLines: !finalizedLines.isEmpty, failure: transcriptWarning
        )
    }

    /// The transcript itself, selected in Finder; the folder when there is no file yet.
    func showTranscriptInFinder() {
        if let file = saveState.file {
            NSWorkspace.shared.activateFileViewerSelecting([file])
        } else {
            let directory = Preferences.scriptDirectory
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            NSWorkspace.shared.open(directory)
        }
    }

    /// Whether there is a finished transcript from this run of the app that can be named.
    var canNameLastTranscript: Bool { !isRunning && !isWritingMinutes && scriptFile.map { FileManager.default.fileExists(atPath: $0.path) } == true }

    /// The setup the engines run. In a call both sides are recognized, each in its own language, so both directions are translated.
    var activeSetup: MeetingSetup { source == .call && setup.translates ? setup.speakingBothWays(true) : setup }

    private func locale(for language: SpokenLanguage) -> String {
        language == .english ? englishVariant.rawValue : language.defaultLocale
    }

    /// The recognizer locale for a language, with the chosen English accent.
    func recognitionLocale(for language: SpokenLanguage) -> String { locale(for: language) }

    /// When the first audio of this listening run was heard; the clock for `spokenTime`.
    private var listeningSince: Date?

    /// When a sentence was said: the start of the audio plus where in it the sentence begins. Its arrival time is much
    /// later, because a recognizer reports a sentence only after it ended (Korean and Japanese sentences stay open for
    /// about 15 seconds), and the transcript is for finding the moment again.
    private func spokenTime(_ event: TranscriptionEvent) -> Date {
        guard let start = event.audioStart, start >= 0, let since = listeningSince else { return event.timestamp }
        return min(since.addingTimeInterval(start), event.timestamp)
    }

    private func apply(_ event: TranscriptionEvent) {
        // The person is quietly dictating a reply on the same microphone: that is not part of the meeting.
        if dictationActive, source != .system { return }
        var text = corrector.correct(RepetitionGuard.collapse(TranscriptCleaner.clean(event.text)))
        let language = String(event.locale.prefix(2))
        if event.isFinal {
            text = ChinesePunctuation.finalized(text, language: language)
            // In a call the other side may still be mid-sentence: a sentence that ended on one side keeps that line on screen.
            let otherIsSpeaking = event.speaker != nil && !partial.isEmpty && partialSpeaker != event.speaker
            let provisional = !otherIsSpeaking && !translatedPartial.isEmpty ? translatedPartial : nil
            if !otherIsSpeaking {
                partial = ""
                translatedPartial = ""
            }
            guard !text.isEmpty else { return }
            let spoken = spokenTime(event)
            var line = TranscriptLine(time: spoken, text: text)
            line.language = language
            line.speaker = event.speaker
            line.session = sessionIndex
            line.provisional = translationActive ? provisional : nil
            line.file = recorder?.fileURL
            finalizedLines.append(line)
            if finalizedLines.count > Self.maxLines { finalizedLines.removeFirst(finalizedLines.count - Self.maxLines) }
            barEntries.append(BarEntry(id: line.id, time: event.timestamp, text: text))
            refreshBar()
            recorder?.append(TranscriptionEvent(text: text, isFinal: true, locale: event.locale, timestamp: spoken, speaker: event.speaker))
            if markPending, pendingMarkSpeaker == nil || pendingMarkSpeaker == event.speaker {
                markPending = false
                pendingMarkSpeaker = nil
                setMark(line.id, marked: true)
            }
            if pipelines[language] != nil { awaitingTranslation.insert(line.id) }
            feed?.yield(.final(line.id, text, language: language))
        } else {
            if partialLanguage != language { partialLanguage = language; translatedPartial = "" }
            partialSpeaker = event.speaker
            partial = text
            feed?.yield(.interim(text, language: language))
        }
    }

    // MARK: Bar text and fading

    private func startPruning() {
        pruneTask?.cancel()
        pruneTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                self?.tick()
            }
        }
    }

    private func tick() {
        refreshBar()
    }

    private func refreshBar() {
        let cutoff = Date().addingTimeInterval(-Self.barLinger)
        barEntries.removeAll { $0.time < cutoff }
        let recent = barEntries.suffix(3)
        let text = TextScript.join(recent.map(\.text))
        if text != barFinalText { barFinalText = text }

        // Confirmed translations come first; everything after the first unconfirmed sentence is tentative.
        var confirmed: [String] = []
        var tentative: [String] = []
        for entry in recent {
            let line = finalizedLines.last { $0.id == entry.id }
            if tentative.isEmpty, let final = line?.translation {
                confirmed.append(final)
            } else if let guess = line?.displayTranslation {
                tentative.append(guess)
            }
        }
        if !translatedPartial.isEmpty { tentative.append(translatedPartial) }
        let value = (TextScript.join(confirmed), TextScript.join(tentative))
        if value != barTranslation { barTranslation = value }
    }

    private static func describe(_ error: Error) -> String {
        if let error = error as? EngineError, let message = error.errorDescription { return message }
        return tr("Something went wrong: \(error.localizedDescription)", "문제가 생겼습니다: \(error.localizedDescription)")
    }
}
