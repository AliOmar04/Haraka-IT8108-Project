import Foundation

/// Sample experts and an in-memory booking service, matching the Feature 14 mockups.
final class MockExpertService: ExpertService {
    private(set) var bookings: [Booking] = []

    func experts() async throws -> [Expert] {
        SampleExperts.all
    }

    func book(_ booking: Booking) async throws {
        bookings.append(booking)
    }
}

/// The sample marketplace. Names are fictional; the verified flag stands in for Feature 15.
enum SampleExperts {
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
            busyHours: [12, 13, 18]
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
            busyHours: [10, 11, 16]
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
    ]
}
