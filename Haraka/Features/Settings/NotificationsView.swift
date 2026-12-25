import SwiftUI

/// Notifications · Owner: Tariq. The list behind the bell: bookings, coach feedback, challenges,
/// community and moderation updates. Unread ones have a dot; tapping one marks it read; swipe to
/// delete; "Mark all read" clears every dot.
struct NotificationsView: View {
    @Environment(NotificationStore.self) private var store

    @State private var failure = false

    var body: some View {
        Group {
            if !store.hasLoaded {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if store.notifications.isEmpty {
                ContentUnavailableView {
                    Label("No notifications", symbol: .notifications)
                } description: {
                    Text("Booking updates and coach feedback appear here.")
                }
                .accessibilityIdentifier("notifications.empty")
            } else {
                List {
                    ForEach(store.notifications) { item in
                        row(item)
                            .listRowBackground(Color.surface)
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) { run { try await store.delete(item.id) } } label: {
                                    Label("Delete", symbol: .delete)
                                }
                                .accessibilityIdentifier("notifications.delete.\(item.id)")
                            }
                    }
                }
                .scrollContentBackground(.hidden)
            }
        }
        .background(.appBackground)
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Mark all read") { run { try await store.markAllRead() } }
                    .disabled(store.unreadCount == 0)
                    .accessibilityIdentifier("notifications.markAll")
            }
        }
        .task { if !store.hasLoaded { await store.load() } }
        .harakaAnimation(Motion.standard, value: store.notifications.map(\.id))
        .alert("Couldn't update notifications", isPresented: $failure) {
            Button("OK") {}
        } message: {
            Text("Please try again.")
        }
    }

    private func row(_ item: AppNotification) -> some View {
        Button {
            run { try await store.markRead(item.id) }
        } label: {
            HStack(alignment: .top, spacing: Spacing.cardGap) {
                Image(symbol: item.kind.symbol)
                    .foregroundStyle(.igniteStrong)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: item.title)
                        .font(.haraka.subheadline.weight(item.isRead ? .regular : .semibold))
                        .foregroundStyle(.textPrimary)
                    Text(verbatim: item.message)
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                    Text(item.date.formatted(.relative(presentation: .named)))
                        .font(.haraka.caption)
                        .foregroundStyle(.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !item.isRead {
                    Circle()
                        .fill(Color.alert)
                        .frame(width: 10, height: 10)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityValue(item.isRead ? Text("Read") : Text("Unread"))
        .accessibilityIdentifier("notifications.row.\(item.id)")
    }

    private func run(_ action: @escaping () async throws -> Void) {
        Task {
            do { try await action() } catch { failure = true }
        }
    }
}

extension NotificationKind {
    var symbol: AppSymbol {
        switch self {
        case .booking: .schedule
        case .coachFeedback: .messages
        case .challenge: .rating
        case .community: .people
        case .moderation: .verify
        case .reminder: .notifications
        }
    }
}

/// The bell for a screen's toolbar. Shows how many notifications are unread and opens the list.
struct NotificationBellButton: View {
    @Environment(NotificationStore.self) private var store

    var body: some View {
        NavigationLink(value: SettingsRoute.notifications) {
            Image(symbol: .notifications)
                .overlay(alignment: .topTrailing) {
                    if store.unreadCount > 0 {
                        Text(verbatim: "\(store.unreadCount)")
                            .font(.caption2.bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .background(Color.alert, in: .capsule)
                            .offset(x: 8, y: -8)
                            .accessibilityHidden(true)
                    }
                }
        }
        .accessibilityLabel(store.unreadCount > 0 ? Text("Notifications, \(store.unreadCount) unread") : Text("Notifications"))
        .accessibilityIdentifier("bell")
        .task { if !store.hasLoaded { await store.load() } }
    }
}

#Preview("Notifications") {
    NavigationStack {
        NotificationsView()
    }
    .environment(NotificationStore())
}
