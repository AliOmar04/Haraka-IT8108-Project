import SwiftUI

/// A soft light that sweeps across a placeholder while content loads. With Reduce Motion on, the
/// placeholder stays still. Apply to placeholder shapes, not to real content.
private struct Shimmer: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .overlay {
                if !reduceMotion {
                    GeometryReader { geometry in
                        LinearGradient(
                            colors: [.clear, .surface.opacity(0.7), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: geometry.size.width * 0.6)
                        .offset(x: geometry.size.width * (phase * 1.6 - 0.6))
                    }
                    .mask(content)
                    .allowsHitTesting(false)
                }
            }
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) { phase = 1 }
            }
    }
}

extension View {
    /// Makes placeholder shapes shimmer while real content loads.
    func harakaShimmer() -> some View {
        modifier(Shimmer())
    }
}

/// A few card-shaped placeholders (a round picture and two lines of text) shown while a list
/// loads, so the screen keeps its shape instead of showing a lone spinner.
struct SkeletonCards: View {
    var count = 3

    var body: some View {
        VStack(spacing: Spacing.cardGap) {
            ForEach(0..<count, id: \.self) { _ in
                HarakaCard {
                    HStack(alignment: .top, spacing: Spacing.cardGap) {
                        Circle().fill(.border).frame(width: Size.iconCircle, height: Size.iconCircle)
                        VStack(alignment: .leading, spacing: Spacing.small) {
                            RoundedRectangle(cornerRadius: Radius.small).fill(.border).frame(width: 140, height: 14)
                            RoundedRectangle(cornerRadius: Radius.small).fill(.border).frame(height: 12)
                            RoundedRectangle(cornerRadius: Radius.small).fill(.border).frame(width: 200, height: 12)
                        }
                    }
                }
            }
        }
        .harakaShimmer()
        // One spoken label instead of a dozen empty shapes.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading")
    }
}

#Preview("SkeletonCards") {
    SkeletonCards()
        .padding(Spacing.screenMargin)
        .background(.appBackground)
}

#Preview("SkeletonCards — Dark") {
    SkeletonCards()
        .padding(Spacing.screenMargin)
        .background(.appBackground)
        .preferredColorScheme(.dark)
}
