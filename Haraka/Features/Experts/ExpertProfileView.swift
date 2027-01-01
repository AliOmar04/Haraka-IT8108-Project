import SwiftUI

/// Screen 14.2 Expert Profile · Feature F14 · Owner: Tariq.
///
/// Helps the member decide whether to book an expert: the verified badge and credentials, specialties,
/// key stats, a short bio, recent reviews, and the two actions fixed at the bottom.
struct ExpertProfileView: View {
    @Environment(ExpertStore.self) private var store
    @Environment(\.floatingTabBarHeight) private var tabBarHeight

    /// The expert's name, as the route passes it (see `TrainDestination`).
    let name: String
    /// Their id, when the link knows it. Two experts can have the same name.
    var id: Expert.ID?

    @State private var isBooking = false

    private var expert: Expert? {
        if let id { return store.expert(id: id) }
        return store.expert(named: name)
    }

    var body: some View {
        Group {
            if let expert {
                content(for: expert)
            } else if store.hasLoaded {
                ContentUnavailableView {
                    Label("Expert not found", symbol: .verify)
                } description: {
                    Text("This expert may no longer be available.")
                }
            } else {
                ProgressView()
            }
        }
        .task {
            await store.refresh()
        }
    }

    private func content(for expert: Expert) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                header(for: expert)
                // Upcoming sessions with this expert, each with Cancel. Hidden until one is booked.
                UpcomingSessionsCard(title: "Your sessions with \(expert.name)", expertID: expert.id)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("expert.nextBooking")
                PastSessionsCard(expertID: expert.id)
                stats(for: expert)
                about(for: expert)
                reviews(for: expert)
            }
            .readableColumn()
            .screenMargins()
            .padding(.vertical, Spacing.small)
        }
        .background(.appBackground)
        .navigationTitle(expert.name)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isBooking) {
            BookSessionSheet(expert: expert, firstDay: store.bookableDays().first ?? .now)
        }
        .safeAreaBar(edge: .bottom) {
            actions(for: expert)
                .frame(maxWidth: Size.controlMaxWidth)
                .screenMargins()
                .padding(.top, Spacing.small)
                // Sits above the floating tab bar, which this screen is pushed under.
                .padding(.bottom, tabBarHeight + Spacing.small)
        }
    }

    // MARK: Sections

    private func header(for expert: Expert) -> some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.small) {
                HStack(spacing: Spacing.cardGap) {
                    Text(verbatim: initials(of: expert.name))
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                        // Shrinks to fit the fixed circle at large text sizes instead of showing "…".
                        .lineLimit(1)
                        .minimumScaleFactor(0.3)
                        .padding(Spacing.xSmall)
                        .frame(width: 56, height: 56)
                        .background(.border, in: .circle)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: Spacing.xSmall) {
                            Text(verbatim: expert.name)
                                .font(.haraka.title)
                                .foregroundStyle(.textPrimary)
                            if expert.isVerified {
                                Label("Verified", symbol: .verify)
                                    .labelStyle(.iconOnly)
                                    .foregroundStyle(.success)
                            }
                        }
                        Group {
                            if let gender = expert.gender {
                                Text("\(Text(expert.kind.singularTitle)) · \(Text(gender.title))")
                            } else {
                                Text(expert.kind.singularTitle)
                            }
                        }
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                        .accessibilityIdentifier("expertProfile.kind")
                    }
                }
                ForEach(expert.credentials, id: \.self) { credential in
                    Label {
                        Text(verbatim: credential)
                    } icon: {
                        Image(symbol: .done)
                            .foregroundStyle(.success)
                    }
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
                }
                HStack(spacing: Spacing.xSmall) {
                    Image(symbol: .rating)
                        .foregroundStyle(.igniteStrong)
                        .accessibilityHidden(true)
                    Text(verbatim: expert.ratingText)
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                }
                specialties(for: expert)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("expert.header")
    }

    /// The expert's areas of focus as chips.
    private func specialties(for expert: Expert) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.small) {
                ForEach(expert.specialties, id: \.self) { specialty in
                    Text(verbatim: specialty)
                        .font(.haraka.caption)
                        .foregroundStyle(.textPrimary)
                        .padding(.horizontal, Spacing.small)
                        .padding(.vertical, Spacing.xSmall)
                        .background(.surface, in: .capsule)
                        .overlay {
                            Capsule().strokeBorder(.border)
                        }
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func stats(for expert: Expert) -> some View {
        AccessibleRow(spacing: Spacing.cardGap) {
            StatTile(symbol: .schedule, tint: .indigoStrong, label: "Years", value: "\(expert.yearsExperience)")
            StatTile(symbol: .people, tint: .igniteStrong, label: "Clients", value: "\(expert.clientCount)")
            StatTile(symbol: .price, tint: .success, label: "Price", value: expert.priceText)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("expert.stats")
    }

    private func about(for expert: Expert) -> some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("About")
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                if !expert.bio.isEmpty {
                    Text(verbatim: expert.bio)
                        .font(.haraka.body)
                        .foregroundStyle(.textPrimary)
                }
                if !expert.languages.isEmpty {
                    Text(verbatim: "Languages: \(expert.languages.joined(separator: ", "))")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                }
                Text("Sessions: In person")
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func reviews(for expert: Expert) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text("Reviews")
                .font(.haraka.headline)
                .foregroundStyle(.textPrimary)
            if expert.reviews.isEmpty {
                Text("No reviews yet.")
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
            } else {
                ForEach(expert.reviews) { review in
                    HarakaCard {
                        VStack(alignment: .leading, spacing: Spacing.xSmall) {
                            HStack {
                                Text(verbatim: review.authorName)
                                    .font(.haraka.headline)
                                    .foregroundStyle(.textPrimary)
                                Spacer()
                                Text(verbatim: String(repeating: "★", count: review.rating))
                                    .foregroundStyle(.igniteStrong)
                                    .accessibilityLabel("\(review.rating) out of 5 stars")
                            }
                            Text(verbatim: review.text)
                                .font(.haraka.body)
                                .foregroundStyle(.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }

    /// Message (opens chat, Feature 12) and Book Session (opens the booking sheet, Screen 14.3).
    private func actions(for expert: Expert) -> some View {
        // Stacks at accessibility sizes so the button titles aren't split.
        AccessibleRow(spacing: Spacing.cardGap) {
            NavigationLink {
                ChatRoomView(target: .person(id: expert.id, name: expert.name))
            } label: {
                Text("Message")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(OutlineButtonStyle())
            .accessibilityIdentifier("expert.message")

            PrimaryButton("Book Session") {
                isBooking = true
            }
            .accessibilityIdentifier("expert.book")
        }
    }

    private func initials(of name: String) -> String {
        name.split(separator: " ").prefix(2).compactMap { $0.first.map(String.init) }.joined()
    }
}

#Preview("Expert Profile") {
    NavigationStack {
        ExpertProfileView(name: "Lina A.")
    }
    .environment(previewExpertStore())
}

#Preview("Expert Profile — Dark") {
    NavigationStack {
        ExpertProfileView(name: "Lina A.")
    }
    .environment(previewExpertStore())
    .preferredColorScheme(.dark)
}

@MainActor
private func previewExpertStore() -> ExpertStore {
    let store = ExpertStore()
    Task { await store.load() }
    return store
}
