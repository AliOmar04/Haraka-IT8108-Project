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

        let femaleArabicOnline = store.experts(of: .fitnessCoach, matching: "", filters: [.female, .arabic, .online])
        #expect(femaleArabicOnline.map(\.id) == ["expert-lina"])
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
        #expect(days.count == ExpertStore.dayCount)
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

        let booking = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .online, note: "  Knee pain on the left  ")

        #expect(booking.price == 12)
        #expect(booking.minutes == 60)
        #expect(booking.note == "Knee pain on the left")
        #expect(store.bookings(for: lina.id) == [booking])
    }

    @Test func aNewBookingIsARequestUntilTheExpertAnswers() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: ExpertStore.demoCoachID)!
        let booking = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .online, note: "")

        #expect(booking.status == .requested)
        #expect(store.requests(for: lina.id) == [booking])
        #expect(store.confirmedSessions(for: lina.id).isEmpty)
    }

    @Test func acceptingARequestConfirmsTheSession() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: ExpertStore.demoCoachID)!
        let booking = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .online, note: "")

        try await store.respond(to: booking, accept: true)

        #expect(store.requests(for: lina.id).isEmpty)
        #expect(store.confirmedSessions(for: lina.id).map(\.id) == [booking.id])
        #expect(store.declinedBookings.isEmpty)
    }

    @Test func decliningARequestFreesTheHourAndTellsTheMember() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: ExpertStore.demoCoachID)!
        let start = slot(hour: 15, on: tomorrow)
        let booking = try await store.book(lina, start: start, mode: .online, note: "")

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
        let booking = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .online, note: "")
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
        let booking = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .online, note: "")

        try await store.cancelAsExpert(booking)

        #expect(store.bookings.count == 1, "A waiting request is answered with Decline, not Cancel")
    }

    @Test func anAnsweredRequestCannotBeAnsweredAgain() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: ExpertStore.demoCoachID)!
        let booking = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .online, note: "")
        try await store.respond(to: booking, accept: true)

        try await store.respond(to: booking, accept: false)

        #expect(store.confirmedSessions(for: lina.id).count == 1)
        #expect(store.declinedBookings.isEmpty)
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
        let booking = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .online, note: "Knee")
        try await store.respond(to: booking, accept: true)
        let old = store.bookings[0]

        let moved = try await store.reschedule(old, to: slot(hour: 16, on: tomorrow))

        #expect(store.bookings.count == 1)
        #expect(moved.start == slot(hour: 16, on: tomorrow))
        #expect(moved.status == .requested)
        #expect(moved.note == "Knee")
        #expect(store.timeSlots(for: lina, on: tomorrow).first { $0.start == slot(hour: 15, on: tomorrow) }?.isAvailable == true)
    }

    @Test func reschedulingFollowsTheTwoHoursInARowRule() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: ExpertStore.demoCoachID)!
        let first = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .online, note: "")
        let second = try await store.book(lina, start: slot(hour: 16, on: tomorrow), mode: .online, note: "")

        // The second hour cannot jump away from the first.
        await expectBookingFailure(.notBackToBack) { try await store.reschedule(second, to: slot(hour: 19, on: tomorrow)) }
        // It can move to the hour on the other side of the first one.
        let moved = try await store.reschedule(second, to: slot(hour: 14, on: tomorrow))
        #expect(moved.start == slot(hour: 14, on: tomorrow))
        #expect(store.bookings.map(\.start) == [slot(hour: 14, on: tomorrow), first.start])
    }

    @Test func aSessionCannotBeMovedToItsOwnHourOrABusyOne() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: ExpertStore.demoCoachID)!
        let booking = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .online, note: "")

        await expectBookingFailure(.slotUnavailable) { try await store.reschedule(booking, to: booking.start) }
        await expectBookingFailure(.slotUnavailable) { try await store.reschedule(booking, to: slot(hour: 12, on: tomorrow)) }
        #expect(store.bookings == [booking])
    }

    // MARK: Reminders and reviews

    private func clockStore(_ clock: TestClock, reminders: SpyReminders = SpyReminders()) async -> ExpertStore {
        let store = ExpertStore(service: MockExpertService(), reminders: reminders, now: { clock.date }, calendar: calendar)
        await store.load()
        return store
    }

    @Test func acceptingASessionSchedulesAReminderAndCancellingRemovesIt() async throws {
        let spy = SpyReminders()
        let store = await clockStore(TestClock(now), reminders: spy)
        let lina = store.expert(id: ExpertStore.demoCoachID)!
        let booking = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .online, note: "")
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
        let first = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .online, note: "")
        try await store.respond(to: first, accept: false)
        #expect(spy.cancelled == [first.id])

        let second = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .online, note: "")
        try await store.reschedule(second, to: slot(hour: 17, on: tomorrow))
        #expect(spy.cancelled == [first.id, second.id])
    }

    @Test func aFinishedSessionCanBeReviewedOnceAndMovesTheExpertsRating() async throws {
        let clock = TestClock(now)
        let store = await clockStore(clock)
        let lina = store.expert(id: ExpertStore.demoCoachID)!
        let booking = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .online, note: "")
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
        let booking = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .online, note: "")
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
        try await store.book(lina, start: start, mode: .online, note: "")

        await expectBookingFailure(.slotUnavailable) { try await store.book(lina, start: start, mode: .inPerson, note: "") }
        #expect(store.bookings.count == 1)
    }

    @Test func busyAndPastSlotsCannotBeBooked() async {
        let store = await loadedStore()
        let lina = store.expert(id: "expert-lina")!

        await expectBookingFailure(.slotUnavailable) { try await store.book(lina, start: slot(hour: 12, on: tomorrow), mode: .online, note: "") }
        await expectBookingFailure(.slotUnavailable) { try await store.book(lina, start: slot(hour: 8, on: now), mode: .online, note: "") }
        #expect(store.bookings.isEmpty)
    }

    @Test func sessionTypeMustBeOffered() async {
        let store = await loadedStore()
        let jassim = store.expert(id: "expert-jassim")!   // online only

        await expectBookingFailure(.modeNotOffered) { try await store.book(jassim, start: slot(hour: 15, on: tomorrow), mode: .inPerson, note: "") }
    }

    @Test func aFailedSaveIsNotAddedToTheBookings() async {
        let store = await loadedStore(service: SaveFailingExpertService())
        let lina = store.expert(id: "expert-lina")!

        do {
            _ = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .online, note: "")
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
        let booking = try await store.book(lina, start: start, mode: .online, note: "")
        #expect(store.upcomingBookings == [booking])

        try await store.cancel(booking)

        #expect(store.upcomingBookings.isEmpty)
        #expect(store.timeSlots(for: lina, on: tomorrow).first { $0.start == start }?.isAvailable == true)
        // The freed hour can be booked again.
        try await store.book(lina, start: start, mode: .online, note: "")
    }

    @Test func aSessionThatHasStartedCannotBeCancelled() async throws {
        let clock = TestClock(now)
        let store = ExpertStore(service: MockExpertService(), now: { clock.date }, calendar: calendar)
        await store.load()
        let lina = store.expert(id: "expert-lina")!
        let booking = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .online, note: "")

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
        try await store.book(lina, start: start, mode: .online, note: "")

        // Yousef is free at 15:00, but the member is already with Lina then.
        #expect(store.timeSlots(for: yousef, on: tomorrow).first { $0.start == start }?.isAvailable == false)
        await expectBookingFailure(.slotUnavailable) { try await store.book(yousef, start: start, mode: .online, note: "") }
    }

    @Test func aMemberCanBookTwoHoursInARowWithOneExpertAndNoMore() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: "expert-lina")!
        try await store.book(lina, start: slot(hour: 16, on: tomorrow), mode: .online, note: "")
        try await store.book(lina, start: slot(hour: 17, on: tomorrow), mode: .online, note: "")

        // A third hour with the same expert is refused, next to the others or not.
        await expectBookingFailure(.expertLimitReached) { try await store.book(lina, start: slot(hour: 18, on: tomorrow), mode: .online, note: "") }
        await expectBookingFailure(.expertLimitReached) { try await store.book(lina, start: slot(hour: 10, on: tomorrow), mode: .online, note: "") }
        #expect(store.timeSlots(for: lina, on: tomorrow).allSatisfy { !$0.isAvailable })
    }

    @Test func theSecondHourMustBeRightBesideTheFirst() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: "expert-lina")!
        try await store.book(lina, start: slot(hour: 16, on: tomorrow), mode: .online, note: "")

        // Only 15:00 and 17:00 are next to 16:00.
        let open = store.timeSlots(for: lina, on: tomorrow).filter(\.isAvailable).map { calendar.component(.hour, from: $0.start) }
        #expect(open == [15, 17])
        await expectBookingFailure(.notBackToBack) { try await store.book(lina, start: slot(hour: 19, on: tomorrow), mode: .online, note: "") }
        // The next day is not "in a row" either.
        await expectBookingFailure(.notBackToBack) { try await store.book(lina, start: slot(hour: 16, on: dayAfterTomorrow), mode: .online, note: "") }
        // The hour before works.
        try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .online, note: "")
    }

    @Test func aMemberCanHaveTwoExpertsButNotThree() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: "expert-lina")!
        let yousef = store.expert(id: "expert-yousef")!
        let third = store.experts.first { $0.id != lina.id && $0.id != yousef.id }!
        try await store.book(lina, start: slot(hour: 16, on: tomorrow), mode: .online, note: "")
        try await store.book(lina, start: slot(hour: 17, on: tomorrow), mode: .online, note: "")
        // Two hours with another expert at different times is fine.
        try await store.book(yousef, start: slot(hour: 9, on: tomorrow), mode: .online, note: "")
        try await store.book(yousef, start: slot(hour: 10, on: tomorrow), mode: .online, note: "")
        #expect(store.upcomingBookings.count == ExpertStore.maxUpcomingBookings)

        // A third expert is refused, at any time.
        await expectBookingFailure(.tooManyExperts) { try await store.book(third, start: slot(hour: 14, on: tomorrow), mode: .online, note: "") }
        #expect(store.blockingReason(for: third) == .tooManyExperts)
    }

    @Test func aThirdExpertIsRefusedEvenWithOneHourEach() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: "expert-lina")!
        let yousef = store.expert(id: "expert-yousef")!
        let third = store.experts.first { $0.id != lina.id && $0.id != yousef.id }!
        try await store.book(lina, start: slot(hour: 16, on: tomorrow), mode: .online, note: "")
        try await store.book(yousef, start: slot(hour: 9, on: tomorrow), mode: .online, note: "")

        await expectBookingFailure(.tooManyExperts) { try await store.book(third, start: slot(hour: 14, on: tomorrow), mode: .online, note: "") }
    }

    @Test func cancellingFreesARoomForAnotherExpert() async throws {
        let store = await loadedStore()
        let lina = store.expert(id: "expert-lina")!
        let yousef = store.expert(id: "expert-yousef")!
        let third = store.experts.first { $0.id != lina.id && $0.id != yousef.id }!
        let first = try await store.book(lina, start: slot(hour: 16, on: tomorrow), mode: .online, note: "")
        try await store.book(yousef, start: slot(hour: 9, on: tomorrow), mode: .online, note: "")

        try await store.cancel(first)

        #expect(store.blockingReason(for: third) == nil)
        try await store.book(third, start: slot(hour: 14, on: tomorrow), mode: .online, note: "")
    }

    @Test func pastSessionsDoNotCountTowardTheLimits() async throws {
        let clock = TestClock(now)
        let store = ExpertStore(service: MockExpertService(), now: { clock.date }, calendar: calendar)
        await store.load()
        let lina = store.expert(id: "expert-lina")!
        try await store.book(lina, start: slot(hour: 16, on: tomorrow), mode: .online, note: "")
        try await store.book(lina, start: slot(hour: 17, on: tomorrow), mode: .online, note: "")
        #expect(store.blockingReason(for: lina) == .expertLimitReached)

        // The day after tomorrow, both sessions are in the past.
        clock.date = calendar.date(byAdding: .day, value: 2, to: now)!

        #expect(store.upcomingBookings.isEmpty)
        #expect(store.blockingReason(for: lina) == nil)
    }

    @Test func aFailedCancelKeepsTheSession() async throws {
        let store = await loadedStore(service: CancelFailingExpertService())
        let lina = store.expert(id: "expert-lina")!
        let booking = try await store.book(lina, start: slot(hour: 15, on: tomorrow), mode: .online, note: "")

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

/// Saves bookings but cannot cancel them.
private final class CancelFailingExpertService: ExpertService {
    struct CancelError: Error {}

    func experts() async throws -> [Expert] { SampleExperts.all }
    func book(_ booking: Booking) async throws {}
    func cancel(_ id: Booking.ID) async throws { throw CancelError() }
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
