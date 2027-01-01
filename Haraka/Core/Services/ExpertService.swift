import Foundation

/// Data for the member's expert marketplace (Feature 14). `ExpertStore` depends on this protocol, so the
/// sample-data mock can later be replaced by Firebase without changing the screens.
///
/// Production note: the rules in `ExpertStore` run on one phone and only see that phone's data. A real
/// service must enforce booking conflicts on the server with an atomic transaction (or equivalent):
/// the expert's free time, the member's limit of 2 upcoming and 1 per day per expert, and the
/// member's no-overlap rule, so that two app instances booking at once cannot both succeed.
protocol ExpertService {
    /// Verified and unverified experts. The store only shows verified ones.
    func experts() async throws -> [Expert]

    /// Saves a booking for the member. Throws `BookingError.slotUnavailable` when the expert already
    /// has a session that overlaps it, so two members can never hold the same time.
    func book(_ booking: Booking) async throws

    /// Cancels one of the member's bookings, which frees the expert's time slot again.
    func cancel(_ id: Booking.ID) async throws

    /// Stores the expert's answer to a booking request.
    func respond(to id: Booking.ID, status: BookingStatus) async throws

    /// Stores the hours an expert is busy, set from the expert's availability screen.
    func setBusyHours(_ hours: Set<Int>, for expertID: Expert.ID) async throws

    /// Gyms that coaches work from, with their opening hours.
    func gyms() async throws -> [Gym]

    /// Stores an expert's availability: working hours per weekday, switched-off hours and single
    /// unavailable slots.
    func saveAvailability(of expert: Expert) async throws

    /// Stores what the expert wrote about themselves: specialties, languages, price and so on.
    func saveDetails(of expert: Expert) async throws

    /// Stores a gym's new opening hours.
    func saveGym(_ gym: Gym) async throws

    /// The member's sessions that were saved earlier, past ones included.
    func bookings() async throws -> [Booking]

    /// Saves the member's review of an expert and marks the booking as reviewed.
    func addReview(_ review: ExpertReview, for expertID: Expert.ID, booking bookingID: Booking.ID) async throws

    /// Bookings as they change in the database, so a request reaches the expert's phone and the answer
    /// reaches the member's while the app is open. Nil when there is nothing live to follow (sample data
    /// on one phone, or nobody signed in with Firebase).
    func liveBookings() -> AsyncStream<BookingFeed>?

    /// The member has read that a request was declined (or a session cancelled by the expert).
    func dismiss(_ id: Booking.ID) async throws

    /// The gender each of these accounts saved on their profile, so an expert sees who booked.
    /// Accounts without one are left out.
    func genders(of accountIDs: Set<String>) async throws -> [String: Gender]
}

/// What `ExpertService.liveBookings()` sends each time something changes.
struct BookingFeed: Sendable {
    /// The signed-in member's waiting and confirmed sessions, or, for an expert, the sessions booked with them.
    var bookings: [Booking]
    /// The member's sessions the expert declined or cancelled, until the member dismisses them.
    var declined: [Booking]
    /// Hours held by anyone's booking, so a time another member took is not offered again.
    var heldSlots: [SlotHold]
    /// The signed-in account, so the store can tell a member's own sessions apart.
    var accountID: String
}

/// One expert hour held by a booking. It carries no personal details, so every member can read it.
struct SlotHold: Hashable, Sendable {
    var expertID: Expert.ID
    var start: Date
    var minutes: Int
    var bookingID: Booking.ID

    var end: Date { start.addingTimeInterval(TimeInterval(minutes * 60)) }
}

extension ExpertService {
    func liveBookings() -> AsyncStream<BookingFeed>? { nil }
    func dismiss(_ id: Booking.ID) async throws {}
    func genders(of accountIDs: Set<String>) async throws -> [String: Gender] { [:] }
    func bookings() async throws -> [Booking] { [] }
    func addReview(_ review: ExpertReview, for expertID: Expert.ID, booking bookingID: Booking.ID) async throws {}
    func respond(to id: Booking.ID, status: BookingStatus) async throws {}
    func setBusyHours(_ hours: Set<Int>, for expertID: Expert.ID) async throws {}
    /// Services that don't store gyms use the sample gym, the one the sample experts work from.
    func gyms() async throws -> [Gym] { SampleExperts.gyms }
    func saveAvailability(of expert: Expert) async throws {}
    func saveDetails(of expert: Expert) async throws {}
    func saveGym(_ gym: Gym) async throws {}
}
