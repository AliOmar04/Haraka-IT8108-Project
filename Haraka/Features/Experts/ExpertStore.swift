import Foundation
import Observation

/// Why a booking could not be saved.
enum BookingError: Error, Equatable {
    /// The chosen time is in the past, busy for the expert, or already booked.
    case slotUnavailable
    /// The expert doesn't offer that kind of session.
    case modeNotOffered
    /// The member already has two upcoming sessions with this expert (`ExpertStore.maxSessionsPerExpert`).
    case expertLimitReached
    /// The member already has upcoming sessions with two other experts (`ExpertStore.maxExperts`).
    case tooManyExperts
    /// A second session with the same expert must be the hour right before or right after the first.
    case notBackToBack
    /// The session has already started, so it can no longer be cancelled.
    case alreadyStarted
}

/// Why a review could not be saved.
enum ReviewError: Error, Equatable {
    /// The rating must be 1 to 5 stars.
    case invalidRating
    /// The session has not finished yet, or it was never confirmed.
    case notFinished
    /// The member already reviewed this session.
    case alreadyReviewed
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
    /// Requests an expert declined, kept so the member is told. `dismissDeclined(_:)` clears one.
    private(set) var declinedBookings: [Booking] = []
    private(set) var hasLoaded = false
    private(set) var didFailToLoad = false

    /// The expert the signed-in demo coach is, and the one the demo advisor is. Until real accounts
    /// are linked to experts (Firebase), the Coach and Advisor roles stand in for these two.
    static let demoCoachID = "expert-lina"
    static let demoAdvisorID = "expert-yousef"

    /// Hours offered for booking each day, e.g. 8 means 08:00.
    static let bookableHours = 8...20
    /// Days shown on the date strip, starting today.
    static let dayCount = 7
    /// Upcoming sessions with one expert: two, and they must be back to back (for example 4 PM and 5 PM).
    static let maxSessionsPerExpert = 2
    /// Different experts a member can have upcoming sessions with at the same time.
    static let maxExperts = 2
    /// The most upcoming sessions a member can hold at once (two experts, two hours each). It stops
    /// one member from blocking many experts' time.
    static let maxUpcomingBookings = maxSessionsPerExpert * maxExperts

    @ObservationIgnored private let service: any ExpertService
    @ObservationIgnored private let reminders: any SessionReminderScheduling
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let calendar: Calendar

    /// - Parameters:
    ///   - service: where the experts come from and where bookings are saved.
    ///   - now: the current time, injectable so tests can pin "today" and "past hours".
    ///   - calendar: used to build days and hours; injectable for tests.
    ///   - reminders: sends the reminder before an accepted session. Does nothing by default.
    init(
        service: any ExpertService = MockExpertService(),
        reminders: any SessionReminderScheduling = NoSessionReminders(),
        now: @escaping () -> Date = { .now },
        calendar: Calendar = .current
    ) {
        self.service = service
        self.reminders = reminders
        self.now = now
        self.calendar = calendar
    }

    /// Loads the experts from the service. Safe to call again to retry after a failure.
    func load() async {
        do {
            allExperts = try await service.experts()
            bookings = try await service.bookings().sorted { $0.start < $1.start }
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

    /// Upcoming sessions with one expert, earliest first. `excluding` leaves one out, so a session
    /// that is being rescheduled does not count against its own new time.
    func upcomingBookings(for expertID: Expert.ID, excluding excludedID: Booking.ID? = nil) -> [Booking] {
        upcomingBookings.filter { $0.expertID == expertID && $0.id != excludedID }
    }

    /// Why the member can't book `expert` at all right now, or nil when they can. This does not look at
    /// a particular hour: see `restriction(for:at:)` for the back-to-back rule.
    func blockingReason(for expert: Expert, excluding excludedID: Booking.ID? = nil) -> BookingError? {
        let mine = upcomingBookings(for: expert.id, excluding: excludedID)
        if mine.count >= Self.maxSessionsPerExpert { return .expertLimitReached }
        let otherExperts = Set(upcomingBookings.filter { $0.id != excludedID }.map(\.expertID)).subtracting([expert.id])
        if mine.isEmpty && otherExperts.count >= Self.maxExperts { return .tooManyExperts }
        return nil
    }

    /// Why the member can't book `expert` at `start`, or nil when the booking rules allow it.
    /// A second hour with the same expert has to be right before or right after the first one.
    func restriction(for expert: Expert, at start: Date, excluding excludedID: Booking.ID? = nil) -> BookingError? {
        if let reason = blockingReason(for: expert, excluding: excludedID) { return reason }
        guard let first = upcomingBookings(for: expert.id, excluding: excludedID).first else { return nil }
        // An hour that is already booked is reported as unavailable, not as "not back to back".
        guard first.start != start else { return nil }
        let gap = abs(start.timeIntervalSince(first.start))
        return gap == TimeInterval(first.minutes * 60) ? nil : .notBackToBack
    }

    // MARK: Expert side (14.4): booking requests and availability

    /// Requests this expert has not answered yet, earliest first. Past requests are dropped.
    func requests(for expertID: Expert.ID) -> [Booking] {
        upcomingBookings(for: expertID).filter { $0.status == .requested }
    }

    /// Confirmed upcoming sessions for this expert, earliest first.
    func confirmedSessions(for expertID: Expert.ID) -> [Booking] {
        upcomingBookings(for: expertID).filter { $0.status == .confirmed }
    }

    /// The expert accepts or declines a request. Declining removes the booking, which frees the
    /// hour for everyone, and tells the member through `declinedBookings`.
    func respond(to booking: Booking, accept: Bool) async throws {
        guard let index = bookings.firstIndex(where: { $0.id == booking.id }),
              bookings[index].status == .requested else { return }
        let status: BookingStatus = accept ? .confirmed : .declined
        try await service.respond(to: booking.id, status: status)
        if accept {
            bookings[index].status = .confirmed
            await reminders.schedule(for: bookings[index], expertName: expert(id: booking.expertID)?.name ?? "")
        } else {
            await reminders.cancel(booking.id)
            var declined = bookings.remove(at: index)
            declined.status = .declined
            declinedBookings.append(declined)
        }
    }

    /// The expert cancels a confirmed session that hasn't started. The hour becomes free again, and
    /// the member is told through `declinedBookings` ("couldn't take your session").
    func cancelAsExpert(_ booking: Booking) async throws {
        guard let index = bookings.firstIndex(where: { $0.id == booking.id }),
              bookings[index].status == .confirmed else { return }
        guard bookings[index].start > now() else { throw BookingError.alreadyStarted }
        try await service.cancel(booking.id)
        await reminders.cancel(booking.id)
        var cancelled = bookings.remove(at: index)
        cancelled.status = .declined
        declinedBookings.append(cancelled)
    }

    /// Hours of the day that have a session (waiting or confirmed) coming up with this expert. They
    /// show as booked on the expert's schedule and can't be switched off or on until the session is
    /// cancelled.
    func bookedHours(for expertID: Expert.ID) -> Set<Int> {
        Set(upcomingBookings(for: expertID).map { calendar.component(.hour, from: $0.start) })
    }

    // MARK: Past sessions and reviews

    /// Confirmed sessions that have ended, newest first.
    var pastSessions: [Booking] {
        let current = now()
        return bookings.filter { $0.status == .confirmed && $0.end <= current }.sorted { $0.start > $1.start }
    }

    /// Past sessions with one expert, newest first.
    func pastSessions(for expertID: Expert.ID) -> [Booking] {
        pastSessions.filter { $0.expertID == expertID }
    }

    /// Saves the member's review of a finished session. It shows on the expert's profile and
    /// moves the expert's rating, and the session can't be reviewed twice.
    func review(_ booking: Booking, rating: Int, text: String) async throws {
        guard (1...5).contains(rating) else { throw ReviewError.invalidRating }
        guard let index = bookings.firstIndex(where: { $0.id == booking.id }),
              bookings[index].status == .confirmed, bookings[index].end <= now() else { throw ReviewError.notFinished }
        guard bookings[index].reviewRating == nil else { throw ReviewError.alreadyReviewed }
        guard let expertIndex = allExperts.firstIndex(where: { $0.id == booking.expertID }) else { throw ReviewError.notFinished }

        let review = ExpertReview(
            authorName: String(localized: "You"),
            rating: rating,
            text: text.trimmingCharacters(in: .whitespacesAndNewlines),
            date: now()
        )
        try await service.addReview(review, for: booking.expertID, booking: booking.id)

        var expert = allExperts[expertIndex]
        let total = expert.rating * Double(expert.reviewCount) + Double(rating)
        expert.reviewCount += 1
        expert.rating = (total / Double(expert.reviewCount) * 10).rounded() / 10
        expert.reviews.insert(review, at: 0)
        allExperts[expertIndex] = expert
        bookings[index].reviewRating = rating
    }

    /// The member has read that a request was declined.
    func dismissDeclined(_ booking: Booking) {
        declinedBookings.removeAll { $0.id == booking.id }
    }

    /// Hours of the day this expert can be booked, in order.
    func availableHours(for expertID: Expert.ID) -> [Int] {
        guard let expert = allExperts.first(where: { $0.id == expertID }) else { return [] }
        return Self.bookableHours.filter { !expert.busyHours.contains($0) }
    }

    /// Opens or closes one hour of the day for new bookings. Sessions already booked stay.
    func setAvailable(_ isAvailable: Bool, hour: Int, for expertID: Expert.ID) async throws {
        guard Self.bookableHours.contains(hour), !bookedHours(for: expertID).contains(hour),
              let index = allExperts.firstIndex(where: { $0.id == expertID }) else { return }
        var busy = allExperts[index].busyHours
        if isAvailable { busy.remove(hour) } else { busy.insert(hour) }
        try await service.setBusyHours(busy, for: expertID)
        allExperts[index].busyHours = busy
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
    /// the expert is busy at that hour, the member already has a session then (with any expert,
    /// because nobody can attend two sessions at once), or the booking rules don't allow it
    /// (two hours in a row per expert, two experts at a time).
    func timeSlots(for expert: Expert, on day: Date, excluding excludedID: Booking.ID? = nil) -> [TimeSlot] {
        let dayStart = calendar.startOfDay(for: day)
        let current = now()
        return Self.bookableHours.compactMap { hour -> TimeSlot? in
            guard let start = calendar.date(byAdding: .hour, value: hour, to: dayStart) else { return nil }
            let isBusy = expert.busyHours.contains(hour)
                || bookings.contains { $0.start == start }
            let isAllowed = restriction(for: expert, at: start, excluding: excludedID) == nil
            return TimeSlot(start: start, isAvailable: start > current && !isBusy && isAllowed)
        }
    }

    /// Books one session. Throws if the booking rules don't allow it, the slot is no longer free,
    /// or the session type isn't offered.
    @discardableResult
    func book(
        _ expert: Expert,
        start: Date,
        mode: CoachSession.Mode,
        note: String
    ) async throws -> Booking {
        if let reason = restriction(for: expert, at: start) { throw reason }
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

    /// Moves a session that hasn't started yet to another hour with the same expert. The booking
    /// rules apply as if the old hour were already free, and the expert has to accept the new
    /// time, so the session becomes a request again.
    @discardableResult
    func reschedule(_ booking: Booking, to start: Date) async throws -> Booking {
        guard let index = bookings.firstIndex(where: { $0.id == booking.id }),
              let expert = expert(id: booking.expertID) else { throw BookingError.slotUnavailable }
        guard booking.start > now() else { throw BookingError.alreadyStarted }
        guard start != booking.start else { throw BookingError.slotUnavailable }
        if let reason = restriction(for: expert, at: start, excluding: booking.id) { throw reason }
        let slot = timeSlots(for: expert, on: start, excluding: booking.id).first { $0.start == start }
        guard let slot, slot.isAvailable else { throw BookingError.slotUnavailable }

        var moved = booking
        moved.id = UUID()
        moved.start = start
        moved.status = .requested
        try await service.book(moved)
        do {
            try await service.cancel(booking.id)
            await reminders.cancel(booking.id)
        } catch {
            // Keep the member's original session if the old one could not be released.
            try? await service.cancel(moved.id)
            throw error
        }
        bookings[index] = moved
        bookings.sort { $0.start < $1.start }
        return moved
    }

    /// Cancels a session that hasn't started yet. The time slot becomes free again for everyone.
    func cancel(_ booking: Booking) async throws {
        guard bookings.contains(where: { $0.id == booking.id }) else { return }
        guard booking.start > now() else { throw BookingError.alreadyStarted }
        try await service.cancel(booking.id)
        await reminders.cancel(booking.id)
        bookings.removeAll { $0.id == booking.id }
    }
}
