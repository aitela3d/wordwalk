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

    /// The empty part of the image over Biscuit's head: he ducks on "oops".
    var headroom: CGFloat { self == .oops ? 0.14 : 0 }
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

/// The stage of an exercise: a big Biscuit beside the exercise, both centered in the window (D-049).
/// Biscuit stays in place while a long answer card scrolls; without `reactions` the content is alone.
struct ExerciseStage<Content: View>: View {
    var reactions: MascotReactions?
    @ViewBuilder var content: Content

    private static var contentWidth: CGFloat { 600 }

    var body: some View {
        GeometryReader { proxy in
            let height = Self.buddyHeight(in: proxy.size)
            ScrollView {
                HStack(spacing: DS.Spacing.xxl) {
                    if reactions != nil {
                        Color.clear.frame(width: ExerciseBuddy.width(for: height), height: 1)
                    }
                    VStack(spacing: DS.Spacing.xl) {
                        content
                    }
                    .frame(maxWidth: reactions == nil ? 640 : Self.contentWidth)
                }
                .padding(DS.Spacing.xxl)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .overlay {
                // The same row as above, so Biscuit stands exactly over the empty place.
                if let reactions {
                    HStack(spacing: DS.Spacing.xxl) {
                        ExerciseBuddy(reactions: reactions, height: height)
                        Color.clear.frame(maxWidth: Self.contentWidth, maxHeight: 1)
                    }
                    .padding(.horizontal, DS.Spacing.xxl)
                    .allowsHitTesting(false)
                }
            }
        }
    }

    /// About 8 cm on the owner's screen; smaller only when the window is small.
    private static func buddyHeight(in size: CGSize) -> CGFloat {
        max(160, min(360, size.width * 0.3, size.height * 0.55))
    }
}

/// Biscuit beside an exercise, with a short line over his head while he reacts (SPEC §13).
private struct ExerciseBuddy: View {
    var reactions: MascotReactions
    var height: CGFloat

    static func width(for height: CGFloat) -> CGFloat { height * 0.8 }

    var body: some View {
        MascotView(mood: reactions.mood, height: height)
            // The images have empty sides: a narrower place must not shrink them.
            .fixedSize()
            .frame(width: Self.width(for: height), height: height)
            .overlay(alignment: .top) {
                VStack(spacing: 0) {
                    if let line = reactions.line {
                        SpeechBubble(text: LocalizedStringKey(line))
                            .fixedSize(horizontal: false, vertical: true)
                            .offset(y: height * reactions.mood.headroom)
                            .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .bottom)))
                    }
                }
                // Grows up from the head, so a long line neither covers nor moves Biscuit.
                .frame(height: 0, alignment: .bottom)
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
