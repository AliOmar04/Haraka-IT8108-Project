@preconcurrency import FirebaseFirestore
import FirebaseAuth
import Foundation

/// Bookings and expert availability in Firestore (Feature 14), so a member's request reaches the
/// expert's phone and the expert's answer reaches the member's, with a notification each way.
///
/// Layout in the database:
/// - `bookings/{bookingID}`: a `Booking`, with `memberID` and `memberName`. A member reads their own;
///   coach and advisor accounts read the ones booked with their expert.
/// - `bookingSlots/{expertID}_{start}`: holds one expert hour while a booking is waiting or confirmed
///   (`expertID`, `start`, `minutes`, `bookingID`; no personal details). It is created in the same
///   transaction as the booking and can't be overwritten, so two members, even on two phones booking
///   at the same moment, can never hold the same hour.
/// - `expertProfiles/{expertID}`: what the expert changed on their Schedule tab: `workingHours`
///   (weekday → `open`/`close`), `busyHours`, `unavailableSlots`, what they wrote about themselves
///   (`specialties`, `languages`, `price`, `years`, `modes`, `bio`), and members' `reviews`.
///   An expert's gender is read from their account (`users/{uid}` `gender`), so what they pick in
///   Edit Profile shows everywhere; an older profile's `isFemale: true` counts only when it is missing.
/// - Members' genders, for the expert's booking requests, are read from `users/{memberID}` too.
/// - `gyms/{gymID}`: a gym's opening hours, when an admin changed them.
///
/// The experts are the coach and advisor accounts in `users`. The expert id is the account id, and an
/// expert is listed once an admin approved them (`verification` is "approved", Feature 15). The sample
/// experts are not listed for a real account, because nobody would answer a booking with them.
/// When nobody is signed in with Firebase (the Debug role picker), everything stays on this phone,
/// as before.
///
/// The member's own limits (2 upcoming and 1 a day per expert, no overlaps) are checked by
/// `ExpertStore` against the member's bookings, which this service keeps in sync across their phones.
final class FirestoreExpertService: ExpertService {
    private let sample: MockExpertService
    private let accountID: () -> String
    private let accountName: () -> String
    /// The expert the signed-in account is, or nil for a member.
    private let expertID: () -> Expert.ID?
    private let notifier: any NotificationSending
    private let now: () -> Date
    private let timeout: Duration

    private var database: Firestore { .firestore() }
    private var isSignedIn: Bool { Auth.auth().currentUser != nil }
    private var bookingsCollection: CollectionReference { database.collection("bookings") }
    private var slotsCollection: CollectionReference { database.collection("bookingSlots") }
    private var profilesCollection: CollectionReference { database.collection("expertProfiles") }
    private var gymsCollection: CollectionReference { database.collection("gyms") }

    private static let errorDomain = "FirestoreExpertService"
    private static let slotTakenCode = 1

    init(
        sample: MockExpertService = MockExpertService(includesPastSessions: true),
        accountID: @escaping () -> String,
        accountName: @escaping () -> String,
        expertID: @escaping () -> Expert.ID?,
        notifier: any NotificationSending = FirestoreNotificationSender(),
        now: @escaping () -> Date = { .now },
        timeout: Duration = FirebaseSessionService.timeout
    ) {
        self.sample = sample
        self.accountID = accountID
        self.accountName = accountName
        self.expertID = expertID
        self.notifier = notifier
        self.now = now
        self.timeout = timeout
    }

    // MARK: Experts and gyms

    func experts() async throws -> [Expert] {
        guard isSignedIn else { return try await sample.experts() }
        let accounts = database.collection("users")
            .whereField("role", in: [UserRole.coach.rawValue, UserRole.advisor.rawValue]).limit(to: 100)
        let details = profilesCollection
        let (users, profiles) = try await withDeadline(timeout) {
            async let users = accounts.getDocuments()
            async let profiles = details.getDocuments()
            return try await (users, profiles)
        }
        let saved = Dictionary(profiles.documents.map { ($0.documentID, $0.data()) }) { first, _ in first }
        return users.documents
            .compactMap { Self.expert(id: $0.documentID, user: $0.data()) }
            .map { expert in saved[expert.id].map { Self.apply($0, to: expert) } ?? expert }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// A coach or advisor account as an expert, before what they saved on their profile. Nil for
    /// anyone else.
    static func expert(id: String, user: [String: Any]) -> Expert? {
        guard let name = user["name"] as? String, !name.isEmpty else { return nil }
        let kind: ExpertKind
        switch (user["role"] as? String).flatMap(UserRole.init(rawValue:)) {
        case .coach: kind = .fitnessCoach
        case .advisor: kind = .nutritionAdvisor
        default: return nil
        }
        return Expert(
            id: id, name: name, kind: kind, isVerified: user["verification"] as? String == "approved",
            gender: Gender(field: user["gender"]), specialties: [], languages: [], levels: Set(ProgramLevel.allCases), modes: [.inPerson],
            pricePerSession: 0, rating: 0, reviewCount: 0, yearsExperience: 0, clientCount: 0,
            credentials: [], bio: "", reviews: [], busyHours: []
        )
    }

    func saveDetails(of expert: Expert) async throws {
        guard isSignedIn else { return try await sample.saveDetails(of: expert) }
        let fields: [String: Any] = [
            "specialties": expert.specialties,
            "languages": expert.languages,
            "price": expert.pricePerSession,
            "years": expert.yearsExperience,
            "modes": expert.modes.map(\.rawValue).sorted(),
            "bio": expert.bio,
        ]
        try await withDeadline(timeout) { try await self.profilesCollection.document(expert.id).setData(fields, merge: true) }
    }

    func gyms() async throws -> [Gym] {
        let gyms = try await sample.gyms()
        guard isSignedIn else { return gyms }
        let snapshot = try await withDeadline(timeout) { try await self.gymsCollection.getDocuments() }
        let saved = Dictionary(snapshot.documents.map { ($0.documentID, $0.data()) }) { first, _ in first }
        return gyms.map { gym in
            guard let hours = saved[gym.id]?["openingHours"] as? [String: Any] else { return gym }
            var changed = gym
            changed.openingHours = Self.hours(from: hours)
            return changed
        }
    }

    func saveAvailability(of expert: Expert) async throws {
        guard isSignedIn else { return try await sample.saveAvailability(of: expert) }
        let fields: [String: Any] = [
            "workingHours": Self.fields(for: expert.workingHours),
            "busyHours": expert.busyHours.sorted(),
            "unavailableSlots": expert.unavailableSlots.sorted().map(Timestamp.init(date:)),
        ]
        try await withDeadline(timeout) { try await self.profilesCollection.document(expert.id).setData(fields, merge: true) }
    }

    func setBusyHours(_ hours: Set<Int>, for expertID: Expert.ID) async throws {
        guard isSignedIn else { return try await sample.setBusyHours(hours, for: expertID) }
        try await withDeadline(timeout) {
            try await self.profilesCollection.document(expertID).setData(["busyHours": hours.sorted()], merge: true)
        }
    }

    func saveGym(_ gym: Gym) async throws {
        guard isSignedIn else { return try await sample.saveGym(gym) }
        try await withDeadline(timeout) {
            try await self.gymsCollection.document(gym.id).setData(["openingHours": Self.fields(for: gym.openingHours)], merge: true)
        }
    }

    // MARK: Bookings

    /// The member's bookings, or the expert's when a coach or advisor is signed in.
    private var ownBookings: Query {
        if let expertID = expertID() {
            bookingsCollection.whereField("expertID", isEqualTo: expertID)
        } else {
            bookingsCollection.whereField("memberID", isEqualTo: accountID())
        }
    }

    func bookings() async throws -> [Booking] {
        guard isSignedIn else { return try await sample.bookings() }
        let snapshot = try await withDeadline(timeout) { try await self.ownBookings.getDocuments() }
        return snapshot.documents.compactMap { try? $0.data(as: Booking.self) }.filter { $0.status != .declined }
    }

    func liveBookings() -> AsyncStream<BookingFeed>? {
        guard isSignedIn else { return nil }
        let account = accountID()
        let isExpert = expertID() != nil
        let bookingsQuery = ownBookings
        // Holds from today on: enough to grey out every time a member can still pick.
        let today = Calendar.current.startOfDay(for: now())
        let slotsQuery = slotsCollection.whereField("start", isGreaterThanOrEqualTo: Timestamp(date: today))
        return AsyncStream { continuation in
            var bookings: [Booking]?
            var holds: [SlotHold]?
            func send() {
                guard let bookings, let holds else { return }
                // An expert doesn't need declined requests; a member sees them until dismissed.
                let declined = isExpert ? [] : bookings.filter { $0.status == .declined }
                continuation.yield(BookingFeed(
                    bookings: bookings.filter { $0.status != .declined },
                    declined: declined,
                    heldSlots: holds,
                    accountID: account
                ))
            }
            let bookingsListener = bookingsQuery.addSnapshotListener { snapshot, _ in
                guard let snapshot else { return }
                bookings = snapshot.documents.compactMap { try? $0.data(as: Booking.self) }
                send()
            }
            let slotsListener = slotsQuery.addSnapshotListener { snapshot, _ in
                guard let snapshot else { return }
                holds = snapshot.documents.compactMap(Self.hold(from:))
                send()
            }
            continuation.onTermination = { _ in
                bookingsListener.remove()
                slotsListener.remove()
            }
        }
    }

    func book(_ booking: Booking) async throws {
        guard isSignedIn else { return try await sample.book(booking) }
        var booking = booking
        booking.memberID = accountID()
        booking.memberName = accountName()
        let fields = try Firestore.Encoder().encode(booking)
        let hold: [String: Any] = [
            "expertID": booking.expertID,
            "start": Timestamp(date: booking.start),
            "minutes": booking.minutes,
            "bookingID": booking.id.uuidString,
        ]
        let slot = slotsCollection.document(Self.slotID(expertID: booking.expertID, start: booking.start))
        let reference = bookingsCollection.document(booking.id.uuidString)

        do {
            try await withDeadline(timeout) { [database] in
                _ = try await database.runTransaction { transaction, errorPointer -> Any? in
                    do {
                        // Someone else holds this hour (the rules also refuse to overwrite a hold).
                        if try transaction.getDocument(slot).exists {
                            errorPointer?.pointee = NSError(domain: Self.errorDomain, code: Self.slotTakenCode)
                            return nil
                        }
                    } catch {
                        errorPointer?.pointee = error as NSError
                        return nil
                    }
                    transaction.setData(hold, forDocument: slot)
                    transaction.setData(fields, forDocument: reference)
                    return nil
                }
            }
        } catch let error as NSError where error.domain == Self.errorDomain && error.code == Self.slotTakenCode {
            throw BookingError.slotUnavailable
        }

        let name = booking.memberName.isEmpty ? String(localized: "A member") : booking.memberName
        await notifier.send(AppNotification(
            kind: .booking,
            title: String(localized: "New booking request"),
            message: String(localized: "\(name) asked for a session on \(Self.when(booking)). Open Schedule to accept or decline."),
            date: now()
        ), to: .expert(booking.expertID))
    }

    func respond(to id: Booking.ID, status: BookingStatus) async throws {
        guard isSignedIn else { return try await sample.respond(to: id, status: status) }
        guard let booking = try await storedBooking(id) else { return }
        let reference = bookingsCollection.document(id.uuidString)
        let batch = database.batch()
        batch.updateData(["status": status.rawValue], forDocument: reference)
        // A declined request frees the hour for everyone.
        if status == .declined {
            batch.deleteDocument(slotsCollection.document(Self.slotID(expertID: booking.expertID, start: booking.start)))
        }
        try await withDeadline(timeout) { try await batch.commit() }

        // Only the expert answers a request, so the signed-in account is the expert.
        let expert = accountName()
        let notification = status == .confirmed
            ? AppNotification(
                kind: .booking,
                title: String(localized: "Session confirmed"),
                message: String(localized: "\(expert) confirmed your session on \(Self.when(booking))."),
                date: now()
            )
            : AppNotification(
                kind: .booking,
                title: String(localized: "Request declined"),
                message: String(localized: "\(expert) can't take your session on \(Self.when(booking)). Please pick another time."),
                date: now()
            )
        await notifier.send(notification, to: .account(booking.memberID))
    }

    func cancel(_ id: Booking.ID) async throws {
        guard isSignedIn else { return try await sample.cancel(id) }
        guard let booking = try await storedBooking(id) else { return }
        let reference = bookingsCollection.document(id.uuidString)
        let slot = slotsCollection.document(Self.slotID(expertID: booking.expertID, start: booking.start))
        let byMember = booking.memberID == accountID()
        let batch = database.batch()
        batch.deleteDocument(slot)
        if byMember {
            batch.deleteDocument(reference)
        } else {
            // Cancelled by the expert: kept as declined until the member has read it.
            batch.updateData(["status": BookingStatus.declined.rawValue], forDocument: reference)
        }
        try await withDeadline(timeout) { try await batch.commit() }

        if byMember {
            let name = booking.memberName.isEmpty ? String(localized: "A member") : booking.memberName
            await notifier.send(AppNotification(
                kind: .booking,
                title: String(localized: "Session cancelled"),
                message: String(localized: "\(name) cancelled the session on \(Self.when(booking))."),
                date: now()
            ), to: .expert(booking.expertID))
        } else {
            await notifier.send(AppNotification(
                kind: .booking,
                title: String(localized: "Session cancelled"),
                message: String(localized: "\(accountName()) cancelled your session on \(Self.when(booking))."),
                date: now()
            ), to: .account(booking.memberID))
        }
    }

    func dismiss(_ id: Booking.ID) async throws {
        guard isSignedIn else { return }
        try await withDeadline(timeout) { try await self.bookingsCollection.document(id.uuidString).delete() }
    }

    func addReview(_ review: ExpertReview, for expertID: Expert.ID, booking bookingID: Booking.ID) async throws {
        guard isSignedIn else { return try await sample.addReview(review, for: expertID, booking: bookingID) }
        // Other members read it, so it carries the member's name instead of "You".
        var review = review
        review.authorName = accountName()
        let encoded = try Firestore.Encoder().encode(review)
        let batch = database.batch()
        batch.setData(["reviews": FieldValue.arrayUnion([encoded])], forDocument: profilesCollection.document(expertID), merge: true)
        batch.updateData(["reviewRating": review.rating], forDocument: bookingsCollection.document(bookingID.uuidString))
        try await withDeadline(timeout) { try await batch.commit() }
    }

    func genders(of accountIDs: Set<String>) async throws -> [String: Gender] {
        let ids = accountIDs.filter { !$0.isEmpty }.sorted()
        guard isSignedIn, !ids.isEmpty else { return [:] }
        let users = database.collection("users")
        // Firestore takes at most 30 ids in one `in` query.
        let queries = stride(from: 0, to: ids.count, by: 30).map { start in
            users.whereField(FieldPath.documentID(), in: Array(ids[start..<min(start + 30, ids.count)]))
        }
        var result: [String: Gender] = [:]
        for query in queries {
            let snapshot = try await withDeadline(timeout) { try await query.getDocuments() }
            for document in snapshot.documents {
                if let gender = Gender(field: document.get("gender")) { result[document.documentID] = gender }
            }
        }
        return result
    }

    // MARK: Helpers

    private func storedBooking(_ id: Booking.ID) async throws -> Booking? {
        let snapshot = try await withDeadline(timeout) {
            try await self.bookingsCollection.document(id.uuidString).getDocument()
        }
        return try? snapshot.data(as: Booking.self)
    }

    /// One document per expert hour, e.g. `expert-lina_1767254400`.
    static func slotID(expertID: Expert.ID, start: Date) -> String {
        "\(expertID)_\(Int(start.timeIntervalSince1970))"
    }

    nonisolated private static func hold(from document: QueryDocumentSnapshot) -> SlotHold? {
        let data = document.data()
        guard let expertID = data["expertID"] as? String,
              let start = (data["start"] as? Timestamp)?.dateValue(),
              let bookingID = (data["bookingID"] as? String).flatMap(UUID.init(uuidString:)) else { return nil }
        return SlotHold(expertID: expertID, start: start, minutes: data["minutes"] as? Int ?? 60, bookingID: bookingID)
    }

    private static func when(_ booking: Booking) -> String {
        booking.start.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute())
    }

    /// Weekday → hours, with the weekday as text because Firestore map keys are text.
    private static func fields(for hours: [Int: HourRange]) -> [String: Any] {
        Dictionary(uniqueKeysWithValues: hours.map { (String($0.key), ["open": $0.value.open, "close": $0.value.close]) })
    }

    private static func hours(from fields: [String: Any]) -> [Int: HourRange] {
        var result: [Int: HourRange] = [:]
        for (key, value) in fields {
            guard let weekday = Int(key), let range = value as? [String: Any],
                  let open = range["open"] as? Int, let close = range["close"] as? Int else { continue }
            result[weekday] = HourRange(open: open, close: close)
        }
        return result
    }

    /// The expert with what was saved for them in `expertProfiles`.
    static func apply(_ data: [String: Any], to expert: Expert) -> Expert {
        var expert = expert
        if let specialties = data["specialties"] as? [String] { expert.specialties = specialties }
        if let languages = data["languages"] as? [String] { expert.languages = languages }
        if let price = data["price"] as? Int { expert.pricePerSession = price }
        if let years = data["years"] as? Int { expert.yearsExperience = years }
        // Every session is in person, whatever an older profile saved.
        expert.modes = [.inPerson]
        // Only for an expert who hasn't picked a gender on their account yet.
        if expert.gender == nil, data["isFemale"] as? Bool == true { expert.gender = .female }
        if let bio = data["bio"] as? String { expert.bio = bio }
        if let working = data["workingHours"] as? [String: Any] { expert.workingHours = hours(from: working) }
        if let busy = data["busyHours"] as? [Int] { expert.busyHours = Set(busy) }
        if let slots = data["unavailableSlots"] as? [Timestamp] { expert.unavailableSlots = Set(slots.map { $0.dateValue() }) }
        if let saved = data["reviews"] as? [[String: Any]] {
            let reviews = saved.compactMap { try? Firestore.Decoder().decode(ExpertReview.self, from: $0) }
            if !reviews.isEmpty {
                let total = expert.rating * Double(expert.reviewCount) + Double(reviews.reduce(0) { $0 + $1.rating })
                expert.reviewCount += reviews.count
                expert.rating = (total / Double(expert.reviewCount) * 10).rounded() / 10
                expert.reviews = reviews.sorted { $0.date > $1.date } + expert.reviews
            }
        }
        return expert
    }
}
