import Foundation

/// Data for the member's expert marketplace (Feature 14). `ExpertStore` depends on this protocol, so the
/// sample-data mock can later be replaced by Firebase without changing the screens.
protocol ExpertService {
    /// Verified and unverified experts. The store only shows verified ones.
    func experts() async throws -> [Expert]

    /// Saves a booking for the member.
    func book(_ booking: Booking) async throws

    /// Cancels one of the member's bookings, which frees the expert's time slot again.
    func cancel(_ id: Booking.ID) async throws

    /// Stores the expert's answer to a booking request.
    func respond(to id: Booking.ID, status: BookingStatus) async throws

    /// Stores the hours an expert is busy, set from the expert's availability screen.
    func setBusyHours(_ hours: Set<Int>, for expertID: Expert.ID) async throws
}

extension ExpertService {
    func respond(to id: Booking.ID, status: BookingStatus) async throws {}
    func setBusyHours(_ hours: Set<Int>, for expertID: Expert.ID) async throws {}
}
