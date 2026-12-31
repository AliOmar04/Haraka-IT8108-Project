import SwiftUI

/// Screen 10.2 Create Challenge · Feature F10 · Owner: Khalid.
///
/// A focused form shown as a sheet: name, type, duration, who to invite and optional stakes.
struct CreateChallengeView: View {
    @Environment(ChallengeStore.self) private var store
    @Environment(ChatStore.self) private var chatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var draft: ChallengeDraft
    /// The draft as opened, to know whether closing would lose anything.
    private let original: ChallengeDraft
    private let onCreate: () -> Void

    @State private var isConfirmingDiscard = false
    @State private var isWorking = false
    /// True once the challenge is saved. The button turns green and says "Created", then the screen closes.
    @State private var didCreate = false
    @State private var didFail = false
    /// Everyone invited is no longer a friend or in the group.
    @State private var isInviteeGone = false

    init(draft: ChallengeDraft = ChallengeDraft(), onCreate: @escaping () -> Void = {}) {
        _draft = State(initialValue: draft)
        original = draft
        self.onCreate = onCreate
    }

    private var hasChanges: Bool { draft != original }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.cardGap) {
                    field("Challenge name", prompt: "Weekend Steps Battle", text: $draft.name, identifier: "create.name")

                    label("Challenge type")
                    typeTiles

                    if draft.kind == .habit {
                        field("Daily goal (optional)", prompt: "8 glasses daily", text: $draft.habitGoal, identifier: "create.habitGoal")
                    }

                    label("Duration")
                    Picker("Duration", selection: $draft.duration) {
                        ForEach(ChallengeDuration.allCases) { duration in
                            Text("\(duration.rawValue) days").tag(duration)
                        }
                    }
                    .pickerStyle(.segmented)

                    label("Invite friends")
                    inviteList
                    Text("After you create it, you can cancel the challenge but not change it.")
                        .font(.haraka.caption)
                        .foregroundStyle(.textSecondary)

                    field("Friendly stakes (optional)", prompt: "Loser buys karak for everyone", text: $draft.stakes, identifier: "create.stakes")
                }
                .frame(maxWidth: Size.controlMaxWidth)
                .frame(maxWidth: .infinity)
                .screenMargins()
                .padding(.vertical, Spacing.small)
            }
            .scrollDismissesKeyboard(.interactively)
            // Nothing can change while the challenge is being made.
            .disabled(isWorking || didCreate)
            .background(.appBackground)
            .safeAreaBar(edge: .bottom) {
                VStack(spacing: Spacing.xSmall) {
                    if !draft.isValid {
                        Text("Add a name and invite at least one friend or group.")
                            .font(.haraka.caption)
                            .foregroundStyle(.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    PrimaryButton("Create Challenge", isLoading: isWorking, isSuccess: didCreate, successTitle: "Created") { create() }
                        // The button shows its own spinner and done state, so it only greys out for an invalid draft.
                        .disabled(!draft.isValid)
                        .accessibilityIdentifier("create.submit")
                }
                .frame(maxWidth: Size.controlMaxWidth)
                .screenMargins()
                .padding(.vertical, Spacing.small)
                // Solid, so the form doesn't show through the faded button and its hint.
                .frame(maxWidth: .infinity)
                .background(.appBackground)
            }
            // Also runs when coming back from Friends, so a new friend can be invited.
            .onAppear {
                Task {
                    await store.loadFriends()
                    // Someone removed on the Friends screen is no longer invited.
                    draft.friendIDs.formIntersection(store.friends.map(\.id))
                }
            }
            .navigationTitle("New Challenge")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if hasChanges {
                            isConfirmingDiscard = true
                        } else {
                            dismiss()
                        }
                    }
                    .disabled(isWorking || didCreate)
                    .accessibilityIdentifier("create.cancel")
                    .confirmationDialog("Discard this challenge?", isPresented: $isConfirmingDiscard, titleVisibility: .visible) {
                        Button("Discard Challenge", role: .destructive) { dismiss() }
                        Button("Keep Editing", role: .cancel) {}
                    }
                }
            }
            .alert("Couldn't create the challenge", isPresented: $didFail) {
                Button("OK", role: .cancel) {}
            } message: {
                if isInviteeGone {
                    Text("Someone you invited is no longer a friend. Choose who to invite again.")
                } else {
                    Text("Please try again.")
                }
            }
        }
        // Swiping down must not silently throw away what was typed.
        .interactiveDismissDisabled(hasChanges || isWorking || didCreate)
    }

    // MARK: Parts

    private func label(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.haraka.subheadline.weight(.semibold))
            .foregroundStyle(.textSecondary)
            .accessibilityAddTraits(.isHeader)
    }

    private func field(
        _ title: LocalizedStringKey,
        prompt: LocalizedStringKey,
        text: Binding<String>,
        identifier: String
    ) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            label(title)
            TextField(title, text: text, prompt: Text(prompt))
                .font(.haraka.body)
                .padding(.horizontal, Spacing.cardPadding)
                .frame(minHeight: Size.primaryButtonHeight)
                .background(.surface, in: .rect(cornerRadius: Radius.card, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                        .strokeBorder(Color.border)
                }
                .accessibilityIdentifier(identifier)
        }
    }

    private var typeTiles: some View {
        LazyVGrid(
            // One tile per row at accessibility sizes, so the type names aren't split mid-word.
            columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 280 : 150), spacing: Spacing.tileGap, alignment: .top)],
            spacing: Spacing.tileGap
        ) {
            ForEach(ChallengeKind.allCases) { typeTile($0) }
        }
    }

    private func typeTile(_ kind: ChallengeKind) -> some View {
        let isSelected = draft.kind == kind

        return Button {
            draft.kind = kind
        } label: {
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                Label {
                    Text(kind.title)
                } icon: {
                    Image(symbol: kind.symbol)
                }
                .font(.haraka.headline)
                .foregroundStyle(.textPrimary)

                Text(kind.subtitle)
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
            }
            .padding(Spacing.cardGap)
            .frame(maxWidth: .infinity, minHeight: Size.statTileHeight, alignment: .leading)
            .background(isSelected ? Color.igniteTint : Color.surface, in: .rect(cornerRadius: Radius.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(isSelected ? Color.primaryAction : Color.border, lineWidth: isSelected ? 2 : 1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("create.type.\(kind.rawValue)")
    }

    private var inviteList: some View {
        HarakaCard {
            VStack(spacing: Spacing.cardGap) {
                if store.friends.isEmpty {
                    Text("You haven't added any friends yet.")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(store.friends) { friend in
                    inviteRow(
                        name: Text(verbatim: friend.name),
                        detail: detail(of: friend),
                        isSelected: draft.friendIDs.contains(friend.id),
                        identifier: "create.friend.\(friend.id)"
                    ) {
                        if draft.friendIDs.contains(friend.id) {
                            draft.friendIDs.remove(friend.id)
                        } else {
                            draft.friendIDs.insert(friend.id)
                        }
                    }
                }
                ForEach(store.groups) { group in
                    let members = group.memberCount.formatted(.number.notation(.compactName))
                    inviteRow(
                        name: Text("Group: \(group.name)"),
                        detail: group.memberCount == 1 ? Text("1 member") : Text("\(members) members"),
                        isSelected: draft.groupID == group.id,
                        identifier: "create.group.\(group.id)",
                        isGroup: true
                    ) {
                        draft.groupID = draft.groupID == group.id ? nil : group.id
                    }
                }
                NavigationLink {
                    FriendsView()
                } label: {
                    Label("Find Friends", symbol: .addUser)
                        .font(.haraka.headline)
                        .foregroundStyle(.textLink)
                        .frame(maxWidth: .infinity, minHeight: Size.minTouchTarget, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("create.findFriends")
            }
        }
    }

    /// "Level 8 · 9.1K steps/day", for friends whose numbers are known.
    private func detail(of friend: Friend) -> Text? {
        guard let level = friend.level, let average = friend.averageDailySteps else { return nil }
        let steps = average.formatted(.number.notation(.compactName))
        return Text("Level \(level) · \(steps) steps/day")
    }

    private func inviteRow(
        name: Text,
        detail: Text?,
        isSelected: Bool,
        identifier: String,
        isGroup: Bool = false,
        toggle: @escaping () -> Void
    ) -> some View {
        Button(action: toggle) {
            HStack(spacing: Spacing.cardGap) {
                if isGroup {
                    Image(symbol: .community)
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textPrimary)
                        .frame(width: Size.iconCircle, height: Size.iconCircle)
                        .background(.border, in: .rect(cornerRadius: Radius.small, style: .continuous))
                        .accessibilityHidden(true)
                } else {
                    AvatarCircle()
                }
                VStack(alignment: .leading, spacing: 2) {
                    name
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                    if let detail {
                        detail
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                // A filled tick or an empty circle, so the choice doesn't rely on colour.
                Image(symbol: isSelected ? .done : .notDone)
                    .symbolVariant(isSelected ? .circle.fill : .none)
                    .font(.title3)
                    .foregroundStyle(isSelected ? Color.success : Color.textSecondary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: Size.minTouchTarget)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }

    private func create() {
        guard !isWorking, !didCreate else { return }
        isWorking = true
        Task {
            do {
                let challenge = try await store.create(draft)
                if challenge.isShared {
                    await chatStore.prepareChat(for: .challenge(id: challenge.id, name: challenge.name))
                }
                isWorking = false
                didCreate = true
                // Let the button show "Created" for a moment, then close.
                try? await Task.sleep(for: .seconds(1.1))
                onCreate()
                dismiss()
            } catch {
                isInviteeGone = error as? ChallengeError == .invalidDraft
                if isInviteeGone {
                    await store.loadFriends()
                    draft.friendIDs.formIntersection(store.friends.map(\.id))
                }
                isWorking = false
                didFail = true
            }
        }
    }
}

#Preview("Create Challenge") {
    CreateChallengeView()
        .environment(PreviewStores.challenges())
        .environment(FriendStore())
        .environment(ChatStore())
}
