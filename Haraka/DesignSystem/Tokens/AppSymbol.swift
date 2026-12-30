import SwiftUI

/// Every SF Symbol used in HARAKA, named by meaning. Features use these cases, never raw
/// symbol strings, so one meaning always gets one symbol across the app.
///
/// Raw values are outline names; views pick the variant (e.g. the tab bar fills the
/// selected tab with `.symbolVariant(.fill)`). All names exist on iOS 26 — checked by
/// `AppSymbolTests`.
///
/// Usage: `Image(symbol: .add)`, `Label("Add", symbol: .add)`
enum AppSymbol: String, CaseIterable, Sendable {

    // MARK: Navigation and sections

    case home = "house"
    case train = "dumbbell"
    /// Food: Nutrition tab, Meal Plans tab and the Eat pillar.
    case food = "fork.knife"
    case community = "person.2"
    /// The signed-in person's own profile/account.
    case profile = "person"
    /// A list of people: clients, users.
    case people = "person.3"
    case programs = "list.bullet"
    case messages = "message"
    case schedule = "calendar"
    case overview = "chart.bar"
    case reports = "flag"
    case verify = "checkmark.shield"
    case settings = "gearshape"
    case signOut = "rectangle.portrait.and.arrow.right"

    // MARK: Actions (icon-only; always give the control a VoiceOver label)

    case add = "plus"
    /// The − of a stepper.
    case less = "minus"
    case delete = "trash"
    case addUser = "person.badge.plus"
    /// Close / Cancel a sheet. Not used yet: Quick Log keeps the "Cancel" word until the
    /// team approves removing words (Design Document rule "Icons always have text labels").
    case close = "xmark"
    case search = "magnifyingglass"
    case share = "square.and.arrow.up"
    case play = "play"
    case pause = "pause"

    // MARK: Indicators

    /// Drill-down indicator on rows. Mirrors automatically in right-to-left.
    case disclosure = "chevron.forward"
    /// Done: a completed set or workout. Use `.symbolVariant(.circle.fill)` for a ticked set.
    case done = "checkmark"
    /// A set that is not done yet (an empty circle).
    case notDone = "circle"
    case timer = "timer"
    case duration = "clock"
    /// Price of a session (Feature 14).
    case price = "banknote"
    /// Heart rate (from Apple Watch).
    case heartRate = "waveform.path.ecg"
    /// Personal records.
    case record = "trophy"

    // MARK: Workouts (Strength uses `train`, HIIT uses `move`, Yoga uses `mind`)

    /// The Outdoor Run quick-start tile (a route).
    case outdoorRun = "point.topleft.down.to.point.bottomright.curvepath"

    // MARK: Group activities (Yoga uses `mind`)

    case walk = "figure.walk"
    case run = "figure.run"
    case cycle = "figure.outdoor.cycle"
    /// Meeting point and route start.
    case meetingPoint = "mappin"
    /// Route finish.
    case finish = "flag.checkered"
    /// Heat, hydration and safety notes.
    case water = "drop"
    /// Ratings, e.g. a host's 4.8 (always filled, so it can sit inside text).
    case rating = "star.fill"
    case favoriteOutline = "star"
    case confirmed = "checkmark.circle.fill"

    // MARK: Live Group Session (Screen 5.3)

    /// SOS: shares the member's location with the host.
    case sos = "exclamationmark.circle"
    /// End the session.
    case stop = "stop"
    /// Send a chat message.
    case send = "arrow.up.circle.fill"

    /// The member refused location access.
    case locationOff = "location.slash"
    /// The group can't be reached (no internet).
    case offline = "wifi.slash"

    // MARK: Friend challenges (Steps uses `outdoorRun`, Active minutes `duration`, Workouts `train`)

    /// An invitation waiting for an answer.
    case invitation = "envelope"
    /// Send encouragement.
    case cheer = "hands.clap"

    // MARK: Coaching (Feature 13)

    /// Items for the coach to review (workouts, AI plans).
    case review = "doc.text"
    /// Video: online sessions and form-check videos.
    case video = "video"
    /// Haraka AI (Feature 2), e.g. an AI plan waiting for the coach's approval.
    case aiPlan = "sparkles"
    /// The "…" menu on a row.
    case more = "ellipsis"
    case edit = "pencil"
    case moveUp = "arrow.up"
    case moveDown = "arrow.down"
    /// Swap an exercise for another one.
    case swap = "arrow.triangle.2.circlepath"

    // MARK: Home, Wellness Score and Quick Log (Feature 3)

    case notifications = "bell"
    /// Daily habits (Feature 6), e.g. the Home habits card.
    case habits = "checklist"
    /// Scan a meal with the camera (Feature 7's AI Meal Scan).
    case camera = "camera"
    /// Heat warnings (the "Feels like 41 °C" banner).
    case heat = "sun.max"
    /// Undo the latest Quick Log entry.
    case undo = "arrow.uturn.backward"
    /// "How is my score calculated?" and other explanations.
    case info = "info.circle"

    // MARK: Sign in and onboarding (Feature 1)

    case showPassword = "eye"
    case hidePassword = "eye.slash"
    /// A form error, e.g. under an email field.
    case warning = "exclamationmark.triangle"
    /// Suspend or ban an account (Feature 15).
    case suspendAccount = "person.crop.circle.badge.xmark"

    // MARK: Community (Feature 11). The heart already means Mind, so a like is a thumbs-up.

    /// Like a post. Use `.symbolVariant(.fill)` once the member has liked it.
    case like = "hand.thumbsup"
    case comment = "bubble.left"
    /// Add or show a photo.
    case photo = "photo"
    /// Community guidelines and privacy notices.
    case guidelines = "shield"
    /// A private group.
    case privateGroup = "lock"

    // MARK: Chat (Feature 12). Messages uses `messages`, Share a workout uses `train`, Report uses `reports`.

    /// Send the message in the message bar.
    case sendMessage = "paperplane"
    /// The pinned message of a chat.
    case pin = "pin"
    /// A poll in a chat.
    case poll = "chart.bar.doc.horizontal"
    case copy = "doc.on.doc"

    // MARK: Wellness pillars (Eat uses `food`)

    /// Move pillar, calories burned and high-intensity workouts.
    case move = "flame"
    case rest = "moon"
    /// Mind pillar, mood, and yoga & mobility.
    case mind = "heart"
}

extension Image {
    /// An SF Symbol image from the app's symbol list.
    init(symbol: AppSymbol) {
        self.init(systemName: symbol.rawValue)
    }
}

extension Label where Title == Text, Icon == Image {
    /// A label with localized title text and an SF Symbol from the app's symbol list.
    init(_ titleKey: LocalizedStringKey, symbol: AppSymbol) {
        self.init(titleKey, systemImage: symbol.rawValue)
    }
}
