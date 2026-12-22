import SwiftUI

/// About and credits (SPEC §20, CLAUDE.md: every source is attributed here and in CREDITS.md).
struct AboutView: View {
    var body: some View {
        Form {
            Section {
                HStack(spacing: DS.Spacing.l) {
                    MascotView(mood: .neutral, height: 96)
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        Text(verbatim: "Wordwalk").font(.title.bold())
                        Text("about.version \(AppModel.appVersion)")
                            .foregroundStyle(.secondary)
                        Text("about.tagline")
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, DS.Spacing.s)
            }

            Section("about.section.credits") {
                CreditRow(
                    title: "NGSL 1.2, NGSL-Spoken 1.2",
                    detail: "© Charles Browne, Brent Culligan, Joseph Phillips · CC BY-SA 4.0",
                    link: "https://www.newgeneralservicelist.com")
                CreditRow(
                    title: "Tatoeba",
                    detail: "tatoeba.org · CC BY 2.0 FR",
                    link: "https://tatoeba.org")
                CreditRow(
                    title: "FSRS-6",
                    detail: "Open Spaced Repetition · MIT License",
                    link: "https://github.com/open-spaced-repetition")
                CreditRow(
                    title: "GRDB.swift",
                    detail: "© Gwendal Roué · MIT License",
                    link: "https://github.com/groue/GRDB.swift")
                LabeledContent {
                    EmptyView()
                } label: {
                    Text("about.credit.mascot")
                    Text("about.credit.generated")
                    Text("about.credit.speech")
                }
            }

            Section("about.section.voice") {
                Text("about.voice.howTo")
                Text("about.voice.path")
                    .font(.callout.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                VoiceSettingsButton()
            }

            Section("about.section.privacy") {
                Text("about.privacy")
            }
        }
        .formStyle(.grouped)
    }
}

private struct CreditRow: View {
    var title: String
    var detail: String
    var link: String

    var body: some View {
        LabeledContent {
            Text(verbatim: link)
                .font(.callout)
                .foregroundStyle(.tertiary)
                .textSelection(.enabled)
        } label: {
            Text(verbatim: title)
            Text(verbatim: detail)
        }
    }
}
