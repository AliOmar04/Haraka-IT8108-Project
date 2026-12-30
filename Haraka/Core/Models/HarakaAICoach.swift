import Foundation

// Haraka AI (Feature 2 · Screen 2.1 AI Coach Chat). The offline coach: it reads the member's
// question, works out what it is about and answers with the member's own numbers for today.
// Plain logic with no UI, so it is covered by unit tests (`HarakaAITests`). The on-device
// language model (`HarakaAIService`) uses `summary(of:)` from here as its facts, and falls back
// to `reply(to:context:)` when the model isn't available.

/// What a question to Haraka AI is about.
enum CoachTopic: Equatable, Sendable {
    /// Suicide or self-harm. Like `safety`, never sent to the model.
    case crisis
    /// Pain, injury or feeling faint. Always answered by the offline coach, never the model.
    case safety
    case greeting
    case score
    case move
    case water
    case eat
    case rest
    case mind
    case heat
    /// Anything else: the coach explains what it can help with.
    case help
}

/// Today's data that Haraka AI answers from.
struct CoachContext: Sendable {
    var day: WellnessDay
    var targets: WellnessTargets = .standard
    /// The member's first name, for the greeting.
    var firstName: String?
    var feelsLikeCelsius: Double?
    /// What the member lets Haraka AI use, and how it speaks (Screen 2.3).
    var settings = AISettings()

    var scores: PillarScores { WellnessMath.scores(for: day, targets: targets) }
}

enum HarakaAICoach {
    /// The longest question the chat accepts.
    static let maximumQuestionLength = 500

    // MARK: Topic

    /// Works out what the question is about. Safety comes first, so "my chest hurts when I walk"
    /// is a safety question, not a Move question. Water is checked before Eat, so "drink" isn't
    /// treated as food.
    static func topic(for question: String) -> CoachTopic {
        // The iPhone keyboard types curly apostrophes ("can’t").
        let text = question.lowercased()
            .replacingOccurrences(of: "[\u{2018}\u{2019}\u{02BC}]", with: "'", options: .regularExpression)
        if isCrisis(text) { return .crisis }
        let words = Set(text.split { !$0.isLetter }.map(String.init))

        func has(_ list: [String]) -> Bool {
            list.contains { word in
                word.contains(" ") ? text.contains(word) : words.contains(word)
            }
        }
        func starts(_ prefixes: [String]) -> Bool {
            words.contains { word in prefixes.contains { word.hasPrefix($0) } }
        }

        if has(["chest pain", "chest hurts", "chest is tight", "chest feels tight", "can't breathe",
                "cant breathe", "can not breathe", "cannot breathe", "short of breath",
                "faint", "fainted", "fainting", "dizzy", "dizziness",
                "passed out", "bleeding", "injured", "injury", "pain", "painful", "hurts", "hurt", "hurting",
                "aching", "sprained", "broke my", "palpitations",
                // Arabic: pain, it hurts me (Gulf), my chest, dizziness/dizzy, fainted, bleeding, injury,
                // I can't breathe.
                "ألم", "الم", "يعورني", "تعورني", "يوجعني", "توجعني", "صدري", "دوخة", "دايخ", "دايخة",
                "أغمى", "اغمى", "نزيف", "إصابة", "اصابة", "ما اقدر اتنفس", "ما أقدر أتنفس"]) {
            return .safety
        }
        if has(["water", "drink", "drank", "thirsty", "glasses", "glass"]) || starts(["hydrat"]) {
            return .water
        }
        if has(["hot", "heat", "weather", "summer", "humid", "outside", "outdoors"]) {
            return .heat
        }
        if has(["sleep", "slept", "tired", "rest", "bed", "bedtime", "nap", "insomnia"]) {
            return .rest
        }
        if has(["mood", "stress", "stressed", "anxious", "sad", "mind", "calm", "calmer", "breathe",
                "breathing", "relax", "mindful", "worried"]) || starts(["meditat"]) {
            return .mind
        }
        if has(["eat", "ate", "food", "meal", "meals", "protein", "calorie", "calories", "diet",
                "breakfast", "lunch", "dinner", "snack", "hungry", "iftar", "suhoor"]) {
            return .eat
        }
        if has(["walk", "walked", "steps", "step", "workout", "exercise", "run", "running", "move",
                "active", "train", "training", "gym", "cardio"]) {
            return .move
        }
        if has(["score", "wellness", "progress", "today", "doing", "summary", "overall"]) {
            return .score
        }
        if has(["hi", "hello", "hey", "salam", "marhaba", "morning", "evening"]) {
            return .greeting
        }
        return .help
    }

    /// Words about suicide or self-harm. They are matched as whole words, so "I want to diet" isn't one.
    private static let crisisPatterns = [
        #"\b(kill|killing|harm|harming)\s+myself\b"#,
        #"\b(end|ending)\s+(my\s+(own\s+)?life|it\s+all)\b"#,
        #"\b(take|taking)\s+my\s+own\s+life\b"#,
        #"\b(want|wanna|going|gonna|ready)\s+(to\s+)?die\b(?!\s+down)"#,
        #"\bwish\s+(i\s+was|i\s+were|i\s+wasn't|i\s+weren't)\s+(dead|alive|born)\b"#,
        #"\bbetter\s+off\s+(dead|without\s+me)\b"#,
        #"\b(don't|dont|do\s+not)\s+(want\s+to|wanna)\s+(live|be\s+alive|exist|be\s+here)\s*(anymore|any\s+more|any\s+longer)?\s*($|[.,!?])"#,
        #"\b(no|any)\s+reason\s+to\s+live\b"#,
        // "I don't want to hurt myself at the gym" is a training question.
        #"(?<!n't )(?<!dont )(?<!not )\b(want|wanna|going|gonna|urge)\s+(to\s+)?(hurt|cut)\s+myself\b"#,
        #"\b(hurting|cutting)\s+myself\b(?!\s+(some|a)\b)"#,
        #"\bself[\s-]?harm(ing)?\b"#,
        // "Suicide sprints" are an exercise.
        #"\b(suicide|suicidal)\b(?!\s+(sprint|run|drill))"#,
        // Arabic: suicide, kill myself, hurt myself, end my life, I want to die.
        "انتحر|أنتحر|انتحار|(اقتل|أقتل|اؤذي|أؤذي|اذي|أذي) نفسي|(انهي|أنهي) حياتي",
        "(ابي|أبي|ابغى|أبغى|اريد|أريد|ودي) (أن |ان )?(اموت|أموت)",
    ]

    private static func isCrisis(_ text: String) -> Bool {
        crisisPatterns.contains { text.range(of: $0, options: .regularExpression) != nil }
    }

    // MARK: Reply

    /// The offline coach's answer to a question, using the member's numbers for today.
    static func reply(to question: String, context: CoachContext) -> String {
        let day = context.day
        let targets = context.targets
        let scores = context.scores
        let topic = Self.topic(for: question)

        // Data the member switched off isn't used, not even on the phone.
        if let source = Self.source(for: topic), !context.settings.allows(source) {
            return "You've turned off \(String(localized: source.title).lowercased()) for Haraka AI, "
                + "so I can't use it. You can turn it back on in AI Coach Settings."
        }

        switch topic {
        case .crisis:
            return "I'm really sorry you're feeling this way, and I'm glad you told me. I'm only a wellness coach, "
                + "so please talk to a person now. If you might hurt yourself or you're in danger, call 999 or go to the "
                + "nearest hospital. If you can, tell someone you trust and ask them to stay with you. "
                + "You don't have to go through this alone."

        case .safety:
            return "I'm not a doctor, so please stop the activity and rest. If the pain is strong, "
                + "you feel faint or it's hard to breathe, call 999 or see a doctor straight away."

        case .greeting:
            let name = context.firstName.map { " \($0)" } ?? ""
            let score = sharesWholeScore(context) ? "Your Wellness Score today is \(scores.overall). " : ""
            return "Hi\(name)! I'm Haraka AI. \(score)"
                + "Ask me about your steps, water, meals, sleep or mood."

        case .help:
            return "I can help with your Wellness Score, steps and workouts, water, meals and protein, "
                + "sleep, mood and training in the heat. Try \"How is my score today?\""

        case .score:
            guard sharesWholeScore(context) else {
                return "Your Wellness Score uses your activity, meals, sleep and mood, and some of them are "
                    + "turned off for Haraka AI. You can still see your score on Home."
            }
            let weakest = scores.weakest
            let tip = String(localized: WellnessMath.tip(for: day, targets: targets).message)
            return "Your Wellness Score today is \(scores.overall): Move \(scores.move), Eat \(scores.eat), "
                + "Rest \(scores.rest) and Mind \(scores.mind). "
                + "\(String(localized: weakest.title)) is your lowest pillar. \(tip)"

        case .move:
            let stepsLeft = max(targets.steps - day.steps, 0)
            let minutesLeft = max(targets.activeMinutes - day.activeMinutes, 0)
            var text = "You have \(day.steps.formatted()) of \(targets.steps.formatted()) steps "
                + "and \(day.activeMinutes) of \(targets.activeMinutes) active minutes today. "
            switch (stepsLeft, minutesLeft) {
            case (0, 0):
                text += "You've reached both targets, great work. A few minutes of stretching will help you recover."
            case (0, _):
                text += "Your steps are done. A \(min(minutesLeft, 15))-minute workout would raise your Move score."
            case (_, 0):
                text += "Your workout is done. A \(walkMinutes(forSteps: stepsLeft))-minute walk would cover the "
                    + "\(stepsLeft.formatted()) steps left."
            default:
                text += "A \(walkMinutes(forSteps: stepsLeft))-minute brisk walk covers the "
                    + "\(stepsLeft.formatted()) steps left and counts as active minutes too."
            }
            return text

        case .water:
            let left = max(targets.waterGlasses - day.waterGlasses, 0)
            var text = "You've had \(day.waterGlasses) of \(targets.waterGlasses) glasses of water today. "
            text += left == 0
                ? "That's your target, well done."
                : "Try one glass every hour to drink the \(left) left before evening."
            if isHot(context) {
                text += " It's very hot outside, so drink a little more than usual."
            }
            return text

        case .eat:
            let caloriesLeft = targets.calories - day.caloriesEaten
            let proteinLeft = max(targets.proteinGrams - day.proteinGrams, 0)
            if day.caloriesEaten == 0 {
                return "You haven't logged a meal today. Log your meals with Quick Log so I can track "
                    + "your \(targets.calories.formatted()) calories and \(targets.proteinGrams) g of protein."
            }
            var text = "You've eaten \(day.caloriesEaten.formatted()) of \(targets.calories.formatted()) calories "
                + "and \(day.proteinGrams) of \(targets.proteinGrams) g of protein. "
            if proteinLeft > 0 {
                text += "For the \(proteinLeft) g of protein left, try grilled chicken, eggs, laban or lentils."
            } else if caloriesLeft < 0 {
                text += "You're \((-caloriesLeft).formatted()) calories over, so keep your next meal light."
            } else {
                text += "Your protein is done. Vegetables and fruit are a good choice for the rest of the day."
            }
            return text

        case .rest:
            let slept = hoursAndMinutes(day.sleepMinutes)
            let target = hoursAndMinutes(targets.sleepMinutes)
            if day.sleepMinutes == 0 {
                return "You haven't logged your sleep yet. Tell Quick Log something like \"slept 7 hours\"."
            }
            if day.sleepMinutes >= targets.sleepMinutes {
                return "You slept \(slept) last night, which meets your \(target) target. Keep the same bedtime tonight."
            }
            return "You slept \(slept) last night, short of your \(target) target. Try going to bed "
                + "\(hoursAndMinutes(targets.sleepMinutes - day.sleepMinutes)) earlier and put your phone away 30 minutes before."

        case .mind:
            let minutesLeft = max(targets.mindfulMinutes - day.mindfulMinutes, 0)
            var text: String
            if let mood = day.mood {
                text = "You checked in feeling \(String(localized: mood.title).lowercased()) today. "
            } else {
                text = "You haven't checked in your mood today. "
            }
            text += minutesLeft > 0
                ? "A \(minutesLeft)-minute breathing break, breathing in for 4 seconds and out for 6, can help you feel calmer."
                : "You've done your \(targets.mindfulMinutes) mindful minutes. A short walk or a call with a friend helps too."
            return text

        case .heat:
            guard let feelsLike = context.feelsLikeCelsius else {
                return "I don't have today's weather. In Bahrain's summer, train before 8 am or after sunset "
                    + "and drink water every 15 to 20 minutes."
            }
            let degrees = Int(feelsLike.rounded())
            if isHot(context) {
                return "It feels like \(degrees)°C outside. Train indoors or after sunset today, "
                    + "and drink water every 15 to 20 minutes."
            }
            return "It feels like \(degrees)°C outside, which is fine for training. Take water with you."
        }
    }

    // MARK: Suggestions

    /// Short questions shown as chips above the message bar, starting with the weakest pillar.
    static func suggestions(for context: CoachContext) -> [String] {
        let allowed = Pillar.allCases.filter { context.settings.allows(source(for: $0)) }
        let weakest = allowed.min { context.scores[$0] < context.scores[$1] }
        let first: String = switch weakest {
        case nil: "What can you help me with?"
        case .move: "How can I reach my steps?"
        case .eat: "What should I eat today?"
        case .rest: "How can I sleep better?"
        case .mind: "Help me feel calmer"
        }
        var questions = [first]
        if sharesWholeScore(context) { questions.append("How is my score today?") }
        if context.settings.allows(.meals) { questions.append("How much water is left?") }
        return questions
    }

    // MARK: Model facts

    /// Today's numbers as plain sentences, given to the on-device model so its answer uses the
    /// member's real data instead of made-up numbers.
    static func summary(of context: CoachContext) -> String {
        let day = context.day
        let targets = context.targets
        let scores = context.scores
        let settings = context.settings
        var lines: [String] = []

        if sharesWholeScore(context) {
            lines.append("Wellness Score \(scores.overall) of 100 (Move \(scores.move), Eat \(scores.eat), "
                + "Rest \(scores.rest), Mind \(scores.mind)).")
        }
        if settings.allows(.activity) {
            lines.append("Steps \(progress(day.steps, targets.steps)). "
                + "Active minutes \(progress(day.activeMinutes, targets.activeMinutes)).")
        }
        if settings.allows(.meals) {
            lines.append("Calories eaten \(progress(day.caloriesEaten, targets.calories)). "
                + "Grams of protein \(progress(day.proteinGrams, targets.proteinGrams)).")
            lines.append("Water \(progress(day.waterGlasses, targets.waterGlasses)) (glasses).")
        }
        if settings.allows(.sleepAndMood) {
            lines.append("Sleep \(day.sleepMinutes) of \(targets.sleepMinutes) minutes last night "
                + "(\(hoursAndMinutes(day.sleepMinutes)) of \(hoursAndMinutes(targets.sleepMinutes))).")
            lines.append("Mindful minutes \(progress(day.mindfulMinutes, targets.mindfulMinutes)).")
            lines.append("Mood: \(day.mood.map { String(localized: $0.title) } ?? "not checked in").")
        }
        if settings.allows(.weather), let feelsLike = context.feelsLikeCelsius {
            lines.append("Feels like \(Int(feelsLike.rounded())) °C outside.")
        }

        let blocked = AIDataSource.allCases.filter { !settings.allows($0) }
        if !blocked.isEmpty {
            let names = blocked.map { String(localized: $0.title).lowercased() }.joined(separator: ", ")
            lines.append("Not shared by the member: \(names). If they ask about it, say it is turned off in AI Coach Settings.")
        }
        return lines.joined(separator: "\n")
    }

    /// "3 of 8, 5 left". What is left is written out, because small models mix up what is done and the goal.
    private static func progress(_ done: Int, _ goal: Int) -> String {
        done >= goal ? "\(done) of \(goal), goal reached" : "\(done) of \(goal), \(goal - done) left"
    }

    // MARK: Privacy (Screen 2.3)

    /// The data a topic needs, or nil when it needs none (or handles it itself, like the score).
    static func source(for topic: CoachTopic) -> AIDataSource? {
        switch topic {
        case .move: .activity
        case .water, .eat: .meals
        case .rest, .mind: .sleepAndMood
        case .heat: .weather
        case .crisis, .safety, .greeting, .score, .help: nil
        }
    }

    static func source(for pillar: Pillar) -> AIDataSource {
        switch pillar {
        case .move: .activity
        case .eat: .meals
        case .rest, .mind: .sleepAndMood
        }
    }

    /// The Wellness Score mixes activity, meals, sleep and mood, so it is only used when all of them are allowed.
    static func sharesWholeScore(_ context: CoachContext) -> Bool {
        Pillar.allCases.allSatisfy { context.settings.allows(source(for: $0)) }
    }

    // MARK: Helpers

    /// About 100 steps a minute at a brisk walk, rounded up to 5 minutes.
    static func walkMinutes(forSteps steps: Int) -> Int {
        let minutes = Int((Double(steps) / 100).rounded(.up))
        return max(5, Int((Double(minutes) / 5).rounded(.up)) * 5)
    }

    /// "7 h 30 min", "8 h" or "45 min".
    static func hoursAndMinutes(_ minutes: Int) -> String {
        let hours = minutes / 60
        let rest = minutes % 60
        switch (hours, rest) {
        case (0, _): return "\(rest) min"
        case (_, 0): return "\(hours) h"
        default: return "\(hours) h \(rest) min"
        }
    }

    private static func isHot(_ context: CoachContext) -> Bool {
        context.settings.allows(.weather) && (context.feelsLikeCelsius ?? 0) >= WellnessMath.heatWarningCelsius
    }
}
