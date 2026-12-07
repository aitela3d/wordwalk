import SwiftUI
import WordwalkKit

/// Profile & Achievements (SPEC §5, §12): the player level over total XP, streaks and the achievements.
struct ProfileView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let learner = model.learner
        let level = learner.playerLevel
        let meter = AchievementMeter(state: learner, library: model.library)
        let unlocked = Achievement.all.filter { learner.achievements[$0.id] != nil }.count

        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.xl) {
                HStack(alignment: .center, spacing: DS.Spacing.xl) {
                    MascotView(mood: moment.mood, height: 150)
                        .frame(width: 170)
                    VStack(alignment: .leading, spacing: DS.Spacing.s) {
                        Text("profile.level \(level.level)")
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                            .accessibilityIdentifier("ui.profile.level")
                        ProgressView(value: level.fraction)
                            .tint(model.accentColor)
                            .frame(maxWidth: 360)
                        Text("profile.toNext \(level.xpForLevel - level.xpIntoLevel) \(level.level + 1)")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Text("profile.totalXP \(learner.totalXP)")
                            .font(.callout.monospacedDigit())
                            .foregroundStyle(.secondary)
                        Text(LocalizedStringKey(moment.line(seed: model.celebration?.seed ?? model.today)))
                            .font(.title3.weight(.medium))
                            .padding(.top, DS.Spacing.s)
                    }
                    Spacer(minLength: 0)
                }
                .card()

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: DS.Spacing.l)], spacing: DS.Spacing.l) {
                    ProfileTile(
                        symbol: "flame.fill", value: "\(learner.currentStreak(today: model.today))",
                        label: "profile.streak")
                    ProfileTile(symbol: "trophy.fill", value: "\(learner.bestStreak)", label: "profile.bestStreak")
                    ProfileTile(
                        symbol: "rosette", value: "\(unlocked)/\(Achievement.all.count)", label: "profile.achievements")
                    ProfileTile(symbol: "book.fill", value: "\(learner.stories.count)", label: "profile.stories")
                }

                Text("profile.achievementsTitle")
                    .font(.title2.bold())
                    .padding(.top, DS.Spacing.s)

                ForEach(Achievement.Group.allCases, id: \.self) { group in
                    VStack(alignment: .leading, spacing: DS.Spacing.m) {
                        Text(LocalizedStringKey(group.titleKey))
                            .font(.headline)
                            .foregroundStyle(.secondary)
                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 230), spacing: DS.Spacing.m)],
                            alignment: .leading, spacing: DS.Spacing.m
                        ) {
                            ForEach(Achievement.all.filter { $0.group == group }) { achievement in
                                AchievementTile(
                                    achievement: achievement, progress: meter.progress(achievement),
                                    unlockedDay: learner.achievements[achievement.id])
                            }
                        }
                    }
                }
            }
            .padding(DS.Spacing.xxl)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(DebugLaunchOptions.scrollsToBottom ? .bottom : .top)
        .accessibilityIdentifier("ui.profile")
    }

    private var moment: MascotMoment {
        if let celebration = model.celebration, celebration.isFresh(at: Date()) { return celebration.moment }
        return .profile
    }
}

extension Achievement.Group {
    var titleKey: String { "profile.group.\(rawValue)" }
}

private struct ProfileTile: View {
    var symbol: String
    var value: String
    var label: LocalizedStringKey

    var body: some View {
        HStack(spacing: DS.Spacing.m) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(verbatim: value)
                    .font(.title2.weight(.semibold).monospacedDigit())
                Text(label)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .card()
    }
}

private struct AchievementTile: View {
    @Environment(AppModel.self) private var model
    var achievement: Achievement
    var progress: AchievementProgress
    var unlockedDay: Int?

    private var isUnlocked: Bool { unlockedDay != nil }

    var body: some View {
        HStack(alignment: .top, spacing: DS.Spacing.m) {
            ZStack {
                Circle()
                    .fill(
                        isUnlocked ? AnyShapeStyle(model.accentColor.opacity(0.2)) : AnyShapeStyle(DS.Surface.cardFill))
                Image(systemName: isUnlocked ? achievement.symbol : "lock.fill")
                    .font(.system(size: isUnlocked ? 20 : 15, weight: .semibold))
                    .foregroundStyle(isUnlocked ? AnyShapeStyle(model.accentColor) : AnyShapeStyle(.tertiary))
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(LocalizedStringKey(achievement.titleKey))
                    .font(.headline)
                    .foregroundStyle(isUnlocked ? .primary : .secondary)
                Text(LocalizedStringKey(achievement.detailKey))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let unlockedDay {
                    Text("profile.unlocked \(dateText(unlockedDay))")
                        .font(.caption)
                        .foregroundStyle(.tint)
                        .padding(.top, DS.Spacing.xxs)
                } else if progress.target > 1 {
                    ProgressView(value: progress.fraction)
                        .tint(model.accentColor)
                        .padding(.top, DS.Spacing.xxs)
                    Text(verbatim: "\(progress.current) / \(progress.target)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
        .card()
        .opacity(isUnlocked ? 1 : 0.85)
        .accessibilityElement(children: .combine)
    }

    /// A study day number as a short date ("7 Dec").
    private func dateText(_ day: Int) -> String {
        let date = Date(timeIntervalSince1970: TimeInterval(day) * 86_400 + 43_200)
        var style = Date.FormatStyle(date: .abbreviated, time: .omitted)
        style.locale = model.locale
        style.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return date.formatted(style)
    }
}
