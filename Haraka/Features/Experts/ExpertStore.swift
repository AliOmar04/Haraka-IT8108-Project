import Foundation
import Observation

/// Why a booking could not be saved.
enum BookingError: Error, Equatable {
    /// The chosen time is in the past, busy for the expert, or already booked.
    case slotUnavailable
    /// The expert doesn't offer that kind of session.
    case modeNotOffered
    /// The member already has the most upcoming sessions allowed at once (`ExpertStore.maxUpcomingBookings`).
    case limitReached
    /// The session has already started, so it can no longer be cancelled.
    case alreadyStarted
}

/// One bookable hour on the Book Session screen.
struct TimeSlot: Identifiable, Hashable {
    var start: Date
    var isAvailable: Bool
    var id: Date { start }
}

/// The member's expert marketplace (Feature 14): verified experts, search and filters, time slots and bookings.
/// Created once in `HarakaApp` and injected with `.environment(_:)`.
@Observable
final class ExpertStore {
    /// Every expert, verified or not. An admin decision (Feature 15) can change who is verified.
    private(set) var allExperts: [Expert] = []
    /// Verified experts only, in sample-data order. These are the experts members can find and book.
    var experts: [Expert] { allExperts.filter(\.isVerified) }
    /// Bookings the member has made this session, earliest first.
    private(set) var bookings: [Booking] = []
    private(set) var hasLoaded = false
    private(set) var didFailToLoad = false

    /// Hours offered for booking each day, e.g. 8 means 08:00.
    static let bookableHours = 8...20
    /// Days shown on the date strip, starting today.
    static let dayCount = 7
    /// The most upcoming sessions a member can hold at once. Enough to plan a busy week with
    /// a coach and an advisor, but it stops one member from blocking many experts' time.
    static let maxUpcomingBookings = 5

    @ObservationIgnored private let service: any ExpertService
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let calendar: Calendar

    /// - Parameters:
    ///   - service: where the experts come from and where bookings are saved.
    ///   - now: the current time, injectable so tests can pin "today" and "past hours".
    ///   - calendar: used to build days and hours; injectable for tests.
    init(service: any ExpertService = MockExpertService(), now: @escaping () -> Date = { .now }, calendar: Calendar = .current) {
        self.service = service
        self.now = now
        self.calendar = calendar
    }

    /// Loads the experts from the service. Safe to call again to retry after a failure.
    func load() async {
        do {
            allExperts = try await service.experts()
            didFailToLoad = false
        } catch {
            didFailToLoad = true
        }
        hasLoaded = true
    }

    /// Shows or hides an expert after an Admin approves or rejects their application (Feature 15).
    func setVerified(_ id: Expert.ID, _ isVerified: Bool) {
        guard let index = allExperts.firstIndex(where: { $0.id == id }) else { return }
        allExperts[index].isVerified = isVerified
    }

    // MARK: Lookups

    func expert(id: Expert.ID) -> Expert? {
        experts.first { $0.id == id }
    }

    /// The expert with this name. Used by links that only know the name (for example an activity's host).
    func expert(named name: String) -> Expert? {
        experts.first { $0.name == name }
    }

    /// Bookings for one expert, earliest first.
    func bookings(for expertID: Expert.ID) -> [Booking] {
        bookings.filter { $0.expertID == expertID }.sorted { $0.start < $1.start }
    }

    /// Sessions that haven't started yet, with every expert, earliest first.
    var upcomingBookings: [Booking] {
        let current = now()
        return bookings.filter { $0.start > current }
    }

    /// Upcoming sessions with one expert, earliest first.
    func upcomingBookings(for expertID: Expert.ID) -> [Booking] {
        upcomingBookings.filter { $0.expertID == expertID }
    }

    /// True when the member can't book another session until one is cancelled or has taken place.
    var hasReachedBookingLimit: Bool {
        upcomingBookings.count >= Self.maxUpcomingBookings
    }

    // MARK: Find an Expert (14.1)

    /// Experts of one kind that match the search text and every selected filter.
    /// The search looks at the name and the specialties, ignoring case and accents.
    func experts(of kind: ExpertKind, matching query: String, filters: Set<ExpertFilter>) -> [Expert] {
        let text = query.trimmingCharacters(in: .whitespaces)
        return experts.filter { expert in
            guard expert.kind == kind else { return false }
            if !text.isEmpty {
                let matchesText = expert.name.localizedStandardContains(text)
                    || expert.specialties.contains { $0.localizedStandardContains(text) }
                guard matchesText else { return false }
            }
            return filters.allSatisfy { $0.matches(expert) }
        }
    }

    // MARK: Book Session (14.3)

    /// The next seven days, starting today, for the date strip.
    func bookableDays() -> [Date] {
        let today = calendar.startOfDay(for: now())
        return (0..<Self.dayCount).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
    }

    /// Every bookable hour on `day` for this expert. A slot is unavailable when it is in the past,
    /// the expert is busy at that hour, or the member already has a session then (with any expert,
    /// because nobody can attend two sessions at once).
    func timeSlots(for expert: Expert, on day: Date) -> [TimeSlot] {
        let dayStart = calendar.startOfDay(for: day)
        let current = now()
        return Self.bookableHours.compactMap { hour -> TimeSlot? in
            guard let start = calendar.date(byAdding: .hour, value: hour, to: dayStart) else { return nil }
            let isBusy = expert.busyHours.contains(hour)
                || bookings.contains { $0.start == start }
            return TimeSlot(start: start, isAvailable: start > current && !isBusy)
        }
    }

    /// Books one session. Throws if the member is at the booking limit, the slot is no longer free,
    /// or the session type isn't offered.
    @discardableResult
    func book(
        _ expert: Expert,
        start: Date,
        mode: CoachSession.Mode,
        note: String
    ) async throws -> Booking {
        guard !hasReachedBookingLimit else { throw BookingError.limitReached }
        guard expert.modes.contains(mode) else { throw BookingError.modeNotOffered }
        let slot = timeSlots(for: expert, on: start).first { $0.start == start }
        guard let slot, slot.isAvailable else { throw BookingError.slotUnavailable }

        let booking = Booking(
            expertID: expert.id,
            start: start,
            minutes: 60,
            mode: mode,
            price: expert.pricePerSession,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        try await service.book(booking)
        bookings.append(booking)
        bookings.sort { $0.start < $1.start }
        return booking
    }

    /// Cancels a session that hasn't started yet. The time slot becomes free again for everyone.
    func cancel(_ booking: Booking) async throws {
        guard bookings.contains(where: { $0.id == booking.id }) else { return }
        guard booking.start > now() else { throw BookingError.alreadyStarted }
        try await service.cancel(booking.id)
        bookings.removeAll { $0.id == booking.id }
    }
}
