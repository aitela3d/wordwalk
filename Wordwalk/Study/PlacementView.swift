import SwiftUI
import WordwalkKit

/// The placement test over the whole window (SPEC §7.2). ← "Don't know", → "Know", 1–4 in checks.
struct PlacementView: View {
    var placement: PlacementController

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: DS.Spacing.l) {
                if placement.phase == .testing {
                    ProgressView(value: placement.test.fractionDone)
                        .animation(DS.Motion.gentle, value: placement.test.fractionDone)
                } else {
                    Spacer()
                }
                if placement.phase != .result {
                    Button("placement.skip") { placement.skip() }
                        .keyboardShortcut(.cancelAction)
                        .accessibilityIdentifier("ui.placement.skip")
                }
            }
            .padding(.horizontal, DS.Spacing.xl)
            .padding(.vertical, DS.Spacing.l)

            ScrollView {
                VStack(spacing: DS.Spacing.xl) {
                    switch placement.phase {
                    case .intro: intro
                    case .testing: testing
                    case .result: result
                    }
                }
                .frame(maxWidth: 600)
                .padding(DS.Spacing.xxl)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Color(nsColor: .windowBackgroundColor).ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("screen.placement")
    }

    private var intro: some View {
        VStack(spacing: DS.Spacing.xl) {
            MascotView(mood: .greeting, height: 200)
            Text("placement.title")
                .font(.largeTitle.bold())
            Text("placement.body")
                .font(.title3)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button {
                placement.begin()
            } label: {
                Text("placement.start").frame(minWidth: 180)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("ui.placement.begin")
        }
    }

    @ViewBuilder private var testing: some View {
        if let word = placement.word {
            VStack(spacing: DS.Spacing.xl) {
                Text(placement.isVerifying ? "placement.verify" : "placement.question")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                HStack(spacing: DS.Spacing.m) {
                    Text(verbatim: word.lemma)
                        .font(.system(size: 44, weight: .bold, design: .rounded))
                    SpeakButton(text: word.lemma)
                }
                .padding(.vertical, DS.Spacing.l)
                if placement.isVerifying {
                    VStack(spacing: DS.Spacing.s) {
                        ForEach(Array(placement.choice.options.enumerated()), id: \.offset) { index, option in
                            OptionButton(number: index + 1, text: option, state: state(for: index)) {
                                placement.pick(index)
                            }
                        }
                    }
                } else {
                    HStack(spacing: DS.Spacing.l) {
                        Button {
                            placement.answer(know: false)
                        } label: {
                            Label("placement.dontKnow", systemImage: "arrow.left")
                                .frame(minWidth: 160)
                        }
                        .keyboardShortcut(.leftArrow, modifiers: [])
                        .accessibilityIdentifier("ui.placement.dontKnow")
                        Button {
                            placement.answer(know: true)
                        } label: {
                            Label("placement.know", systemImage: "arrow.right")
                                .labelStyle(TrailingIconLabelStyle())
                                .frame(minWidth: 160)
                        }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.rightArrow, modifiers: [])
                        .accessibilityIdentifier("ui.placement.know")
                    }
                    .controlSize(.large)
                    Text("placement.keysHint")
                        .font(.callout)
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }

    private func state(for index: Int) -> OptionButton.State {
        guard let picked = placement.picked else { return .idle }
        if index == placement.choice.correct { return .right }
        return index == picked ? .wrong : .dimmed
    }

    private var result: some View {
        VStack(spacing: DS.Spacing.xl) {
            MascotView(mood: .pride, height: 180)
            Text("placement.result.title")
                .font(.largeTitle.bold())
            Text("placement.result.known \(placement.test.knownWordIDs.count)")
                .font(.title3)
            VStack(spacing: DS.Spacing.s) {
                ForEach(Band.allCases) { band in
                    let tested = placement.test.testedBands.contains(band)
                    BandResultRow(band: band, share: tested ? placement.test.share(of: band) : nil)
                }
            }
            .card()
            Text("placement.result.note")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                placement.finish()
            } label: {
                Text("placement.result.done").frame(minWidth: 180)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("ui.placement.finish")
        }
    }
}

private struct BandResultRow: View {
    @Environment(\.locale) private var locale
    var band: Band
    var share: Double?

    var body: some View {
        HStack(spacing: DS.Spacing.m) {
            Text(verbatim: band.title)
                .frame(width: 90, alignment: .leading)
                .monospacedDigit()
            ProgressView(value: share ?? 0)
                .tint(share ?? 0 >= PlacementTest.wholeBandShare ? DS.Palette.success : Color.accentColor)
            Group {
                if let share {
                    Text(verbatim: share.formatted(.percent.precision(.fractionLength(0)).locale(locale)))
                } else {
                    Text(verbatim: "—")
                }
            }
            .frame(width: 48, alignment: .trailing)
            .monospacedDigit()
            .foregroundStyle(.secondary)
        }
    }
}

struct TrailingIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: DS.Spacing.s) {
            configuration.title
            configuration.icon
        }
    }
}
