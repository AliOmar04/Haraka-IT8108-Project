import Charts
import SwiftUI

/// Screen 13.3 Client Workout Review · Feature F13 · Owner: Tariq.
///
/// Where the coach reviews a client's completed workout: the summary, a heart-rate chart, the
/// client's form-check video, quick feedback cues and written feedback. "Adjust Next Week" opens
/// the client's program on the following week; "Send Feedback" delivers the feedback.
struct ClientWorkoutReviewView: View {
    @Environment(CoachStore.self) private var store

    let workoutID: ClientWorkout.ID

    var body: some View {
        if let review = store.clientWorkout(id: workoutID), let client = store.client(id: review.clientID) {
            ReviewContent(review: review, client: client)
        } else {
            ContentUnavailableView {
                Label("Workout not found", symbol: .train)
            } description: {
                Text("It may have been removed.")
            }
        }
    }
}

private struct ReviewContent: View {
    @Environment(CoachStore.self) private var store
    @Environment(\.floatingTabBarHeight) private var tabBarHeight

    let review: ClientWorkout
    let client: Client

    @State private var cues: Set<FeedbackCue> = []
    @State private var message = ""
    @State private var isSending = false
    @State private var didFail = false
    @FocusState private var isMessageFocused: Bool

    private var canSend: Bool { CoachFeedback.canSend(cues: cues, message: message) && !isSending }

    var body: some View {
        ScrollView {
            // iPhone: one column, as in the prototype. iPad: the workout on the left, the feedback
            // on the right.
            AdaptiveColumns {
                SummaryCard(review: review)
                HeartRateCard(samples: review.heartRate)
                if let exercise = review.formVideoExercise {
                    FormVideoCard(exercise: exercise, url: review.formVideoURL)
                }
            } trailing: {
                if let feedback = review.feedback {
                    SentFeedbackCard(feedback: feedback)
                } else {
                    feedbackForm
                }
            }
            .screenMargins()
            .padding(.vertical, Spacing.small)
        }
        // This screen is pushed under the floating tab bar, so leave room for it or the Send
        // button can end up behind the bar.
        .contentMargins(.bottom, tabBarHeight, for: .scrollContent)
        .background(.appBackground)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(client.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: CoachRoute.chat(.contact(id: client.id, name: client.name))) {
                    Label("Message \(client.name)", symbol: .messages)
                }
                .accessibilityIdentifier("review.message")
            }
            // The feedback field takes several lines, so Return adds a line. Done puts the
            // keyboard away so the buttons below it can be reached.
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { isMessageFocused = false }
                    .accessibilityIdentifier("review.keyboardDone")
            }
        }
        .alert("Couldn't send your feedback", isPresented: $didFail) {
            Button("OK") {}
        } message: {
            Text("Please try again.")
        }
    }

    @ViewBuilder
    private var feedbackForm: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.small) {
                ForEach(FeedbackCue.allCases) { cue in
                    SelectableChip(Text(cue.title), isSelected: cues.contains(cue)) {
                        if cues.contains(cue) {
                            cues.remove(cue)
                        } else {
                            cues.insert(cue)
                        }
                    }
                    .accessibilityIdentifier("review.cue.\(cue.rawValue)")
                }
            }
        }
        .scrollIndicators(.hidden)

        VStack(alignment: .leading, spacing: Spacing.small) {
            FieldLabel("Feedback")
            TextField("Good depth! Push knees out on the way up…", text: $message, axis: .vertical)
                .font(.haraka.body)
                .lineLimit(2...6)
                .focused($isMessageFocused)
                .padding(Spacing.cardPadding)
                .background(.surface, in: .rect(cornerRadius: Radius.small, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                        .strokeBorder(.border)
                }
                .accessibilityIdentifier("review.feedback")
        }

        HStack(spacing: Spacing.cardGap) {
            adjustNextWeek
            PrimaryButton("Send Feedback") { send() }
                .disabled(!canSend)
                .accessibilityIdentifier("review.send")
        }
    }

    /// Opens the client's program on the week after the current one (week 2 of the sample data),
    /// so the coach can change it based on this workout.
    @ViewBuilder
    private var adjustNextWeek: some View {
        if let program = store.program(for: client.id) {
            NavigationLink(value: CoachRoute.program(program.id, week: min(1, program.weeks.count - 1))) {
                Text("Adjust Next Week")
            }
            .buttonStyle(SecondaryLinkStyle())
            .accessibilityIdentifier("review.adjust")
        }
    }

    private func send() {
        isMessageFocused = false
        isSending = true
        Task {
            do {
                try await store.sendFeedback(cues: cues, message: message, for: review.id)
            } catch {
                didFail = true
            }
            isSending = false
        }
    }
}

/// Workout name and when, then duration, completion, effort and average heart rate.
private struct SummaryCard: View {
    let review: ClientWorkout

    var body: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                Label {
                    Text("\(review.workout.name) · \(review.workout.startedAt.formatted(.relative(presentation: .named)))")
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                } icon: {
                    Image(symbol: review.workout.kind.symbol)
                        .foregroundStyle(.igniteStrong)
                }
                details
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("review.summary")
    }

    private var details: Text {
        let minutes = Int((review.workout.duration / 60).rounded())
        let sets = "\(review.workout.completedSets)/\(review.plannedSets)"
        if let effort = review.workout.effort, let heartRate = review.averageHeartRate {
            return Text("\(minutes) min · \(sets) sets · effort \(effort)/5 · avg HR \(heartRate)")
        } else if let heartRate = review.averageHeartRate {
            return Text("\(minutes) min · \(sets) sets · avg HR \(heartRate)")
        } else {
            return Text("\(minutes) min · \(sets) sets")
        }
    }
}

/// Heart rate across the session, to judge intensity. Sample data until Apple Watch data is
/// connected (HealthKit).
private struct HeartRateCard: View {
    let samples: [HeartRateSample]

    private var average: Int? {
        samples.isEmpty ? nil : samples.map(\.bpm).reduce(0, +) / samples.count
    }

    var body: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Heart rate during workout")
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                    Spacer()
                    if let average {
                        Text("avg \(average) bpm")
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                    }
                }

                if samples.isEmpty {
                    Text("No heart-rate data for this workout.")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                } else {
                    Chart(samples, id: \.minute) { sample in
                        LineMark(x: .value("Minute", sample.minute), y: .value("Heart rate", sample.bpm))
                            .foregroundStyle(.indigoStrong)
                            .interpolationMethod(.catmullRom)
                        PointMark(x: .value("Minute", sample.minute), y: .value("Heart rate", sample.bpm))
                            .foregroundStyle(.indigoStrong)
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .chartXAxisLabel("Minutes")
                    .frame(height: 140)
                    .accessibilityLabel("Heart rate during the workout")
                    .accessibilityValue(summary)
                }
            }
        }
        .accessibilityIdentifier("review.heartRate")
    }

    private var summary: Text {
        let lowest = samples.map(\.bpm).min() ?? 0
        let highest = samples.map(\.bpm).max() ?? 0
        return Text("From \(lowest) to \(highest) beats per minute")
    }
}

/// The client's form-check video. Playback is not available yet, so this shows which exercise
/// was recorded.
private struct FormVideoCard: View {
    let exercise: String
    /// The uploaded video, or nil for sample workouts that only record which exercise was filmed.
    var url: URL?

    var body: some View {
        VStack(spacing: Spacing.small) {
            Label {
                Text("Form-check video · \(exercise)")
            } icon: {
                Image(symbol: .play)
            }
            .font(.haraka.body)
            .foregroundStyle(.textSecondary)

            if let url {
                Link(destination: url) {
                    Text("Open video")
                        .font(.haraka.headline)
                }
                .accessibilityIdentifier("review.video.open")
            } else {
                Text("Video playback is coming soon.")
                    .font(.haraka.caption)
                    .foregroundStyle(.textSecondary)
            }
        }
        .multilineTextAlignment(.center)
        .padding(Spacing.cardPadding)
        .frame(maxWidth: .infinity, minHeight: 160)
        .background(.border, in: .rect(cornerRadius: Radius.card, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("review.video")
    }
}

/// Shown instead of the form once feedback has been sent.
private struct SentFeedbackCard: View {
    let feedback: CoachFeedback

    var body: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Label {
                    Text("Feedback sent \(feedback.sentAt.formatted(.relative(presentation: .named)))")
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                } icon: {
                    // The tick draws itself when the Send Feedback form turns into this card.
                    SuccessCheckmark(tint: .success, size: 22)
                }
                if !feedback.cues.isEmpty {
                    Text(feedback.cues.map { String(localized: $0.title) }.formatted(.list(type: .and)))
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                }
                if !feedback.message.isEmpty {
                    Text(verbatim: feedback.message)
                        .font(.haraka.body)
                        .foregroundStyle(.textPrimary)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("review.sent")
    }
}

/// `SecondaryButton`'s look for a NavigationLink ("Adjust Next Week" opens a screen).
private struct SecondaryLinkStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.haraka.button)
            .foregroundStyle(.textPrimary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: Size.primaryButtonHeight)
            .padding(.horizontal, Spacing.cardPadding)
            .background(.border, in: .capsule)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(.capsule)
    }
}

#Preview("Client Workout Review") {
    NavigationStack {
        ReviewPreview()
    }
    .environment(previewCoachStore())
}

#Preview("Client Workout Review — Dark") {
    NavigationStack {
        ReviewPreview()
    }
    .environment(previewCoachStore())
    .preferredColorScheme(.dark)
}

/// Loads the sample data and shows Fatima's workout, as on the mockup.
private struct ReviewPreview: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        Group {
            if let fatima = store.clientWorkouts.first(where: { $0.clientID == SampleCoaching.fatima.id }) {
                ClientWorkoutReviewView(workoutID: fatima.id)
            } else {
                ProgressView()
            }
        }
        .task { await store.load() }
    }
}
