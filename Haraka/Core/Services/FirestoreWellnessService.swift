@preconcurrency import FirebaseFirestore
import Foundation

/// The member's daily wellness data in Firestore (Feature 3), so Quick Log entries and the Wellness
/// Score are still there after the app is closed, and on the member's other phone.
///
/// Layout in the database: `members/{memberID}/wellnessDays/{yyyy-MM-dd}`, one document per day.
/// The day's name comes from the document id, not from a time, so a day logged in Bahrain is still
/// the same day when the phone is in another time zone.
final class FirestoreWellnessService: WellnessService {

    private let database: Firestore
    private let memberID: () -> String
    private let calendar: Calendar
    private let timeout: Duration
    private let weather: any WeatherService

    /// - Parameters:
    ///   - memberID: the member's id, read each time it is needed (it changes on sign-in).
    ///   - timeout: how long to wait for the database before giving up (e.g. no internet).
    ///   - weather: where the "feels like" temperature comes from.
    init(
        database: Firestore = .firestore(), memberID: @escaping () -> String,
        calendar: Calendar = .current, timeout: Duration = .seconds(10),
        weather: any WeatherService = OpenMeteoWeatherService()
    ) {
        self.database = database
        self.memberID = memberID
        self.calendar = calendar
        self.timeout = timeout
        self.weather = weather
    }

    private var wellnessDays: CollectionReference {
        database.collection("members").document(memberID()).collection("wellnessDays")
    }

    func days(endingAt date: Date, count: Int) async throws -> [WellnessDay] {
        let dates = WellnessDayKey.dates(endingAt: date, count: count, calendar: calendar)
        guard let first = dates.first, let last = dates.last else { return [] }
        let query = wellnessDays
            .whereField(FieldPath.documentID(), isGreaterThanOrEqualTo: WellnessDayKey.key(for: first, calendar: calendar))
            .whereField(FieldPath.documentID(), isLessThanOrEqualTo: WellnessDayKey.key(for: last, calendar: calendar))
        let saved = try await withDeadline(timeout) {
            // A document that doesn't match the model (e.g. edited by hand) is skipped, not fatal.
            try await query.getDocuments().documents.reduce(into: [String: WellnessDay]()) { result, document in
                result[document.documentID] = try? document.data(as: WellnessDay.self)
            }
        }
        return WellnessDayKey.fill(dates, with: saved, calendar: calendar)
    }

    /// The live weather in Bahrain. Without it (e.g. no internet) Home shows no heat banner. Real accounts
    /// have no sample habits: Home hides that card until there is real data.
    func context(at date: Date) async throws -> WellnessContext {
        WellnessContext(feelsLikeCelsius: await weather.feelsLikeCelsius(at: date), habits: nil, logAgain: [])
    }

    /// The date names the document, so saving a day again (another entry, or Undo) replaces it.
    func save(_ day: WellnessDay) async throws {
        let document = wellnessDays.document(WellnessDayKey.key(for: day.date, calendar: calendar))
        let data = try Firestore.Encoder().encode(day)
        try await withDeadline(timeout) { [data] in try await document.setData(data) }
    }
}
