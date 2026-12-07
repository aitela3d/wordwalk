import SwiftUI

/// The ⌘/ sheet (SPEC §16): every keyboard shortcut of the app, by place.
struct ShortcutsView: View {
    @Environment(\.dismiss) private var dismiss

    private struct ShortcutGroup: Identifiable {
        var title: LocalizedStringKey
        var rows: [(keys: String, action: LocalizedStringKey)]
        var id: String { rows.map(\.keys).joined() }
    }

    private let groups: [ShortcutGroup] = [
        ShortcutGroup(
            title: "shortcuts.group.general",
            rows: [
                ("⌘1 … ⌘6", "shortcuts.sections"),
                ("⌘,", "shortcuts.settings"),
                ("⇧⌘E", "shortcuts.export"),
                ("⇧⌘I", "shortcuts.import"),
                ("⌘/", "shortcuts.thisList"),
                ("Esc", "shortcuts.closeSheet"),
            ]),
        ShortcutGroup(
            title: "shortcuts.group.study",
            rows: [
                ("Return", "shortcuts.check"),
                ("Esc", "shortcuts.leave"),
                ("1 … 4", "shortcuts.choose"),
                ("⌘R", "shortcuts.replay"),
                ("Space", "shortcuts.replaySpace"),
                ("⌘K", "shortcuts.hint"),
                ("⌘D", "shortcuts.dontKnow"),
                ("⌘E", "shortcuts.tooEasy"),
            ]),
        ShortcutGroup(
            title: "shortcuts.group.places",
            rows: [
                ("⌘Return", "shortcuts.continuePath"),
                ("⌘N", "shortcuts.addMyWord"),
            ]),
        ShortcutGroup(
            title: "shortcuts.group.reading",
            rows: [
                ("⌘R", "shortcuts.readAloud"),
                ("⌘.", "shortcuts.stopReading"),
                ("⌘T", "shortcuts.translation"),
                ("⇧⌘R", "shortcuts.shadowing"),
            ]),
        ShortcutGroup(
            title: "shortcuts.group.shadowing",
            rows: [
                ("Return", "shortcuts.speak"),
                ("1", "shortcuts.gotIt"),
                ("2", "shortcuts.notYet"),
            ]),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.l) {
            Text("shortcuts.title").font(.title2.bold())
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.l) {
                    ForEach(groups) { group in
                        VStack(alignment: .leading, spacing: DS.Spacing.s) {
                            Text(group.title)
                                .font(.headline)
                                .foregroundStyle(.secondary)
                            ForEach(group.rows, id: \.keys) { row in
                                HStack(spacing: DS.Spacing.l) {
                                    Text(verbatim: row.keys)
                                        .font(.body.monospaced())
                                        .padding(.horizontal, DS.Spacing.s)
                                        .padding(.vertical, DS.Spacing.xxs)
                                        .background(DS.Surface.cardFill, in: .rect(cornerRadius: DS.Radius.s))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: DS.Radius.s).strokeBorder(
                                                DS.Surface.cardStroke)
                                        )
                                        .frame(width: 120, alignment: .trailing)
                                    Text(row.action)
                                }
                            }
                        }
                    }
                }
            }
            .frame(maxHeight: 520)
            HStack {
                Spacer()
                Button("common.done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(DS.Spacing.xl)
        .frame(width: 500)
    }
}
