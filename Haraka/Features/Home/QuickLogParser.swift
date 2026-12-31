import Foundation

/// Understands short typed or dictated Quick Log sentences, such as "I drank 2 glasses",
/// "slept 7 hours 30 minutes", "walked 20 minutes", "ran 2 km", "8,000 steps" or "feeling not good".
///
/// How it works, in two sentences: the sentence is split into whole words, and a keyword picks
/// the kind of entry (glass → water, slept → sleep, steps, ran, walked, or a mood word). Each number
/// is read together with the unit after it, so "7 hours 30 minutes" adds up to 450 minutes,
/// and "not" before a mood word turns it around.
///
/// It works offline. Haraka AI (Feature 2) can later replace it; Quick Log only depends on `parse(_:)`.
enum QuickLogParser {

    static func parse(_ text: String) -> QuickLogEntry.Kind? {
        let words = words(in: text)

        if containsAny(words, waterWords) {
            let glasses = Int((firstNumber(in: words) ?? 1).rounded())
            return (1...20).contains(glasses) ? .water(glasses: glasses) : nil
        }
        // A sleep or walk sentence without a number may still be a mood: "my sleep was bad".
        // A number without a unit is hours for sleep: "slept 7" means 7 hours.
        if containsAny(words, sleepWords), let minutes = duration(in: words, bareNumberIsHours: true) {
            return (1...(24 * 60)).contains(minutes) ? .sleep(minutes: minutes) : nil
        }
        if containsAny(words, stepWords) {
            guard let steps = firstNumber(in: words), steps >= 1, steps <= 100_000 else { return nil }
            return .steps(Int(steps.rounded()))
        }
        // A run is saved like a walk, with its own name, time and steps. "ran 20" means 20 minutes.
        if containsAny(words, runWords),
           let minutes = duration(in: words, bareNumberIsHours: false, minutesPerKilometre: minutesPerRunningKilometre) {
            guard (1...600).contains(minutes) else { return nil }
            let kilometres = distance(in: words)
            return .walk(
                name: kilometres > 0
                    ? String(localized: "Run · \(kilometres.formatted(.number.precision(.fractionLength(0...1)))) km")
                    : String(localized: "Run · \(minutes) min"),
                minutes: minutes,
                steps: minutes * stepsPerRunningMinute
            )
        }
        // A number without a unit is minutes for a walk: "walked 20" means 20 minutes.
        if containsAny(words, walkWords), let minutes = duration(in: words, bareNumberIsHours: false) {
            guard (1...600).contains(minutes) else { return nil }
            return .walk(
                name: String(localized: "Walk · \(minutes) min"),
                minutes: minutes,
                steps: minutes * stepsPerWalkingMinute
            )
        }
        return mood(in: words).map { QuickLogEntry.Kind.mood($0) }
    }

    /// An average walking pace, used to estimate steps for a logged walk.
    static let stepsPerWalkingMinute = 95
    /// An easy running pace, used to estimate steps for a logged run.
    static let stepsPerRunningMinute = 165

    // MARK: Words

    private static let waterWords: Set = ["glass", "glasses", "water", "drank", "drink", "drinking"]
    private static let sleepWords: Set = ["slept", "sleep", "sleeping"]
    private static let stepWords: Set = ["step", "steps"]
    private static let walkWords: Set = ["walk", "walks", "walked", "walking"]
    private static let runWords: Set = ["run", "runs", "ran", "running", "jog", "jogs", "jogged", "jogging"]
    private static let hourWords: Set = ["h", "hr", "hrs", "hour", "hours"]
    private static let minuteWords: Set = ["m", "min", "mins", "minute", "minutes"]
    private static let kilometreWords: Set = ["k", "km", "kms", "kilometre", "kilometres", "kilometer", "kilometers"]
    private static let mileWords: Set = ["mile", "miles", "mi"]
    private static let metreWords: Set = ["metre", "metres", "meter", "meters"]
    /// Walking at about 5 km/h: one kilometre takes about 12 minutes.
    private static let minutesPerWalkingKilometre = 12.0
    /// An easy run at about 9 km/h: one kilometre takes about 6.5 minutes.
    private static let minutesPerRunningKilometre = 6.5
    private static let negations: Set = ["not", "never", "isn't", "don't", "didn't", "dont", "isnt"]
    private static let numberWords = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]

    /// Lower-cased whole words. A number stuck to its unit is split: "7h" → "7", "h";
    /// "7.5hrs" → "7.5", "hrs"; "7h30" → "7", "h", "30". A time length like "7:30" becomes
    /// "7", "h", "30", "min". Commas inside numbers are removed: "8,000" → "8000".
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
                let parts = word.split(separator: ":").map(String.init)
                if parts.count == 2, let hours = Int(parts[0]), let minutes = Int(parts[1]) {
                    words += [String(hours), "h", String(minutes), "min"]
                } else {
                    words += parts.flatMap { Self.words(in: $0) }
                }
            } else if first.isNumber {
                words += numberAndUnitParts(of: word)
            } else {
                words.append(word)
            }
        }
        return words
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

    private static func containsAny(_ words: [String], _ keywords: Set<String>) -> Bool {
        words.contains { keywords.contains($0) }
    }

    /// A word as a number: "2", "7.5", or one to ten written out.
    private static func number(_ word: String) -> Double? {
        if let value = Double(word) { return value }
        return numberWords.firstIndex(of: word).map { Double($0 + 1) }
    }

    static func firstNumber(in words: [String]) -> Double? {
        words.compactMap { number($0) }.first
    }

    /// A number and its unit as a distance in kilometres, or nil when the unit isn't a distance.
    /// "m" means metres from 100 up ("ran 400m") and minutes below it ("walked 20m").
    private static func kilometres(_ value: Double, _ unit: String) -> Double? {
        if kilometreWords.contains(unit) { return value }
        if mileWords.contains(unit) { return value * 1.609 }
        if metreWords.contains(unit) || (unit == "m" && value >= 100) { return value / 1_000 }
        return nil
    }

    /// Every distance in the sentence added up, in kilometres. 0 when there is none.
    private static func distance(in words: [String]) -> Double {
        words.indices.dropLast().reduce(0) { total, index in
            total + (number(words[index]).flatMap { kilometres($0, words[index + 1]) } ?? 0)
        }
    }

    /// Adds up every number with the unit after it, in minutes: "1 hour 30 minutes" → 90. A distance
    /// counts only when no time is given: a walk of "2 km" → 24, but "2 km in 30 minutes" → 30. A number straight after hours is minutes: "7 hours 30" or "7h30".
    /// When no number has a unit, a bare number counts as hours or minutes, as the caller chooses;
    /// when one does, other bare numbers are ignored: "slept 8 hours after 2 coffees" → 480.
    private static func duration(
        in words: [String],
        bareNumberIsHours: Bool,
        minutesPerKilometre: Double = minutesPerWalkingKilometre
    ) -> Int? {
        let timeWords = hourWords.union(minuteWords)
        let hasTime = words.indices.dropLast().contains { index in
            guard let value = number(words[index]) else { return false }
            return timeWords.contains(words[index + 1]) && kilometres(value, words[index + 1]) == nil
        }
        let hasUnits = hasTime || distance(in: words) > 0

        var total = 0.0
        var found = false
        for (index, word) in words.enumerated() {
            guard let value = number(word) else { continue }
            let unit = index + 1 < words.count ? words[index + 1] : ""
            let previous = index > 0 ? words[index - 1] : ""
            if let length = kilometres(value, unit) {
                if hasTime { continue }
                total += length * minutesPerKilometre
            } else if hourWords.contains(unit) {
                total += value * 60
            } else if minuteWords.contains(unit) {
                total += value
            } else if hourWords.contains(previous) {
                total += value
            } else if hasUnits {
                continue
            } else {
                total += bareNumberIsHours ? value * 60 : value
            }
            found = true
        }
        return found ? Int(total.rounded()) : nil
    }

    // MARK: Mood

    private static let moods: [(words: Set<String>, mood: Mood)] = [
        (["awful", "terrible", "horrible"], .awful),
        (["great", "amazing", "excellent"], .great),
        (["good", "happy"], .good),
        (["okay", "ok", "fine"], .okay),
        (["low", "tired", "sad", "bad"], .low),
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
