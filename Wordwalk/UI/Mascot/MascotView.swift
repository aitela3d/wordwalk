import SwiftUI

/// Biscuit's moods (SPEC §13). Images come from `scripts/mascot/mascot.swift`.
enum Mood: String, CaseIterable {
    case neutral
    case greeting
    case joy
    case pride
    case surprise
    case thinking
    case oops
    case sad
    case sleeping

    var imageName: String { "biscuit-\(rawValue)" }
}

/// Biscuit on a soft floor shadow, with subtle transform-only animation.
struct MascotView: View {
    var mood: Mood
    var height: CGFloat = 220

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isBreathingIn = false
    @State private var isBouncing = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Ellipse()
                .fill(Color.black.opacity(0.45))
                .frame(width: height * 0.62, height: height * 0.07)
                .blur(radius: height * 0.03)
                .offset(y: height * 0.012)

            Image(mood.imageName)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(height: height)
                .id(mood)
                .transition(.opacity)
                .scaleEffect(isBreathingIn ? 1.012 : 1, anchor: .bottom)
                .rotationEffect(.degrees(mood == .thinking && !reduceMotion ? -4 : 0), anchor: .bottom)
                .offset(y: isBouncing ? -height * 0.06 : 0)
        }
        .animation(DS.Motion.standard, value: mood)
        .onAppear(perform: startBreathing)
        .onChange(of: mood) { bounceIfJoyful() }
        .onChange(of: reduceMotion) { startBreathing() }
        .accessibilityElement()
        .accessibilityLabel(Text("mascot.name"))
    }

    /// A small spring bounce when Biscuit becomes joyful (SPEC §13).
    private func bounceIfJoyful() {
        guard mood == .joy, !reduceMotion else { return }
        withAnimation(.spring(response: 0.22, dampingFraction: 0.5)) { isBouncing = true }
        Task {
            try? await Task.sleep(for: .milliseconds(220))
            withAnimation(.spring(response: 0.3, dampingFraction: 0.45)) { isBouncing = false }
        }
    }

    /// Idle breathing: at most 1.5% scale over about four seconds (SPEC §13).
    private func startBreathing() {
        guard !reduceMotion else {
            isBreathingIn = false
            return
        }
        withAnimation(.easeInOut(duration: 2).repeatForever(autoreverses: true)) {
            isBreathingIn = true
        }
    }
}

/// A small Biscuit for exercise screens, with a short line while he reacts (SPEC §13).
struct ExerciseBuddy: View {
    var reactions: MascotReactions

    var body: some View {
        HStack(spacing: DS.Spacing.s) {
            if let line = reactions.line {
                Text(LocalizedStringKey(line))
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                    .padding(.horizontal, DS.Spacing.m)
                    .padding(.vertical, DS.Spacing.xs)
                    .background(Capsule().fill(DS.Surface.cardFill))
                    .overlay(Capsule().strokeBorder(DS.Surface.cardStroke))
                    .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .trailing)))
            }
            MascotView(mood: reactions.mood, height: 48)
                .frame(width: 52)
        }
        .animation(DS.Motion.standard, value: reactions)
        .accessibilityHidden(true)
    }
}

/// A short line from Biscuit.
struct SpeechBubble: View {
    var text: LocalizedStringKey

    var body: some View {
        Text(text)
            .font(.title3.weight(.medium))
            .multilineTextAlignment(.center)
            .padding(.horizontal, DS.Spacing.l + 2)
            .padding(.vertical, DS.Spacing.m)
            .background(alignment: .bottom) {
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: DS.Radius.xl)
                        .fill(DS.Surface.cardFill)
                    BubbleTail()
                        .fill(DS.Surface.cardFill)
                        .frame(width: 18, height: 9)
                        .offset(y: 9)
                }
            }
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.xl).strokeBorder(DS.Surface.cardStroke))
            .padding(.bottom, 9)
    }
}

private nonisolated struct BubbleTail: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.closeSubpath()
        return path
    }
}
