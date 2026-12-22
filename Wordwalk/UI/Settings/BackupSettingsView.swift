import SwiftUI
import WordwalkKit

struct BackupSettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var pendingRestore: URL?

    var body: some View {
        Form {
            Section {
                Text("backup.explanation")
                    .foregroundStyle(.secondary)
                HStack(spacing: DS.Spacing.s) {
                    Button("backup.now") { Task { await model.backUpNow() } }
                    Button("backup.showInFinder") { model.revealBackupsInFinder() }
                    Spacer()
                    Button("backup.restoreFromFile") {
                        Task { pendingRestore = await model.chooseFileAndRestore() }
                    }
                }
                .disabled(model.isBusy)
            } header: {
                Text("backup.section.automatic")
            }

            Section {
                if model.backups.isEmpty {
                    Text("backup.none").foregroundStyle(.secondary)
                } else {
                    ForEach(model.backups) { backup in
                        BackupRow(backup: backup) { pendingRestore = backup.url }
                    }
                }
            } header: {
                Text("backup.section.list \(model.backups.count)")
            }

            Section {
                LabeledContent {
                    HStack(spacing: DS.Spacing.s) {
                        if model.secondaryBackupFolder != nil {
                            Button("backup.secondary.remove") { model.setSecondaryBackupFolder(nil) }
                        }
                        Button("backup.secondary.choose") { Task { await model.chooseSecondaryFolder() } }
                    }
                } label: {
                    Text("backup.secondary.title")
                    if let folder = model.secondaryBackupFolder {
                        Text(verbatim: folder.path).truncationMode(.middle)
                    } else {
                        Text("backup.secondary.none")
                    }
                }
            } header: {
                Text("backup.section.secondary")
            } footer: {
                Text("backup.secondary.help")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Section {
                Text("backup.transfer.explanation")
                    .foregroundStyle(.secondary)
                HStack(spacing: DS.Spacing.s) {
                    Button("backup.export") { Task { await model.exportData() } }
                        .accessibilityIdentifier("ui.backup.export")
                    Button("backup.import") { Task { await model.importData() } }
                        .accessibilityIdentifier("ui.backup.import")
                }
                .disabled(model.isBusy)
            } header: {
                Text("backup.section.transfer")
            }
        }
        .formStyle(.grouped)
        .task { await model.refreshBackups() }
        .confirmationDialog(
            "backup.restore.confirmTitle",
            isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } }),
            presenting: pendingRestore
        ) { url in
            Button("backup.restore.confirm", role: .destructive) {
                Task { await model.restore(from: url) }
            }
            Button("common.cancel", role: .cancel) {}
        } message: { url in
            if model.phone.isOn {
                Text("backup.restore.confirmMessage.sync \(url.lastPathComponent)")
            } else {
                Text("backup.restore.confirmMessage \(url.lastPathComponent)")
            }
        }
    }
}

private struct BackupRow: View {
    var backup: BackupInfo
    var onRestore: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        LabeledContent {
            Button("backup.restore", action: onRestore)
                .disabled(model.isBusy)
        } label: {
            Text(backup.date, format: .dateTime.day().month(.wide).year().hour().minute())
            Text(verbatim: "\(model.text(kindKey)) · \(sizeText)")
        }
    }

    private var sizeText: String {
        backup.sizeBytes.formatted(.byteCount(style: .file).locale(model.locale))
    }

    private var kindKey: String {
        switch backup.kind {
        case .daily: "backup.kind.daily"
        case .manual: "backup.kind.manual"
        case .beforeRestore: "backup.kind.beforeRestore"
        case .beforeImport: "backup.kind.beforeImport"
        case .beforeSync: "backup.kind.beforeSync"
        }
    }
}
