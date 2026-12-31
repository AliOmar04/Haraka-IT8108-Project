import SwiftUI

// Pieces of the chat screens (12.1 Messages and 12.2 Group Chat).

/// The picture of a chat: a person for a direct chat, a trophy for a challenge, a route for a live
/// activity, and the first letters of its name for a group, so two groups never look the same.
struct ChatIcon: View {
    let kind: ChatKind
    /// The chat's name, for a group's letters.
    var title = ""
    var size: CGFloat = Size.iconCircle

    private var symbol: AppSymbol {
        switch kind {
        case .direct: .profile
        case .group: .community
        case .challenge: .record
        case .live: .outdoorRun
        }
    }

    private var foreground: Color {
        switch kind {
        case .direct: .ai
        case .group: .lagoonStrong
        case .challenge: .reward
        case .live: .textLink
        }
    }

    private var background: Color {
        switch kind {
        case .direct: .indigoTint
        case .group: .lagoonTint
        case .challenge: .amberTint
        case .live: .igniteTint
        }
    }

    var body: some View {
        picture
            .foregroundStyle(foreground)
            .frame(width: size, height: size)
            .background(background, in: kind == .direct ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: Radius.small, style: .continuous)))
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var picture: some View {
        let initials = ChatLogic.initials(of: title)
        if kind == .group, !initials.isEmpty {
            Text(verbatim: initials)
                .font(.haraka.subheadline.bold())
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(2)
        } else {
            Image(symbol: symbol)
                .font(.haraka.subheadline)
        }
    }
}

/// The pinned announcement under the chat header (Screen 12.2, element 2). A group admin can unpin it.
struct PinnedBanner: View {
    let text: String
    let canUnpin: Bool
    let onUnpin: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
            Image(symbol: .pin)
                .foregroundStyle(.textLink)
                .accessibilityHidden(true)
            Text("\(Text("Pinned:").bold()) \(Text(verbatim: text))")
                .font(.haraka.subheadline)
                .foregroundStyle(.textPrimary)
                // A long announcement must leave room for the chat. The message itself has the rest.
                .lineLimit(3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.cardGap)
        .background(.igniteTint, in: .rect(cornerRadius: Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(.igniteBase)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("chat.pinned")
        .contextMenu {
            if canUnpin {
                Button("Unpin", symbol: .pin, action: onUnpin)
            }
        }
    }
}

/// A text or workout message in a speech bubble: the member's own on the right in Indigo Tint,
/// other people's on the left on the Surface colour with their name above.
struct MessageBubble: View {
    let message: ChatMessage
    let isOwn: Bool
    /// Shows the sender's name above the bubble (group chats, first message of a run).
    let showsName: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            if showsName, !isOwn {
                Text(verbatim: message.senderName)
                    .font(.haraka.caption)
                    .foregroundStyle(.textSecondary)
            }
            content
        }
        .padding(.horizontal, Spacing.cardGap + 2)
        .padding(.vertical, Spacing.small + 2)
        .background(isOwn ? Color.indigoTint : Color.surface, in: .rect(cornerRadius: Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(isOwn ? Color.ai.opacity(0.5) : Color.border)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var content: some View {
        if message.isRemoved {
            Text("Message removed")
                .font(.haraka.body.italic())
                .foregroundStyle(.textSecondary)
        } else if message.kind == .workout, let workout = message.workout {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("Shared a workout")
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
                WorkoutAttachmentCard(attachment: workout)
            }
        } else {
            Text(verbatim: message.text)
                .font(.haraka.body)
                .foregroundStyle(.textPrimary)
                .multilineTextAlignment(.leading)
        }
    }
}

/// A poll (Screen 12.2, element 4). Tapping an option votes for it, or moves the member's vote, and
/// the counts follow the database live, so every member sees the result change.
struct PollCard: View {
    let message: ChatMessage
    let memberID: String
    let showsName: Bool
    let onVote: (PollOption) -> Void

    var body: some View {
        let myVote = message.vote(of: memberID)

        VStack(alignment: .leading, spacing: Spacing.cardGap) {
            if showsName, message.senderID != memberID {
                Text(verbatim: message.senderName)
                    .font(.haraka.caption)
                    .foregroundStyle(.textSecondary)
            }

            if message.isRemoved {
                Text("Message removed")
                    .font(.haraka.body.italic())
                    .foregroundStyle(.textSecondary)
            } else {
                Label {
                    Text(verbatim: message.text)
                } icon: {
                    Image(symbol: .poll)
                }
                .font(.haraka.headline)
                .foregroundStyle(.textPrimary)

                ForEach(message.pollOptions) { option in
                    optionRow(option, isChosen: option.id == myVote)
                }
                Text(voteSummary)
                    .font(.haraka.caption)
                    .foregroundStyle(.textSecondary)
            }
        }
        .padding(Spacing.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.surface, in: .rect(cornerRadius: Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(.border)
        }
        .accessibilityIdentifier("chat.poll.\(message.id)")
    }

    private var voteSummary: String {
        message.totalVotes == 1
            ? String(localized: "1 vote in total")
            : String(localized: "\(message.totalVotes) votes in total")
    }

    private func optionRow(_ option: PollOption, isChosen: Bool) -> some View {
        let count = message.voteCount(for: option.id)
        let share = ChatLogic.share(of: option.id, in: message)

        return Button {
            onVote(option)
        } label: {
            HStack(spacing: Spacing.small) {
                Text(verbatim: option.text)
                    .font(.haraka.body)
                    .foregroundStyle(isChosen ? Color.textPrimary : Color.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: count == 1 ? String(localized: "1 vote") : String(localized: "\(count) votes"))
                    .font(.haraka.subheadline.weight(.semibold))
                    .foregroundStyle(.textPrimary)
            }
            .padding(.horizontal, Spacing.cardGap)
            .frame(minHeight: Size.minTouchTarget)
            .background(alignment: .leading) {
                // The share of the votes, as a bar behind the row.
                GeometryReader { geometry in
                    Rectangle()
                        .fill(isChosen ? Color.indigoTint : Color.border.opacity(0.5))
                        .frame(width: geometry.size.width * share)
                }
                .clipShape(.rect(cornerRadius: Radius.small, style: .continuous))
            }
            .overlay {
                RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                    .strokeBorder(isChosen ? Color.ai : Color.border, lineWidth: isChosen ? 2 : 1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityHint("Votes for this answer")
        .accessibilityIdentifier("chat.poll.option.\(message.id).\(option.id)")
    }
}

/// "Ali is typing…" with moving dots (Screen 12.2, element 5).
struct TypingIndicator: View {
    let text: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: Spacing.small) {
            Image(symbol: .more)
                .font(.title3)
                .foregroundStyle(.ai)
                .symbolEffect(.variableColor.iterative, isActive: !reduceMotion)
                .accessibilityHidden(true)
            Text(verbatim: text)
                .font(.haraka.caption)
                .foregroundStyle(.textSecondary)
        }
        .padding(.horizontal, Spacing.cardGap + 2)
        .padding(.vertical, Spacing.small)
        .background(.surface, in: .capsule)
        .overlay { Capsule().strokeBorder(.border) }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("chat.typing")
    }
}

/// The message bar (Screen 12.2, element 6): `+` for a poll or a workout, the text field and Send.
struct MessageBar: View {
    @Bindable var room: ChatRoomStore
    let onMakePoll: () -> Void
    let onShareWorkout: () -> Void

    private var canSend: Bool { !ChatLogic.trimmed(room.draft).isEmpty }

    var body: some View {
        HStack(alignment: .bottom, spacing: Spacing.small) {
            Menu {
                Button("Poll", symbol: .poll, action: onMakePoll)
                    .accessibilityIdentifier("chat.attach.poll")
                Button("Share a workout", symbol: .train, action: onShareWorkout)
                    .accessibilityIdentifier("chat.attach.workout")
            } label: {
                Image(symbol: .add)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.textPrimary)
                    .frame(width: Size.minTouchTarget, height: Size.minTouchTarget)
                    .background(.border, in: .circle)
            }
            .accessibilityLabel("Add to chat")
            .accessibilityIdentifier("chat.attach")

            TextField("Message", text: $room.draft, axis: .vertical)
                .font(.haraka.body)
                .lineLimit(1...5)
                .padding(.horizontal, Spacing.cardGap + 2)
                .frame(minHeight: Size.minTouchTarget)
                .background(.surface, in: .rect(cornerRadius: Size.minTouchTarget / 2, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: Size.minTouchTarget / 2, style: .continuous).strokeBorder(.border)
                }
                .accessibilityIdentifier("chat.input")

            Button {
                Task { await room.sendDraft() }
            } label: {
                Image(symbol: .sendMessage)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.textOnAction)
                    .frame(width: Size.minTouchTarget, height: Size.minTouchTarget)
                    .background(.primaryAction, in: .circle)
                    .opacity(canSend ? 1 : 0.4)
            }
            .disabled(!canSend)
            .accessibilityLabel("Send")
            .accessibilityIdentifier("chat.send")
        }
        .padding(.horizontal, Spacing.screenMargin)
        .padding(.vertical, Spacing.small)
        .background(.appBackground)
        .onChange(of: room.draft) {
            room.draftChanged()
        }
    }
}

extension Button where Label == SwiftUI.Label<Text, Image> {
    /// A button with a localized title and a symbol from the app's symbol list, for menus.
    init(_ titleKey: LocalizedStringKey, symbol: AppSymbol, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(role: role, action: action) {
            SwiftUI.Label(titleKey, symbol: symbol)
        }
    }
}
