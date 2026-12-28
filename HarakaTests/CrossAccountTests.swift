import Foundation
import Testing
@testable import Haraka

// Unit tests for what keeps two accounts in step: bookings that arrive from the database (Feature 14)
// and notifications that arrive in an inbox. The Firestore services are replaced by fakes that send
// what the database would.

/// Sends booking updates the way `FirestoreExpertService.liveBookings()` does.
private final class LiveExpertService: ExpertService {
    let feed: AsyncStream<BookingFeed>
    let continuation: AsyncStream<BookingFeed>.Continuation
    private(set) var dismissed: [Booking.ID] = []

    init() {
        (feed, continuation) = AsyncStream.makeStream(of: BookingFeed.self)
    }

    func experts() async throws -> [Expert] { SampleExperts.all }
    func book(_ booking: Booking) async throws {}
    func cancel(_ id: Booking.ID) async throws {}
    func liveBookings() -> AsyncStream<BookingFeed>? { feed }
    func dismiss(_ id: Booking.ID) async throws { dismissed.append(id) }
}

/// Records the reminders the store sets.
private final class RecordingReminders: SessionReminderScheduling {
    private(set) var scheduled: [Booking.ID] = []
    private(set) var cancelled: [Booking.ID] = []
    func schedule(for booking: Booking, expertName: String) async { scheduled.append(booking.id) }
    func cancel(_ bookingID: Booking.ID) async { cancelled.append(bookingID) }
}

@MainActor
struct CrossAccountBookingTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 10))! }
    private var tomorrowAt15: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 15))! }

    private func request(status: BookingStatus = .requested, memberID: String = "member-1") -> Booking {
        Booking(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            expertID: "expert-lina", start: tomorrowAt15, minutes: 60, mode: .online, price: 12, note: "",
            status: status, memberID: memberID, memberName: "Sara"
        )
    }

    /// Sends one update and waits until the store has applied it.
    private func send(_ feed: BookingFeed, to service: LiveExpertService, store: ExpertStore, until done: () -> Bool) async {
        service.continuation.yield(feed)
        for _ in 0..<100 where !done() { await Task.yield() }
    }

    @Test func aRequestFromAnotherPhoneAppearsOnTheExpertSchedule() async {
        let service = LiveExpertService()
        let store = ExpertStore(service: service, now: { now }, calendar: calendar)
        await store.load()
        let listening = Task { await store.listen() }
        defer { listening.cancel() }

        let booking = request()
        await send(BookingFeed(bookings: [booking], declined: [], heldSlots: [], accountID: "coach-1"),
                   to: service, store: store) { !store.requests(for: "expert-lina").isEmpty }

        #expect(store.requests(for: "expert-lina").map(\.memberName) == ["Sara"])
    }

    @Test func theMembersPhoneSetsTheReminderWhenTheExpertAccepts() async {
        let service = LiveExpertService()
        let reminders = RecordingReminders()
        let store = ExpertStore(service: service, reminders: reminders, now: { now }, calendar: calendar)
        await store.load()
        let listening = Task { await store.listen() }
        defer { listening.cancel() }

        await send(BookingFeed(bookings: [request()], declined: [], heldSlots: [], accountID: "member-1"),
                   to: service, store: store) { !store.bookings.isEmpty }
        #expect(reminders.scheduled.isEmpty)

        await send(BookingFeed(bookings: [request(status: .confirmed)], declined: [], heldSlots: [], accountID: "member-1"),
                   to: service, store: store) { !reminders.scheduled.isEmpty }

        #expect(store.bookings.first?.status == .confirmed)
        #expect(reminders.scheduled == [request().id])
    }

    @Test func aDeclinedRequestReachesTheMemberAndCanBeDismissed() async {
        let service = LiveExpertService()
        let reminders = RecordingReminders()
        let store = ExpertStore(service: service, reminders: reminders, now: { now }, calendar: calendar)
        await store.load()
        let listening = Task { await store.listen() }
        defer { listening.cancel() }

        await send(BookingFeed(bookings: [request()], declined: [], heldSlots: [], accountID: "member-1"),
                   to: service, store: store) { !store.bookings.isEmpty }
        await send(BookingFeed(bookings: [], declined: [request(status: .declined)], heldSlots: [], accountID: "member-1"),
                   to: service, store: store) { !store.declinedBookings.isEmpty }

        #expect(store.bookings.isEmpty)
        #expect(store.declinedBookings.map(\.id) == [request().id])
        #expect(reminders.cancelled == [request().id])

        store.dismissDeclined(request(status: .declined))
        for _ in 0..<100 where service.dismissed.isEmpty { await Task.yield() }
        #expect(store.declinedBookings.isEmpty)
        #expect(service.dismissed == [request().id])
    }

    @Test func anHourAnotherMemberHoldsIsNotOffered() async throws {
        let service = LiveExpertService()
        let store = ExpertStore(service: service, now: { now }, calendar: calendar)
        await store.load()
        let listening = Task { await store.listen() }
        defer { listening.cancel() }
        let lina = try #require(store.expert(id: "expert-lina"))
        #expect(store.isOpen(lina, at: tomorrowAt15))

        let hold = SlotHold(expertID: "expert-lina", start: tomorrowAt15, minutes: 60, bookingID: UUID())
        await send(BookingFeed(bookings: [], declined: [], heldSlots: [hold], accountID: "member-2"),
                   to: service, store: store) { !store.heldSlots.isEmpty }

        #expect(!store.isOpen(lina, at: tomorrowAt15))
        await #expect(throws: BookingError.slotUnavailable) {
            try await store.book(lina, start: tomorrowAt15, mode: .online, note: "")
        }
        // Another expert at the same hour is still free.
        let jassim = try #require(store.expert(id: "expert-jassim"))
        #expect(store.isOpen(jassim, at: tomorrowAt15))
    }

    @Test func signingOutClearsLiveBookingsButKeepsSampleOnes() async throws {
        // Sample data: nothing live, so a booking stays for the expert on the same phone.
        let sample = ExpertStore(service: MockExpertService(), now: { now }, calendar: calendar)
        await sample.load()
        let lina = try #require(sample.expert(id: "expert-lina"))
        try await sample.book(lina, start: tomorrowAt15, mode: .online, note: "")
        sample.signedOut()
        #expect(sample.bookings.count == 1)

        // A real account: the next person must not see these sessions.
        let service = LiveExpertService()
        let live = ExpertStore(service: service, now: { now }, calendar: calendar)
        await live.load()
        let listening = Task { await live.listen() }
        await send(BookingFeed(bookings: [request()], declined: [], heldSlots: [], accountID: "member-1"),
                   to: service, store: live) { !live.bookings.isEmpty }
        listening.cancel()
        live.signedOut()
        #expect(live.bookings.isEmpty)
        #expect(live.heldSlots.isEmpty)
    }
}

/// Sends inbox updates the way `FirestoreNotificationService.updates()` does.
private final class LiveNotificationService: NotificationService {
    let stream: AsyncStream<[AppNotification]>
    let continuation: AsyncStream<[AppNotification]>.Continuation
    init() { (stream, continuation) = AsyncStream.makeStream(of: [AppNotification].self) }
    func notifications() async throws -> [AppNotification] { [] }
    func markRead(_ ids: Set<AppNotification.ID>) async throws {}
    func delete(_ id: AppNotification.ID) async throws {}
    func updates() -> AsyncStream<[AppNotification]>? { stream }
}

private final class RecordingBanners: NotificationBannerShowing {
    private(set) var prepared = false
    private(set) var shown: [String] = []
    func prepare() async { prepared = true }
    func show(_ notification: AppNotification) async { shown.append(notification.title) }
}

@MainActor
struct InboxTests {
    @Test func onlyNewUnreadNotificationsShowABanner() async {
        let service = LiveNotificationService()
        let banners = RecordingBanners()
        let store = NotificationStore(service: service, banners: banners)
        let listening = Task { await store.listen() }
        defer { listening.cancel() }

        let old = AppNotification(kind: .booking, title: "Old", message: "", date: .now.addingTimeInterval(-60))
        service.continuation.yield([old])
        for _ in 0..<100 where !store.hasLoaded { await Task.yield() }
        #expect(banners.prepared)
        #expect(banners.shown.isEmpty)
        #expect(store.unreadCount == 1)

        let request = AppNotification(kind: .booking, title: "New booking request", message: "", date: .now)
        service.continuation.yield([old, request])
        for _ in 0..<100 where banners.shown.isEmpty { await Task.yield() }

        #expect(banners.shown == ["New booking request"])
        #expect(store.notifications.first?.title == "New booking request")
        #expect(store.unreadCount == 2)
    }

    @Test func sampleDataHasNothingLiveAndShowsNoBanner() async {
        let banners = RecordingBanners()
        let store = NotificationStore(banners: banners)
        await store.listen()
        #expect(!banners.prepared)
        #expect(!store.hasLoaded)
    }

    @Test func recipientsMapToTheirInboxes() {
        #expect(NotificationRecipient.account("uid-1").inboxID == "uid-1")
        #expect(NotificationRecipient.expert("expert-lina").inboxID == "expert-lina")
        #expect(NotificationRecipient.admins.inboxID == "admins")
    }

    @Test func eachExpertHourHasOneSlotDocument() {
        let start = Date(timeIntervalSince1970: 1_767_254_400)
        #expect(FirestoreExpertService.slotID(expertID: "expert-lina", start: start) == "expert-lina_1767254400")
        #expect(FirestoreExpertService.slotID(expertID: "expert-lina", start: start)
            != FirestoreExpertService.slotID(expertID: "expert-jassim", start: start))
    }
}
