import Foundation

/// Display text for challenges, so the list and the leaderboard match.
enum ChallengeFormat {

    /// "41,200 steps", "45 min", "1 workout" or "9 days".
    static func score(_ value: Int, _ kind: ChallengeKind) -> String {
        let number = value.formatted()
        return switch kind {
        case .steps: value == 1 ? String(localized: "1 step") : String(localized: "\(number) steps")
        case .activeMinutes: String(localized: "\(number) min")
        case .workouts: value == 1 ? String(localized: "1 workout") : String(localized: "\(number) workouts")
        case .habit: value == 1 ? String(localized: "1 day") : String(localized: "\(number) days")
        }
    }

    /// "4 days left", "Last day", "Starts Saturday" or "Ended".
    static func timeLeft(_ challenge: Challenge, now: Date, calendar: Calendar = .current) -> String {
        switch challenge.phase(at: now, calendar: calendar) {
        case .upcoming:
            return startsText(challenge.firstDay(calendar: calendar), now: now, calendar: calendar)
        case .active:
            let days = challenge.daysLeft(at: now, calendar: calendar)
            return days == 1 ? String(localized: "Last day") : String(localized: "\(days) days left")
        case .ended:
            return String(localized: "Ended")
        }
    }

    /// The number typed into "Today's steps". Ignores separators such as "9,000" and accepts
    /// Arabic digits; `nil` if there are no digits at all.
    static func steps(from text: String) -> Int? {
        let digits = text.compactMap(\.wholeNumberValue).prefix(7)
        guard !digits.isEmpty else { return nil }
        return digits.reduce(0) { $0 * 10 + $1 }
    }

    /// "Weekly" for seven days, otherwise "14 days".
    static func length(_ challenge: Challenge) -> String {
        challenge.durationDays == 7
            ? String(localized: "Weekly")
            : String(localized: "\(challenge.durationDays) days")
    }

    /// "Steps Battle · Weekly", on the challenge cards.
    static func cardTitle(_ challenge: Challenge) -> String {
        "\(challenge.name) · \(length(challenge))"
    }

    /// "Weekly Steps Battle", on the leaderboard. A name that already says "week" is left alone.
    static func headline(_ challenge: Challenge) -> String {
        guard challenge.durationDays == 7, !challenge.name.localizedStandardContains("week") else {
            return challenge.name
        }
        return String(localized: "Weekly \(challenge.name)")
    }

    /// "“30-minute workouts · 7 days” · starts Saturday", on an invitation.
    static func invitation(_ challenge: Challenge, now: Date, calendar: Calendar = .current) -> String {
        let what = String(localized: "\(challenge.name) · \(challenge.durationDays) days")
        let when: String
        if challenge.phase(at: now, calendar: calendar) != .upcoming {
            when = timeLeft(challenge, now: now, calendar: calendar)
        } else if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
                  calendar.isDate(challenge.firstDay(calendar: calendar), inSameDayAs: tomorrow) {
            when = String(localized: "starts tomorrow")
        } else {
            let day = challenge.firstDay(calendar: calendar).formatted(.dateTime.weekday(.wide))
            when = String(localized: "starts \(day)")
        }
        return "“\(what)” · \(when)"
    }

    /// "Starts tomorrow" or "Starts Saturday".
    static func startsText(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(date, inSameDayAs: tomorrow) {
            return String(localized: "Starts tomorrow")
        }
        let day = date.formatted(.dateTime.weekday(.wide))
        return String(localized: "Starts \(day)")
    }

    /// "Ends Saturday 11:59 PM", or "Ended 3 Dec".
    static func ends(_ challenge: Challenge, now: Date, calendar: Calendar = .current) -> String {
        let end = challenge.endDate(calendar: calendar)
        if now > end {
            let day = end.formatted(.dateTime.day().month(.abbreviated))
            return String(localized: "Ended \(day)")
        }
        // A weekday name is only clear for dates in the coming week.
        let isThisWeek = end.timeIntervalSince(now) < 7 * 24 * 3600
        let day = isThisWeek
            ? end.formatted(.dateTime.weekday(.wide))
            : end.formatted(.dateTime.day().month(.abbreviated))
        let time = end.formatted(date: .omitted, time: .shortened)
        return String(localized: "Ends \(day) \(time)")
    }

    /// "Khalid, Ali +4": the first two other people, then how many more.
    static func names(in challenge: Challenge, excluding memberID: String) -> String {
        let others = challenge.participants.filter { $0.id != memberID }
        let first = others.prefix(2)
            .map { String($0.name.split(separator: " ").first ?? "") }
            .joined(separator: ", ")
        let rest = challenge.participants.count - min(others.count, 2)
        return rest > 0 && others.count > 2 ? "\(first) +\(rest)" : first
    }

    /// "You moved up to #2! 4,680 steps behind Khalid".
    static func rankChange(_ change: RankChange, kind: ChallengeKind) -> String {
        let headline = change.movedUp
            ? String(localized: "You moved up to #\(change.rank)!")
            : String(localized: "You're now #\(change.rank).")
        guard let name = change.aheadName else {
            return headline + " " + String(localized: "You're in the lead.")
        }
        let first = String(name.split(separator: " ").first ?? "")
        return headline + " " + String(localized: "\(score(change.gap, kind)) behind \(first)")
    }
}
