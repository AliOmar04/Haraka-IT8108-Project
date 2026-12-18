import SwiftUI

/// A tick that draws itself: the circle closes first, then the check is drawn inside it.
/// It lets people *feel* that an action worked ("Meal logged", "Workout saved") instead of just
/// reading that it did. With Reduce Motion on, it appears already complete.
///
///     SuccessCheckmark(tint: .success)
///
/// Give it `.id(...)` when it must play again for a new event (for example each new toast).
struct SuccessCheckmark: View {
    var tint: Color = .success
    var size: CGFloat = 24

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Grows with Dynamic Type, so the tick keeps up with the button text at large sizes.
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1
    @State private var circle: CGFloat = 0
    @State private var tick: CGFloat = 0

    var body: some View {
        ZStack {
            Circle()
                .trim(from: 0, to: circle)
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            CheckShape()
                .trim(from: 0, to: tick)
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
        }
        // A tick points the same way in every language, so it is not mirrored for Arabic.
        .environment(\.layoutDirection, .leftToRight)
        .padding(lineWidth / 2)
        .frame(width: scaledSize, height: scaledSize)
        .accessibilityHidden(true)
        .task {
            guard !reduceMotion else {
                circle = 1
                tick = 1
                return
            }
            withAnimation(.easeOut(duration: 0.3)) { circle = 1 }
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(.easeOut(duration: 0.25)) { tick = 1 }
        }
    }

    private var scaledSize: CGFloat { size * scale }
    private var lineWidth: CGFloat { max(2, scaledSize / 11) }
}

/// The tick mark, as a path that can be trimmed to draw itself.
private struct CheckShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.28, y: rect.minY + rect.height * 0.52))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.44, y: rect.minY + rect.height * 0.68))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.72, y: rect.minY + rect.height * 0.34))
        return path
    }
}

#Preview("SuccessCheckmark") {
    HStack(spacing: Spacing.cardGap) {
        SuccessCheckmark(size: 24)
        SuccessCheckmark(tint: .igniteStrong, size: 56)
    }
    .padding(Spacing.screenMargin)
    .background(.appBackground)
}
