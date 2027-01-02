import Foundation
import Observation

/// Why a booking could not be saved.
enum BookingError: Error, Equatable {
    /// The chosen time is in the past, outside the booking window, outside the expert's or gym's
    /// hours, switched off by the expert, or already reserved.
    case slotUnavailable
    /// The expert doesn't offer that kind of session.
    case modeNotOffered
    /// The member already has two upcoming sessions with this expert (`ExpertStore.maxUpcomingPerExpert`).
    case expertLimitReached
    /// The member already has a session with this expert that day (`ExpertStore.maxPerDayPerExpert`).
    case dailyLimitReached
    /// The member already has a session, with any expert, that overlaps this time.
    case memberConflict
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
    /// True when the expert side allows it: inside the expert's and gym's hours, not switched off,
    /// not reserved and not in the past. Slots that are not open are not shown to members.
    var isOpen: Bool
    /// The member-side rule that stops this booking, or nil. Shown as a disabled slot with a reason.
    var restriction: BookingError?
    var isAvailable: Bool { isOpen && restriction == nil }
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
    /// Hours other members hold with any expert (real accounts only), so a time someone else booked
    /// on another phone is not offered. Empty with sample data, where every booking is in `bookings`.
    private(set) var heldSlots: [SlotHold] = []
    /// The gender each booking member saved on their profile (account id → gender), for the expert's
    /// requests and sessions. Read again whenever the bookings change or the Schedule opens.
    private(set) var memberGenders: [String: Gender] = [:]
    /// True while bookings follow the database (`listen()`), so signing out must clear them.
    @ObservationIgnored private var isLive = false

    /// The expert the coach is, and the one the advisor is, in sample-data runs and with the Debug
    /// role picker. A real coach or advisor account is its own expert (`expertID(for:)`).
    static let demoCoachID = "expert-lina"
    static let demoAdvisorID = "expert-yousef"

    /// The expert this account is, or nil for a member or an admin. A real account's expert id is its
    /// account id, so every coach and advisor has their own bookings, schedule and messages.
    static func expertID(for user: User?) -> Expert.ID? {
        guard let user else { return nil }
        let isSample = user.id.isEmpty || user.id.hasPrefix("mock-")
        switch user.role {
        case .coach: return isSample ? demoCoachID : user.id
        case .advisor: return isSample ? demoAdvisorID : user.id
        default: return nil
        }
    }

    /// Hours offered for booking each day, e.g. 8 means 08:00.
    static let bookableHours = 8...20
    /// How many days ahead a member can book, starting today. Configurable per store (for example 14).
    static let defaultBookingWindowDays = 7
    /// Upcoming sessions (waiting or confirmed) a member can hold with one expert. Each expert counts on
    /// its own: there is no limit on the total, or on how many different experts a member books.
    static let maxUpcomingPerExpert = 2
    /// Sessions a member can hold with one expert on the same day.
    static let maxPerDayPerExpert = 1

    /// Gyms and their opening hours. A coach with a `gymID` can only be booked while the gym is open.
    private(set) var gyms: [Gym] = []
    /// Days shown on the date strip, starting today.
    let bookingWindowDays: Int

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
        calendar: Calendar = .current,
        bookingWindowDays: Int = ExpertStore.defaultBookingWindowDays
    ) {
        self.bookingWindowDays = max(1, bookingWindowDays)
        self.service = service
        self.reminders = reminders
        self.now = now
        self.calendar = calendar
    }

    /// Loads the experts from the service. Safe to call again to retry after a failure.
    func load() async {
        do {
            allExperts = try await service.experts()
            gyms = try await service.gyms()
            bookings = try await service.bookings().sorted { $0.start < $1.start }
            didFailToLoad = false
        } catch {
            didFailToLoad = true
        }
        hasLoaded = true
        await loadMemberGenders()
    }

    /// The member's gender from their own profile, or nil when they haven't chosen one.
    func memberGender(of booking: Booking) -> Gender? {
        memberGenders[booking.memberID]
    }

    /// Reads the booking members' genders from their profiles, so a change they make in Edit
    /// Profile shows on the expert's Schedule. Keeps what it had if the read fails.
    func loadMemberGenders() async {
        let ids = Set(bookings.map(\.memberID).filter { !$0.isEmpty })
        guard !ids.isEmpty, let genders = try? await service.genders(of: ids) else { return }
        memberGenders = genders
    }

    /// Loads the experts again when a screen opens, so a coach an admin approved a moment ago shows up.
    /// Only for real accounts: with sample data every change is already in this store.
    func refresh() async {
        guard hasLoaded, !didFailToLoad else { return await load() }
        guard isLive, let latest = try? await service.experts() else { return }
        allExperts = latest
        await loadMemberGenders()
    }

    /// Follows bookings in the database while a real account is signed in: a member's request appears
    /// on the expert's phone, the expert's answer on the member's, and times other members take stop
    /// being offered. Returns at once with sample data. Runs until the task is cancelled (sign-out).
    func listen() async {
        guard let feed = service.liveBookings() else { return }
        isLive = true
        for await update in feed {
            await apply(update)
        }
    }

    /// Signed out: the next account must not see this one's sessions. Sample bookings stay, so the
    /// expert can see a member's request after switching roles on one phone.
    func signedOut() {
        guard isLive else { return }
        isLive = false
        bookings = []
        declinedBookings = []
        heldSlots = []
        memberGenders = [:]
        hasLoaded = false
    }

    private func apply(_ feed: BookingFeed) async {
        let before = Dictionary(bookings.map { ($0.id, $0.status) }) { first, _ in first }
        bookings = feed.bookings.sorted { $0.start < $1.start }
        declinedBookings = feed.declined.sorted { $0.start < $1.start }
        heldSlots = feed.heldSlots
        // The reminder belongs on the member's phone, so it is set here when the expert's answer arrives.
        for booking in bookings where booking.memberID == feed.accountID && booking.status == .confirmed && before[booking.id] != .confirmed {
            await reminders.schedule(for: booking, expertName: allExperts.first { $0.id == booking.expertID }?.name ?? "")
        }
        for booking in feed.declined where before[booking.id] != nil {
            await reminders.cancel(booking.id)
        }
        // Only an expert's feed has other members' bookings; a member's own gender isn't shown.
        if bookings.contains(where: { $0.memberID != feed.accountID }) {
            await loadMemberGenders()
        }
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

    /// Sessions that count toward the member's limits: waiting or confirmed, and not finished yet.
    /// A session that has ended is completed and stops counting; declined and cancelled ones are
    /// removed from `bookings`, so they never count.
    var countingBookings: [Booking] {
        let current = now()
        return bookings.filter { $0.status != .declined && $0.end > current }
    }

    /// Upcoming sessions with one expert, earliest first. `excluding` leaves one out, so a session
    /// that is being rescheduled does not count against its own new time.
    func upcomingBookings(for expertID: Expert.ID, excluding excludedID: Booking.ID? = nil) -> [Booking] {
        countingBookings.filter { $0.expertID == expertID && $0.id != excludedID }
    }

    // MARK: Booking rules (member side)
    // These depend only on the member's own sessions. Whether the expert is free is a separate
    // question, answered by `isOpen(_:at:minutes:excluding:)`. A booking needs both.

    /// Why the member can't book `expert` at all right now, or nil when they can. This does not look at
    /// a particular time: see `restriction(for:at:)` for the day and overlap rules.
    func blockingReason(for expert: Expert, excluding excludedID: Booking.ID? = nil) -> BookingError? {
        upcomingBookings(for: expert.id, excluding: excludedID).count >= Self.maxUpcomingPerExpert
            ? .expertLimitReached : nil
    }

    /// Why the member can't book `expert` at `start`, or nil when the booking rules allow it:
    /// at most two upcoming sessions and one per day with this expert, and never two sessions at the
    /// same time, even with different experts.
    func restriction(for expert: Expert, at start: Date, minutes: Int = 60, excluding excludedID: Booking.ID? = nil) -> BookingError? {
        if let reason = blockingReason(for: expert, excluding: excludedID) { return reason }
        let mine = upcomingBookings(for: expert.id, excluding: excludedID)
        if mine.filter({ calendar.isDate($0.start, inSameDayAs: start) }).count >= Self.maxPerDayPerExpert {
            return .dailyLimitReached
        }
        let candidate = Booking(expertID: expert.id, start: start, minutes: minutes, mode: .inPerson, price: 0, note: "")
        if countingBookings.contains(where: { $0.id != excludedID && $0.overlaps(candidate) }) {
            return .memberConflict
        }
        return nil
    }

    /// True when the member already has a session with this expert on `day`.
    func hasSession(with expert: Expert, on day: Date, excluding excludedID: Booking.ID? = nil) -> Bool {
        upcomingBookings(for: expert.id, excluding: excludedID).contains { calendar.isDate($0.start, inSameDayAs: day) }
    }

    // MARK: Availability (expert side)

    /// The gym this expert works from, if any.
    func gym(for expert: Expert) -> Gym? {
        guard let gymID = expert.gymID else { return nil }
        return gyms.first { $0.id == gymID }
    }

    /// Whether the expert can take a session at `start`. All of these must hold: the booking window,
    /// the expert's own working hours for that weekday, the gym's opening hours when the expert works
    /// from a gym, an hour the expert hasn't switched off, a slot the expert hasn't blocked, and no
    /// other session with this expert overlapping it.
    func isOpen(_ expert: Expert, at start: Date, minutes: Int = 60, excluding excludedID: Booking.ID? = nil) -> Bool {
        let current = now()
        guard start > current, isInsideWindow(start) else { return false }
        let weekday = calendar.component(.weekday, from: start)
        let startMinute = calendar.component(.hour, from: start) * 60 + calendar.component(.minute, from: start)
        let endMinute = startMinute + minutes
        guard let own = expert.workingHours[weekday], own.fits(startMinute: startMinute, endMinute: endMinute) else { return false }
        if expert.gymID != nil {
            // A coach assigned to a gym is never bookable when the gym is closed or can't be found.
            guard let hours = gym(for: expert)?.openingHours[weekday],
                  hours.fits(startMinute: startMinute, endMinute: endMinute) else { return false }
        }
        let hour = calendar.component(.hour, from: start)
        guard !expert.busyHours.contains(hour), !expert.unavailableSlots.contains(start) else { return false }
        let candidate = Booking(expertID: expert.id, start: start, minutes: minutes, mode: .inPerson, price: 0, note: "")
        let isHeld = heldSlots.contains {
            $0.expertID == expert.id && $0.bookingID != excludedID && $0.start < candidate.end && candidate.start < $0.end
        }
        return !isHeld && !bookings.contains { $0.expertID == expert.id && $0.id != excludedID && $0.status != .declined && $0.overlaps(candidate) }
    }

    /// True when `start` is within the booking window (today up to `bookingWindowDays` days ahead).
    private func isInsideWindow(_ start: Date) -> Bool {
        let today = calendar.startOfDay(for: now())
        guard let end = calendar.date(byAdding: .day, value: bookingWindowDays, to: today) else { return false }
        return start >= today && start < end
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
        guard let current = bookings.first(where: { $0.id == booking.id }),
              current.status == .requested else { return }
        try await service.respond(to: booking.id, status: accept ? .confirmed : .declined)
        if !accept { await reminders.cancel(booking.id) }
        // The live update may have changed the list while waiting, so find the booking again.
        guard let index = bookings.firstIndex(where: { $0.id == booking.id }) else { return }
        if accept {
            bookings[index].status = .confirmed
            let confirmed = bookings[index]
            // With sample data one phone plays both roles, so the member's reminder is set here. A real
            // member's phone sets it itself when the answer arrives (`apply`).
            if confirmed.memberID.isEmpty {
                await reminders.schedule(for: confirmed, expertName: expert(id: booking.expertID)?.name ?? "")
            }
        } else {
            var declined = bookings.remove(at: index)
            declined.status = .declined
            declinedBookings.append(declined)
        }
    }

    /// The expert cancels a confirmed session that hasn't started. The hour becomes free again, and
    /// the member is told through `declinedBookings` ("couldn't take your session").
    func cancelAsExpert(_ booking: Booking) async throws {
        guard let current = bookings.first(where: { $0.id == booking.id }),
              current.status == .confirmed else { return }
        guard current.start > now() else { throw BookingError.alreadyStarted }
        try await service.cancel(booking.id)
        await reminders.cancel(booking.id)
        // The live update may have changed the list while waiting, so find the booking again.
        guard let index = bookings.firstIndex(where: { $0.id == booking.id }) else { return }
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
        Task { [service] in try? await service.dismiss(booking.id) }
    }

    /// The expert changes what members see on their profile: specialties, price, languages and so on.
    func saveDetails(of expert: Expert) async throws {
        guard allExperts.contains(where: { $0.id == expert.id }) else { return }
        try await service.saveDetails(of: expert)
        guard let index = allExperts.firstIndex(where: { $0.id == expert.id }) else { return }
        allExperts[index] = expert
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

    /// Sets the hours the expert works on one weekday (1 = Sunday … 7 = Saturday), or makes it a day
    /// off with nil. Existing sessions stay, so the change only affects new bookings.
    func setWorkingHours(_ range: HourRange?, weekday: Int, for expertID: Expert.ID) async throws {
        guard (1...7).contains(weekday), let index = allExperts.firstIndex(where: { $0.id == expertID }) else { return }
        if let range {
            // Hours must sit on the bookable grid (8 AM to 9 PM) and open before they close.
            let limit = Self.bookableHours.lowerBound...(Self.bookableHours.upperBound + 1)
            guard limit.contains(range.open), limit.contains(range.close), range.open < range.close else { return }
        }
        var expert = allExperts[index]
        expert.workingHours[weekday] = range
        try await service.saveAvailability(of: expert)
        allExperts[index] = expert
    }

    /// Blocks or unblocks one start time on one date, for example for an appointment. A time that
    /// already has a session can't be changed until the session is cancelled.
    func setSlotUnavailable(_ isUnavailable: Bool, at start: Date, for expertID: Expert.ID) async throws {
        guard let index = allExperts.firstIndex(where: { $0.id == expertID }) else { return }
        let hasSession = upcomingBookings(for: expertID).contains { $0.start == start }
        guard !hasSession else { return }
        var expert = allExperts[index]
        if isUnavailable { expert.unavailableSlots.insert(start) } else { expert.unavailableSlots.remove(start) }
        try await service.saveAvailability(of: expert)
        allExperts[index] = expert
    }

    /// Changes a gym's opening hours for one weekday (nil closes it). Every coach at the gym is
    /// bookable only inside the new hours from then on.
    func setGymHours(_ range: HourRange?, weekday: Int, for gymID: Gym.ID) async throws {
        guard (1...7).contains(weekday), let index = gyms.firstIndex(where: { $0.id == gymID }) else { return }
        var gym = gyms[index]
        gym.openingHours[weekday] = range
        try await service.saveGym(gym)
        gyms[index] = gym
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

    /// The days a member can book, starting today, for the date strip.
    func bookableDays() -> [Date] {
        let today = calendar.startOfDay(for: now())
        return (0..<bookingWindowDays).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
    }

    /// Every bookable hour on `day` for this expert, with whether the expert is free (`isOpen`) and
    /// which member rule, if any, stops the member from taking it.
    func timeSlots(for expert: Expert, on day: Date, excluding excludedID: Booking.ID? = nil) -> [TimeSlot] {
        let dayStart = calendar.startOfDay(for: day)
        return Self.bookableHours.compactMap { hour -> TimeSlot? in
            guard let start = calendar.date(byAdding: .hour, value: hour, to: dayStart) else { return nil }
            return TimeSlot(
                start: start,
                isOpen: isOpen(expert, at: start, excluding: excludedID),
                restriction: restriction(for: expert, at: start, excluding: excludedID)
            )
        }
    }

    /// Books one session. Throws if the booking rules don't allow it, the slot is no longer free,
    /// or the session type isn't offered. The rules are checked here, not only in the screen, and the
    /// session is held in `bookings` before the service is called, so a second request that arrives
    /// while this one is still saving is checked against it and can't create a duplicate or a clash.
    @discardableResult
    func book(
        _ expert: Expert,
        start: Date,
        mode: CoachSession.Mode,
        note: String
    ) async throws -> Booking {
        guard expert.modes.contains(mode) else { throw BookingError.modeNotOffered }
        guard isOpen(expert, at: start) else { throw BookingError.slotUnavailable }
        if let reason = restriction(for: expert, at: start) { throw reason }

        let booking = Booking(
            expertID: expert.id,
            start: start,
            minutes: 60,
            mode: mode,
            price: expert.pricePerSession,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        bookings.append(booking)
        bookings.sort { $0.start < $1.start }
        do {
            try await service.book(booking)
        } catch {
            bookings.removeAll { $0.id == booking.id }
            throw error
        }
        return booking
    }

    /// Moves a session that hasn't started yet to another time with the same expert. The booking
    /// rules apply as if the old time were already free, and the expert has to accept the new
    /// time, so the session becomes a request again.
    @discardableResult
    func reschedule(_ booking: Booking, to start: Date) async throws -> Booking {
        guard let index = bookings.firstIndex(where: { $0.id == booking.id }),
              let expert = expert(id: booking.expertID) else { throw BookingError.slotUnavailable }
        guard booking.start > now() else { throw BookingError.alreadyStarted }
        guard start != booking.start else { throw BookingError.slotUnavailable }
        guard isOpen(expert, at: start, excluding: booking.id) else { throw BookingError.slotUnavailable }
        if let reason = restriction(for: expert, at: start, excluding: booking.id) { throw reason }

        var moved = booking
        moved.id = UUID()
        moved.start = start
        moved.status = .requested
        // Hold the new time straight away (see `book`), and put the old one back if saving fails.
        bookings[index] = moved
        bookings.sort { $0.start < $1.start }
        func restore() {
            bookings.removeAll { $0.id == moved.id }
            bookings.append(booking)
            bookings.sort { $0.start < $1.start }
        }
        do {
            try await service.book(moved)
        } catch {
            restore()
            throw error
        }
        do {
            try await service.cancel(booking.id)
            await reminders.cancel(booking.id)
        } catch {
            // Keep the member's original session if the old one could not be released.
            try? await service.cancel(moved.id)
            restore()
            throw error
        }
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
