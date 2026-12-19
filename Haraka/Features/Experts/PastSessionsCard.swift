import SwiftUI

/// The member's finished expert sessions, each with a Review button · Feature F14 · Owner: Tariq.
///
/// Shown on Find an Expert (every finished session) and on an Expert Profile (only that expert's).
/// A reviewed session shows the stars the member gave. It hides itself when there is nothing to show.
struct PastSessionsCard: View {
    @Environment(ExpertStore.self) private var store

    /// Only this expert's sessions, or every finished session when `nil`.
    var expertID: Expert.ID?

    @State private var reviewing: Booking?

    private var sessions: [Booking] {
        expertID.map { store.pastSessions(for: $0) } ?? store.pastSessions
    }

    var body: some View {
        Group {
            if !sessions.isEmpty {
                HarakaCard {
                    VStack(alignment: .leading, spacing: Spacing.small) {
                        Label {
                            Text("Past sessions")
                                .font(.haraka.headline)
                                .foregroundStyle(.textPrimary)
                        } icon: {
                            Image(symbol: .done)
                                .foregroundStyle(.success)
                        }
                        .accessibilityAddTraits(.isHeader)

                        ForEach(Array(sessions.enumerated()), id: \.element.id) { index, booking in
                            if index > 0 { Divider() }
                            row(booking, index: index)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityIdentifier("pastSessions")
            }
        }
        .sheet(item: $reviewing) { booking in
            ReviewSessionSheet(booking: booking)
        }
    }

    private func row(_ booking: Booking, index: Int) -> some View {
        HStack(spacing: Spacing.cardGap) {
            VStack(alignment: .leading, spacing: 2) {
                if expertID == nil {
                    Text(verbatim: store.expert(id: booking.expertID)?.name ?? String(localized: "Expert"))
                        .font(.haraka.subheadline.weight(.semibold))
                        .foregroundStyle(.textPrimary)
                }
                Text(verbatim: booking.start.formatted(date: .abbreviated, time: .shortened))
                    .font(.haraka.subheadline)
                    .foregroundStyle(expertID == nil ? Color.textSecondary : Color.textPrimary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)

            if let rating = booking.reviewRating {
                Label("\(rating)", symbol: .rating)
                    .font(.haraka.pill)
                    .foregroundStyle(.success)
                    .accessibilityLabel("You rated this session \(rating) out of 5")
                    .accessibilityIdentifier("pastSessions.rated.\(index)")
            } else {
                PillButton("Review", style: .emphasized) { reviewing = booking }
                    .accessibilityIdentifier("pastSessions.review.\(index)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pastSessions.row.\(index)")
    }
}

/// The review sheet: a 1 to 5 star rating and an optional comment. The Submit button spins, turns
/// green with "Thanks!", and the sheet closes.
struct ReviewSessionSheet: View {
    @Environment(ExpertStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let booking: Booking

    @State private var rating = 0
    @State private var text = ""
    @State private var isSaving = false
    @State private var didSave = false
    @State private var didFail = false

    private var expertName: String {
        store.expert(id: booking.expertID)?.name ?? String(localized: "this expert")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.cardGap) {
                    Text("How was your session with \(expertName)?")
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)

                    HStack(spacing: Spacing.small) {
                        ForEach(1...5, id: \.self) { star in
                            Button {
                                rating = star
                            } label: {
                                Image(symbol: star <= rating ? .rating : .favoriteOutline)
                                    .font(.title)
                                    .foregroundStyle(star <= rating ? Color.igniteStrong : Color.textSecondary)
                                    .frame(minWidth: Size.minTouchTarget, minHeight: Size.minTouchTarget)
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(star) out of 5")
                            .accessibilityAddTraits(star == rating ? .isSelected : [])
                            .accessibilityIdentifier("review.star.\(star)")
                        }
                    }
                    .harakaAnimation(Motion.standard, value: rating)
                    .sensoryFeedback(.selection, trigger: rating)

                    TextField("Add a comment (optional)", text: $text, axis: .vertical)
                        .lineLimit(3...6)
                        .font(.haraka.body)
                        .padding(Spacing.cardPadding)
                        .background(.surface, in: .rect(cornerRadius: Radius.small, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                                .strokeBorder(.border)
                        }
                        .accessibilityIdentifier("review.text")
                }
                .screenMargins()
                .padding(.vertical, Spacing.small)
            }
            .background(.appBackground)
            .navigationTitle("Review Session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("review.cancel")
                }
            }
            .safeAreaBar(edge: .bottom) {
                PrimaryButton("Submit Review", isLoading: isSaving, isSuccess: didSave, successTitle: "Thanks!") { submit() }
                    .disabled(rating == 0)
                    .frame(maxWidth: Size.controlMaxWidth)
                    .screenMargins()
                    .padding(.vertical, Spacing.small)
                    .accessibilityIdentifier("review.submit")
            }
            .alert("Couldn't save your review", isPresented: $didFail) {
                Button("OK") {}
            } message: {
                Text("Please try again.")
            }
        }
    }

    private func submit() {
        guard rating > 0, !isSaving, !didSave else { return }
        isSaving = true
        Task {
            do {
                try await store.review(booking, rating: rating, text: text)
                isSaving = false
                didSave = true
                // Let the button show "Thanks!" for a moment, then close the sheet.
                try? await Task.sleep(for: .seconds(1.1))
                dismiss()
            } catch {
                isSaving = false
                didFail = true
            }
        }
    }
}

#Preview("Past Sessions") {
    PastSessionsPreview()
}

private struct PastSessionsPreview: View {
    @State private var store = ExpertStore(service: MockExpertService(includesPastSessions: true))

    var body: some View {
        ScrollView {
            PastSessionsCard()
                .padding(Spacing.screenMargin)
        }
        .background(.appBackground)
        .environment(store)
        .task { await store.load() }
    }
}
