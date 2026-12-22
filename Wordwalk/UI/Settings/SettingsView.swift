import AVFoundation
import SwiftUI
import WordwalkKit

struct SettingsView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case general
        case phone
        case backup
        case about

        var id: String { rawValue }

        var title: LocalizedStringKey {
            switch self {
            case .general: "settings.tab.general"
            case .phone: "settings.tab.phone"
            case .backup: "settings.tab.backup"
            case .about: "settings.tab.about"
            }
        }
    }

    @State private var tab: Tab = DebugLaunchOptions.settingsTab ?? .general

    var body: some View {
        VStack(spacing: 0) {
            Picker("settings.tab.label", selection: $tab) {
                ForEach(Tab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 480)
            .padding(.top, DS.Spacing.l)
            .padding(.bottom, DS.Spacing.xs)

            Group {
                switch tab {
                case .general: GeneralSettingsView()
                case .phone: PhoneSettingsView()
                case .backup: BackupSettingsView()
                case .about: AboutView()
                }
            }
            .frame(maxWidth: 720)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

struct GeneralSettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var retention = AppSettings().desiredRetention
    @State private var volume = AppSettings().soundVolume
    @State private var voices: [SpeechVoice] = []

    var body: some View {
        Form {
            Section("settings.section.interface") {
                Picker("settings.language", selection: binding(\.language, .language) { .string($0.rawValue) }) {
                    Text(verbatim: "Русский").tag(AppLanguage.ru)
                    Text(verbatim: "English").tag(AppLanguage.en)
                }
                .pickerStyle(.segmented)
                Picker("settings.appearance", selection: binding(\.appearance, .appearance) { .string($0.rawValue) }) {
                    Text("settings.appearance.dark").tag(AppAppearance.dark)
                    Text("settings.appearance.light").tag(AppAppearance.light)
                    Text("settings.appearance.system").tag(AppAppearance.system)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("ui.settings.appearance")
                LabeledContent {
                    AccentPicker()
                } label: {
                    Text("settings.accent")
                    Text("settings.accent.help")
                }
            }

            Section {
                Picker(
                    "settings.newItemsPerDay", selection: binding(\.newItemsPerDay, .newItemsPerDay) { .int(Int64($0)) }
                ) {
                    ForEach(AppSettings.newItemsOptions, id: \.self) { Text(verbatim: "\($0)").tag($0) }
                }
                .pickerStyle(.segmented)
                Picker("settings.dailyGoal", selection: binding(\.dailyGoalXP, .dailyGoalXP) { .int(Int64($0)) }) {
                    ForEach(AppSettings.dailyGoalOptions, id: \.self) { Text("settings.xpValue \($0)").tag($0) }
                }
                .pickerStyle(.segmented)
                LabeledContent {
                    HStack(spacing: DS.Spacing.m) {
                        Slider(value: $retention, in: AppSettings.retentionRange, step: 0.01) { editing in
                            if !editing { commitRetention() }
                        }
                        .frame(maxWidth: 220)
                        Text(retention, format: .percent.precision(.fractionLength(0)))
                            .monospacedDigit()
                            .frame(width: 44, alignment: .trailing)
                    }
                } label: {
                    Text("settings.retention")
                    Text("settings.retention.help")
                }
            } header: {
                Text("settings.section.learning")
            }

            Section("settings.section.voice") {
                Picker("settings.voice", selection: voiceSelection) {
                    Text("settings.voice.automatic").tag(String?.none)
                    ForEach(voices) { voice in
                        Text(verbatim: voice.name).tag(Optional(voice.id))
                    }
                }
                Picker("settings.speechRate", selection: binding(\.speechRate, .speechRate) { .string($0.rawValue) }) {
                    Text("settings.speechRate.normal").tag(SpeechRate.normal)
                    Text("settings.speechRate.slow").tag(SpeechRate.slow)
                }
                .pickerStyle(.segmented)
                LabeledContent {
                    Button("settings.voice.test") {
                        model.speaker.speak(
                            "Hi! I'm Biscuit. Let's go for a walk.",
                            voiceID: model.settings.voiceIdentifier, rate: model.settings.speechRate)
                    }
                } label: {
                    Text("settings.voice.testLabel")
                }
                LabeledContent {
                    VoiceSettingsButton()
                } label: {
                    Text("settings.voice.more")
                    Text("about.voice.path")
                }
            }

            Section("settings.section.sounds") {
                Toggle("settings.sounds", isOn: binding(\.soundsEnabled, .soundsEnabled) { .bool($0) })
                LabeledContent("settings.volume") {
                    Slider(value: $volume, in: 0...1) { editing in
                        if !editing { model.update(.soundVolume, to: .double((volume * 100).rounded() / 100)) }
                    }
                    .frame(maxWidth: 220)
                }
                .disabled(!model.settings.soundsEnabled)
            }
        }
        .formStyle(.grouped)
        .onAppear {
            retention = model.settings.desiredRetention
            volume = model.settings.soundVolume
            voices = Speaker.englishVoices()
        }
        // A voice downloaded in System Settings appears in the list at once.
        .onReceive(
            NotificationCenter.default.publisher(for: AVSpeechSynthesizer.availableVoicesDidChangeNotification)
                .receive(on: DispatchQueue.main)
        ) { _ in
            voices = Speaker.englishVoices()
        }
    }

    private func commitRetention() {
        model.update(.desiredRetention, to: .double((retention * 100).rounded() / 100))
    }

    /// A stored voice that is no longer offered shows as "Best installed", which is what is heard.
    private var voiceSelection: Binding<String?> {
        Binding(
            get: { voices.first { $0.id == model.settings.voiceIdentifier }?.id },
            set: { model.update(.voiceIdentifier, to: $0.map(JSONValue.string) ?? .null) }
        )
    }

    /// A binding that shows the current setting and records a change event when the user edits it.
    private func binding<Value>(
        _ keyPath: KeyPath<AppSettings, Value>, _ key: AppSettings.Key, encode: @escaping (Value) -> JSONValue
    ) -> Binding<Value> {
        Binding(
            get: { model.settings[keyPath: keyPath] },
            set: { model.update(key, to: encode($0)) }
        )
    }
}

/// Opens the macOS page where voices are downloaded (a local system link, not a network call).
struct VoiceSettingsButton: View {
    private static let page = URL(
        string: "x-apple.systempreferences:com.apple.Accessibility-Settings.extension?SpokenContent")

    @Environment(\.openURL) private var openURL

    var body: some View {
        Button("settings.voice.openSystem") {
            if let page = Self.page { openURL(page) }
        }
    }
}

/// Accent colors (SPEC §12, D-044): cornflower and Biscuit are always there; Path chests unlock the others.
private struct AccentPicker: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let unlocked = Set(model.learner.path.unlockedAccents)
        HStack(spacing: DS.Spacing.s) {
            ForEach(AccentChoice.pickerOrder, id: \.self) { choice in
                let isUnlocked = unlocked.contains(choice)
                let isSelected = model.settings.accent == choice
                Button {
                    model.update(.accent, to: .string(choice.rawValue))
                } label: {
                    ZStack {
                        Circle()
                            .fill(DS.accent(choice).opacity(isUnlocked ? 1 : 0.25))
                        if isSelected {
                            Image(systemName: "checkmark")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                        } else if !isUnlocked {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 24, height: 24)
                    .overlay(
                        Circle().strokeBorder(Color.primary.opacity(isSelected ? 0.5 : 0), lineWidth: 2).padding(-3)
                    )
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(!isUnlocked)
                .help(Text(isUnlocked ? LocalizedStringKey(choice.titleKey) : "settings.accent.locked"))
                .accessibilityLabel(Text(LocalizedStringKey(choice.titleKey)))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
}
