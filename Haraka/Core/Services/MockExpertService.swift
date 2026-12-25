import Foundation

/// Sample experts and an in-memory booking service, matching the Feature 14 mockups.
final class MockExpertService: ExpertService {
    private(set) var storedBookings: [Booking] = []
    /// Sample sessions that already happened, so the demo can show "Leave a review" without waiting.
    private let pastSessions: [Booking]

    /// - Parameter includesPastSessions: adds two finished sessions (one with a coach, one with
    ///   an advisor) to what `bookings()` returns. Tests leave it off.
    init(includesPastSessions: Bool = false) {
        guard includesPastSessions else { pastSessions = []; return }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        func yesterday(_ hour: Int, daysAgo: Int) -> Date {
            let day = calendar.date(byAdding: .day, value: -daysAgo, to: today) ?? today
            return calendar.date(byAdding: .hour, value: hour, to: day) ?? day
        }
        pastSessions = [
            Booking(expertID: "expert-jassim", start: yesterday(17, daysAgo: 2), minutes: 60, mode: .online, price: 14, note: "", status: .confirmed),
            Booking(expertID: "expert-yousef", start: yesterday(10, daysAgo: 4), minutes: 60, mode: .online, price: 12, note: "", status: .confirmed),
        ]
    }

    func bookings() async throws -> [Booking] {
        pastSessions + storedBookings
    }

    func experts() async throws -> [Expert] {
        SampleExperts.all
    }

    func book(_ booking: Booking) async throws {
        // The service is the last line of defence: two requests can never hold overlapping time with one expert.
        if storedBookings.contains(where: { $0.expertID == booking.expertID && $0.status != .declined && $0.overlaps(booking) }) {
            throw BookingError.slotUnavailable
        }
        storedBookings.append(booking)
    }

    func cancel(_ id: Booking.ID) async throws {
        storedBookings.removeAll { $0.id == id }
    }

    func respond(to id: Booking.ID, status: BookingStatus) async throws {
        guard let index = storedBookings.firstIndex(where: { $0.id == id }) else { return }
        storedBookings[index].status = status
    }

    func addReview(_ review: ExpertReview, for expertID: Expert.ID, booking bookingID: Booking.ID) async throws {}

    func setBusyHours(_ hours: Set<Int>, for expertID: Expert.ID) async throws {}

    func gyms() async throws -> [Gym] {
        SampleExperts.gyms
    }
}

/// The sample marketplace. Names are fictional; the verified flag stands in for Feature 15.
enum SampleExperts {
    /// The sample gym: open every day, with shorter hours on Friday.
    static let gyms: [Gym] = [
        Gym(
            id: "gym-fitzone",
            name: "FitZone Manama",
            openingHours: {
                var hours = HourRange.everyDay(8, 21)
                hours[6] = HourRange(open: 13, close: 21)
                return hours
            }()
        ),
    ]

    static let all: [Expert] = [
        Expert(
            id: "expert-lina",
            name: "Lina A.",
            kind: .fitnessCoach,
            isVerified: true,
            isFemale: true,
            specialties: ["Strength", "Postnatal fitness", "Mobility"],
            languages: ["Arabic", "English"],
            levels: [.beginner, .intermediate],
            modes: [.online, .inPerson],
            pricePerSession: 12,
            rating: 4.9,
            reviewCount: 86,
            yearsExperience: 7,
            clientCount: 42,
            credentials: ["NASM Certified Personal Trainer", "Postnatal Exercise Specialist"],
            bio: "I help women rebuild strength safely after pregnancy and train busy adults at every level. Sessions are in Arabic or English.",
            reviews: [
                ExpertReview(authorName: "Noora K.", rating: 5, text: "Patient, clear and motivating. My back pain eased within weeks.", date: .distantPast),
                ExpertReview(authorName: "Fatima K.", rating: 5, text: "Every session has a plan. I always know why I am doing an exercise.", date: .distantPast),
            ],
            busyHours: [12, 13, 18],
            gymID: "gym-fitzone"
        ),
        Expert(
            id: "expert-jassim",
            name: "Jassim H.",
            kind: .fitnessCoach,
            isVerified: true,
            isFemale: false,
            specialties: ["Strength", "Endurance", "Running"],
            languages: ["Arabic", "English"],
            levels: [.intermediate, .advanced],
            modes: [.online],
            pricePerSession: 15,
            rating: 4.8,
            reviewCount: 120,
            yearsExperience: 10,
            clientCount: 65,
            credentials: ["ACSM Certified Personal Trainer", "Certified Running Coach"],
            bio: "Strength and endurance coaching for runners and lifters. Online sessions with video form checks.",
            reviews: [
                ExpertReview(authorName: "Omar B.", rating: 5, text: "Smart programming. I finally got my 10K time down.", date: .distantPast),
            ],
            busyHours: [9, 10, 17, 18, 19]
        ),
        Expert(
            id: "expert-reem",
            name: "Reem K.",
            kind: .fitnessCoach,
            isVerified: true,
            isFemale: true,
            specialties: ["Yoga", "Mobility", "Senior fitness"],
            languages: ["Arabic"],
            levels: [.beginner],
            modes: [.inPerson],
            pricePerSession: 8,
            rating: 4.7,
            reviewCount: 39,
            yearsExperience: 5,
            clientCount: 28,
            credentials: ["200-hour Yoga Teacher Training", "Senior Fitness Instructor"],
            bio: "Gentle, adaptive sessions for beginners and older adults, in person in Manama.",
            reviews: [
                ExpertReview(authorName: "Layla M.", rating: 5, text: "Calm and very careful with my knees. I look forward to every class.", date: .distantPast),
            ],
            busyHours: [8, 9, 15]
        ),
        Expert(
            id: "expert-hassan",
            name: "Hassan A.",
            kind: .fitnessCoach,
            isVerified: true,
            isFemale: false,
            specialties: ["Adaptive training", "Rehab-friendly strength"],
            languages: ["Arabic", "English"],
            levels: [.beginner, .intermediate, .advanced],
            modes: [.online, .inPerson],
            pricePerSession: 20,
            rating: 4.6,
            reviewCount: 22,
            yearsExperience: 6,
            clientCount: 19,
            credentials: ["Adaptive Fitness Specialist"],
            bio: "Training plans adapted for people with mobility limitations, online or in person.",
            reviews: [],
            busyHours: [10, 11, 16],
            gymID: "gym-fitzone"
        ),
        Expert(
            id: "expert-yousef",
            name: "Dr. Yousef N.",
            kind: .nutritionAdvisor,
            isVerified: true,
            isFemale: false,
            specialties: ["Weight management", "Sports nutrition"],
            languages: ["Arabic", "English"],
            levels: [.beginner, .intermediate],
            modes: [.online],
            pricePerSession: 10,
            rating: 4.8,
            reviewCount: 64,
            yearsExperience: 9,
            clientCount: 51,
            credentials: ["PhD in Nutrition Science", "Registered Dietitian"],
            bio: "Evidence-based meal plans for weight management and sports performance.",
            reviews: [
                ExpertReview(authorName: "Ahmed S.", rating: 4, text: "Practical advice that fits my work schedule.", date: .distantPast),
            ],
            busyHours: [13, 14]
        ),
        Expert(
            id: "expert-dana",
            name: "Dana R.",
            kind: .nutritionAdvisor,
            isVerified: false,
            isFemale: true,
            specialties: ["Diabetes-friendly eating"],
            languages: ["English"],
            levels: [.beginner],
            modes: [.online],
            pricePerSession: 14,
            rating: 4.5,
            reviewCount: 9,
            yearsExperience: 3,
            clientCount: 11,
            credentials: ["Bachelor of Nutrition"],
            bio: "Simple eating plans for people managing blood sugar.",
            reviews: [],
            busyHours: []
        ),
        // Applicants waiting in Feature 15. Their profiles exist but stay hidden until an Admin approves them.
        Expert(
            id: "expert-reem-a",
            name: "Reem A.",
            kind: .fitnessCoach,
            isVerified: false,
            isFemale: true,
            specialties: ["Yoga", "Mobility"],
            languages: ["Arabic", "English"],
            levels: [.beginner, .intermediate],
            modes: [.online, .inPerson],
            pricePerSession: 11,
            rating: 0,
            reviewCount: 0,
            yearsExperience: 4,
            clientCount: 0,
            credentials: ["Yoga Alliance RYT-200"],
            bio: "Gentle yoga and mobility sessions for every level.",
            reviews: [],
            busyHours: []
        ),
        Expert(
            id: "expert-omar",
            name: "Omar T.",
            kind: .fitnessCoach,
            isVerified: false,
            isFemale: false,
            specialties: ["Strength", "Weight loss"],
            languages: ["Arabic", "English"],
            levels: [.beginner, .intermediate, .advanced],
            modes: [.online, .inPerson],
            pricePerSession: 13,
            rating: 0,
            reviewCount: 0,
            yearsExperience: 6,
            clientCount: 0,
            credentials: ["NASM Certified Personal Trainer"],
            bio: "Strength training plans built around your week.",
            reviews: [],
            busyHours: []
        ),
        Expert(
            id: "expert-salma",
            name: "Salma N.",
            kind: .nutritionAdvisor,
            isVerified: false,
            isFemale: true,
            specialties: ["Weight management", "Family meals"],
            languages: ["Arabic", "English"],
            levels: [.beginner, .intermediate],
            modes: [.online],
            pricePerSession: 15,
            rating: 0,
            reviewCount: 0,
            yearsExperience: 5,
            clientCount: 0,
            credentials: ["Registered Dietitian"],
            bio: "Practical meal plans that fit family life.",
            reviews: [],
            busyHours: []
        ),
        Expert(
            id: "expert-yaser",
            name: "Yaser H.",
            kind: .fitnessCoach,
            isVerified: false,
            isFemale: false,
            specialties: ["Group fitness", "Cardio"],
            languages: ["Arabic"],
            levels: [.beginner, .intermediate],
            modes: [.inPerson],
            pricePerSession: 9,
            rating: 0,
            reviewCount: 0,
            yearsExperience: 3,
            clientCount: 0,
            credentials: ["ACE Group Fitness Instructor"],
            bio: "Energetic cardio and group training sessions.",
            reviews: [],
            busyHours: []
        ),
        Expert(
            id: "expert-mona",
            name: "Mona F.",
            kind: .fitnessCoach,
            isVerified: false,
            isFemale: true,
            specialties: ["Pilates", "Posture"],
            languages: ["Arabic", "English"],
            levels: [.beginner, .intermediate],
            modes: [.online, .inPerson],
            pricePerSession: 12,
            rating: 0,
            reviewCount: 0,
            yearsExperience: 5,
            clientCount: 0,
            credentials: ["Certified Pilates Instructor"],
            bio: "Pilates for posture, core strength and back care.",
            reviews: [],
            busyHours: []
        ),
    ]
}
