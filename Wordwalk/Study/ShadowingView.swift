import SwiftUI
import WordwalkKit

/// One sentence to repeat aloud.
struct ShadowLine: Identifiable, Equatable {
    var id: Int
    var en: String
    var ru: String?
}

/// Shadowing (SPEC §8, type 8): listen, then say the sentence aloud. On-device recognition shows which
/// words it heard; "Got it" / "Not yet" are always there, and nothing here blocks progress or changes
/// the memory of any word.
@Observable
final class ShadowingController {
    enum Phase: Equatable {
        case ready
        case listening
        case checked
        case summary
    }

    let lines: [ShadowLine]
    let recognizer = ShadowingRecognizer()
    private(set) var index = 0
    private(set) var phase: Phase = .ready
    /// Which words of the current sentence were heard (after listening).
    private(set) var matches: [Bool] = []
    private(set) var gotIt = 0
    @ObservationIgnored private weak var model: AppModel?
    @ObservationIgnored private var autoStop: Task<Void, Never>?

    /// Listening stops by itself after this long.
    static let maxListening: Duration = .seconds(12)

    init(lines: [ShadowLine], model: AppModel) {
        self.lines = lines
        self.model = model
    }

    var line: ShadowLine? { lines.indices.contains(index) ? lines[index] : nil }

    /// Words heard so far, live while listening.
    var liveMatches: [Bool] {
        guard let line else { return [] }
        return ShadowingMatch.match(target: line.en, heard: recognizer.heard)
    }

    func begin() async {
        if let heard = DebugLaunchOptions.shadowHeard, let line {
            matches = ShadowingMatch.match(target: line.en, heard: heard)
            phase = .checked
            return
        }
        listen()
        await recognizer.prepare()
    }

    func listen() {
        guard phase != .listening, let line else { return }
        model?.speak(line.en)
    }

    func startListening() async {
        guard recognizer.availability == .ready, phase == .ready || phase == .checked else { return }
        model?.speaker.stop()
        matches = []
        phase = .listening
        await recognizer.start()
        guard recognizer.isListening else {
            phase = .ready
            return
        }
        autoStop?.cancel()
        autoStop = Task { [weak self] in
            try? await Task.sleep(for: Self.maxListening)
            guard !Task.isCancelled else { return }
            await self?.stopListening()
        }
    }

    func stopListening() async {
        guard phase == .listening else { return }
        autoStop?.cancel()
        await recognizer.stop()
        if let line {
            matches = ShadowingMatch.match(target: line.en, heard: recognizer.heard)
        }
        phase = .checked
    }

    /// Stops as soon as every word was heard.
    func heardChanged() async {
        guard phase == .listening, !liveMatches.isEmpty, liveMatches.allSatisfy({ $0 }) else { return }
        await stopListening()
    }

    func selfCheck(_ ok: Bool) async {
        await stopListening()
        if ok { gotIt += 1 }
        index += 1
        matches = []
        if index >= lines.count {
            phase = .summary
        } else {
            phase = .ready
            listen()
        }
    }

    func close() {
        autoStop?.cancel()
        Task { await recognizer.stop() }
        model?.speaker.stop()
        model?.shadowing = nil
    }
}

struct ShadowingView: View {
    var shadowing: ShadowingController
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: DS.Spacing.l) {
                Button {
                    shadowing.close()
                } label: {
                    Image(systemName: "xmark")
                        .font(.title3.weight(.semibold))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .help(Text("shadowing.leave"))
                .accessibilityLabel(Text("shadowing.leave"))
                .accessibilityIdentifier("ui.session.close")

                Text("shadowing.title")
                    .font(.headline)
                ProgressView(value: Double(shadowing.index), total: Double(max(shadowing.lines.count, 1)))
                    .tint(.accentColor)
                Text(verbatim: "\(min(shadowing.index + 1, shadowing.lines.count))/\(shadowing.lines.count)")
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, DS.Spacing.xl)
            .padding(.vertical, DS.Spacing.l)

            ScrollView {
                VStack(spacing: DS.Spacing.xl) {
                    if shadowing.phase == .summary {
                        summary
                    } else if let line = shadowing.line {
                        sentence(line)
                    }
                }
                .frame(maxWidth: 640)
                .padding(.horizontal, DS.Spacing.xxl)
                .padding(.vertical, DS.Spacing.xxxl)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Color(nsColor: .windowBackgroundColor).ignoresSafeArea())
        .task { await shadowing.begin() }
        .onChange(of: shadowing.recognizer.heard) { Task { await shadowing.heardChanged() } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("screen.shadowing")
    }

    @ViewBuilder private func sentence(_ line: ShadowLine) -> some View {
        let phase = shadowing.phase
        let matches = phase == .listening ? shadowing.liveMatches : shadowing.matches

        Text("shadowing.hint")
            .font(.callout)
            .foregroundStyle(.secondary)

        VStack(spacing: DS.Spacing.m) {
            Text(highlighted(line.en, matches: phase == .ready ? [] : matches))
                .font(.system(size: 28, weight: .semibold))
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("ui.shadowing.sentence")
            if let ru = line.ru {
                Text(verbatim: ru)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .card(padding: DS.Spacing.xl)

        HStack(spacing: DS.Spacing.m) {
            Button {
                shadowing.listen()
            } label: {
                Label("shadowing.listen", systemImage: "speaker.wave.2.fill")
            }
            .keyboardShortcut("r", modifiers: .command)
            .disabled(phase == .listening)

            if shadowing.recognizer.availability == .ready {
                Button {
                    Task { await shadowing.primaryActionForMicrophone() }
                } label: {
                    Label(
                        phase == .listening
                            ? "shadowing.stop" : phase == .checked ? "shadowing.again" : "shadowing.speak",
                        systemImage: phase == .listening ? "stop.fill" : "mic.fill")
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(phase == .checked ? nil : KeyboardShortcut(.return, modifiers: []))
                .accessibilityIdentifier("ui.shadowing.microphone")
            }
        }
        .controlSize(.large)

        status(matches: matches)

        HStack(spacing: DS.Spacing.m) {
            Button {
                Task { await shadowing.selfCheck(false) }
            } label: {
                Text("shadowing.notYet").frame(minWidth: 120)
            }
            .keyboardShortcut("2", modifiers: [])
            Button {
                Task { await shadowing.selfCheck(true) }
            } label: {
                Text("shadowing.gotIt").frame(minWidth: 120)
            }
            .keyboardShortcut("1", modifiers: [])
            .modifier(DefaultIfChecked(isChecked: phase == .checked || shadowing.recognizer.availability != .ready))
        }
        .controlSize(.large)
        .padding(.top, DS.Spacing.s)
    }

    @ViewBuilder private func status(matches: [Bool]) -> some View {
        switch shadowing.recognizer.availability {
        case .denied:
            Text("shadowing.denied")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        case .unavailable:
            Text("shadowing.unavailable")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        case .unknown, .ready:
            switch shadowing.phase {
            case .listening:
                Label("shadowing.listening", systemImage: "waveform")
                    .symbolEffect(.variableColor.iterative)
                    .foregroundStyle(.tint)
            case .checked:
                if matches.contains(true) {
                    Text("shadowing.heard \(matches.filter { $0 }.count) \(matches.count)")
                        .font(.headline)
                        .foregroundStyle(matches.allSatisfy { $0 } ? DS.Palette.success : .primary)
                        .accessibilityIdentifier("ui.shadowing.result")
                } else {
                    Text("shadowing.nothingHeard")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            default:
                EmptyView()
            }
        }
    }

    private var summary: some View {
        VStack(spacing: DS.Spacing.xl) {
            MascotView(mood: shadowing.gotIt * 2 >= shadowing.lines.count ? .pride : .joy, height: 180)
            Text("shadowing.summary \(shadowing.gotIt) \(shadowing.lines.count)")
                .font(.title2.bold())
            Button {
                shadowing.close()
            } label: {
                Text("shadowing.done").frame(minWidth: 160)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
        }
    }

    /// Heard words in the accent color, missed ones dimmed; before listening, the plain sentence.
    private func highlighted(_ sentence: String, matches: [Bool]) -> AttributedString {
        var result = AttributedString()
        var wordIndex = 0
        for segment in TextSegment.split(sentence) {
            var part = AttributedString(segment.text)
            if segment.isWord, !matches.isEmpty {
                let heard = matches.indices.contains(wordIndex) && matches[wordIndex]
                part.foregroundColor = heard ? DS.Palette.success : Color.secondary.opacity(0.7)
                wordIndex += 1
            }
            result += part
        }
        return result
    }
}

/// "Got it" is the default button once the sentence was checked (or when there is no recognizer).
private struct DefaultIfChecked: ViewModifier {
    var isChecked: Bool

    func body(content: Content) -> some View {
        if isChecked {
            content.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
        } else {
            content
        }
    }
}

extension ShadowingController {
    /// The microphone button: start, stop, or try the same sentence again.
    func primaryActionForMicrophone() async {
        switch phase {
        case .listening: await stopListening()
        case .ready, .checked: await startListening()
        case .summary: break
        }
    }
}
