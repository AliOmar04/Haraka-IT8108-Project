# Development log: booking and availability changes (F14, F15)

Branch: `feature/booking-rules-v2` (not merged into `develop`).

## What changed
- **Booking rules per expert.** Replaced the old global rules (4 upcoming sessions in total, 2 experts at most, second hour back-to-back only) with: 2 upcoming sessions and 1 per day with each expert, no global limit, no limit on the number of experts, and no overlapping sessions for the member. Requested and confirmed sessions count; completed, cancelled and declined do not.
- **Overlap.** Sessions are compared by real time intersection (`Booking.overlaps`), so back-to-back is allowed.
- **Duplicates and simultaneous taps.** `book` and `reschedule` hold the session in the store before saving and release it if saving fails, so a second request is checked against it.
- **Availability.** `Expert` gained working hours per weekday, single unavailable slots and an optional gym. `Gym` has opening hours per weekday. A slot is open only if the booking window, the expert's hours, the gym's hours (if any), the expert's switched-off hours and blocked times, and the expert's existing sessions all allow it.
- **Booking window.** `ExpertStore(bookingWindowDays:)`, default 7.
- **UI.** The Book Session sheet shows only open times and explains refusals. The Schedule tab has working days, available hours and "Block a single time" (`ExpertAvailabilityCard`). Admin Overview has a Gyms card that opens Gym operating hours (`GymHoursView`).
- **Service.** `ExpertService` gained `gyms()`, `saveAvailability(of:)` and `saveGym(_:)` with default implementations. The mock refuses overlapping bookings with one expert.

## Not changed
- Hourly grid, 8 AM to 9 PM.
- Free and paid display. No payments, packages, subscriptions or credits.
- The mock architecture. No Firebase was added.

## Known limits
- The mock cannot see other app instances. Production must enforce conflicts server-side with an atomic transaction or equivalent (see the README, Booking and availability).

## Tests
- Unit tests in `ExpertTests` cover each rule, availability, gym hours, the booking window, free and paid sessions and simultaneous requests.
- UI tests: same-day refusal, locked hours and coach cancel, closed hours, reschedule, and the admin closing and reopening a gym day.
