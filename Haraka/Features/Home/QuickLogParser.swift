import Foundation

/// Understands short typed or dictated Quick Log sentences, such as "I drank 2 glasses",
/// "slept 7 hours 30 minutes", "walked 20 minutes", "ran 2 km", "10k steps" or "feeling not good".
///
/// How it works, in three sentences: the sentence is split into whole words, and a keyword picks the
/// kind of entry (glass → water, slept → sleep, ran → a run, or a mood word). Each number is read
/// together with the unit after it, so "7 hours 30 minutes" is 450 minutes and "2 glasses" is never
/// taken for a walk. When a sentence holds two things to log, the member is asked for one at a time.
///
/// It works offline. Haraka AI (Feature 2) can later replace it; Quick Log only depends on `read(_:)`.
enum QuickLogParser {

    /// What a sentence means.
    enum Reading: Equatable {
        case entry(QuickLogEntry.Kind)
        /// Two things in one sentence, such as "ran 5 km and drank 2 glasses".
        case moreThanOne
        /// Food, or a drink that isn't water. It needs its calories, so it is logged from the Meal tile.
        case meal
        case unknown
    }

    /// The entry in a sentence, or nil when there isn't exactly one.
    static func parse(_ text: String) -> QuickLogEntry.Kind? {
        guard case .entry(let kind) = read(text) else { return nil }
        return kind
    }

    static func read(_ text: String) -> Reading {
        let words = words(in: text)
        let activities = Activity.allCases.filter { containsAny(words, $0.words) }
        let measures = measures(in: words, hasDistances: activities.contains { $0.minutesPerKilometre != nil })

        let steps = steps(in: words)
        let glasses = glasses(in: words, measures: measures)
        var timed = timedEntry(for: activities, in: words, measures: measures)
        // "walked 5,000 steps" is one entry: the steps already are the walk.
        if steps != nil, case .walk? = timed { timed = nil }

        let found: [QuickLogEntry.Kind?] = [
            steps.map { .steps($0) }, glasses.map { .water(glasses: $0) }, timed,
        ]
        let entries = found.compactMap { $0 }
        // Two activities, each with its own time or distance: "ran 2 km and walked 10 minutes".
        let hasTwoActivities = activities.filter { $0 != .workout }.count > 1
            && measures.filter { $0.amount != .bare }.count > 1
        if entries.count > 1 || (timed != nil && hasTwoActivities) { return .moreThanOne }
        if let entry = entries.first { return isRealistic(entry) ? .entry(entry) : .unknown }

        let isAboutFeeling = containsAny(words, feelingWords)
        if !isAboutFeeling, containsAny(words, foodWords) || isAnotherDrink(words) { return .meal }
        return mood(in: words).map { .entry(.mood($0)) } ?? .unknown
    }

    private static func isRealistic(_ entry: QuickLogEntry.Kind) -> Bool {
        switch entry {
        case .water(let glasses): (1...20).contains(glasses)
        case .sleep(let minutes): (1...(24 * 60)).contains(minutes)
        case .steps(let steps): (1...100_000).contains(steps)
        case .walk(_, let minutes, _), .mindful(let minutes): (1...600).contains(minutes)
        case .mood, .food: true
        }
    }

    // MARK: Activities

    /// Everything that is logged by its time.
    private enum Activity: CaseIterable {
        case sleep, mindful, run, walk, ride, swim, yoga, workout

        var words: Set<String> {
            switch self {
            case .sleep: ["slept", "sleep", "sleeping"]
            case .mindful: ["meditate", "meditated", "meditating", "meditation", "mindfulness", "breathing"]
            case .run: ["run", "runs", "ran", "running", "jog", "jogs", "jogged", "jogging"]
            case .walk: ["walk", "walks", "walked", "walking"]
            case .ride: ["cycle", "cycled", "cycling", "bike", "biked", "biking", "bicycle"]
            case .swim: ["swim", "swam", "swum", "swimming"]
            case .yoga: ["yoga"]
            case .workout: ["gym", "workout", "workouts", "exercise", "exercised", "exercising", "trained", "training"]
            }
        }

        /// Shown in the toast, such as "Run · 2 km".
        var title: String {
            switch self {
            case .sleep: String(localized: "Sleep")
            case .mindful: String(localized: "Mindful")
            case .run: String(localized: "Run")
            case .walk: String(localized: "Walk")
            case .ride: String(localized: "Bike ride")
            case .swim: String(localized: "Swim")
            case .yoga: String(localized: "Yoga")
            case .workout: String(localized: "Workout")
            }
        }

        /// An easy pace, used when only the distance is given. Nil when a distance makes no sense.
        var minutesPerKilometre: Double? {
            switch self {
            case .run: 6.5
            case .walk: 12
            case .ride: 4
            case .swim: 30
            case .sleep, .mindful, .yoga, .workout: nil
            }
        }

        /// Used to estimate the steps. Only walks and runs have them.
        var stepsPerMinute: Int {
            switch self {
            case .walk: stepsPerWalkingMinute
            case .run: stepsPerRunningMinute
            default: 0
            }
        }
    }

    /// An average walking pace, used to estimate steps for a logged walk.
    static let stepsPerWalkingMinute = 95
    /// An easy running pace, used to estimate steps for a logged run.
    static let stepsPerRunningMinute = 165

    /// The activity with its time, or nil when none has one: "my sleep was bad" may still be a mood.
    /// The keyword nearest to the first number wins: "couldn't sleep, so I walked 20 minutes" is a walk.
    private static func timedEntry(
        for activities: [Activity], in words: [String], measures: [Measure]
    ) -> QuickLogEntry.Kind? {
        guard let first = measures.first else { return nil }
        func gap(_ activity: Activity) -> Int {
            words.indices.filter { activity.words.contains(words[$0]) }.map { abs($0 - first.index) }.min() ?? .max
        }
        guard let activity = activities.min(by: { gap($0) < gap($1) }) else { return nil }

        let distance = measures.filter { $0.amount == .kilometres }.map(\.value).reduce(0, +)
        let time = measures.map { measure -> Double in
            switch measure.amount {
            case .minutes: measure.value
            case .clock: minutes(onClock: measure.value, for: activity, kilometres: distance)
            case .kilometres, .bare: 0
            }
        }.reduce(0, +)
        let total: Double
        if time > 0 {
            // "2 km in 15 minutes" took 15 minutes.
            total = time
        } else if distance > 0 {
            guard let pace = activity.minutesPerKilometre else { return nil }
            total = distance * pace
        } else {
            // Without a unit, "slept 7" means hours and "walked 20" means minutes.
            total = activity == .sleep ? first.value * 60 : first.value
        }
        // Far too large to be real, and too large for a whole number.
        guard total < 1_000_000 else { return nil }
        let minutes = Int(total.rounded())

        switch activity {
        case .sleep:
            return .sleep(minutes: minutes)
        case .mindful:
            return .mindful(minutes: minutes)
        default:
            // Every activity is saved like a walk, with its own name, time and steps.
            let hasDistance = distance > 0 && activity.minutesPerKilometre != nil
            let kilometres = distance.formatted(.number.precision(.fractionLength(0...1)))
            return .walk(
                name: hasDistance
                    ? String(localized: "\(activity.title) · \(kilometres) km")
                    : String(localized: "\(activity.title) · \(minutes) min"),
                minutes: minutes,
                steps: minutes * activity.stepsPerMinute
            )
        }
    }

    /// "7:30" is 7 hours 30 minutes, but "5 km in 28:30" is 28 minutes 30 seconds. With a distance,
    /// the hours are only used when that isn't far slower than an easy pace.
    private static func minutes(onClock value: Double, for activity: Activity, kilometres: Double) -> Double {
        guard let pace = activity.minutesPerKilometre else { return value }
        let longestInHours = kilometres > 0 ? kilometres * pace * 3 : 10 * 60
        return value < longestInHours ? value : value / 60
    }

    // MARK: Water and steps

    /// The glasses of water in the sentence, or nil when it isn't about water. A glass is 250 ml.
    private static func glasses(in words: [String], measures: [Measure]) -> Int? {
        guard containsAny(words, waterWords), !isAnotherDrink(words) else { return nil }
        var total = 0.0
        for index in words.indices.dropLast() {
            guard let value = number(words[index]), let size = glassesPerUnit[words[index + 1]] else { continue }
            total += value * size
        }
        if total == 0 {
            // "2 big glasses" or "drank 2"; "drank water" is one glass.
            total = measures.first { $0.amount == .bare }?.value ?? 1
        }
        return total < 1_000_000 ? max(Int(total.rounded()), total > 0 ? 1 : 0) : nil
    }

    /// "a cup of coffee" and "drank 2 coffees" aren't water, but "water after my coffee" is.
    private static func isAnotherDrink(_ words: [String]) -> Bool {
        containsAny(words, otherDrinks) && !containsAny(words, ["water", "waters"])
    }

    /// "8,000 steps", "10k steps" or "steps: 8000".
    private static func steps(in words: [String]) -> Int? {
        guard let index = words.firstIndex(where: { stepWords.contains($0) }) else { return nil }
        var value: Double?
        if index >= 2, thousandWords.contains(words[index - 1]) {
            value = number(words[index - 2]).map { $0 * 1_000 }
        } else if index >= 1 {
            value = number(words[index - 1])
        }
        if value == nil, index + 1 < words.count { value = number(words[index + 1]) }
        guard let value, value < 1_000_000 else { return nil }
        return Int(value.rounded())
    }

    // MARK: Words

    private static let waterWords = Set(["water", "waters", "glass", "glasses", "drank", "drink", "drinking"])
        .union(litreWords).union(millilitreWords)
    private static let otherDrinks: Set = [
        "coffee", "coffees", "tea", "teas", "karak", "latte", "lattes", "juice", "juices", "milk", "laban",
        "soda", "cola", "coke", "pepsi", "smoothie", "smoothies", "shake", "shakes",
    ]
    private static let foodWords: Set = [
        "ate", "eat", "eaten", "eating", "food", "meal", "breakfast", "lunch", "dinner", "snack", "suhoor", "iftar",
    ]
    private static let feelingWords: Set = ["feel", "feeling", "felt", "feels", "i'm", "im", "am"]
    private static let stepWords: Set = ["step", "steps"]
    private static let thousandWords: Set = ["k", "thousand"]
    private static let hourWords: Set = ["h", "hr", "hrs", "hour", "hours"]
    private static let minuteWords: Set = ["m", "min", "mins", "minute", "minutes"]
    private static let kilometreWords: Set = ["k", "km", "kms", "kilometre", "kilometres", "kilometer", "kilometers"]
    private static let mileWords: Set = ["mile", "miles", "mi"]
    private static let metreWords: Set = ["metre", "metres", "meter", "meters"]
    private static let litreWords: Set = ["l", "litre", "litres", "liter", "liters"]
    private static let millilitreWords: Set = ["ml", "millilitre", "millilitres", "milliliter", "milliliters"]
    /// How many 250 ml glasses each unit holds. A bottle is the usual 500 ml.
    private static let glassesPerUnit: [String: Double] = {
        var sizes = ["glass": 1.0, "glasses": 1, "cup": 1, "cups": 1, "water": 1, "waters": 1, "bottle": 2, "bottles": 2]
        for word in litreWords { sizes[word] = 4 }
        for word in millilitreWords { sizes[word] = 1.0 / 250 }
        return sizes
    }()
    /// A number before one of these is not a time or a distance: "gym 3 times", "slept at 11 pm".
    private static let otherUnits: Set = Set([
        "am", "pm", "times", "time", "x", "sets", "set", "reps", "kg", "kgs", "kcal", "cal", "calories",
        "day", "days", "week", "weeks", "month", "months",
    ]).union(stepWords).union(otherDrinks).union(glassesPerUnit.keys)
    private static let negations: Set = ["not", "never", "isn't", "don't", "didn't", "dont", "isnt"]
    private static let numberWords = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]

    /// Lower-cased whole words. A number stuck to its unit is split: "7h" → "7", "h";
    /// "7.5hrs" → "7.5", "hrs"; "7h30" → "7", "h", "30". A time length like "7:30" stays one word. Commas inside numbers are removed: "8,000" → "8000".
    static func words(in text: String) -> [String] {
        // The iPhone keyboard types a curly apostrophe ("don’t"); treat it like a straight one.
        let text = text.lowercased().replacingOccurrences(of: "’", with: "'")
        let pieces = text.split {
            !($0.isLetter || $0.isNumber || $0 == "." || $0 == "," || $0 == "'" || $0 == ":")
        }
        var words: [String] = []
        for piece in pieces {
            // Trailing punctuation: "glasses." or "steps,".
            let word = String(piece).trimmingCharacters(in: CharacterSet(charactersIn: ".,':"))
            guard let first = word.first else { continue }

            if word.contains(":") {
                if clock(word) != nil {
                    words.append(word)
                } else {
                    words += word.split(separator: ":").flatMap { Self.words(in: String($0)) }
                }
            } else if first.isNumber {
                words += numberAndUnitParts(of: word)
            } else {
                words.append(word)
            }
        }
        return withHalves(words)
    }

    /// Splits a word that starts with a number wherever letters and digits meet:
    /// "7h30" → "7", "h", "30".
    private static func numberAndUnitParts(of word: String) -> [String] {
        var parts: [String] = []
        var current = ""
        var currentIsLetters = false
        for character in word {
            if !current.isEmpty, character.isLetter != currentIsLetters {
                parts.append(current)
                current = ""
            }
            currentIsLetters = character.isLetter
            current.append(character)
        }
        if !current.isEmpty { parts.append(current) }
        return parts.map { part in
            part.first?.isLetter == true ? part : part.replacingOccurrences(of: ",", with: "")
        }
    }

    /// Turns halves and "an hour" into numbers: "7 and a half hours" → "7.5", "hours"; "an hour and a
    /// half" → "1", "hour", "30", "min"; "half an hour" → "0.5", "hour". Also joins "worked out".
    private static func withHalves(_ words: [String]) -> [String] {
        let wholeUnits = hourWords.union(kilometreWords).union(mileWords).union(litreWords).union(["bottle", "glass", "cup"])
        var result: [String] = []
        var index = 0
        while index < words.count {
            let word = words[index]
            let next = index + 1 < words.count ? words[index + 1] : ""
            if ["work", "worked", "working"].contains(word), next == "out" {
                result.append("workout")
                index += 2
                continue
            }
            if ["a", "an"].contains(word), wholeUnits.contains(next) {
                result.append("1")
            } else if word == "half" {
                var before = result
                if before.last == "a" { before.removeLast() }
                let followsAnd = before.last == "and"
                if followsAnd { before.removeLast() }
                if followsAnd, let value = before.last.flatMap({ number($0) }) {
                    result = before.dropLast() + [String(value + 0.5)]
                } else if followsAnd, let unit = before.last, hourWords.contains(unit) {
                    result = before + ["30", "min"]
                } else {
                    let hasArticle = ["a", "an"].contains(next)
                    let unit = hasArticle && index + 2 < words.count ? words[index + 2] : next
                    if wholeUnits.contains(unit) {
                        result.append("0.5")
                        if hasArticle { index += 1 }
                    } else {
                        result.append(word)
                    }
                }
            } else {
                result.append(word)
            }
            index += 1
        }
        return result
    }

    private static func containsAny(_ words: [String], _ keywords: Set<String>) -> Bool {
        words.contains { keywords.contains($0) }
    }

    /// A word as a number: "2", "7.5", or one to ten written out. Words such as "nan" and "infinity"
    /// aren't numbers here.
    private static func number(_ word: String) -> Double? {
        if word.first?.isNumber == true { return Double(word) }
        return numberWords.firstIndex(of: word).map { Double($0 + 1) }
    }

    // MARK: Times and distances

    /// A number in the sentence that is a time, a distance, or has no unit.
    private struct Measure {
        /// `clock` is a length like "7:30", in minutes when it is read as hours and minutes.
        enum Amount { case minutes, clock, kilometres, bare }
        var amount: Amount
        var value: Double
        /// Where its number is in the sentence.
        var index: Int
    }

    /// The times, distances and bare numbers, in order. "7 hours 30 minutes", "7 hours 30" and "7h30"
    /// are one time of 450 minutes. Clock times ("at 11") and "2 hours ago" are left out.
    /// `hasDistances` is true when the sentence has an activity with a distance, such as a run.
    private static func measures(in words: [String], hasDistances: Bool) -> [Measure] {
        func word(_ index: Int) -> String { words.indices.contains(index) ? words[index] : "" }

        var result: [Measure] = []
        var index = 0
        while index < words.count {
            let start = index
            index += 1
            let unit = word(start + 1)
            let isClockTime = ["at", "until", "till"].contains(word(start - 1))
            if let clock = clock(words[start]) {
                if !isClockTime, !["am", "pm"].contains(unit), unit != "ago" {
                    result.append(Measure(amount: clock.amount, value: clock.minutes, index: start))
                }
                continue
            }
            guard let value = number(words[start]) else { continue }
            var measure: Measure?

            if hourWords.contains(unit) {
                index = start + 2
                var minutes = value * 60
                let isJoined = word(index) == "and"
                let next = isJoined ? index + 1 : index
                if let extra = number(word(next)) {
                    if minuteWords.contains(word(next + 1)), extra < 60 {
                        minutes += extra
                        index = next + 2
                    } else if !isJoined, !isUnit(word(next + 1)) {
                        minutes += extra
                        index = next + 1
                    }
                }
                measure = Measure(amount: .minutes, value: minutes, index: start)
            } else if thousandWords.contains(unit), stepWords.contains(word(start + 2)) {
                continue
            } else if let length = kilometres(value, unit), unit != "m" || hasDistances {
                index = start + 2
                measure = Measure(amount: .kilometres, value: length, index: start)
            } else if minuteWords.contains(unit) {
                index = start + 2
                measure = Measure(amount: .minutes, value: value, index: start)
            } else if !otherUnits.contains(unit) {
                measure = Measure(amount: .bare, value: value, index: start)
            }

            if let measure, !isClockTime, word(index) != "ago" { result.append(measure) }
        }
        return result
    }

    /// "7:30" as hours and minutes, or "1:05:30" as hours, minutes and seconds. In minutes.
    private static func clock(_ word: String) -> (amount: Measure.Amount, minutes: Double)? {
        let parts = word.split(separator: ":", omittingEmptySubsequences: false).map { Int($0) }
        let numbers = parts.compactMap { $0 }
        guard numbers.count == parts.count, numbers.allSatisfy({ (0..<1_000).contains($0) }),
              numbers.dropFirst().allSatisfy({ $0 < 60 }) else { return nil }
        switch numbers.count {
        case 2: return (.clock, Double(numbers[0] * 60 + numbers[1]))
        case 3: return (.minutes, Double(numbers[0] * 60 + numbers[1]) + Double(numbers[2]) / 60)
        default: return nil
        }
    }

    private static func isUnit(_ word: String) -> Bool {
        hourWords.contains(word) || minuteWords.contains(word) || otherUnits.contains(word) || kilometres(1, word) != nil
    }

    /// A number and its unit as a distance in kilometres, or nil when the unit isn't a distance.
    /// "m" means metres from 100 up ("ran 400m") and minutes below it ("walked 20m"). Only activities
    /// with a distance use the metres: "slept 480m" is always minutes.
    private static func kilometres(_ value: Double, _ unit: String) -> Double? {
        if kilometreWords.contains(unit) { return value }
        if mileWords.contains(unit) { return value * 1.609 }
        if metreWords.contains(unit) || (unit == "m" && value >= 100) { return value / 1_000 }
        return nil
    }

    // MARK: Mood

    private static let moods: [(words: Set<String>, mood: Mood)] = [
        (["awful", "terrible", "horrible"], .awful),
        (["great", "amazing", "excellent", "fantastic", "wonderful"], .great),
        (["good", "happy", "calm", "relaxed"], .good),
        (["okay", "ok", "fine"], .okay),
        (["low", "tired", "sad", "bad", "stressed", "sick", "ill", "exhausted", "anxious", "unhappy", "upset"], .low),
    ]

    /// The first mood word, whole words only. "not" just before it turns it around:
    /// "not good" is low, "not bad" is okay.
    private static func mood(in words: [String]) -> Mood? {
        for (index, word) in words.enumerated() {
            guard let mood = moods.first(where: { $0.words.contains(word) })?.mood else { continue }
            let negated = words[max(0, index - 2)..<index].contains { negations.contains($0) }
            guard negated else { return mood }
            return mood.rawValue >= Mood.okay.rawValue ? .low : .okay
        }
        return nil
    }
}
