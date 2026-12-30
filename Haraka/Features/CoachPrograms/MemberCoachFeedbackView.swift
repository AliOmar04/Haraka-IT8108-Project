import PhotosUI
import SwiftUI

/// Screen 13.4 Coach Feedback (member side) · Feature F13 · Owner: Tariq.
/// The member's side of Coach Programs: send the coach a form-check video of an exercise from one
/// of their workouts, and read the feedback the coach sent back. Reached from the Train tab.
struct MemberCoachFeedbackView: View {
    @Environment(CoachStore.self) private var store

    private var memberID: Client.ID { store.memberClientID }

    @State private var workoutID: ClientWorkout.ID?
    @State private var exerciseName: String?
    @State private var pickedVideo: PhotosPickerItem?
    @State private var isSending = false
    /// True once the video is saved. The Send button turns green and says "Sent", then resets.
    @State private var didSend = false
    @State private var failureMessage: LocalizedStringKey?

    private var workouts: [ClientWorkout] { store.workouts(forMember: memberID) }

    private var selectedWorkout: ClientWorkout? {
        workouts.first { $0.id == workoutID } ?? workouts.first
    }

    private var exerciseNames: [String] {
        selectedWorkout?.workout.exercises.map(\.exercise.name) ?? []
    }

    private var chosenExercise: String? {
        if let exerciseName, exerciseNames.contains(exerciseName) { return exerciseName }
        return exerciseNames.first
    }

    private var canSend: Bool { pickedVideo != nil && selectedWorkout != nil && !isSending && !didSend }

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
                        Text("Complete a workout from your coach's program to send a form video.")
                    }
                } else {
                    formVideoCard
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
        .alert("Couldn't send the video", isPresented: Binding(
            get: { failureMessage != nil },
            set: { if !$0 { failureMessage = nil } }
        )) {
            Button("OK") {}
        } message: {
            if let failureMessage { Text(failureMessage) }
        }
    }

    // MARK: Send a form video

    private var formVideoCard: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                Text("Send a form video")
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                Text("Film one exercise so your coach can check your form. They will reply here.")
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)

                Picker("Workout", selection: Binding(
                    get: { selectedWorkout?.id },
                    set: { workoutID = $0; exerciseName = nil }
                )) {
                    ForEach(workouts) { workout in
                        Text(verbatim: workout.workout.name).tag(Optional(workout.id))
                    }
                }
                .accessibilityIdentifier("memberFeedback.workout")
                .modifier(AccessiblePickerStyle())

                Picker("Exercise", selection: Binding(
                    get: { chosenExercise },
                    set: { exerciseName = $0 }
                )) {
                    ForEach(exerciseNames, id: \.self) { name in
                        Text(verbatim: name).tag(Optional(name))
                    }
                }
                .accessibilityIdentifier("memberFeedback.exercise")
                .modifier(AccessiblePickerStyle())

                PhotosPicker(selection: $pickedVideo, matching: .videos) {
                    Label(pickedVideo == nil ? "Choose a video" : "Video chosen · tap to change", symbol: .video)
                        .font(.haraka.button)
                        .foregroundStyle(.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: Size.primaryButtonHeight)
                        .background(.border, in: .capsule)
                }
                .accessibilityIdentifier("memberFeedback.pick")

                PrimaryButton("Send to Coach", isLoading: isSending, isSuccess: didSend, successTitle: "Sent") {
                    send()
                }
                .disabled(!canSend && !didSend)
                .accessibilityIdentifier("memberFeedback.send")
            }
        }
    }

    private func send() {
        guard canSend, let video = pickedVideo, let workout = selectedWorkout, let exercise = chosenExercise else { return }
        isSending = true
        Task {
            do {
                guard let data = try await video.loadTransferable(type: Data.self) else {
                    throw MediaUploadError.emptyFile
                }
                let uploaded = try await MediaUploads.makeService().upload(data, kind: .video, filename: "form-\(workout.id).mov")
                try await store.attachFormVideo(uploaded.url, exercise: exercise, to: workout.id)
                isSending = false
                didSend = true
                // Let the button show "Sent" for a moment, then get ready for another video.
                try? await Task.sleep(for: .seconds(1.5))
                pickedVideo = nil
                didSend = false
            } catch MediaUploadError.fileTooLarge {
                isSending = false
                failureMessage = "This video is too large. Choose one under 100 MB."
            } catch CoachServiceError.noCoach {
                isSending = false
                failureMessage = "Book a session with a fitness coach in Find an Expert first. Your video goes to them once they accept."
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
                Text("No feedback yet. Your coach reviews your workouts and replies here.")
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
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
