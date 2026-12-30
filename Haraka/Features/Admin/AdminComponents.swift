import Charts
import SwiftUI

// Building blocks for the Admin Overview (Screen 15.1).

/// A symbol on a soft tinted rounded square. Grows with Dynamic Type so the symbol never spills out.
struct AdminIconTile: View {
    let symbol: AppSymbol
    let tint: Color
    let background: Color

    @ScaledMetric(relativeTo: .headline) private var size = Size.iconCircle

    var body: some View {
        Image(symbol: symbol)
            .font(.haraka.headline)
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(background, in: .rect(cornerRadius: Radius.small, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// One line in "Action required": an icon, a title and a subtitle, and a trailing action.
struct ActionRequiredRow<Trailing: View>: View {
    let symbol: AppSymbol
    let tint: Color
    let background: Color
    let title: Text
    let subtitle: Text
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: Spacing.cardGap) {
            AdminIconTile(symbol: symbol, tint: tint, background: background)

            VStack(alignment: .leading, spacing: 2) {
                title
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                subtitle
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            trailing
        }
    }
}

/// One bar of the daily active users chart.
private struct DayBar: Identifiable {
    let weekday: Int
    let label: String
    let fullName: String
    let count: Int
    let isBusiest: Bool
    var id: Int { weekday }
}

/// New accounts on each day of this week, with the busiest day in the strong colour.
struct DailySignUpsCard: View {
    let days: [DailySignUps]

    private var bars: [DayBar] {
        let calendar = Calendar.current
        let busiest = days.map(\.count).max()
        return days.map { day in
            // Weekday symbols start on Sunday, so Monday (1) … Saturday (6) map to 1 … 6 and Sunday (7) to 0.
            let index = day.weekday % 7
            return DayBar(
                weekday: day.weekday,
                label: calendar.veryShortStandaloneWeekdaySymbols[index],
                fullName: calendar.standaloneWeekdaySymbols[index],
                count: day.count,
                // A week with no sign-ups has no busiest day.
                isBusiest: day.count > 0 && day.count == busiest
            )
        }
    }

    var body: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                HStack(alignment: .firstTextBaseline) {
                    Text("New sign-ups")
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                    Spacer()
                    Text("This week")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                }
                chart
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("New sign-ups this week")
        .accessibilityValue(summary)
        .accessibilityIdentifier("admin.chart")
    }

    private var chart: some View {
        Chart(bars) { bar in
            // The full day name is the unique value, so Tuesday and Thursday (both "T") stay separate bars.
            BarMark(x: .value("Day", bar.fullName), y: .value("Sign-ups", bar.count))
                .foregroundStyle(bar.isBusiest ? Color.igniteStrong : Color.igniteBase)
                .clipShape(.rect(cornerRadius: 6, style: .continuous))
        }
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: bars.map(\.fullName)) { value in
                AxisValueLabel {
                    if let name = value.as(String.self), let bar = bars.first(where: { $0.fullName == name }) {
                        Text(verbatim: bar.label)
                            .foregroundStyle(Color.textSecondary)
                    }
                }
            }
        }
        .frame(height: Size.adminChartHeight)
    }

    /// "Busiest day Saturday, 120 sign-ups" for VoiceOver.
    private var summary: Text {
        guard let busiest = bars.first(where: \.isBusiest) else { return Text("No sign-ups yet this week") }
        return Text("Busiest day \(busiest.fullName), \(busiest.count.formatted()) sign-ups")
    }
}
