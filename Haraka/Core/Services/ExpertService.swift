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

    /// Stores a gym's new opening hours.
    func saveGym(_ gym: Gym) async throws

    /// The member's sessions that were saved earlier, past ones included.
    func bookings() async throws -> [Booking]

    /// Saves the member's review of an expert and marks the booking as reviewed.
    func addReview(_ review: ExpertReview, for expertID: Expert.ID, booking bookingID: Booking.ID) async throws
}

extension ExpertService {
    func bookings() async throws -> [Booking] { [] }
    func addReview(_ review: ExpertReview, for expertID: Expert.ID, booking bookingID: Booking.ID) async throws {}
    func respond(to id: Booking.ID, status: BookingStatus) async throws {}
    func setBusyHours(_ hours: Set<Int>, for expertID: Expert.ID) async throws {}
    /// Services that don't store gyms use the sample gym, the one the sample experts work from.
    func gyms() async throws -> [Gym] { SampleExperts.gyms }
    func saveAvailability(of expert: Expert) async throws {}
    func saveGym(_ gym: Gym) async throws {}
}
