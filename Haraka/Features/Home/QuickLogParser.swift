import Foundation

/// Understands short typed or dictated Quick Log sentences, such as "I drank 2 glasses",
/// "slept 7.5 hours", "walked 20 minutes", "8,000 steps" or "feeling great".
///
/// It is a simple keyword reader that works offline. Haraka AI (Feature 2) can later replace it
/// to understand free-form sentences; Quick Log only depends on `parse(_:)`.
enum QuickLogParser {

    static func parse(_ text: String) -> QuickLogEntry.Kind? {
        let text = text.lowercased()
        let number = firstNumber(in: text)

        if has(text, "glass", "water", "drank", "drink") {
            let glasses = Int((number ?? 1).rounded())
            return (1...20).contains(glasses) ? .water(glasses: glasses) : nil
        }
        if has(text, "slept", "sleep") {
            guard let number else { return nil }
            // "slept 45 minutes" is in minutes; anything else ("7 hours", "7.5h", "slept 7") in hours.
            let minutes = has(text, "min") ? Int(number.rounded()) : Int((number * 60).rounded())
            return (1...(24 * 60)).contains(minutes) ? .sleep(minutes: minutes) : nil
        }
        if has(text, "step") {
            guard let number, number >= 1, number <= 100_000 else { return nil }
            return .steps(Int(number.rounded()))
        }
        if has(text, "walk") {
            guard let number else { return nil }
            let minutes = has(text, "hour") ? Int((number * 60).rounded()) : Int(number.rounded())
            guard (1...600).contains(minutes) else { return nil }
            return .walk(
                name: String(localized: "Walk · \(minutes) min"),
                minutes: minutes,
                steps: minutes * stepsPerWalkingMinute
            )
        }
        return mood(in: text).map { QuickLogEntry.Kind.mood($0) }
    }

    /// An average walking pace, used to estimate steps for a logged walk.
    static let stepsPerWalkingMinute = 95

    private static func has(_ text: String, _ words: String...) -> Bool {
        words.contains { text.contains($0) }
    }

    /// The first number in the text, e.g. 8000 in "8,000 steps" or 7.5 in "slept 7.5h".
    /// Also reads the words one to ten.
    static func firstNumber(in text: String) -> Double? {
        let tokens = text.split { !($0.isNumber || $0 == "." || $0 == ",") }
        for token in tokens {
            let digits = token.replacingOccurrences(of: ",", with: "")
            if let value = Double(digits) { return value }
        }
        let words = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]
        let spoken = text.split { !$0.isLetter }.map(String.init)
        for word in spoken {
            if let index = words.firstIndex(of: word) { return Double(index + 1) }
        }
        return nil
    }

    private static func mood(in text: String) -> Mood? {
        if has(text, "awful", "terrible", "horrible") { return .awful }
        if has(text, "great", "amazing", "excellent") { return .great }
        if has(text, "good", "happy") { return .good }
        if has(text, "okay", "fine", "ok") { return .okay }
        if has(text, "low", "tired", "sad", "bad") { return .low }
        return nil
    }
}
