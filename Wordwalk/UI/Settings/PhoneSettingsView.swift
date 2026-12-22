import CoreImage.CIFilterBuiltins
import SwiftUI
import WordwalkKit

/// Settings → Phone (D-051): how to open Wordwalk on the iPhone, and the sync key.
struct PhoneSettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var input = ""
    @State private var isChecking = false
    @State private var problem: SyncError?
    @State private var isConfirmingOff = false

    private var status: SyncStatus { model.phone.status }

    var body: some View {
        Form {
            Section("phone.section.app") {
                HStack(alignment: .center, spacing: DS.Spacing.l) {
                    QRCode(text: PhoneSync.site)
                        .frame(width: 116, height: 116)
                        .accessibilityLabel(Text("phone.qr"))
                    VStack(alignment: .leading, spacing: DS.Spacing.s) {
                        Text("phone.install")
                            .fixedSize(horizontal: false, vertical: true)
                        Text(verbatim: PhoneSync.site)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
                .padding(.vertical, DS.Spacing.xs)
            }

            Section {
                if model.phone.isOn { stateRow }
                if !model.phone.isOn || status.error == .token { keyRows }
            } header: {
                Text("sync.section")
            } footer: {
                Text("sync.privacy")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .confirmationDialog("sync.off.confirmTitle", isPresented: $isConfirmingOff) {
            Button("sync.off", role: .destructive) { Task { await model.phone.disconnect() } }
            Button("common.cancel", role: .cancel) {}
        } message: {
            Text("sync.off.confirmMessage")
        }
    }

    @ViewBuilder private var stateRow: some View {
        // "5 minutes ago" must not stand still while the page is open.
        TimelineView(.periodic(from: .now, by: 30)) { timeline in
            LabeledContent {
                HStack(spacing: DS.Spacing.s) {
                    Button("sync.now") { Task { await model.phone.sync(force: true) } }
                        .disabled(status.phase == .busy || status.error == .token)
                    Button("sync.off") { isConfirmingOff = true }
                }
            } label: {
                Text("sync.state")
                if status.phase == .busy {
                    Text("sync.busy")
                } else if let last = status.lastSync {
                    Text("sync.last \(ago(last, now: timeline.date))")
                } else {
                    Text("sync.never")
                }
            }
        }
        if let error = status.error { ProblemRow(error: error) }
    }

    @ViewBuilder private var keyRows: some View {
        Text("sync.about")
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        LabeledContent {
            Button("sync.create") {
                if let page = URL(string: PhoneSync.newKeyPage) { openURL(page) }
            }
        } label: {
            Text("sync.step1")
            Text("sync.step1.help")
        }
        LabeledContent {
            HStack(spacing: DS.Spacing.s) {
                SecureField("sync.key", text: $input, prompt: Text("sync.key"))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 210)
                    .onSubmit(connect)
                    .onChange(of: input) { problem = nil }
                    .accessibilityIdentifier("ui.sync.key")
                Button(isChecking ? "sync.checking" : "sync.connect", action: connect)
                    .buttonStyle(.borderedProminent)
                    .disabled(isChecking || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        } label: {
            Text("sync.step2")
            Text("sync.step2.help")
        }
        if let problem { ProblemRow(error: problem, whileConnecting: true) }
    }

    private func connect() {
        guard !isChecking, !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        isChecking = true
        problem = nil
        Task {
            problem = await model.phone.connect(input)
            isChecking = false
            guard problem == nil else { return }
            input = ""
            model.notice = Notice(style: .success, text: "sync.connected")
            await model.phone.sync(force: true)
        }
    }

    private func ago(_ date: Date, now: Date) -> String {
        let seconds = max(0, now.timeIntervalSince(date))
        guard seconds >= 60 else { return model.text("sync.justNow") }
        return date.formatted(.relative(presentation: .numeric, unitsStyle: .wide).locale(model.locale))
    }
}

private struct ProblemRow: View {
    var error: SyncError
    var whileConnecting = false

    var body: some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill")
        }
        .foregroundStyle(error.passes ? AnyShapeStyle(.secondary) : AnyShapeStyle(DS.Palette.danger))
    }

    private var text: LocalizedStringKey {
        if whileConnecting, error.passes { return "sync.error.connecting" }
        return switch error {
        case .token: "sync.error.token"
        case .access: "sync.error.access"
        case .noRepo: "sync.error.noRepo"
        case .isPublic: "sync.error.isPublic"
        case .limit: "sync.error.limit"
        case .offline: "sync.error.offline"
        case .server: "sync.error.server"
        case .conflict: "sync.error.conflict"
        case .storage: "sync.error.storage"
        case .newer: "sync.error.newer"
        }
    }
}

/// A QR code drawn on this Mac: the iPhone camera opens the address from it.
private struct QRCode: View {
    var text: String

    var body: some View {
        if let image {
            Image(decorative: image, scale: 1)
                .interpolation(.none)
                .resizable()
                .aspectRatio(1, contentMode: .fit)
                .padding(DS.Spacing.s)
                .background(.white, in: .rect(cornerRadius: DS.Radius.m))
        }
    }

    private var image: CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        return CIContext().createCGImage(output, from: output.extent)
    }
}
