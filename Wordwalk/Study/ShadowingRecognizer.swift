import AVFoundation
import Observation
import Speech
import os

/// On-device speech recognition for shadowing (SPEC §4, §8). Uses `SpeechTranscriber` when its en-US
/// model is already installed, otherwise `SFSpeechRecognizer` with on-device recognition required.
/// It never asks the system to download a model, so the app makes no network calls (D-040).
@Observable
final class ShadowingRecognizer {
    enum Availability: Equatable {
        case unknown
        case ready
        /// The microphone or speech recognition was not allowed.
        case denied
        /// No on-device English model.
        case unavailable
    }

    private(set) var availability: Availability = .unknown
    private(set) var isListening = false
    /// What was heard so far (volatile results included).
    private(set) var heard = ""

    @ObservationIgnored private var usesTranscriber = false
    @ObservationIgnored private var legacyRecognizer: SFSpeechRecognizer?
    @ObservationIgnored private var transcriber: TranscriberBackend?
    @ObservationIgnored private var legacy: LegacyBackend?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private let logger = Logger(subsystem: "app.wordwalk", category: "shadowing")

    static let locale = Locale(identifier: "en-US")

    /// Asks for the microphone and speech recognition (only the first time) and finds a recognizer.
    func prepare() async {
        guard availability == .unknown else { return }
        guard await Self.microphoneAllowed(), await Self.speechRecognitionAllowed() else {
            availability = .denied
            return
        }
        if SpeechTranscriber.isAvailable, await Self.transcriberModelInstalled() {
            usesTranscriber = true
            availability = .ready
        } else if let recognizer = SFSpeechRecognizer(locale: Self.locale), recognizer.supportsOnDeviceRecognition {
            legacyRecognizer = recognizer
            availability = .ready
        } else {
            availability = .unavailable
        }
        logger.info("Shadowing recognizer: \(String(describing: self.availability), privacy: .public)")
    }

    func start() async {
        guard availability == .ready, !isListening else { return }
        heard = ""
        generation += 1
        let current = generation
        let onText: @Sendable (String) -> Void = { [weak self] text in
            Task { @MainActor in
                guard let self, self.generation == current else { return }
                self.heard = text
            }
        }
        isListening = true
        do {
            if usesTranscriber {
                let backend = TranscriberBackend()
                transcriber = backend
                try await backend.start(locale: Self.locale, onText: onText)
            } else if let legacyRecognizer {
                let backend = LegacyBackend()
                legacy = backend
                try backend.start(recognizer: legacyRecognizer, onText: onText)
            }
        } catch {
            logger.error("Listening failed: \(String(describing: error), privacy: .public)")
            await stop()
            availability = .unavailable
        }
    }

    func stop() async {
        guard isListening else { return }
        isListening = false
        if let transcriber {
            await transcriber.stop()
        }
        legacy?.stop()
        transcriber = nil
        legacy = nil
    }

    // MARK: Permissions

    private static func microphoneAllowed() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: true
        case .notDetermined: await AVCaptureDevice.requestAccess(for: .audio)
        default: false
        }
    }

    private static func speechRecognitionAllowed() async -> Bool {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: true
        case .notDetermined: await requestSpeechAuthorization() == .authorized
        default: false
        }
    }

    private nonisolated static func requestSpeechAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
    }

    private static func transcriberModelInstalled() async -> Bool {
        let wanted = locale.identifier(.bcp47)
        return await SpeechTranscriber.installedLocales.contains { $0.identifier(.bcp47) == wanted }
    }
}

enum ShadowingError: Error {
    case noAudioFormat
    case noConverter
}

/// SpeechAnalyzer + SpeechTranscriber fed from the microphone.
private nonisolated final class TranscriberBackend: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private var analyzer: SpeechAnalyzer?
    private var continuation: AsyncStream<AnalyzerInput>.Continuation?
    private var results: Task<Void, Never>?

    func start(locale: Locale, onText: @escaping @Sendable (String) -> Void) async throws {
        let transcriber = SpeechTranscriber(
            locale: locale, transcriptionOptions: [], reportingOptions: [.volatileResults], attributeOptions: [])
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
            throw ShadowingError.noAudioFormat
        }
        try await analyzer.prepareToAnalyze(in: format)
        let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
        self.analyzer = analyzer
        self.continuation = continuation
        results = Task {
            var finished = ""
            do {
                for try await result in transcriber.results {
                    let text = String(result.text.characters)
                    if result.isFinal {
                        finished += text + " "
                        onText(finished)
                    } else {
                        onText(finished + text)
                    }
                }
            } catch {
                return
            }
        }
        try await analyzer.start(inputSequence: stream)

        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard let converter = AVAudioConverter(from: inputFormat, to: format) else { throw ShadowingError.noConverter }
        input.installTap(
            onBus: 0, bufferSize: 4096, format: inputFormat,
            block: Self.tap(converter: converter, format: format, continuation: continuation))
        engine.prepare()
        try engine.start()
    }

    func stop() async {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        continuation?.finish()
        try? await analyzer?.finalizeAndFinishThroughEndOfInput()
        await results?.value
    }

    /// Converts microphone buffers to the analyzer's format. Runs on the audio thread, so it is made in a
    /// nonisolated context and touches nothing else.
    private static func tap(
        converter: AVAudioConverter, format: AVAudioFormat, continuation: AsyncStream<AnalyzerInput>.Continuation
    ) -> AVAudioNodeTapBlock {
        { buffer, _ in
            let ratio = format.sampleRate / buffer.format.sampleRate
            let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 16
            guard let converted = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return }
            let feeder = BufferFeeder(buffer: buffer)
            var error: NSError?
            converter.convert(to: converted, error: &error) { _, status in feeder.next(status) }
            if error == nil, converted.frameLength > 0 {
                continuation.yield(AnalyzerInput(buffer: converted))
            }
        }
    }
}

/// Hands one buffer to an `AVAudioConverter`, then reports that no more data is ready.
private nonisolated final class BufferFeeder: @unchecked Sendable {
    private var buffer: AVAudioPCMBuffer?

    init(buffer: AVAudioPCMBuffer) {
        self.buffer = buffer
    }

    func next(_ status: UnsafeMutablePointer<AVAudioConverterInputStatus>) -> AVAudioBuffer? {
        guard let buffer else {
            status.pointee = .noDataNow
            return nil
        }
        self.buffer = nil
        status.pointee = .haveData
        return buffer
    }
}

/// SFSpeechRecognizer with on-device recognition required.
private nonisolated final class LegacyBackend: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?

    func start(recognizer: SFSpeechRecognizer, onText: @escaping @Sendable (String) -> Void) throws {
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        self.request = request
        task = recognizer.recognitionTask(with: request, resultHandler: Self.handler(onText))
        let input = engine.inputNode
        input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0), block: Self.tap(request))
        engine.prepare()
        try engine.start()
    }

    func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        request?.endAudio()
    }

    private static func handler(
        _ onText: @escaping @Sendable (String) -> Void
    ) -> (SFSpeechRecognitionResult?, (any Error)?) -> Void {
        { result, _ in
            if let result { onText(result.bestTranscription.formattedString) }
        }
    }

    private static func tap(_ request: SFSpeechAudioBufferRecognitionRequest) -> AVAudioNodeTapBlock {
        { buffer, _ in request.append(buffer) }
    }
}
