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
}
