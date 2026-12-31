import SwiftUI
import UIKit

/// Screen 12.2 Group Chat · Feature F12 · Owner: Khalid.
/// Real-time messages for a group, a challenge or one person: text, shared workouts and polls, a
/// pinned announcement, typing indicators and "Seen". Opened from Messages, a group page, a
/// challenge leaderboard, a coach's client review or an expert's profile.
struct ChatRoomView: View {
    let target: ChatTarget

    @Environment(ChatStore.self) private var chats
    @State private var room: ChatRoomStore?

    var body: some View {
        Group {
            if let room {
                ChatRoomContent(room: room)
            } else {
                Color.appBackground
            }
        }
        .navigationTitle(target.title)
        .navigationBarTitleDisplayMode(.inline)
        // The message bar sits at the bottom of the screen, where the tab bar would cover it.
        .hidesFloatingTabBar()
        .onAppear {
            if room == nil {
                room = chats.makeRoom(for: target)
            }
        }
    }
}

private struct ChatRoomContent: View {
    let room: ChatRoomStore

    @Environment(WorkoutStore.self) private var workouts
    @Environment(\.dismiss) private var dismiss

    /// Changing it starts listening again ("Try Again").
    @State private var attempt = 0
    @State private var isMakingPoll = false
    @State private var isSharingWorkout = false
    @State private var messageToReport: ChatMessage?
    @State private var messageToRemove: ChatMessage?
    @State private var didReport = false
    @State private var isShowingMembers = false
    /// The member left the group from the members sheet: the chat closes once the sheet has.
    @State private var hasLeft = false

    private static let bottomID = "chat.bottom"
    /// Whether the newest message is on screen. New messages scroll the list only then, so they
    /// don't pull someone away from an older message they are reading.
    @State private var isAtBottom = true

    var body: some View {
        VStack(spacing: 0) {
            if let pinned = room.pinnedText, !room.isNoLongerMember {
                PinnedBanner(text: pinned, canUnpin: room.canPin) {
                    Task { await room.unpin() }
                }
                .padding(.horizontal, Spacing.screenMargin)
                .padding(.bottom, Spacing.small)
            }
            if room.isNoLongerMember {
                ContentUnavailableView {
                    Label("This chat isn't available", symbol: .people)
                } description: {
                    Text("It was closed, or you are no longer in this group.")
                }
                .accessibilityIdentifier("chat.notMember")
            } else {
                messageList
            }
        }
        .background(.appBackground)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !room.isNoLongerMember {
                MessageBar(room: room, onMakePoll: { isMakingPoll = true }, onShareWorkout: { isSharingWorkout = true })
            }
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                header
            }
            if room.kind != .direct, room.conversation != nil, !room.isNoLongerMember {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isShowingMembers = true
                    } label: {
                        Label("Members", symbol: .people)
                    }
                    .accessibilityIdentifier("chat.members")
                }
            }
        }
        .task(id: attempt) {
            await room.run()
        }
        .sheet(isPresented: $isShowingMembers, onDismiss: { if hasLeft { dismiss() } }) {
            ChatMembersSheet(room: room) { hasLeft = true }
        }
        .sheet(isPresented: $isMakingPoll) {
            NewPollSheet(room: room)
        }
        .sheet(isPresented: $isSharingWorkout) {
            ShareWorkoutSheet(workouts: workouts.history) { workout in
                Task { await room.share(workout) }
            }
        }
        .alert("Chat", isPresented: errorIsShown) {
            Button("OK") {}
        } message: {
            Text(verbatim: room.errorMessage ?? "")
        }
        .alert("Report sent", isPresented: $didReport) {
            Button("OK") {}
        }
        .confirmationDialog("Why are you reporting this?", isPresented: isReporting, titleVisibility: .visible, presenting: messageToReport) { message in
            ForEach(ReportReasons.all, id: \.self) { reason in
                Button(reason) {
                    Task {
                        await room.report(message, reason: reason)
                        didReport = room.errorMessage == nil
                    }
                }
            }
        }
        .confirmationDialog("Remove this message?", isPresented: isRemoving, titleVisibility: .visible, presenting: messageToRemove) { message in
            Button("Remove", role: .destructive) {
                Task { await room.remove(message) }
            }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: Spacing.small) {
            ChatIcon(kind: room.kind, title: room.title, size: 32)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: room.title)
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                    .lineLimit(1)
                if !room.subtitle.isEmpty {
                    Text(verbatim: room.subtitle)
                        .font(.haraka.caption)
                        .foregroundStyle(.textSecondary)
                        .lineLimit(1)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("chat.header")
    }

    // MARK: Messages

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: Spacing.small) {
                    status

                    let messages = room.messages
                    ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
                        row(for: message, previous: index > 0 ? messages[index - 1] : nil)
                    }

                    if let typing = room.typingText {
                        TypingIndicator(text: typing)
                    }

                    Color.clear.frame(height: 1).id(Self.bottomID)
                }
                .padding(.horizontal, Spacing.screenMargin)
                .padding(.vertical, Spacing.small)
                .frame(maxWidth: Size.controlMaxWidth * 1.4)
                .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.visibleRect.maxY >= geometry.contentSize.height - 120
            } action: { _, isAtBottom in
                self.isAtBottom = isAtBottom
            }
            .onChange(of: room.messages.last?.id) {
                guard isAtBottom || room.messages.last?.senderID == room.memberID else { return }
                withAnimation(.smooth(duration: 0.25)) {
                    proxy.scrollTo(Self.bottomID, anchor: .bottom)
                }
            }
            .onChange(of: room.typingText != nil) {
                guard isAtBottom else { return }
                withAnimation(.smooth(duration: 0.25)) {
                    proxy.scrollTo(Self.bottomID, anchor: .bottom)
                }
            }
        }
    }

    /// Loading, "no internet" and "no messages yet".
    @ViewBuilder
    private var status: some View {
        if room.didFailToLoad {
            ContentUnavailableView {
                Label("Can't open this chat", symbol: .warning)
            } description: {
                Text("Check your internet connection and try again.")
            } actions: {
                Button("Try Again") { attempt += 1 }
                    .accessibilityIdentifier("chat.retry")
            }
        } else if !room.hasLoaded {
            ProgressView()
                .padding(.top, Spacing.screenMargin)
        } else if room.messages.isEmpty {
            ContentUnavailableView {
                Label("No messages yet", symbol: .messages)
            }
            .accessibilityIdentifier("chat.empty")
        }
    }

    @ViewBuilder
    private func row(for message: ChatMessage, previous: ChatMessage?) -> some View {
        let isOwn = message.senderID == room.memberID
        // In a group, the first message of a run shows who wrote it.
        let showsName = room.kind != .direct && (previous?.senderID != message.senderID || previous?.kind == .system)

        if message.kind == .system {
            Text(verbatim: message.text)
                .font(.haraka.caption)
                .foregroundStyle(.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, Spacing.xSmall)
        } else if message.kind == .poll {
            PollCard(message: message, memberID: room.memberID, showsName: showsName) { option in
                Task { await room.vote(for: option, on: message) }
            }
            .contextMenu { actions(for: message) }
            seenLabel(for: message)
                .frame(maxWidth: .infinity, alignment: .trailing)
        } else {
            HStack(spacing: 0) {
                if isOwn { Spacer(minLength: 48) }
                VStack(alignment: isOwn ? .trailing : .leading, spacing: Spacing.xSmall) {
                    MessageBubble(message: message, isOwn: isOwn, showsName: showsName)
                        .contextMenu { actions(for: message) }
                    seenLabel(for: message)
                }
                if !isOwn { Spacer(minLength: 48) }
            }
            .accessibilityIdentifier("chat.message.\(message.id)")
        }
    }

    @ViewBuilder
    private func seenLabel(for message: ChatMessage) -> some View {
        if room.seenMessageID == message.id {
            Text("Seen")
                .font(.haraka.caption)
                .foregroundStyle(.textSecondary)
                .accessibilityIdentifier("chat.seen")
        }
    }

    @ViewBuilder
    private func actions(for message: ChatMessage) -> some View {
        if message.kind == .text, !message.isRemoved {
            Button("Copy", symbol: .copy) {
                UIPasteboard.general.string = message.text
            }
        }
        if room.canPin, !message.isRemoved, message.kind != .system {
            Button("Pin", symbol: .pin) {
                Task { await room.pin(message) }
            }
            .accessibilityIdentifier("chat.action.pin")
        }
        if room.canReport(message) {
            Button("Report", symbol: .reports) {
                messageToReport = message
            }
            .accessibilityIdentifier("chat.action.report")
        }
        if room.canRemove(message) {
            Button("Remove", symbol: .delete, role: .destructive) {
                messageToRemove = message
            }
            .accessibilityIdentifier("chat.action.remove")
        }
    }

    // MARK: Bindings and options

    private var errorIsShown: Binding<Bool> {
        Binding(
            get: { room.errorMessage != nil },
            set: { if !$0 { room.errorMessage = nil } }
        )
    }

    private var isReporting: Binding<Bool> {
        Binding(
            get: { messageToReport != nil },
            set: { if !$0 { messageToReport = nil } }
        )
    }

    private var isRemoving: Binding<Bool> {
        Binding(
            get: { messageToRemove != nil },
            set: { if !$0 { messageToRemove = nil } }
        )
    }
}

// MARK: - Poll

/// The form behind "+ › Poll": a question and two to four answers.
private struct NewPollSheet: View {
    let room: ChatRoomStore

    @Environment(\.dismiss) private var dismiss

    /// An answer field. It has its own id, so removing one never confuses the fields after it.
    private struct AnswerField: Identifiable {
        let id = UUID()
        var text = ""
    }

    @State private var question = ""
    @State private var answers = [AnswerField(), AnswerField()]
    @State private var isSending = false
    @State private var failure: String?

    private var isValid: Bool {
        ChatLogic.pollOptions(question: question, answers: answers.map(\.text)) != nil
    }

    private var hasSameAnswers: Bool {
        let filled = answers.map { ChatLogic.trimmed($0.text).lowercased() }.filter { !$0.isEmpty }
        return Set(filled).count < filled.count
    }

    private func text(of id: AnswerField.ID) -> Binding<String> {
        Binding(
            get: { answers.first { $0.id == id }?.text ?? "" },
            set: { newValue in
                if let index = answers.firstIndex(where: { $0.id == id }) {
                    answers[index].text = newValue
                }
            }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Question") {
                    TextField("Saturday run time?", text: $question)
                        .accessibilityIdentifier("poll.question")
                }

                Section {
                    ForEach(Array(answers.enumerated()), id: \.element.id) { index, answer in
                        HStack {
                            TextField("Answer \(index + 1)", text: text(of: answer.id))
                                .accessibilityIdentifier("poll.answer.\(index)")
                            if answers.count > ChatLogic.pollOptionRange.lowerBound {
                                Button {
                                    answers.removeAll { $0.id == answer.id }
                                } label: {
                                    Image(symbol: .delete)
                                        .foregroundStyle(.alert)
                                }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Remove answer \(index + 1)")
                            }
                        }
                    }
                    if answers.count < ChatLogic.pollOptionRange.upperBound {
                        Button("Add Answer", symbol: .add) {
                            answers.append(AnswerField())
                        }
                        .accessibilityIdentifier("poll.addAnswer")
                    }
                } header: {
                    Text("Answers")
                } footer: {
                    // Only when something is wrong, so it explains why Send is off.
                    if question.count > ChatLogic.maxPollQuestionLength {
                        Text("Keep the question under \(ChatLogic.maxPollQuestionLength) characters.").foregroundStyle(.alert)
                    } else if answers.contains(where: { $0.text.count > ChatLogic.maxPollOptionLength }) {
                        Text("Keep answers under \(ChatLogic.maxPollOptionLength) characters.").foregroundStyle(.alert)
                    } else if hasSameAnswers {
                        Text("Two answers are the same.").foregroundStyle(.alert)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(.appBackground)
            .navigationTitle("New Poll")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("poll.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Send") {
                        Task { await send() }
                    }
                    .disabled(!isValid || isSending)
                    .accessibilityIdentifier("poll.send")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(isSending)
        // The chat's own alert can't show while this form covers it.
        .alert("Couldn't send the poll", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("OK") {}
        } message: {
            Text(verbatim: failure ?? "")
        }
    }

    private func send() async {
        isSending = true
        defer { isSending = false }
        if await room.sendPoll(question: question, answers: answers.map(\.text)) {
            dismiss()
        } else {
            failure = room.errorMessage
            room.errorMessage = nil
        }
    }
}

// MARK: - Share a workout

/// The list behind "+ › Share a workout": the member's saved workouts, newest first.
private struct ShareWorkoutSheet: View {
    let workouts: [CompletedWorkout]
    let onShare: (CompletedWorkout) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if workouts.isEmpty {
                    ContentUnavailableView {
                        Label("No saved workouts", symbol: .train)
                    }
                } else {
                    List(workouts) { workout in
                        Button {
                            onShare(workout)
                            dismiss()
                        } label: {
                            WorkoutAttachmentCard(attachment: CommunityStore.attachment(for: workout))
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .accessibilityIdentifier("shareWorkout.row")
                    }
                    .listStyle(.plain)
                }
            }
            .background(.appBackground)
            .navigationTitle("Share a workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("shareWorkout.cancel")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

#Preview("Group Chat") {
    NavigationStack {
        ChatRoomView(target: .challenge(id: SampleChallenges.stepsBattleID, name: "Steps Battle"))
    }
    .environment(ChatStore())
    .environment(WorkoutStore())
}
