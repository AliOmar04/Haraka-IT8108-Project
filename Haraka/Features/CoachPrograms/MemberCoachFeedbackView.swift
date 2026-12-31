import PhotosUI
import SwiftUI

/// Screen 13.4 Coach Feedback (member side) · Feature F13 · Owner: Tariq.
/// The member's side of Coach Programs: send the coach one of their finished workouts to review,
/// with a video of one exercise if they want their form checked, and read the feedback the coach sent back. Reached from the Train tab.
struct MemberCoachFeedbackView: View {
    @Environment(CoachStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var memberID: Client.ID { store.memberClientID }

    @State private var workoutID: ClientWorkout.ID?
    @State private var videoItem: PhotosPickerItem?
    @State private var video: PickedVideo?
    @State private var isLoadingVideo = false
    /// The exercise the video shows.
    @State private var exerciseName: String?
    @State private var isSending = false
    /// True once the workout is sent. The Send button turns green and says "Sent", then resets.
    @State private var didSend = false
    @State private var failureMessage: LocalizedStringKey?

    private var workouts: [ClientWorkout] { store.workouts(forMember: memberID) }

    private var selectedWorkout: ClientWorkout? {
        workouts.first { $0.id == workoutID } ?? workouts.first
    }

    private var exerciseNames: [String] {
        selectedWorkout?.workout.exercises.map(\.exercise.name) ?? []
    }

    /// The picked exercise, or the first one. A workout without exercises (a run) uses its own name.
    private var filmedExercise: String {
        if let exerciseName, exerciseNames.contains(exerciseName) { return exerciseName }
        return exerciseNames.first ?? selectedWorkout?.workout.name ?? ""
    }

    private var canSend: Bool { selectedWorkout != nil && !isSending && !didSend && !isLoadingVideo }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                if !store.hasLoaded {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.top, Spacing.cardGap * 3)
                } else if workouts.isEmpty {
                    ContentUnavailableView {
                        Label("No workouts yet", symbol: .train)
                    } description: {
                        Text("Complete a workout to send it to your coach.")
                    }
                } else {
                    sendWorkoutCard
                    feedbackSection
                }
            }
            .screenMargins()
            .padding(.vertical, Spacing.small)
        }
        .clearsFloatingTabBar()
        // Pull down for new feedback and newly finished workouts.
        .refreshable { await store.load() }
        .background(.appBackground)
        .navigationTitle("Coach Feedback")
        .navigationBarTitleDisplayMode(.large)
        // Every time: a workout finished since the last visit should be here to send.
        .task { await store.load() }
        .alert("Couldn't send the workout", isPresented: Binding(
            get: { failureMessage != nil },
            set: { if !$0 { failureMessage = nil } }
        )) {
            Button("OK") {}
        } message: {
            if let failureMessage { Text(failureMessage) }
        }
        .onChange(of: videoItem) { _, item in
            if let item { loadVideo(item) }
        }
    }

    // MARK: Send a workout

    private var sendWorkoutCard: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                Text("Ask your coach")
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                Text("Send a finished workout so your coach can review it. Add a video of one exercise to get your form checked.")
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)

                Picker("Workout", selection: Binding(
                    get: { selectedWorkout?.id },
                    set: { workoutID = $0 }
                )) {
                    ForEach(workouts) { workout in
                        Text(verbatim: workout.workout.name).tag(Optional(workout.id))
                    }
                }
                .accessibilityIdentifier("memberFeedback.workout")
                .modifier(AccessiblePickerStyle())
                .disabled(isSending)

                videoSection

                PrimaryButton("Send to Coach", isLoading: isSending, isSuccess: didSend, successTitle: "Sent") {
                    send()
                }
                .disabled(!canSend && !isSending && !didSend)
                .accessibilityIdentifier("memberFeedback.send")

                if isSending && video != nil {
                    Text("Sending your video. This can take a minute.")
                        .font(.haraka.caption)
                        .foregroundStyle(.textSecondary)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    // MARK: Form video

    @ViewBuilder
    private var videoSection: some View {
        if let video {
            FormVideoPlayer(url: video.url)
                .accessibilityLabel("Your form video")
                .accessibilityIdentifier("memberFeedback.video")
            if exerciseNames.count > 1 {
                Picker("Exercise in the video", selection: Binding(
                    get: { filmedExercise },
                    set: { exerciseName = $0 }
                )) {
                    ForEach(Array(Set(exerciseNames)).sorted(), id: \.self) { name in
                        Text(verbatim: name).tag(name)
                    }
                }
                .accessibilityIdentifier("memberFeedback.exercise")
                .modifier(AccessiblePickerStyle())
                .disabled(isSending)
            }
            HStack(spacing: Spacing.small) {
                videoPicker("Change video")
                    .buttonStyle(PillButtonStyle(style: .neutral))
                PillButton("Remove video") { clearVideo() }
                    .accessibilityIdentifier("memberFeedback.removeVideo")
            }
            .disabled(isSending)
        } else if isLoadingVideo {
            ProgressView("Getting your video…")
                .font(.haraka.subheadline)
                .frame(maxWidth: .infinity, minHeight: Size.primaryButtonHeight)
        } else {
            // What the coach got for this workout, so the member can see it arrived.
            if let sent = selectedWorkout, let url = sent.formVideoURL {
                Label("Video sent · \(sent.formVideoExercise ?? sent.workout.name)", symbol: .done)
                    .font(.haraka.subheadline)
                    .foregroundStyle(.success)
                    .accessibilityIdentifier("memberFeedback.sentVideo")
                FormVideoPlayer(url: url)
                    .accessibilityLabel("The form video you sent")
            }
            videoPicker(selectedWorkout?.formVideoURL == nil ? "Add a form video" : "Send a new video")
                .buttonStyle(SecondaryLinkStyle())
                .disabled(isSending)
        }
    }

    private func videoPicker(_ title: LocalizedStringKey) -> some View {
        PhotosPicker(selection: $videoItem, matching: .videos) {
            Label(title, symbol: .video)
        }
        .accessibilityIdentifier("memberFeedback.pickVideo")
    }

    private func loadVideo(_ item: PhotosPickerItem) {
        clearVideo()
        isLoadingVideo = true
        Task {
            video = try? await item.loadTransferable(type: PickedVideo.self)
            isLoadingVideo = false
            if video == nil { failureMessage = "This video can't be opened. Choose another one." }
        }
    }

    private func clearVideo() {
        video?.deleteFile()
        video = nil
        videoItem = nil
        exerciseName = nil
    }

    private func send() {
        guard canSend, let workout = selectedWorkout else { return }
        isSending = true
        Task {
            do {
                if let video {
                    try await store.share(workout.id, video: video.smallerCopy(), of: filmedExercise)
                } else {
                    try await store.share(workout.id)
                }
                isSending = false
                didSend = true
                // Let the button show "Sent" for a moment, then get ready for another workout.
                try? await Task.sleep(for: .seconds(1.5))
                didSend = false
                clearVideo()
            } catch MediaUploadError.fileTooLarge {
                isSending = false
                failureMessage = "This video is too long. Choose a shorter one."
            } catch CoachServiceError.noCoach {
                isSending = false
                failureMessage = "Book a session with a fitness coach first. Your workouts go to that coach."
            } catch {
                isSending = false
                failureMessage = "Please check your connection and try again."
            }
        }
    }

    // MARK: Feedback from the coach

    @ViewBuilder
    private var feedbackSection: some View {
        let received = store.feedback(forMember: memberID)
        Text("Feedback from your coach")
            .font(.haraka.headline)
            .foregroundStyle(.textPrimary)
        if received.isEmpty {
            HarakaCard {
                if sizeClass == .regular {
                    // One small line looks lost on an iPad.
                    ContentUnavailableView {
                        Label("No feedback yet", symbol: .messages)
                    } description: {
                        Text("Your coach reviews your workouts and replies here.")
                    }
                    .frame(maxWidth: .infinity, minHeight: 520)
                } else {
                    Text("No feedback yet. Your coach reviews your workouts and replies here.")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .accessibilityIdentifier("memberFeedback.empty")
        } else {
            ForEach(received, id: \.workout.id) { item in
                HarakaCard {
                    VStack(alignment: .leading, spacing: Spacing.small) {
                        Text(verbatim: item.workout.workout.name)
                            .font(.haraka.headline)
                            .foregroundStyle(.textPrimary)
                        Text(item.feedback.sentAt.formatted(.relative(presentation: .named)))
                            .font(.haraka.caption)
                            .foregroundStyle(.textSecondary)
                        if !item.feedback.cues.isEmpty {
                            Text(item.feedback.cues.map { String(localized: $0.title) }.formatted(.list(type: .and)))
                                .font(.haraka.subheadline)
                                .foregroundStyle(.textSecondary)
                        }
                        if let exercise = item.workout.formVideoExercise {
                            Label("Form video · \(exercise)", symbol: .video)
                                .font(.haraka.subheadline)
                                .foregroundStyle(.textSecondary)
                        }
                        if !item.feedback.message.isEmpty {
                            Text(verbatim: item.feedback.message)
                                .font(.haraka.body)
                                .foregroundStyle(.textPrimary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("memberFeedback.item.\(item.workout.id)")
            }
        }
    }
}

/// A menu picker normally; at accessibility text sizes a row that opens a list, because the menu
/// button doesn't grow with its wrapped title and overlaps the next control.
private struct AccessiblePickerStyle: ViewModifier {
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        if typeSize.isAccessibilitySize {
            content.pickerStyle(.navigationLink)
        } else {
            content.pickerStyle(.menu)
        }
    }
}

#Preview("Coach Feedback") {
    NavigationStack {
        MemberCoachFeedbackView()
    }
    .environment(CoachStore())
}
