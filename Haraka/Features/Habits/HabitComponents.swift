import SwiftUI

/// Icons and colours of the habit kinds, from the mockups.
extension HabitKind {
    var symbol: AppSymbol {
        switch self {
        case .water: .water
        case .sleep: .rest
        case .steps: .outdoorRun
        case .mindful: .mind
        case .eating: .food
        case .custom: .edit
        }
    }

    var tint: Color {
        switch self {
        case .water, .mindful: .lagoonTint
        case .sleep: .indigoTint
        case .steps: .igniteTint
        case .eating: .mintTint
        case .custom: .amberTint
        }
    }

    var strong: Color {
        switch self {
        case .water, .mindful: .lagoonStrong
        case .sleep: .indigoStrong
        case .steps: .igniteStrong
        case .eating: .mintStrong
        case .custom: .amberStrong
        }
    }
}

/// How habits are written, so every screen shows them the same way.
enum HabitFormat {
    /// "Drink water", "Sleep 7h", "Walk 8,000 steps".
    static func title(_ habit: Habit) -> String {
        switch habit.kind {
        case .water: String(localized: "Drink water")
        case .sleep: String(localized: "Sleep \(HomeFormat.sleep(habit.target))")
        case .steps: String(localized: "Walk \(HomeFormat.count(habit.target)) steps")
        case .mindful: String(localized: "Mindful breathing")
        case .eating: String(localized: "Eat healthy meals")
        case .custom: habit.customName
        }
    }

    /// The target on its own: "8 glasses", "7h 30m".
    static func amount(_ value: Int, _ kind: HabitKind) -> String {
        switch kind {
        case .water: value == 1 ? String(localized: "1 glass") : String(localized: "\(value) glasses")
        case .sleep: HomeFormat.sleep(value)
        case .steps: String(localized: "\(HomeFormat.count(value)) steps")
        case .mindful: String(localized: "\(value) min")
        case .eating: value == 1 ? String(localized: "1 meal") : String(localized: "\(value) meals")
        case .custom: value == 1 ? String(localized: "1 time") : String(localized: "\(value) times")
        }
    }

    /// "5 of 8 glasses".
    static func progress(_ value: Int, of target: Int, _ kind: HabitKind) -> String {
        switch kind {
        case .sleep: value == 0
            ? String(localized: "Last night isn't logged yet")
            : String(localized: "Last night: \(HomeFormat.sleep(value))")
        case .steps: String(localized: "\(HomeFormat.count(value)) so far")
        default: String(localized: "\(value) of \(amount(target, kind))")
        }
    }

    static func kilograms(_ value: Double) -> String {
        Measurement(value: value, unit: UnitMass.kilograms)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(1))))
    }

    /// "Every day", or the short day names.
    static func days(_ weekdays: Set<Int>, calendar: Calendar = .current) -> String {
        if weekdays == HabitMath.everyDay { return String(localized: "Every day") }
        return orderedWeekdays(calendar: calendar).filter(weekdays.contains)
            .map { calendar.shortWeekdaySymbols[$0 - 1] }
            .formatted(.list(type: .and, width: .narrow))
    }

    /// 1…7 starting on the first day of the week where the member lives.
    static func orderedWeekdays(calendar: Calendar = .current) -> [Int] {
        (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
    }
}

/// The icon square at the start of a habit row.
struct HabitIcon: View {
    let kind: HabitKind

    var body: some View {
        Image(symbol: kind.symbol)
            .foregroundStyle(kind.strong)
            .frame(width: Size.iconCircle, height: Size.iconCircle)
            .background(kind.tint, in: .rect(cornerRadius: Radius.small, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// The seven days of this week (Screen 6.1). A day fills up as its habits are done, and tapping
/// it shows that day. Future days can't be opened.
struct WeekStrip: View {
    let days: [Date]
    let today: Date
    @Binding var selection: Date
    let progress: (Date) -> (done: Int, total: Int)

    var body: some View {
        HStack(spacing: Spacing.xSmall) {
            ForEach(days, id: \.self) { day in
                let isSelected = Calendar.current.isDate(day, inSameDayAs: selection)
                let progress = progress(day)
                Button {
                    selection = day
                } label: {
                    VStack(spacing: Spacing.xSmall) {
                        Text(day, format: .dateTime.weekday(.narrow))
                            .font(.haraka.caption)
                        Text(day, format: .dateTime.day())
                            .font(.haraka.headline)
                            .monospacedDigit()
                        Capsule()
                            .fill(progress.done > 0 ? (isSelected ? Color.textOnAction : .success) : .clear)
                            .frame(width: 16, height: 4)
                    }
                    .foregroundStyle(isSelected ? .textOnAction : day > today ? .textSecondary : .textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.vertical, Spacing.small)
                    .frame(maxWidth: .infinity, minHeight: Size.minTouchTarget)
                    .background(isSelected ? Color.primaryAction : .clear, in: .rect(cornerRadius: Radius.small, style: .continuous))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(day > today)
                .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().month()))
                .accessibilityValue("\(progress.done) of \(progress.total) habits done")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("habits.week")
    }
}

/// The five faces of the mood check-in. Drawn, because SF Symbols only has a smiling face.
struct MoodFace: View {
    let mood: Mood
    let isSelected: Bool

    var body: some View {
        ZStack {
            Circle()
                .fill(isSelected ? Color.lagoonTint : .clear)
            Circle()
                .strokeBorder(isSelected ? Color.lagoonStrong : .border, lineWidth: 2)
            FaceShape(smile: mood.share * 2 - 1)
                .stroke(isSelected ? Color.lagoonStrong : .textSecondary, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .padding(Size.minTouchTarget * 0.28)
        }
        .frame(width: Size.minTouchTarget, height: Size.minTouchTarget)
    }

    /// Two eyes and a mouth that bends from sad (−1) to happy (1).
    private struct FaceShape: Shape {
        let smile: Double

        func path(in rect: CGRect) -> Path {
            var path = Path()
            for x in [0.25, 0.75] {
                path.move(to: CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * 0.15))
                path.addLine(to: CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * 0.25))
            }
            let mouth = rect.minY + rect.height * 0.75
            let bend = rect.height * 0.25 * smile
            path.move(to: CGPoint(x: rect.minX, y: mouth - bend / 2))
            path.addQuadCurve(
                to: CGPoint(x: rect.maxX, y: mouth - bend / 2),
                control: CGPoint(x: rect.midX, y: mouth + bend * 1.5)
            )
            return path
        }
    }
}
