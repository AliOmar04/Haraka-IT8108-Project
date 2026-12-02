import Foundation

/// Understands short typed or dictated Quick Log sentences, such as "I drank 2 glasses",
/// "slept 7 hours 30 minutes", "walked 20 minutes", "8,000 steps" or "feeling not good".
///
/// How it works, in two sentences: the sentence is split into whole words, and a keyword picks
/// the kind of entry (glass → water, slept → sleep, steps, walked, or a mood word). Each number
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
        if containsAny(words, sleepWords) {
            // A number without a unit is hours: "slept 7" means 7 hours.
            guard let minutes = duration(in: words, bareNumberIsHours: true),
                  (1...(24 * 60)).contains(minutes) else { return nil }
            return .sleep(minutes: minutes)
        }
        if containsAny(words, stepWords) {
            guard let steps = firstNumber(in: words), steps >= 1, steps <= 100_000 else { return nil }
            return .steps(Int(steps.rounded()))
        }
        if containsAny(words, walkWords) {
            // A number without a unit is minutes: "walked 20" means 20 minutes.
            guard let minutes = duration(in: words, bareNumberIsHours: false),
                  (1...600).contains(minutes) else { return nil }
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

    // MARK: Words

    private static let waterWords: Set = ["glass", "glasses", "water", "drank", "drink", "drinking"]
    private static let sleepWords: Set = ["slept", "sleep", "sleeping"]
    private static let stepWords: Set = ["step", "steps"]
    private static let walkWords: Set = ["walk", "walks", "walked", "walking"]
    private static let hourWords: Set = ["h", "hr", "hrs", "hour", "hours"]
    private static let minuteWords: Set = ["m", "min", "mins", "minute", "minutes"]
    private static let negations: Set = ["not", "never", "isn't", "don't", "didn't", "dont", "isnt"]
    private static let numberWords = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]

    /// Lower-cased whole words. A number stuck to its unit is split: "7h" → "7", "h";
    /// "7.5hrs" → "7.5", "hrs". Commas inside numbers are removed: "8,000" → "8000".
    static func words(in text: String) -> [String] {
        // The iPhone keyboard types a curly apostrophe ("don’t"); treat it like a straight one.
        let text = text.lowercased().replacingOccurrences(of: "’", with: "'")
        let pieces = text.split { !($0.isLetter || $0.isNumber || $0 == "." || $0 == "," || $0 == "'") }
        var words: [String] = []
        for piece in pieces {
            // Trailing punctuation: "glasses." or "steps,".
            let word = String(piece).trimmingCharacters(in: CharacterSet(charactersIn: ".,'"))
            guard let first = word.first else { continue }

            // Split "7h" into "7" and "h".
            if first.isNumber, let unitStart = word.firstIndex(where: \.isLetter) {
                words.append(String(word[..<unitStart]).replacingOccurrences(of: ",", with: ""))
                words.append(String(word[unitStart...]))
            } else if first.isNumber {
                words.append(word.replacingOccurrences(of: ",", with: ""))
            } else {
                words.append(word)
            }
        }
        return words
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

    /// Adds up every number with the unit after it, in minutes: "1 hour 30 minutes" → 90.
    /// A number with no unit after it counts as hours or minutes, as the caller chooses.
    private static func duration(in words: [String], bareNumberIsHours: Bool) -> Int? {
        var total = 0.0
        var found = false
        for (index, word) in words.enumerated() {
            guard let value = number(word) else { continue }
            let unit = index + 1 < words.count ? words[index + 1] : ""
            if hourWords.contains(unit) {
                total += value * 60
            } else if minuteWords.contains(unit) {
                total += value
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
