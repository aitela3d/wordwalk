import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Group {
            switch model.loadState {
            case .loading:
                ProgressView()
                    .controlSize(.large)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let detail):
                StartupFailureView(detail: detail)
            case .ready:
                let overlayShown = model.overlayShown
                ZStack {
                    // Kept alive under a session so the sidebar state survives; hidden from
                    // clicks, keys and VoiceOver while the session covers it.
                    MainView()
                        // The window buttons stay; the title and the sidebar button go away.
                        .toolbar(removing: overlayShown ? .title : nil)
                        .toolbarBackgroundVisibility(overlayShown ? .hidden : .automatic, for: .windowToolbar)
                        .allowsHitTesting(!overlayShown)
                        // Hit testing does not cover keyboard shortcuts: without this, Return on
                        // "Continue" could press "Start walk" underneath and restart the session.
                        .disabled(overlayShown)
                        .accessibilityHidden(overlayShown)
                    if let session = model.activeSession {
                        SessionView(session: session)
                            .transition(.opacity)
                    } else if let placement = model.placement {
                        PlacementView(placement: placement)
                            .transition(.opacity)
                    } else if let practice = model.grammarPractice {
                        GrammarPracticeView(practice: practice)
                            .transition(.opacity)
                    } else if let quiz = model.quiz {
                        QuizView(quiz: quiz)
                            .transition(.opacity)
                    } else if let shadowing = model.shadowing {
                        ShadowingView(shadowing: shadowing)
                            .transition(.opacity)
                    }
                }
                .animation(DS.Motion.standard, value: model.activeSession == nil)
                .animation(DS.Motion.standard, value: model.placement == nil)
                .animation(DS.Motion.standard, value: model.grammarPractice == nil)
                .animation(DS.Motion.standard, value: model.quiz == nil)
                .animation(DS.Motion.standard, value: model.shadowing == nil)
            }
        }
        .overlay(alignment: .bottom) { NoticeOverlay() }
        .onChange(of: model.overlayShown) { _, isShown in
            if !isShown { model.phone.syncSoon() }
        }
        .sheet(isPresented: $model.showsShortcuts) { ShortcutsView() }
    }
}

struct MainView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let item = model.selection ?? .today
        let overlayShown = model.overlayShown
        NavigationSplitView {
            SidebarView()
                .toolbar(removing: overlayShown ? .sidebarToggle : nil)
        } detail: {
            ZStack {
                switch item {
                case .today: TodayView()
                case .words: WordsView()
                case .path: PathView()
                case .grammar: GrammarView()
                case .reading: ReadingView()
                case .stats: StatsView()
                case .profile: ProfileView()
                case .settings: SettingsView()
                }
            }
            .id(item)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("screen.\(item.rawValue)")
            .transition(.opacity)
            .animation(DS.Motion.standard, value: item)
            .navigationTitle(model.text(item.titleKey))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Shown when the database cannot be opened. Offers recovery from a backup; never deletes anything.
struct StartupFailureView: View {
    var detail: String
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: DS.Spacing.xl) {
            MascotView(mood: .oops, height: 180)
            VStack(spacing: DS.Spacing.s) {
                Text("failure.title").font(.title.bold())
                Text("failure.body")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 460)
            }
            HStack(spacing: DS.Spacing.m) {
                Button("failure.restore") { Task { await model.recoverFromBackup() } }
                    .buttonStyle(.borderedProminent)
                Button("failure.openFolder") { model.revealDataFolderInFinder() }
                Button("failure.retry") { Task { await model.retryOpening() } }
            }
            .controlSize(.large)
            Text(verbatim: detail)
                .font(.caption.monospaced())
                .foregroundStyle(.tertiary)
                .textSelection(.enabled)
                .lineLimit(3)
                .frame(maxWidth: 560)
        }
        .padding(DS.Spacing.xxxl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Short confirmations and errors at the bottom of the window.
struct NoticeOverlay: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            if let notice = model.notice {
                HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.s) {
                    Image(
                        systemName: notice.symbol
                            ?? (notice.style == .success ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    )
                    .foregroundStyle(
                        notice.symbol != nil
                            ? model.accentColor : notice.style == .success ? DS.Palette.success : DS.Palette.danger)
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        Text(notice.text)
                            .accessibilityIdentifier(notice.style == .success ? "ui.notice.success" : "ui.notice.error")
                        if let detail = notice.detail, notice.style == .error {
                            Text(verbatim: detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                                .textSelection(.enabled)
                        }
                    }
                    Button {
                        model.notice = nil
                    } label: {
                        Image(systemName: "xmark").font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(Text("common.close"))
                    .accessibilityIdentifier("ui.notice.close")
                }
                .padding(.horizontal, DS.Spacing.l)
                .padding(.vertical, DS.Spacing.m)
                .frame(maxWidth: 560, alignment: .leading)
                .glassEffect(in: .rect(cornerRadius: DS.Radius.l))
                .padding(.bottom, DS.Spacing.xl)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .task(id: notice.id) {
                    guard notice.style == .success else { return }
                    try? await Task.sleep(for: .seconds(4))
                    if model.notice?.id == notice.id {
                        model.notice = nil
                    }
                }
            }
        }
        .animation(DS.Motion.gentle, value: model.notice)
    }
}
