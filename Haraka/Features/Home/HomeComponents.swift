import SwiftUI

/// The Wellness Score rings: one ring per pillar, each in its own colour (Move outside, then Eat,
/// Rest and Mind), with the overall score in the middle. Used on Home (3.1) and Wellness Score (3.2).
struct WellnessRings: View {
    let scores: PillarScores
    var size: CGFloat = 128

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var lineWidth: CGFloat { size * 0.065 }
    private var gap: CGFloat { lineWidth * 1.35 }

    var body: some View {
        ZStack {
            ForEach(Array(Pillar.allCases.enumerated()), id: \.element) { index, pillar in
                let inset = CGFloat(index) * gap + lineWidth / 2
                ZStack {
                    Circle()
                        .stroke(pillar.tint, lineWidth: lineWidth)
                    Circle()
                        .trim(from: 0, to: Double(scores[pillar]) / 100)
                        .stroke(pillar.strong, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .padding(inset)
            }

            Text(scores.overall, format: .number)
                .font(.system(size: size * 0.22, weight: .bold, design: .rounded))
                .foregroundStyle(.textPrimary)
                .monospacedDigit()
                .contentTransition(.numericText())
        }
        .frame(width: size, height: size)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.6), value: scores)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Wellness Score")
        .accessibilityValue("\(scores.overall)")
    }
}

/// One pillar with its icon, name, score and a progress bar in the pillar's colour.
struct PillarBar: View {
    let pillar: Pillar
    let score: Int

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            HStack(spacing: Spacing.xSmall) {
                Image(symbol: pillar.icon)
                    .foregroundStyle(pillar.strong)
                    .accessibilityHidden(true)
                Text(pillar.title)
                    .foregroundStyle(.textPrimary)
                Spacer(minLength: Spacing.small)
                Text(score, format: .number)
                    .fontWeight(.semibold)
                    .foregroundStyle(.textPrimary)
                    .monospacedDigit()
            }
            .font(.haraka.subheadline)

            ProgressBar(value: Double(score) / 100, tint: pillar.strong, track: .border)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(pillar.title))
        .accessibilityValue("\(score)")
    }
}

/// A thin capsule progress bar.
struct ProgressBar: View {
    let value: Double
    let tint: Color
    var track: Color = .border

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Capsule()
            .fill(track)
            .frame(height: 8)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(tint)
                        .frame(width: proxy.size.width * min(max(value, 0), 1))
                }
            }
            .clipShape(.capsule)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.6), value: value)
            .accessibilityHidden(true)
    }
}

/// A tappable row card: a coloured icon, a title and a subtitle, and an optional trailing view.
/// Used for Today's habits and Ask Haraka AI on Home, and the AI tip on Wellness Score.
struct IconRowCard<Trailing: View>: View {
    let symbol: AppSymbol
    let tint: Color
    let title: Text
    let subtitle: Text?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HarakaCard {
            HStack(spacing: Spacing.cardGap) {
                Image(symbol: symbol)
                    .font(.haraka.headline)
                    .foregroundStyle(tint)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    title
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                    if let subtitle {
                        subtitle
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                trailing
            }
        }
        .contentShape(.rect)
    }
}

extension IconRowCard where Trailing == DisclosureIndicator {
    /// A row card that opens another screen (with a chevron).
    init(symbol: AppSymbol, tint: Color, title: Text, subtitle: Text?) {
        self.init(symbol: symbol, tint: tint, title: title, subtitle: subtitle) {
            DisclosureIndicator()
        }
    }
}

/// The chevron at the end of a row that opens another screen.
struct DisclosureIndicator: View {
    var body: some View {
        Image(symbol: .disclosure)
            .font(.haraka.subheadline.weight(.semibold))
            .foregroundStyle(.textSecondary)
            .accessibilityHidden(true)
    }
}

/// The heat banner on Home: a Coral warning with a safer time to exercise.
struct HeatBanner: View {
    let feelsLikeCelsius: Double

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.small) {
            Image(symbol: .heat)
                .foregroundStyle(.alert)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Feels like \(HomeFormat.temperature(feelsLikeCelsius)) now. Walk after 7 PM or try an indoor session.")
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textPrimary)
                // The weather service asks apps to name it.
                Text("Weather: Open-Meteo")
                    .font(.haraka.caption)
                    .foregroundStyle(.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(Spacing.cardGap)
        .background(.coralTint, in: .rect(cornerRadius: Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(Color.alert.opacity(0.35))
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home.heatBanner")
    }
}

/// Screens pushed from the Home tab: Wellness Score (3.2) and screens that belong to other
/// features, shown as placeholders until those features are built.
enum HomeDestination: Hashable {
    /// Screen 3.2 Wellness Score (Feature 3).
    case wellnessScore
    /// Screen 6.1 Habits & Goals (Feature 6).
    case habits
    /// Screen 2.1 AI Coach Chat (Feature 2).
    case aiCoach
    /// The list behind the bell, the same one as on Profile.
    case notifications

    @ViewBuilder
    var screen: some View {
        switch self {
        case .wellnessScore:
            WellnessScoreView()
        case .habits:
            HabitsView()
        case .aiCoach:
            AICoachChatView()
        case .notifications:
            NotificationsView()
        }
    }
}

#Preview("Rings and bars") {
    let scores = PillarScores(move: 85, eat: 74, rest: 68, mind: 80)
    HarakaCard {
        HStack(spacing: Spacing.cardPadding) {
            WellnessRings(scores: scores)
            VStack(spacing: Spacing.small) {
                ForEach(Pillar.allCases) { PillarBar(pillar: $0, score: scores[$0]) }
            }
        }
    }
    .padding(Spacing.screenMargin)
    .frame(maxHeight: .infinity)
    .background(.appBackground)
}
