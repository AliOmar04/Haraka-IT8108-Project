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

    @Test func failedLoadIsReported() async {
        let store = ExpertStore(service: FailingExpertService(), now: { now }, calendar: calendar)
        await store.load()

        #expect(store.hasLoaded)
        #expect(store.didFailToLoad)
        #expect(store.experts.isEmpty)
    }

    /// Runs `action` and checks that it throws the expected booking error.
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
}

private final class FailingExpertService: ExpertService {
    struct LoadError: Error {}

    func experts() async throws -> [Expert] { throw LoadError() }
    func book(_ booking: Booking) async throws { throw LoadError() }
}
