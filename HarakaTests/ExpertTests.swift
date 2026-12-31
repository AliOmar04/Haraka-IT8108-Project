import Foundation
import Testing
@testable import Haraka

// Unit tests for Feature 14 · Find & Book an Expert: which experts are shown, search and filters,
// the time slots on the booking sheet, and saving bookings.

@MainActor
struct ExpertSearchTests {
    /// A fixed "now" so tests don't depend on the day they run.
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 10))! }

    private func loadedStore() async -> ExpertStore {
        let store = ExpertStore(service: MockExpertService(), now: { now }, calendar: calendar)
        await store.load()
        return store
    }

    @Test func onlyVerifiedExpertsAreShown() async {
        let store = await loadedStore()

        #expect(store.hasLoaded)
        #expect(store.experts.count == 5)
        #expect(store.experts.allSatisfy { $0.isVerified })
        #expect(store.expert(id: "expert-dana") == nil)
    }

    /// Every applicant in Feature 15 needs a hidden profile, or approving them would show nothing to members.
    @Test func everyApplicantHasAHiddenProfileThatAppearsOnApproval() async {
        let store = await loadedStore()
        let applications = SampleAdmin.applications(now: .now)

        #expect(applications.count == 6)
        for application in applications {
            guard let expertID = application.expertID else {
                Issue.record("\(application.name) has no profile in Find an Expert")
                continue
            }
            #expect(store.expert(id: expertID) == nil)
            store.setVerified(expertID, true)
            #expect(store.expert(id: expertID)?.name == application.name)
            #expect(store.expert(id: expertID)?.kind == application.kind)
        }
        #expect(store.experts.count == 11)
    }

    @Test func anAdminDecisionShowsOrHidesAnExpert() async {
        let store = await loadedStore()
        #expect(store.expert(id: "expert-dana") == nil)
        #expect(store.allExperts.count == 11)

        // Approved in Feature 15: Dana now appears under Nutrition Advisors.
        store.setVerified("expert-dana", true)
        #expect(store.experts.count == 6)
        #expect(store.experts(of: .nutritionAdvisor, matching: "", filters: []).map(\.id).contains("expert-dana"))

        // Rejected later: she is hidden again.
        store.setVerified("expert-dana", false)
        #expect(store.expert(id: "expert-dana") == nil)

        // An unknown id changes nothing.
        store.setVerified("expert-unknown", true)
        #expect(store.experts.count == 5)
    }

    @Test func kindSwitchShowsOnlyThatKind() async {
        let store = await loadedStore()

        let coaches = store.experts(of: .fitnessCoach, matching: "", filters: [])
        let advisors = store.experts(of: .nutritionAdvisor, matching: "", filters: [])

        #expect(coaches.count == 4)
        #expect(advisors.map(\.name) == ["Dr. Yousef N."])
        #expect(coaches.allSatisfy { $0.kind == .fitnessCoach })
    }

    @Test func searchMatchesNameAndSpecialtyIgnoringCase() async {
        let store = await loadedStore()

        #expect(store.experts(of: .fitnessCoach, matching: "lina", filters: []).map(\.id) == ["expert-lina"])
        #expect(store.experts(of: .fitnessCoach, matching: "POSTNATAL", filters: []).map(\.id) == ["expert-lina"])
        #expect(store.experts(of: .fitnessCoach, matching: "  ", filters: []).count == 4)
        #expect(store.experts(of: .fitnessCoach, matching: "zzz", filters: []).isEmpty)
    }

    @Test func filtersMustAllMatch() async {
        let store = await loadedStore()

        let femaleArabic = store.experts(of: .fitnessCoach, matching: "", filters: [.female, .arabic])
        #expect(femaleArabic.map(\.id).sorted() == ["expert-lina", "expert-reem"])

        let femaleArabicBeginner = store.experts(of: .fitnessCoach, matching: "", filters: [.female, .arabic, .beginner])
        #expect(femaleArabicBeginner.allSatisfy { $0.levels.contains(.beginner) })
        #expect(Set(femaleArabicBeginner.map(\.id)).isSubset(of: ["expert-lina", "expert-reem"]))
    }

    @Test func budgetFilterUsesTenDinars() async {
        let store = await loadedStore()

        let budget = store.experts(of: .fitnessCoach, matching: "", filters: [.budget])
        #expect(budget.map(\.id) == ["expert-reem"])
    }
}

@MainActor
struct ExpertBookingTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 10))! }
    private var tomorrow: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 9))! }
    private var dayAfterTomorrow: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 10))! }

    private func loadedStore(service: (any ExpertService)? = nil) async -> ExpertStore {
        let store = ExpertStore(service: service ?? MockExpertService(), now: { now }, calendar: calendar)
        await store.load()
        return store
    }

    @Test func dateStripStartsTodayAndHasSevenDays() async {
        let store = await loadedStore()

        let days = store.bookableDays()
        #expect(days.count == store.bookingWindowDays)
        #expect(days.first == calendar.date(from: DateComponents(year: 2026, month: 12, day: 8)))
    }

    @Test func pastHoursAndBusyHoursAreUnavailable() async {
        let store = await loadedStore()
        let lina = store.expert(id: "expert-lina")!            // busy at 12, 13 and 18
        let slots = store.timeSlots(for: lina, on: now)

        #expect(slots.count == ExpertStore.bookableHours.count)
        // 8 and 9 are earlier than the current time (10:00), so they are unavailable.
        #expect(slots.first { $0.start == slot(hour: 8, on: now) }?.isAvailable == false)
        #expect(slots.first { $0.start == slot(hour: 10, on: now) }?.isAvailable == false)
        #expect(slots.first { $0.start == slot(hour: 12, on: now) }?.isAvailable == false)
        #expect(slots.first { $0.start == slot(hour: 15, on: now) }?.isAvailable == true)
    }

    @Test func tomorrowsHoursAreAvailableExceptBusyOnes() async {
        let store = await loadedStore()
        let lina = store.expert(id: "expert-lina")!
        let slots = store.timeSlots(for: lina, on: tomorrow)

        #expect(slots.first { $0.start == slot(hour: 12, on: tomorrow) }?.isAvailable == false)
        #expect(slots.first { $0.start == slot(hour: 9, on: tomorrow) }?.isAvailable == true)
    }

    @Test func bookingSavesTheSessionWithPriceAndTrimmedNote() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: "expert-lina")!

        let booking = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "  Knee pain on the left  ")

        #expect(booking.price == 12)
        #expect(booking.minutes == 60)
        #expect(booking.note == "Knee pain on the left")
        #expect(store.bookings(for: lina.id) == [booking])
    }

    @Test func aNewBookingIsARequestUntilTheExpertAnswers() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: ExpertStore.demoCoachID)!
        let booking = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "")

        #expect(booking.status == .requested)
        #expect(store.requests(for: lina.id) == [booking])
        #expect(store.confirmedSessions(for: lina.id).isEmpty)
    }

    @Test func acceptingARequestConfirmsTheSession() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: ExpertStore.demoCoachID)!
        let booking = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "")

        try await store.respond(to: booking, accept: true)

        #expect(store.requests(for: lina.id).isEmpty)
        #expect(store.confirmedSessions(for: lina.id).map(\.id) == [booking.id])
        #expect(store.declinedBookings.isEmpty)
    }

    @Test func decliningARequestFreesTheHourAndTellsTheMember() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: ExpertStore.demoCoachID)!
        let start = slot(hour: 15, on: tomorrow)
        let booking = try await store.book(lina, start: start, mode: .inPerson, note: "")

        try await store.respond(to: booking, accept: false)

        #expect(store.bookings.isEmpty)
        #expect(store.declinedBookings.map(\.id) == [booking.id])
        #expect(store.timeSlots(for: lina, on: tomorrow).first { $0.start == start }?.isAvailable == true)
        store.dismissDeclined(booking)
        #expect(store.declinedBookings.isEmpty)
    }

    @Test func aBookedHourIsLockedOnTheExpertScheduleUntilTheSessionIsCancelled() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: ExpertStore.demoCoachID)!
        let booking = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "")
        try await store.respond(to: booking, accept: true)

        #expect(store.bookedHours(for: lina.id) == [15])
        try await store.setAvailable(false, hour: 15, for: lina.id)
        #expect(store.availableHours(for: lina.id).contains(15), "A booked hour cannot be switched off")

        try await store.cancelAsExpert(booking)
        #expect(store.bookedHours(for: lina.id).isEmpty)
        #expect(store.bookings.isEmpty)
        #expect(store.declinedBookings.map(\.id) == [booking.id], "The member is told")
        #expect(store.timeSlots(for: lina, on: tomorrow).first { $0.start == booking.start }?.isAvailable == true)
    }

    @Test func anExpertCanOnlyCancelAConfirmedSession() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: ExpertStore.demoCoachID)!
        let booking = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "")

        try await store.cancelAsExpert(booking)

        #expect(store.bookings.count == 1, "A waiting request is answered with Decline, not Cancel")
    }

    @Test func anAnsweredRequestCannotBeAnsweredAgain() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: ExpertStore.demoCoachID)!
        let booking = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "")
        try await store.respond(to: booking, accept: true)

        try await store.respond(to: booking, accept: false)

        #expect(store.confirmedSessions(for: lina.id).count == 1)
        #expect(store.declinedBookings.isEmpty)
    }

    // MARK: Live updates while an answer is being saved

    // The live feed can drop a booking while the store waits for the save (for example, the member
    // cancelled at the same moment). The expert's answer must then leave every other booking alone,
    // wherever the dropped one was in the list. Before the fix, the store kept the old position:
    // with the booking first it removed the wrong one, and with it last it crashed.

    @Test(arguments: [false, true])
    func aBookingDroppedByTheLiveFeedWhileDecliningChangesNoOtherBooking(targetIsLast: Bool) async throws {
        let service = LiveFeedExpertService()
        let store = await loadedStore(service: service)
        let target = try await bookTwoRequests(in: store, targetIsLast: targetIsLast)
        let others = store.bookings.filter { $0.id != target.id }
        let listener = Task { await store.listen() }
        defer { listener.cancel() }
        service.whileSaving = { await service.drop(target.id, from: store) }

        try await store.respond(to: target, accept: false)

        #expect(store.bookings == others)
        #expect(store.declinedBookings.isEmpty)
    }

    @Test(arguments: [false, true])
    func aBookingDroppedByTheLiveFeedWhileAcceptingChangesNoOtherBooking(targetIsLast: Bool) async throws {
        let service = LiveFeedExpertService()
        let store = await loadedStore(service: service)
        let target = try await bookTwoRequests(in: store, targetIsLast: targetIsLast)
        let others = store.bookings.filter { $0.id != target.id }
        let listener = Task { await store.listen() }
        defer { listener.cancel() }
        service.whileSaving = { await service.drop(target.id, from: store) }

        try await store.respond(to: target, accept: true)

        #expect(store.bookings == others)
    }

    @Test(arguments: [false, true])
    func aBookingDroppedByTheLiveFeedWhileCancellingChangesNoOtherBooking(targetIsLast: Bool) async throws {
        let service = LiveFeedExpertService()
        let store = await loadedStore(service: service)
        let requested = try await bookTwoRequests(in: store, targetIsLast: targetIsLast)
        for booking in store.bookings { try await store.respond(to: booking, accept: true) }
        let target = try #require(store.bookings.first { $0.id == requested.id })
        let others = store.bookings.filter { $0.id != target.id }
        let listener = Task { await store.listen() }
        defer { listener.cancel() }
        service.whileSaving = { await service.drop(target.id, from: store) }

        try await store.cancelAsExpert(target)

        #expect(store.bookings == others)
        #expect(store.declinedBookings.isEmpty)
    }

    /// Books two requests with the demo coach, tomorrow and the day after, and returns the one the
    /// test acts on: the first in the list or the last.
    private func bookTwoRequests(in store: ExpertStore, targetIsLast: Bool) async throws -> Booking {
        let lina = try #require(store.expert(id: ExpertStore.demoCoachID))
        let first = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "")
        let last = try await store.book(lina, start: slot(hour: 15, on: dayAfterTomorrow), mode: .inPerson, note: "")
        return targetIsLast ? last : first
    }

    @Test func closingAnHourRemovesItFromTheBookingSheetAndOpeningBringsItBack() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: ExpertStore.demoCoachID)!
        #expect(store.availableHours(for: lina.id).contains(15))

        try await store.setAvailable(false, hour: 15, for: lina.id)
        #expect(!store.availableHours(for: lina.id).contains(15))
        let closed = store.expert(id: lina.id)!
        #expect(store.timeSlots(for: closed, on: tomorrow).first { $0.start == slot(hour: 15, on: tomorrow) }?.isAvailable == false)

        try await store.setAvailable(true, hour: 15, for: lina.id)
        #expect(store.availableHours(for: lina.id).contains(15))
    }

    @Test func hoursOutsideTheBookableDayAreIgnored() async throws {
        let store = await loadedStore()
        let before = store.availableHours(for: ExpertStore.demoCoachID)
        try await store.setAvailable(false, hour: 3, for: ExpertStore.demoCoachID)
        #expect(store.availableHours(for: ExpertStore.demoCoachID) == before)
    }

    @Test func reschedulingMovesTheSessionAndAsksTheExpertAgain() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: ExpertStore.demoCoachID)!
        let booking = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "Knee")
        try await store.respond(to: booking, accept: true)
        let old = store.bookings[0]

        let moved = try await store.reschedule(old, to: slot(hour: 16, on: tomorrow))

        #expect(store.bookings.count == 1)
        #expect(moved.start == slot(hour: 16, on: tomorrow))
        #expect(moved.status == .requested)
        #expect(moved.note == "Knee")
        #expect(store.timeSlots(for: lina, on: tomorrow).first { $0.start == slot(hour: 15, on: tomorrow) }?.isOpen == true, "The old hour is free for the expert again")
    }

    @Test func reschedulingFollowsTheSameBookingRules() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: ExpertStore.demoCoachID)!
        let yousef = store.expert(id: ExpertStore.demoAdvisorID)!
        let first = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "")
        let second = try await store.book(lina, start: slot(hour: 15, on: dayAfterTomorrow), mode: .inPerson, note: "")
        try await store.book(yousef, start: slot(hour: 16, on: calendar.date(byAdding: .day, value: 3, to: now)!), mode: .inPerson, note: "")

        // The second session cannot move onto the day of the first (one per day with an expert).
        await expectBookingFailure(.dailyLimitReached) { try await store.reschedule(second, to: slot(hour: 19, on: tomorrow)) }
        // Nor onto a time the member already spends with another expert.
        await expectBookingFailure(.memberConflict) { try await store.reschedule(second, to: slot(hour: 16, on: calendar.date(byAdding: .day, value: 3, to: now)!)) }
        // A free time on its own day works.
        let moved = try await store.reschedule(second, to: slot(hour: 17, on: dayAfterTomorrow))
        #expect(moved.start == slot(hour: 17, on: dayAfterTomorrow))
        #expect(store.bookings.contains(first))
    }

    @Test func aSessionCannotBeMovedToItsOwnHourOrABusyOne() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: ExpertStore.demoCoachID)!
        let booking = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "")

        await expectBookingFailure(.slotUnavailable) { try await store.reschedule(booking, to: booking.start) }
        await expectBookingFailure(.slotUnavailable) { try await store.reschedule(booking, to: slot(hour: 12, on: tomorrow)) }
        #expect(store.bookings == [booking])
    }

    // MARK: Reminders and reviews

    private func clockStore(_ clock: TestClock, reminders: SpyReminders? = nil) async -> ExpertStore {
        let store = ExpertStore(service: MockExpertService(), reminders: reminders ?? SpyReminders(), now: { clock.date }, calendar: calendar)
        await store.load()
        return store
    }

    @Test func acceptingASessionSchedulesAReminderAndCancellingRemovesIt() async throws {
        let spy = SpyReminders()
        let store = await clockStore(TestClock(now), reminders: spy)
        let lina = store.expert(id: ExpertStore.demoCoachID)!
        let booking = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "")
        #expect(spy.scheduled.isEmpty, "A request has no reminder until it is accepted")

        try await store.respond(to: booking, accept: true)
        #expect(spy.scheduled == [booking.id])

        try await store.cancel(store.bookings[0])
        #expect(spy.cancelled == [booking.id])
    }

    @Test func decliningAndReschedulingRemoveTheOldReminder() async throws {
        let spy = SpyReminders()
        let store = await clockStore(TestClock(now), reminders: spy)
        let lina = store.expert(id: ExpertStore.demoCoachID)!
        let first = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "")
        try await store.respond(to: first, accept: false)
        #expect(spy.cancelled == [first.id])

        let second = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "")
        try await store.reschedule(second, to: slot(hour: 17, on: tomorrow))
        #expect(spy.cancelled == [first.id, second.id])
    }

    @Test func aFinishedSessionCanBeReviewedOnceAndMovesTheExpertsRating() async throws {
        let clock = TestClock(now)
        let store = await clockStore(clock)
        let lina = store.expert(id: ExpertStore.demoCoachID)!
        let booking = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "")
        try await store.respond(to: booking, accept: true)
        #expect(store.pastSessions.isEmpty)
        await expectReviewFailure(.notFinished) { try await store.review(booking, rating: 5, text: "") }

        clock.date = slot(hour: 17, on: tomorrow)
        #expect(store.pastSessions.map(\.id) == [booking.id])
        await expectReviewFailure(.invalidRating) { try await store.review(booking, rating: 6, text: "") }

        let before = store.expert(id: lina.id)!
        try await store.review(booking, rating: 5, text: "  Great session  ")
        let after = store.expert(id: lina.id)!
        #expect(after.reviewCount == before.reviewCount + 1)
        #expect(after.reviews.first?.text == "Great session")
        #expect(after.reviews.first?.rating == 5)
        #expect(after.rating >= before.rating)
        #expect(store.pastSessions.first?.reviewRating == 5)

        await expectReviewFailure(.alreadyReviewed) { try await store.review(booking, rating: 4, text: "") }
    }

    @Test func anUnansweredRequestCannotBeReviewed() async throws {
        let clock = TestClock(now)
        let store = await clockStore(clock)
        let lina = store.expert(id: ExpertStore.demoCoachID)!
        let booking = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "")
        clock.date = slot(hour: 17, on: tomorrow)

        #expect(store.pastSessions.isEmpty)
        await expectReviewFailure(.notFinished) { try await store.review(booking, rating: 5, text: "") }
    }

    @Test func sampleServiceCanIncludeFinishedSessionsForTheDemo() async {
        let store = ExpertStore(service: MockExpertService(includesPastSessions: true))
        await store.load()
        #expect(store.pastSessions.count == 2)
        #expect(store.upcomingBookings.isEmpty)
    }

    @Test func aBookedSlotCannotBeBookedAgain() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: "expert-lina")!
        let start = slot(hour: 15, on: tomorrow)
        try await store.book(lina, start: start, mode: .inPerson, note: "")

        await expectBookingFailure(.slotUnavailable) { try await store.book(lina, start: start, mode: .inPerson, note: "") }
        #expect(store.bookings.count == 1)
    }

    @Test func busyAndPastSlotsCannotBeBooked() async {
        let store = await loadedStore()
        let lina = store.expert(id: "expert-lina")!

        await expectBookingFailure(.slotUnavailable) { try await store.book(lina, start: slot(hour: 12, on: tomorrow), mode: .inPerson, note: "") }
        await expectBookingFailure(.slotUnavailable) { try await store.book(lina, start: slot(hour: 8, on: now), mode: .inPerson, note: "") }
        #expect(store.bookings.isEmpty)
    }

    /// Every session is in person: online video sessions can't be booked with anyone.
    @Test func everySessionIsInPerson() async {
        let store = await loadedStore()
        #expect(store.experts(of: .fitnessCoach, matching: "", filters: []).allSatisfy { $0.modes == [.inPerson] })
        let jassim = store.expert(id: "expert-jassim")!

        await expectBookingFailure(.modeNotOffered) { try await store.book(jassim, start: slot(hour: 15, on: tomorrow), mode: .online, note: "") }
    }

    @Test func aFailedSaveIsNotAddedToTheBookings() async {
        let store = await loadedStore(service: SaveFailingExpertService())
        let lina = store.expert(id: "expert-lina")!

        do {
            _ = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "")
            Issue.record("The save should have failed")
        } catch {
            #expect(error is SaveFailingExpertService.SaveError)
        }
        #expect(store.bookings.isEmpty)
    }

    // MARK: Upcoming sessions, cancelling and the booking limit

    @Test func cancellingRemovesTheSessionAndFreesTheSlot() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: "expert-lina")!
        let start = slot(hour: 15, on: tomorrow)
        let booking = try await store.book(lina, start: start, mode: .inPerson, note: "")
        #expect(store.upcomingBookings == [booking])

        try await store.cancel(booking)

        #expect(store.upcomingBookings.isEmpty)
        #expect(store.timeSlots(for: lina, on: tomorrow).first { $0.start == start }?.isAvailable == true)
        // The freed hour can be booked again.
        try await store.book(lina, start: start, mode: .inPerson, note: "")
    }

    @Test func aSessionThatHasStartedCannotBeCancelled() async throws {
        let clock = TestClock(now)
        let store = ExpertStore(service: MockExpertService(), now: { clock.date }, calendar: calendar)
        await store.load()
        let lina = store.expert(id: "expert-lina")!
        let booking = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "")

        clock.date = slot(hour: 15, on: tomorrow).addingTimeInterval(60)

        await expectBookingFailure(.alreadyStarted) { try await store.cancel(booking) }
        #expect(store.bookings == [booking])
        #expect(store.upcomingBookings.isEmpty, "A started session is no longer upcoming")
    }

    @Test func theMemberCannotBeInTwoSessionsAtOnce() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: "expert-lina")!
        let yousef = store.expert(id: "expert-yousef")!
        let start = slot(hour: 15, on: tomorrow)
        try await store.book(lina, start: start, mode: .inPerson, note: "")

        // Yousef is free at 15:00, but the member is already with Lina then.
        let slot = store.timeSlots(for: yousef, on: tomorrow).first { $0.start == start }
        #expect(slot?.isOpen == true)
        #expect(slot?.restriction == .memberConflict)
        #expect(slot?.isAvailable == false)
        await expectBookingFailure(.memberConflict) { try await store.book(yousef, start: start, mode: .inPerson, note: "") }
    }

    // MARK: Booking rules (member side)

    private var day3: Date { calendar.date(byAdding: .day, value: 3, to: now)! }

    @Test func twoUpcomingSessionsWithOneExpertAreAllowed() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: "expert-lina")!
        try await store.book(lina, start: slot(hour: 16, on: tomorrow), mode: .inPerson, note: "")
        try await store.book(lina, start: slot(hour: 16, on: dayAfterTomorrow), mode: .inPerson, note: "")

        #expect(store.upcomingBookings(for: lina.id).count == 2)
    }

    @Test func aThirdUpcomingSessionWithTheSameExpertIsRefused() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: "expert-lina")!
        try await store.book(lina, start: slot(hour: 16, on: tomorrow), mode: .inPerson, note: "")
        try await store.book(lina, start: slot(hour: 16, on: dayAfterTomorrow), mode: .inPerson, note: "")

        await expectBookingFailure(.expertLimitReached) { try await store.book(lina, start: slot(hour: 16, on: day3), mode: .inPerson, note: "") }
        #expect(store.blockingReason(for: lina) == .expertLimitReached)
        #expect(store.timeSlots(for: lina, on: day3).filter(\.isOpen).allSatisfy { !$0.isAvailable })
        #expect(store.upcomingBookings(for: lina.id).count == 2)
    }

    @Test func everyExpertHasItsOwnLimitAndThereIsNoGlobalLimit() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: "expert-lina")!
        let yousef = store.expert(id: "expert-yousef")!
        let jassim = store.expert(id: "expert-jassim")!
        let reem = store.expert(id: "expert-reem")!
        // Two with each of three experts, at different times so none overlap, then a fourth expert.
        try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "")
        try await store.book(lina, start: slot(hour: 15, on: dayAfterTomorrow), mode: .inPerson, note: "")
        try await store.book(yousef, start: slot(hour: 10, on: tomorrow), mode: .inPerson, note: "")
        try await store.book(yousef, start: slot(hour: 10, on: dayAfterTomorrow), mode: .inPerson, note: "")
        try await store.book(jassim, start: slot(hour: 11, on: tomorrow), mode: .inPerson, note: "")
        try await store.book(jassim, start: slot(hour: 11, on: dayAfterTomorrow), mode: .inPerson, note: "")
        try await store.book(reem, start: slot(hour: 16, on: tomorrow), mode: .inPerson, note: "")

        #expect(store.countingBookings.count == 7, "More than four sessions, with more than two experts")
        #expect(store.blockingReason(for: reem) == nil)
    }

    @Test func aMemberCannotBookTheSameExpertTwiceOnOneDay() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: "expert-lina")!
        try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "")

        // Even an hour that is back to back with the first.
        await expectBookingFailure(.dailyLimitReached) { try await store.book(lina, start: slot(hour: 16, on: tomorrow), mode: .inPerson, note: "") }
        await expectBookingFailure(.dailyLimitReached) { try await store.book(lina, start: slot(hour: 20, on: tomorrow), mode: .inPerson, note: "") }
        #expect(store.hasSession(with: lina, on: tomorrow))
        // Another day is fine, and so is another expert on the same day.
        try await store.book(lina, start: slot(hour: 15, on: dayAfterTomorrow), mode: .inPerson, note: "")
        try await store.book(store.expert(id: "expert-yousef")!, start: slot(hour: 9, on: tomorrow), mode: .inPerson, note: "")
    }

    @Test func overlappingSessionsWithDifferentExpertsAreRefused() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: "expert-lina")!
        let yousef = store.expert(id: "expert-yousef")!
        try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "")

        await expectBookingFailure(.memberConflict) { try await store.book(yousef, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "") }
    }

    @Test func overlapIsRealIntervalIntersection() {
        let tenAM = Booking(expertID: "a", start: slot(hour: 10, on: tomorrow), minutes: 90, mode: .inPerson, price: 0, note: "")
        let eleven = Booking(expertID: "b", start: slot(hour: 11, on: tomorrow), minutes: 60, mode: .inPerson, price: 0, note: "")
        let noon = Booking(expertID: "b", start: slot(hour: 12, on: tomorrow), minutes: 60, mode: .inPerson, price: 0, note: "")

        #expect(tenAM.overlaps(eleven), "10:00–11:30 overlaps 11:00–12:00")
        #expect(eleven.overlaps(tenAM))
        #expect(!tenAM.overlaps(noon))
        #expect(!eleven.overlaps(noon), "11:00–12:00 and 12:00–13:00 only touch")
    }

    @Test func backToBackSessionsWithDifferentExpertsAreAllowed() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: "expert-lina")!
        let yousef = store.expert(id: "expert-yousef")!
        try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "")

        try await store.book(yousef, start: slot(hour: 16, on: tomorrow), mode: .inPerson, note: "")
        try await store.book(yousef, start: slot(hour: 10, on: dayAfterTomorrow), mode: .inPerson, note: "")
        #expect(store.countingBookings.count == 3)
    }

    @Test func aCompletedSessionStopsCountingTowardTheLimit() async throws {
        let clock = TestClock(now)
        let store = ExpertStore(service: MockExpertService(), now: { clock.date }, calendar: calendar)
        await store.load()
        let lina = store.expert(id: "expert-lina")!
        try await store.book(lina, start: slot(hour: 16, on: tomorrow), mode: .inPerson, note: "")
        try await store.book(lina, start: slot(hour: 16, on: dayAfterTomorrow), mode: .inPerson, note: "")
        #expect(store.blockingReason(for: lina) == .expertLimitReached)

        // Tomorrow's session has ended; the one on the day after is still upcoming.
        clock.date = slot(hour: 17, on: tomorrow).addingTimeInterval(60)

        #expect(store.upcomingBookings(for: lina.id).count == 1)
        #expect(store.blockingReason(for: lina) == nil)
        try await store.book(lina, start: slot(hour: 16, on: day3), mode: .inPerson, note: "")
    }

    @Test func cancelledAndDeclinedSessionsDoNotCount() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: "expert-lina")!
        let first = try await store.book(lina, start: slot(hour: 16, on: tomorrow), mode: .inPerson, note: "")
        let second = try await store.book(lina, start: slot(hour: 16, on: dayAfterTomorrow), mode: .inPerson, note: "")
        #expect(store.blockingReason(for: lina) == .expertLimitReached)

        try await store.cancel(first)
        #expect(store.blockingReason(for: lina) == nil)
        try await store.book(lina, start: slot(hour: 16, on: tomorrow), mode: .inPerson, note: "")
        #expect(store.blockingReason(for: lina) == .expertLimitReached)

        // The coach declines one: it is gone and frees the limit again.
        try await store.respond(to: second, accept: false)
        #expect(store.blockingReason(for: lina) == nil)
        try await store.book(lina, start: slot(hour: 16, on: day3), mode: .inPerson, note: "")
    }

    @Test func pendingRequestsCountSoTheLimitCannotBeSkipped() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: "expert-lina")!
        let first = try await store.book(lina, start: slot(hour: 16, on: tomorrow), mode: .inPerson, note: "")
        try await store.book(lina, start: slot(hour: 16, on: dayAfterTomorrow), mode: .inPerson, note: "")
        #expect(store.bookings.allSatisfy { $0.status == .requested }, "Nothing was accepted yet")

        await expectBookingFailure(.expertLimitReached) { try await store.book(lina, start: slot(hour: 16, on: day3), mode: .inPerson, note: "") }
        // Accepting does not change the count.
        try await store.respond(to: first, accept: true)
        #expect(store.blockingReason(for: lina) == .expertLimitReached)
    }

    // MARK: Availability (expert side)

    @Test func anExpertCannotBeBookedTwiceAtOverlappingTimes() async throws {
        // Another member already holds 15:00–16:30 with Lina; the store loads it from the service.
        let service = MockExpertService()
        let theirs = Booking(expertID: "expert-lina", start: slot(hour: 15, on: tomorrow), minutes: 90, mode: .inPerson, price: 12, note: "")
        try await service.book(theirs)
        let store = await loadedStore(service: service)
        let lina = store.expert(id: "expert-lina")!

        await expectBookingFailure(.slotUnavailable) { try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "") }
        await expectBookingFailure(.slotUnavailable) { try await store.book(lina, start: slot(hour: 16, on: tomorrow), mode: .inPerson, note: "") }
        #expect(store.timeSlots(for: lina, on: tomorrow).first { $0.start == slot(hour: 16, on: tomorrow) }?.isOpen == false)
        #expect(store.timeSlots(for: lina, on: tomorrow).first { $0.start == slot(hour: 17, on: tomorrow) }?.isOpen == true)

        // The service refuses an overlap on its own, so a late request cannot sneak in.
        let late = Booking(expertID: "expert-lina", start: slot(hour: 15, on: tomorrow), minutes: 60, mode: .inPerson, price: 12, note: "")
        await #expect(throws: BookingError.slotUnavailable) { try await service.book(late) }
    }

    @Test func aReservedSlotCannotBeBookedAgain() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: "expert-lina")!
        try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "")

        #expect(store.timeSlots(for: lina, on: tomorrow).first { $0.start == slot(hour: 15, on: tomorrow) }?.isOpen == false)
        await expectBookingFailure(.slotUnavailable) { try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "") }
    }

    @Test func bookingsOutsideTheExpertsWorkingHoursAreRefused() async throws {
        let store = await loadedStore()
        let yousef = store.expert(id: "expert-yousef")!         // no gym
        let wednesday = calendar.component(.weekday, from: tomorrow)

        // Works Wednesdays 10 AM to 2 PM only.
        try await store.setWorkingHours(HourRange(open: 10, close: 14), weekday: wednesday, for: yousef.id)
        var current = store.expert(id: yousef.id)!
        await expectBookingFailure(.slotUnavailable) { try await store.book(current, start: slot(hour: 9, on: tomorrow), mode: .inPerson, note: "") }
        await expectBookingFailure(.slotUnavailable) { try await store.book(current, start: slot(hour: 14, on: tomorrow), mode: .inPerson, note: "") }
        try await store.book(current, start: slot(hour: 11, on: tomorrow), mode: .inPerson, note: "")

        // A different hours on each weekday: Thursday is a day off.
        let thursday = calendar.component(.weekday, from: dayAfterTomorrow)
        try await store.setWorkingHours(nil, weekday: thursday, for: yousef.id)
        current = store.expert(id: yousef.id)!
        #expect(store.timeSlots(for: current, on: dayAfterTomorrow).allSatisfy { !$0.isOpen })
        await expectBookingFailure(.slotUnavailable) { try await store.book(current, start: slot(hour: 11, on: dayAfterTomorrow), mode: .inPerson, note: "") }

        // Changing the hours again opens new times.
        try await store.setWorkingHours(HourRange(open: 15, close: 18), weekday: thursday, for: yousef.id)
        current = store.expert(id: yousef.id)!
        #expect(store.timeSlots(for: current, on: dayAfterTomorrow).filter(\.isOpen).map { calendar.component(.hour, from: $0.start) } == [15, 16, 17])
    }

    @Test func anExpertCanBlockASingleTime() async throws {
        let store = await loadedStore()
        let yousef = store.expert(id: "expert-yousef")!
        let start = slot(hour: 11, on: tomorrow)

        try await store.setSlotUnavailable(true, at: start, for: yousef.id)
        var current = store.expert(id: yousef.id)!
        #expect(store.timeSlots(for: current, on: tomorrow).first { $0.start == start }?.isOpen == false)
        #expect(store.timeSlots(for: current, on: dayAfterTomorrow).first { $0.start == slot(hour: 11, on: dayAfterTomorrow) }?.isOpen == true)
        await expectBookingFailure(.slotUnavailable) { try await store.book(current, start: start, mode: .inPerson, note: "") }

        try await store.setSlotUnavailable(false, at: start, for: yousef.id)
        current = store.expert(id: yousef.id)!
        try await store.book(current, start: start, mode: .inPerson, note: "")
        // A time with a session cannot be blocked.
        try await store.setSlotUnavailable(true, at: start, for: yousef.id)
        #expect(store.expert(id: yousef.id)!.unavailableSlots.isEmpty)
    }

    @Test func aGymCoachIsOnlyBookableWhileTheGymIsOpen() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: "expert-lina")!            // works from FitZone, closed before 1 PM on Fridays
        let jassim = store.expert(id: "expert-jassim")!        // no gym
        let friday = calendar.date(byAdding: .day, value: 3, to: now)!
        #expect(calendar.component(.weekday, from: friday) == 6)

        // 9 AM: Lina is free by her own hours but the gym is closed. Jassim has no gym.
        #expect(store.timeSlots(for: lina, on: friday).first { $0.start == slot(hour: 9, on: friday) }?.isOpen == false)
        await expectBookingFailure(.slotUnavailable) { try await store.book(lina, start: slot(hour: 9, on: friday), mode: .inPerson, note: "") }
        try await store.book(jassim, start: slot(hour: 11, on: friday), mode: .inPerson, note: "")
        // 2 PM: both are open.
        try await store.book(lina, start: slot(hour: 14, on: friday), mode: .inPerson, note: "")
    }

    @Test func gymHoursAndCoachHoursBothApply() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: "expert-lina")!
        let wednesday = calendar.component(.weekday, from: tomorrow)
        func openHours() -> [Int] {
            store.timeSlots(for: store.expert(id: lina.id)!, on: tomorrow).filter(\.isOpen).map { calendar.component(.hour, from: $0.start) }
        }
        #expect(openHours() == [8, 9, 10, 11, 14, 15, 16, 17, 19, 20], "Lina's own hours, minus her switched-off 12, 13 and 18")

        // The gym shortens its Wednesday: slots change at once.
        try await store.setGymHours(HourRange(open: 10, close: 16), weekday: wednesday, for: "gym-fitzone")
        #expect(openHours() == [10, 11, 14, 15])

        // The coach's own hours narrow it further. The gym is not changed.
        try await store.setWorkingHours(HourRange(open: 11, close: 15), weekday: wednesday, for: lina.id)
        #expect(openHours() == [11, 14])
        #expect(store.gyms.first?.openingHours[wednesday] == HourRange(open: 10, close: 16))

        // A closed gym means no bookings at all.
        try await store.setGymHours(nil, weekday: wednesday, for: "gym-fitzone")
        #expect(openHours().isEmpty)
    }

    @Test func theBookingWindowIsConfigurable() async throws {
        let store = ExpertStore(service: MockExpertService(), now: { now }, calendar: calendar, bookingWindowDays: 14)
        await store.load()
        let lina = store.expert(id: "expert-lina")!
        let day10 = calendar.date(byAdding: .day, value: 10, to: now)!
        let day14 = calendar.date(byAdding: .day, value: 14, to: now)!

        #expect(store.bookableDays().count == 14)
        try await store.book(lina, start: slot(hour: 16, on: day10), mode: .inPerson, note: "")
        await expectBookingFailure(.slotUnavailable) { try await store.book(lina, start: slot(hour: 16, on: day14), mode: .inPerson, note: "") }

        // The default stays seven days.
        let standard = await loadedStore()
        await expectBookingFailure(.slotUnavailable) { try await standard.book(standard.expert(id: "expert-lina")!, start: slot(hour: 16, on: day10), mode: .inPerson, note: "") }
    }

    // MARK: Free and paid sessions, repeated requests

    @Test func freeAndPaidSessionsFollowTheSameRules() async throws {
        let store = await loadedStore(service: FreeSessionsExpertService())
        let free = store.expert(id: "expert-lina")!            // free in this service
        let paid = store.expert(id: "expert-yousef")!
        #expect(free.pricePerSession == 0)
        #expect(paid.pricePerSession > 0)

        let freeBooking = try await store.book(free, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "")
        let paidBooking = try await store.book(paid, start: slot(hour: 10, on: tomorrow), mode: .inPerson, note: "")
        #expect(freeBooking.price == 0)
        #expect(paidBooking.price == paid.pricePerSession)

        await expectBookingFailure(.dailyLimitReached) { try await store.book(free, start: slot(hour: 17, on: tomorrow), mode: .inPerson, note: "") }
        await expectBookingFailure(.dailyLimitReached) { try await store.book(paid, start: slot(hour: 17, on: tomorrow), mode: .inPerson, note: "") }
        try await store.book(free, start: slot(hour: 15, on: dayAfterTomorrow), mode: .inPerson, note: "")
        await expectBookingFailure(.expertLimitReached) { try await store.book(free, start: slot(hour: 15, on: day3), mode: .inPerson, note: "") }
    }

    @Test func twoRequestsForTheSameSlotAtOnceCreateOnlyOneBooking() async throws {
        let store = await loadedStore(service: SlowExpertService())
        let lina = store.expert(id: "expert-lina")!
        let start = slot(hour: 15, on: tomorrow)

        let first = Task { try? await store.book(lina, start: start, mode: .inPerson, note: "") }
        let second = Task { try? await store.book(lina, start: start, mode: .inPerson, note: "") }
        let results = await [first.value, second.value]

        #expect(results.compactMap { $0 }.count == 1)
        #expect(store.bookings.count == 1)
    }

    @Test func simultaneousRequestsCannotGoOverTheLimitOrOverlap() async throws {
        let store = await loadedStore(service: SlowExpertService())
        let lina = store.expert(id: "expert-lina")!
        let yousef = store.expert(id: "expert-yousef")!

        // Three different days with Lina at once: only two get in.
        let days = [tomorrow, dayAfterTomorrow, day3]
        let tasks = days.map { day in Task { try? await store.book(lina, start: slot(hour: 16, on: day), mode: .inPerson, note: "") } }
        var saved = 0
        for task in tasks where await task.value != nil { saved += 1 }
        #expect(saved == 2)
        #expect(store.upcomingBookings(for: lina.id).count == 2)

        // Two experts at the same moment on a free day: the member can only attend one.
        let a = Task { try? await store.book(lina, start: slot(hour: 19, on: day3), mode: .inPerson, note: "") }
        let b = Task { try? await store.book(yousef, start: slot(hour: 19, on: day3), mode: .inPerson, note: "") }
        let both = await [a.value, b.value].compactMap { $0 }
        #expect(both.count == 1)
    }

    @Test func aFailedSaveReleasesTheHeldSlot() async throws {
        let store = await loadedStore(service: SaveFailingExpertService())
        let lina = store.expert(id: "expert-lina")!

        await #expect(throws: (any Error).self) { try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "") }
        #expect(store.bookings.isEmpty)
        #expect(store.timeSlots(for: lina, on: tomorrow).first { $0.start == slot(hour: 15, on: tomorrow) }?.isOpen == true, "The old hour is free for the expert again")
    }

    @Test func aFailedCancelKeepsTheSession() async throws {
        let store = await loadedStore(service: CancelFailingExpertService())
        let lina = store.expert(id: "expert-lina")!
        let booking = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "")

        do {
            try await store.cancel(booking)
            Issue.record("The cancel should have failed")
        } catch {
            #expect(error is CancelFailingExpertService.CancelError)
        }
        #expect(store.upcomingBookings == [booking])
    }

    @Test func failedLoadIsReported() async {
        let store = ExpertStore(service: FailingExpertService(), now: { now }, calendar: calendar)
        await store.load()

        #expect(store.hasLoaded)
        #expect(store.didFailToLoad)
        #expect(store.experts.isEmpty)
    }

    /// Runs `action` and checks that it throws the expected booking error.
    private func expectReviewFailure(_ expected: ReviewError, _ action: () async throws -> Void) async {
        do {
            try await action()
            Issue.record("Expected \(expected) but the review was saved")
        } catch let error as ReviewError {
            #expect(error == expected)
        } catch {
            Issue.record("Unexpected error \(error)")
        }
    }

    private func expectBookingFailure(_ expected: BookingError, _ action: () async throws -> Void) async {
        do {
            try await action()
            Issue.record("Expected \(expected) but the booking succeeded")
        } catch let error as BookingError {
            #expect(error == expected)
        } catch {
            Issue.record("Unexpected error \(error)")
        }
    }

    private func slot(hour: Int, on day: Date) -> Date {
        calendar.date(byAdding: .hour, value: hour, to: calendar.startOfDay(for: day))!
    }
}

/// Loads the sample experts but cannot save a booking.
private final class SaveFailingExpertService: ExpertService {
    struct SaveError: Error {}

    func experts() async throws -> [Expert] { SampleExperts.all }
    func book(_ booking: Booking) async throws { throw SaveError() }
    func cancel(_ id: Booking.ID) async throws { throw SaveError() }
}

private final class FailingExpertService: ExpertService {
    struct LoadError: Error {}

    func experts() async throws -> [Expert] { throw LoadError() }
    func book(_ booking: Booking) async throws { throw LoadError() }
    func cancel(_ id: Booking.ID) async throws { throw LoadError() }
}

/// The sample experts, but Lina's sessions are free.
private final class FreeSessionsExpertService: ExpertService {
    private let inner = MockExpertService()

    func experts() async throws -> [Expert] {
        SampleExperts.all.map { expert in
            var expert = expert
            if expert.id == "expert-lina" { expert.pricePerSession = 0 }
            return expert
        }
    }
    func gyms() async throws -> [Gym] { SampleExperts.gyms }
    func book(_ booking: Booking) async throws { try await inner.book(booking) }
    func cancel(_ id: Booking.ID) async throws { try await inner.cancel(id) }
}

/// Saves slowly, so a second request can arrive while the first is still being saved.
private final class SlowExpertService: ExpertService {
    func experts() async throws -> [Expert] { SampleExperts.all }
    func gyms() async throws -> [Gym] { SampleExperts.gyms }
    func book(_ booking: Booking) async throws { try await Task.sleep(for: .milliseconds(50)) }
    func cancel(_ id: Booking.ID) async throws {}
}

/// Saves bookings but cannot cancel them.
private final class CancelFailingExpertService: ExpertService {
    struct CancelError: Error {}

    func experts() async throws -> [Expert] { SampleExperts.all }
    func book(_ booking: Booking) async throws {}
    func cancel(_ id: Booking.ID) async throws { throw CancelError() }
}

/// The sample service with a live feed the test drives. `whileSaving` runs in the middle of an
/// answer or a cancel, like a database update that arrives before the save returns.
private final class LiveFeedExpertService: ExpertService {
    private let inner = MockExpertService()
    private let feed = AsyncStream.makeStream(of: BookingFeed.self)
    var whileSaving: (@MainActor () async -> Void)?

    func experts() async throws -> [Expert] { try await inner.experts() }
    func bookings() async throws -> [Booking] { try await inner.bookings() }
    func book(_ booking: Booking) async throws { try await inner.book(booking) }
    func liveBookings() -> AsyncStream<BookingFeed>? { feed.stream }

    func respond(to id: Booking.ID, status: BookingStatus) async throws {
        try await inner.respond(to: id, status: status)
        await whileSaving?()
    }

    func cancel(_ id: Booking.ID) async throws {
        try await inner.cancel(id)
        await whileSaving?()
    }

    /// Sends a live update without the booking, then waits until the store has applied it.
    @MainActor func drop(_ id: Booking.ID, from store: ExpertStore) async {
        feed.continuation.yield(BookingFeed(
            bookings: store.bookings.filter { $0.id != id },
            declined: store.declinedBookings,
            heldSlots: [],
            accountID: "expert-account"
        ))
        var waited = 0
        while store.bookings.contains(where: { $0.id == id }), waited < 1_000 {
            await Task.yield()
            waited += 1
        }
        #expect(!store.bookings.contains { $0.id == id }, "The store never applied the live update")
    }
}

/// Records which reminders the store asked for.
private final class SpyReminders: SessionReminderScheduling, @unchecked Sendable {
    private(set) var scheduled: [Booking.ID] = []
    private(set) var cancelled: [Booking.ID] = []

    func schedule(for booking: Booking, expertName: String) async { scheduled.append(booking.id) }
    func cancel(_ bookingID: Booking.ID) async { cancelled.append(bookingID) }
}

/// A clock the test can move forward, for rules that depend on the current time.
private final class TestClock {
    var date: Date
    init(_ date: Date) { self.date = date }
}
