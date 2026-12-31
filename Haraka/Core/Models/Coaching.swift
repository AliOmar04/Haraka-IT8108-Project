import Foundation

// Models for Feature 13, Coach Programs & Client Feedback (Screens 13.1–13.3).
// A coach builds multi-week programs, assigns them to clients and reviews the workouts their
// clients complete. Exercises come from Feature 4's library (`Exercise`), and a reviewed workout
// wraps Feature 4's `CompletedWorkout`, so both features describe training the same way.

/// Target difficulty of a program (Screen 13.2's level control).
enum ProgramLevel: String, CaseIterable, Identifiable, Hashable, Sendable, Codable {
    case beginner
    case intermediate
    case advanced

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .beginner: "Beginner"
        case .intermediate: "Intermediate"
        case .advanced: "Advanced"
        }
    }
}

/// One exercise in a program day, e.g. "Goblet Squat 3 × 10 · rest 60 s" or "Plank 3 × 30 s".
struct ProgramExercise: Identifiable, Hashable, Sendable, Codable {
    var id = UUID()
    var exercise: Exercise
    var sets: Int
    /// Reps per set, or seconds per set when `isTimed` is true.
    var target: Int
    /// The exercise is held for time (e.g. a plank) rather than counted in reps.
    var isTimed = false
    /// Rest between sets in seconds. 0 means no rest is shown.
    var restSeconds = 60
    /// Short extra instruction, e.g. "each side".
    var note = ""

    /// Default prescription when a coach adds an exercise from the library.
    static func standard(_ exercise: Exercise) -> ProgramExercise {
        ProgramExercise(exercise: exercise, sets: 3, target: 10)
    }
}

/// One training day of a program week, e.g. "Day 1 · Full Body A".
struct ProgramDay: Identifiable, Hashable, Sendable, Codable {
    var id = UUID()
    /// Optional focus shown after "Day N", e.g. "Full Body A".
    var name = ""
    var exercises: [ProgramExercise] = []
}

/// One week of a program.
struct ProgramWeek: Identifiable, Hashable, Sendable, Codable {
    var id = UUID()
    var days: [ProgramDay] = [ProgramDay()]

    /// A copy with new identities, so it can be edited without changing the original week.
    func duplicated() -> ProgramWeek {
        ProgramWeek(days: days.map { day in
            ProgramDay(name: day.name, exercises: day.exercises.map { exercise in
                var copy = exercise
                copy.id = UUID()
                return copy
            })
        })
    }
}

/// A coach's multi-week program (Screen 13.2), assigned to one or more clients.
struct CoachProgram: Identifiable, Hashable, Sendable, Codable {
    var id = UUID()
    var name = ""
    var level: ProgramLevel = .beginner
    var weeks: [ProgramWeek] = [ProgramWeek()]
    var assignedClientIDs: [Client.ID] = []
    /// Saved but not yet assigned to anyone.
    var isDraft: Bool { assignedClientIDs.isEmpty }

    var daysPerWeek: Int { weeks.map(\.days.count).max() ?? 0 }
    var exerciseCount: Int { weeks.reduce(0) { $0 + $1.days.reduce(0) { $0 + $1.exercises.count } } }

    /// A program can be saved once it has a name and at least one exercise.
    var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && exerciseCount > 0
    }

    // MARK: Editing (used by the Program Builder)

    /// Adds a week after the last one. It starts as a copy of the last week, so the coach only
    /// changes what progresses (weights, reps) instead of rebuilding every day.
    mutating func addWeek() {
        weeks.append(weeks.last?.duplicated() ?? ProgramWeek())
    }

    /// Removes a week, but never the last remaining one.
    mutating func removeWeek(at index: Int) {
        guard weeks.count > 1, weeks.indices.contains(index) else { return }
        weeks.remove(at: index)
    }

    /// Adds an empty day to a week.
    mutating func addDay(toWeek week: Int) {
        guard weeks.indices.contains(week) else { return }
        weeks[week].days.append(ProgramDay())
    }

    /// Adds an exercise at the end of a day.
    mutating func add(_ exercise: ProgramExercise, week: Int, day: Int) {
        guard weeks.indices.contains(week), weeks[week].days.indices.contains(day) else { return }
        weeks[week].days[day].exercises.append(exercise)
    }

    /// Replaces an exercise (edit or swap), keeping its place in the day.
    mutating func update(_ exercise: ProgramExercise, week: Int, day: Int) {
        guard let index = index(of: exercise.id, week: week, day: day) else { return }
        weeks[week].days[day].exercises[index] = exercise
    }

    /// Moves an exercise one place up (`offset` -1) or down (`offset` 1) within its day.
    mutating func move(_ exerciseID: ProgramExercise.ID, by offset: Int, week: Int, day: Int) {
        guard let index = index(of: exerciseID, week: week, day: day) else { return }
        let target = index + offset
        guard weeks[week].days[day].exercises.indices.contains(target) else { return }
        weeks[week].days[day].exercises.swapAt(index, target)
    }

    /// Removes an exercise from a day.
    mutating func remove(_ exerciseID: ProgramExercise.ID, week: Int, day: Int) {
        guard let index = index(of: exerciseID, week: week, day: day) else { return }
        weeks[week].days[day].exercises.remove(at: index)
    }

    private func index(of exerciseID: ProgramExercise.ID, week: Int, day: Int) -> Int? {
        guard weeks.indices.contains(week), weeks[week].days.indices.contains(day) else { return nil }
        return weeks[week].days[day].exercises.firstIndex { $0.id == exerciseID }
    }
}

/// A client the coach trains.
struct Client: Identifiable, Hashable, Sendable, Codable {
    let id: String
    var name: String
    var goal: String
    /// Planned workouts the client skipped this week.
    var missedWorkoutsThisWeek = 0
    /// Haraka AI (Feature 2) drafted a plan for this client that waits for the coach's approval.
    var hasAIPlanToReview = false
}

/// One heart-rate reading during a workout.
struct HeartRateSample: Hashable, Sendable, Codable {
    /// Minutes since the workout started.
    var minute: Double
    var bpm: Int
}

/// One-tap coaching cues on Screen 13.3.
enum FeedbackCue: String, CaseIterable, Identifiable, Hashable, Sendable, Codable {
    case greatDepth
    case kneesOut
    case slowDown
    case increaseWeight
    case keepBackFlat

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .greatDepth: "Great depth"
        case .kneesOut: "Knees out"
        case .slowDown: "Slow down"
        case .increaseWeight: "Increase weight"
        case .keepBackFlat: "Keep back flat"
        }
    }
}

/// Feedback a coach sent on a reviewed workout.
struct CoachFeedback: Hashable, Sendable, Codable {
    var cues: [FeedbackCue]
    var message: String
    var sentAt: Date

    /// There must be at least one cue or some written text to send.
    static func canSend(cues: Set<FeedbackCue>, message: String) -> Bool {
        !cues.isEmpty || !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// A client's completed workout waiting for (or given) the coach's review (Screen 13.3).
struct ClientWorkout: Identifiable, Hashable, Sendable, Codable {
    var id = UUID()
    var clientID: Client.ID
    var workout: CompletedWorkout
    /// Sets the program planned for this workout, to show completion such as "9/9 sets".
    var plannedSets: Int
    /// Heart rate across the session (from Apple Watch in the full app).
    var heartRate: [HeartRateSample]
    /// The exercise the client filmed for a form check, if they sent a video.
    var formVideoExercise: String?
    /// Where that video is stored online (Cloudinary).
    var formVideoURL: URL?
    var formVideoSentAt: Date?
    var feedback: CoachFeedback?

    /// The coach replied. A video sent after the reply needs a new one.
    var isReviewed: Bool {
        guard let feedback else { return false }
        return (formVideoSentAt ?? .distantPast) <= feedback.sentAt
    }

    mutating func attach(_ video: FormVideo) {
        formVideoExercise = video.exercise
        formVideoURL = video.url
        formVideoSentAt = video.sentAt
    }

    /// Average of the heart-rate readings, or nil when there are none.
    var averageHeartRate: Int? {
        guard !heartRate.isEmpty else { return nil }
        return heartRate.map(\.bpm).reduce(0, +) / heartRate.count
    }
}

/// A form-check video that is already uploaded, with the exercise it shows.
struct FormVideo: Hashable, Sendable {
    var url: URL
    var exercise: String
    var sentAt: Date
}

/// How far a client has got in their program (Screen 13.5).
struct ClientProgress: Hashable, Sendable {
    var workouts: Int
    var reviewed: Int
    var completedSets: Int
    var plannedSets: Int

    /// Sets done as a share of the planned sets, 0...1. Nothing planned counts as 0.
    var fraction: Double {
        guard plannedSets > 0 else { return 0 }
        return min(1, Double(completedSets) / Double(plannedSets))
    }
}

/// A coaching session on the coach's schedule.
struct CoachSession: Identifiable, Hashable, Sendable, Codable {
    enum Mode: String, Hashable, Sendable, Codable {
        case online
        case inPerson
    }

    var id = UUID()
    var clientID: Client.ID
    var start: Date
    var minutes: Int
    var mode: Mode
}

/// One row of the "Needs attention" list on Screen 13.1: a client situation turned into a task.
struct AttentionItem: Identifiable, Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        /// A completed workout to review (Screen 13.3).
        case reviewWorkout(ClientWorkout.ID)
        /// The client missed workouts and can be nudged.
        case missedWorkouts(Int)
        /// An AI plan (Feature 2) to approve.
        case aiPlan
    }

    var client: Client
    var kind: Kind
    /// For reviews: the workout name, or the filmed exercise when there is a form video.
    var detail: String
    var hasFormVideo = false

    var id: String {
        switch kind {
        case .reviewWorkout(let workoutID): "review-\(workoutID)"
        case .missedWorkouts: "missed-\(client.id)"
        case .aiPlan: "ai-\(client.id)"
        }
    }
}
