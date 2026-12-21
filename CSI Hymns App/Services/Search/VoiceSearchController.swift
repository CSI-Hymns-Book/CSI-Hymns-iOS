import AVFoundation
import Foundation
import Observation
import Speech

/// The language someone speaks a search in. Apple's recognizer has no Kannada, so Kannada speech
/// goes through the Hindi one: it writes the sounds in Hindi script, which the search turns into
/// Kannada script (see `IndicScript`).
enum VoiceSearchLanguage: String, CaseIterable, Identifiable {
    case kannada
    case english

    var id: String { rawValue }

    var recognizerLocale: Locale {
        switch self {
        case .kannada: Locale(identifier: "hi-IN")
        case .english: Locale(identifier: "en-IN")
        }
    }

    /// Fits beside the mic in a search bar.
    var shortLabel: String {
        switch self {
        case .kannada: "ಕ"
        case .english: "EN"
        }
    }

    var name: String {
        switch self {
        case .kannada: "ಕನ್ನಡ"
        case .english: "English"
        }
    }

    var next: VoiceSearchLanguage { self == .kannada ? .english : .kannada }
}

/// Listens through the microphone and hands back what is said while it is being said, so a
/// search can update word by word. Stops by itself shortly after the speaker goes quiet.
@Observable
final class VoiceSearchController {
    enum State: Equatable {
        case idle
        case listening
        case denied
        case unavailable(String)
    }

    private(set) var state: State = .idle
    var isListening: Bool { state == .listening }

    /// How long to wait for the first word before giving up.
    private static let noSpeechTimeout: Duration = .seconds(5)
    /// How long a pause after speaking ends the search.
    private static let silenceTimeout: Duration = .seconds(1.6)
    private static let tapBufferSize: AVAudioFrameCount = 1024

    @ObservationIgnored private let audioEngine = AVAudioEngine()
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    @ObservationIgnored private var stopTimer: Task<Void, Never>?
    @ObservationIgnored private var onText: ((String) -> Void)?

    /// Starts listening in `language`, calling `onText` with the words heard so far each time
    /// they change. Calling it while listening stops instead.
    func toggle(language: VoiceSearchLanguage, onText: @escaping (String) -> Void) {
        if isListening {
            stop()
        } else {
            Task { await start(language: language, onText: onText) }
        }
    }

    func start(language: VoiceSearchLanguage, onText: @escaping (String) -> Void) async {
        guard state != .listening else { return }
        guard await Self.requestPermissions() else {
            state = .denied
            return
        }
        guard let recognizer = SFSpeechRecognizer(locale: language.recognizerLocale), recognizer.isAvailable else {
            state = .unavailable("Voice search isn't available right now. Check your internet connection and try again.")
            return
        }
        do {
            try beginRecognition(with: recognizer)
            self.onText = onText
            state = .listening
            HapticsManager.shared.triggerLight()
            scheduleStop(after: Self.noSpeechTimeout)
        } catch {
            print("VoiceSearchController: could not start listening: \(error)")
            tearDown()
            state = .unavailable("The microphone couldn't start. Please try again.")
        }
    }

    func stop() {
        guard state == .listening else { return }
        tearDown()
        state = .idle
        HapticsManager.shared.triggerSelection()
    }

    /// Clears a denied or unavailable state once it has been shown.
    func acknowledgeProblem() {
        if state != .listening { state = .idle }
    }

    // MARK: - Recognition

    private func beginRecognition(with recognizer: SFSpeechRecognizer) throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement, options: [.duckOthers])
        try session.setActive(true, options: .notifyOthersOnDeactivation)

        let input = audioEngine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw VoiceSearchError.noMicrophone }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = false
        request.taskHint = .search

        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: Self.tapBufferSize, format: format, block: Self.makeTap(feeding: request))
        audioEngine.prepare()
        try audioEngine.start()

        self.request = request
        task = recognizer.recognitionTask(with: request, resultHandler: Self.makeResultHandler(for: self))
    }

    private func handle(text: String?, isFinal: Bool, failed: Bool) {
        guard state == .listening else { return }
        if let text, !text.isEmpty {
            onText?(text)
            scheduleStop(after: Self.silenceTimeout)
        }
        if isFinal || failed { stop() }
    }

    private func scheduleStop(after delay: Duration) {
        stopTimer?.cancel()
        stopTimer = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.stop()
        }
    }

    private func tearDown() {
        stopTimer?.cancel()
        stopTimer = nil
        if audioEngine.isRunning { audioEngine.stop() }
        audioEngine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
        onText = nil
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            print("VoiceSearchController: could not release the audio session: \(error)")
        }
    }

    // MARK: - Off the main actor
    // The audio tap and the recognizer call back on their own threads, so their closures are
    // built outside the main actor and hop back to it with plain values.

    private nonisolated static func makeTap(feeding request: SFSpeechAudioBufferRecognitionRequest) -> AVAudioNodeTapBlock {
        { buffer, _ in request.append(buffer) }
    }

    private nonisolated static func makeResultHandler(
        for owner: VoiceSearchController
    ) -> (SFSpeechRecognitionResult?, Error?) -> Void {
        { [weak owner] result, error in
            let text = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            let failed = error != nil
            Task { @MainActor in owner?.handle(text: text, isFinal: isFinal, failed: failed) }
        }
    }

    private nonisolated static func requestPermissions() async -> Bool {
        let speech = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
        }
        guard speech else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }
}

private enum VoiceSearchError: Error {
    case noMicrophone
}
