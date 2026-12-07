import SwiftUI
import WordwalkKit

/// Today (SPEC §5): Biscuit, the streak, the daily goal ring and one button to study.
struct TodayView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let today = model.today
        let learner = model.learner
        let plan = model.plan(.walk)
        let reviews = plan.filter { $0.stage == .review }.count
        let newItems = plan.count - reviews
        let hasWeakWords = !model.plan(.weakWords).isEmpty

        ScrollView {
            VStack(spacing: DS.Spacing.xxl) {
                VStack(spacing: DS.Spacing.m) {
                    let moment = moment(planIsEmpty: plan.isEmpty)
                    SpeechBubble(text: LocalizedStringKey(moment.line(seed: lineSeed(for: moment))))
                    MascotView(mood: moment.mood, height: 230)
                }
                .padding(.top, DS.Spacing.xl)

                HStack(spacing: DS.Spacing.l) {
                    StreakCard(current: learner.currentStreak(today: today), best: learner.bestStreak)
                    GoalCard(earned: learner.xp(on: today), goal: model.settings.dailyGoalXP)
                }
                .frame(maxWidth: 560)

                VStack(spacing: DS.Spacing.m) {
                    Button {
                        model.startSession(.walk)
                    } label: {
                        Label("today.startWalk", systemImage: "pawprint.fill")
                            .font(.title3.weight(.semibold))
                            .frame(minWidth: 280)
                            .padding(.vertical, DS.Spacing.xs)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                    .disabled(plan.isEmpty)
                    .accessibilityIdentifier("ui.today.startWalk")

                    if plan.isEmpty {
                        Text("today.allDone")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("today.planSummary \(reviews) \(newItems)")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }

                    HStack(spacing: DS.Spacing.s) {
                        Button("today.reviewsOnly") { model.startSession(.reviewsOnly) }
                            .disabled(reviews == 0)
                        Button("today.continuePath") { model.continuePath() }
                            .accessibilityIdentifier("ui.today.continuePath")
                        Button("today.weakWords") { model.startSession(.weakWords) }
                            .disabled(!hasWeakWords)
                    }
                    .padding(.top, DS.Spacing.xs)

                    if learner.placement?.skipped != false, learner.memory.cards.count < 50 {
                        Button("today.takePlacement") { model.startPlacement() }
                            .buttonStyle(.plain)
                            .foregroundStyle(.tint)
                            .padding(.top, DS.Spacing.s)
                    }
                }
            }
            .padding(DS.Spacing.xxxl)
            .frame(maxWidth: .infinity)
        }
    }

    /// SPEC §13 mood triggers that apply on Today: a fresh celebration first, then the streak, the evening
    /// and the daily goal.
    private func moment(planIsEmpty: Bool) -> MascotMoment {
        if let celebration = model.celebration, celebration.isFresh(at: Date()) { return celebration.moment }
        let hour = Calendar.current.component(.hour, from: Date())
        if model.learner.streakWasLost(today: model.today) { return .streakLost }
        if hour >= 18, model.learner.days[model.today] == nil { return .evening }
        if model.learner.goalMet(on: model.today) { return .goalMet }
        return planIsEmpty ? .allDone : .greeting
    }

    /// Lines change from day to day (and with each celebration), not on every redraw.
    private func lineSeed(for moment: MascotMoment) -> Int {
        if let celebration = model.celebration, celebration.moment == moment { return celebration.seed }
        return model.today
    }
}

private struct StreakCard: View {
    var current: Int
    var best: Int

    var body: some View {
        HStack(spacing: DS.Spacing.m) {
            Image(systemName: "flame.fill")
                .font(.system(size: 30))
                .foregroundStyle(current > 0 ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                .frame(width: 44)
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text("today.streakDays \(current)")
                    .font(.title3.weight(.semibold))
                Text("today.bestStreak \(best)")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 64)
        .card()
    }
}

private struct GoalCard: View {
    var earned: Int
    var goal: Int

    var body: some View {
        HStack(spacing: DS.Spacing.m) {
            GoalRing(progress: goal > 0 ? Double(earned) / Double(goal) : 0)
                .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text("today.goalProgress \(earned) \(goal)")
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                Text("today.goalCaption")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 64)
        .card()
    }
}

struct GoalRing: View {
    var progress: Double
    var lineWidth: CGFloat = 6

    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.1), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(.tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(lineWidth / 2)
        .animation(DS.Motion.gentle, value: progress)
    }
}
