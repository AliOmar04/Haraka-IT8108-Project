import SwiftUI

/// Screen 13.5 Enrolled Clients · Feature F13 · Owner: Tariq.
/// Lists the clients enrolled in one program with how far each has got, and lets the coach take a
/// client off the program. Opened from "Enrolled clients" in the Program Builder.
struct EnrolledClientsView: View {
    @Environment(CoachStore.self) private var store

    let programID: CoachProgram.ID

    @State private var clientToRemove: Client?
    @State private var failedToRemove = false

    private var program: CoachProgram? { store.program(id: programID) }

    private var clients: [Client] {
        guard let program else { return [] }
        return program.assignedClientIDs.compactMap { store.client(id: $0) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                if clients.isEmpty {
                    ContentUnavailableView {
                        Label("No clients enrolled", symbol: .people)
                    } description: {
                        Text("Assign this program to clients from the Program Builder.")
                    }
                } else {
                    ForEach(clients) { client in
                        row(for: client)
                    }
                }
            }
            .readableColumn()
            .screenMargins()
            .padding(.vertical, Spacing.small)
        }
        .clearsFloatingTabBar()
        .background(.appBackground)
        .navigationTitle(program?.name ?? "Enrolled Clients")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if !store.hasLoaded { await store.load() }
        }
        .confirmationDialog(
            "Remove from this program?",
            isPresented: Binding(get: { clientToRemove != nil }, set: { if !$0 { clientToRemove = nil } }),
            titleVisibility: .visible,
            presenting: clientToRemove
        ) { client in
            Button("Remove \(client.name)", role: .destructive) { remove(client) }
            Button("Keep", role: .cancel) {}
        } message: { client in
            Text("\(client.name) keeps their workout history, but no longer follows this program.")
        }
        .alert("Couldn't remove the client", isPresented: $failedToRemove) {
            Button("OK") {}
        } message: {
            Text("Please try again.")
        }
    }

    private func row(for client: Client) -> some View {
        let progress = store.progress(for: client.id)
        return HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.small) {
                HStack(spacing: Spacing.cardGap) {
                    ClientAvatar()
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: client.name)
                            .font(.haraka.headline)
                            .foregroundStyle(.textPrimary)
                        Text(verbatim: client.goal)
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                ProgressView(value: progress.fraction)
                    .tint(.primaryAction)
                if progress.workouts == 0 {
                    Text("No workouts completed yet")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                } else {
                    Text("^[\(progress.workouts) workouts](inflect: true) · \(progress.completedSets)/\(progress.plannedSets) sets · \(progress.reviewed) reviewed")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                }
                Button("Remove from Program", role: .destructive) {
                    clientToRemove = client
                }
                .font(.haraka.subheadline)
                .frame(minHeight: Size.minTouchTarget)
                .accessibilityIdentifier("enrolled.remove.\(client.id)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("enrolled.row.\(client.id)")
    }

    private func remove(_ client: Client) {
        Task {
            do {
                try await store.unassign(client.id)
            } catch {
                failedToRemove = true
            }
        }
    }
}

#Preview("Enrolled Clients") {
    NavigationStack {
        EnrolledClientsView(programID: SampleCoaching.programs[0].id)
    }
    .environment(CoachStore())
}
