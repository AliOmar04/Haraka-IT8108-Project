import SwiftUI

/// Screen 15.2 Review Report · Feature F15 · Owner: Tariq.
///
/// Lets the admin review one reported post or message: the AI risk level and how many people reported
/// it, the content exactly as other members saw it, the reason and the author's history, and the
/// actions in order of severity. Removing content needs a confirmation, because it affects another member.
struct ReviewReportView: View {
    @Environment(AdminStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.floatingTabBarHeight) private var tabBarHeight

    let reportID: ModerationReport.ID

    @State private var isConfirmingRemoval = false
    @State private var isConfirmingWarning = false
    @State private var isSanctioning = false
    @State private var isSaving = false
    @State private var didFail = false
    /// The action that was saved. Its button turns into a green "done" state in place, then this screen closes.
    @State private var resolved: ModerationAction?

    var body: some View {
        if let report = store.report(id: reportID) {
            content(for: report)
        } else {
            ContentUnavailableView {
                Label("Report not found", symbol: .reports)
            } description: {
                Text("It may already have been handled.")
            }
        }
    }

    private func content(for report: ModerationReport) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                labels(for: report)
                reportedContent(for: report)
                details(for: report)
            }
            .screenMargins()
            .padding(.vertical, Spacing.small)
        }
        .background(.appBackground)
        .navigationTitle("Report #\(report.id.formatted(.number.grouping(.never)))")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaBar(edge: .bottom) {
            actions(for: report)
                .frame(maxWidth: Size.controlMaxWidth)
                .screenMargins()
                .padding(.top, Spacing.small)
                // Sits above the floating tab bar, which this screen is pushed under.
                .padding(.bottom, tabBarHeight + Spacing.small)
        }
        .confirmationDialog(
            report.contentKind == .post ? "Remove this post?" : "Remove this message?",
            isPresented: $isConfirmingRemoval,
            titleVisibility: .visible
        ) {
            // The admin picks the reason, which is sent to the author with the removal notice.
            ForEach(RemovalReason.allCases) { reason in
                Button(String(localized: reason.title), role: .destructive) { perform(.removeContent, removalReason: reason) }
                    .accessibilityIdentifier("report.reason.\(reason.rawValue)")
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(report.contentKind == .post
                 ? "The post will be hidden for everyone. Choose the reason the author will be sent."
                 : "The message will be hidden for everyone. Choose the reason the author will be sent.")
        }
        .confirmationDialog("Warn \(report.authorHandle)?", isPresented: $isConfirmingWarning, titleVisibility: .visible) {
            Button("Send Warning") { perform(.warnAuthor) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("They will get a warning about this content. The content stays visible.")
        }
        .sheet(isPresented: $isSanctioning) {
            SanctionSheet(userHandle: report.authorHandle, reportID: report.id)
        }
        .alert("Couldn't save your decision", isPresented: $didFail) {
            Button("OK") {}
        } message: {
            Text("Please try again.")
        }
    }

    // MARK: Sections

    /// AI risk level, number of reporters and the type of content.
    private func labels(for report: ModerationReport) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.small) {
                ReportPill(text: report.aiRisk.pillText, style: report.aiRisk.pillStyle)
                ReportPill(text: report.reportersText)
                ReportPill(text: Text(report.kindTitle))
            }
        }
        .scrollIndicators(.hidden)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("report.labels")
    }

    /// The content as members saw it: author, where and when, the text, and a photo if there was one.
    private func reportedContent(for report: ModerationReport) -> some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                HStack(spacing: Spacing.cardGap) {
                    Text(verbatim: initial(of: report.authorHandle))
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                        .frame(width: Size.iconCircle, height: Size.iconCircle)
                        .background(.border, in: .circle)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: report.authorHandle)
                            .font(.haraka.headline)
                            .foregroundStyle(.textPrimary)
                        Text("\(report.source) · \(report.postedAt, format: .relative(presentation: .numeric, unitsStyle: .abbreviated))")
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                    }
                }
                Text(verbatim: report.text)
                    .font(.haraka.body)
                    .foregroundStyle(.textPrimary)
                if report.hasPhoto {
                    Label("Photo attached", symbol: .photo)
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 140)
                        .background(.border, in: .rect(cornerRadius: Radius.small, style: .continuous))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("report.content")
    }

    /// Why it was reported, and the author's history.
    private func details(for report: ModerationReport) -> some View {
        HarakaCard {
            VStack(spacing: Spacing.small) {
                LabeledContent("Reason") {
                    Text(verbatim: report.reason)
                        .multilineTextAlignment(.trailing)
                }
                Divider()
                LabeledContent("Account created") {
                    Text(report.authorJoinedAt, format: .relative(presentation: .numeric, unitsStyle: .wide))
                }
                Divider()
                LabeledContent("Previous warnings") {
                    Text(report.authorWarnings.formatted())
                }
                if let sanction = store.activeSanction(for: report.authorHandle) {
                    Divider()
                    LabeledContent("Account") {
                        if let endsAt = sanction.endsAt {
                            Text("Suspended until \(endsAt.formatted(date: .abbreviated, time: .omitted))")
                        } else {
                            Text("Banned")
                        }
                    }
                    .accessibilityIdentifier("report.accountStatus")
                }
            }
            .font(.haraka.subheadline)
            .foregroundStyle(.textPrimary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("report.details")
    }

    /// Actions in order of severity: remove, warn, dismiss. The one chosen shows what happened to it
    /// in the button itself; the others fade.
    private func actions(for report: ModerationReport) -> some View {
        VStack(spacing: Spacing.cardGap) {
            Button {
                isConfirmingRemoval = true
            } label: {
                HStack(spacing: Spacing.small) {
                    if resolved == .removeContent {
                        SuccessCheckmark(tint: .alert, size: 22)
                        Text("Removed")
                    } else {
                        Label(report.contentKind == .post ? "Remove Post" : "Remove Message", symbol: .delete)
                    }
                }
                .contentTransition(.interpolate)
            }
            .buttonStyle(DestructiveOutlineStyle())
            .harakaSuccessPulse(trigger: resolved == .removeContent)
            .sensoryFeedback(.success, trigger: resolved) { _, new in new == .removeContent }
            .opacity(fades(.removeContent))
            .accessibilityIdentifier("report.remove")

            // Locks the author out of the app, separately from what happens to this content.
            Button {
                isSanctioning = true
            } label: {
                Text("Suspend or Ban \(report.authorHandle)")
            }
            .buttonStyle(OutlineButtonStyle())
            .opacity(resolved == nil ? 1 : 0.35)
            .accessibilityIdentifier("report.sanction")

            HStack(spacing: Spacing.cardGap) {
                SecondaryButton("Warn User", isSuccess: resolved == .warnAuthor, successTitle: "Warned") {
                    isConfirmingWarning = true
                }
                .opacity(fades(.warnAuthor))
                .accessibilityIdentifier("report.warn")

                Button { perform(.dismiss) } label: {
                    HStack(spacing: Spacing.small) {
                        if resolved == .dismiss {
                            SuccessCheckmark(tint: .textPrimary, size: 22)
                            Text("Dismissed")
                        } else {
                            Text("Dismiss")
                        }
                    }
                    .contentTransition(.interpolate)
                }
                .buttonStyle(OutlineButtonStyle())
                .harakaSuccessPulse(trigger: resolved == .dismiss)
                .sensoryFeedback(.success, trigger: resolved) { _, new in new == .dismiss }
                .opacity(fades(.dismiss))
                .accessibilityIdentifier("report.dismiss")
            }
        }
        .harakaAnimation(Motion.celebrate, value: resolved)
        .allowsHitTesting(resolved == nil)
        // Once resolved the report is no longer open, but the chosen button must not look disabled.
        .disabled(isSaving || (report.status != .open && resolved == nil))
    }

    /// Fades the buttons that were not chosen once an action is saved.
    private func fades(_ action: ModerationAction) -> Double {
        resolved == nil || resolved == action ? 1 : 0.35
    }

    /// The first letter of the name after the "user_" prefix, e.g. "F" for user_fit99.
    private func initial(of handle: String) -> String {
        let name = handle.hasPrefix("user_") ? String(handle.dropFirst(5)) : handle
        return String(name.prefix(1)).uppercased()
    }

    // MARK: Actions

    private func perform(_ action: ModerationAction, removalReason: RemovalReason? = nil) {
        guard resolved == nil, !isSaving else { return }
        isSaving = true
        Task {
            do {
                try await store.resolve(reportID, with: action, removalReason: removalReason)
                isSaving = false
                resolved = action
                // Let the chosen button show its green "done" state for a moment, then close the screen.
                try? await Task.sleep(for: .seconds(1.1))
                dismiss()
            } catch {
                isSaving = false
                didFail = true
            }
        }
    }
}

#Preview("Review Report") {
    NavigationStack {
        ReviewReportView(reportID: 2041)
    }
    .environment(previewAdminStore())
}

#Preview("Review Report — Dark") {
    NavigationStack {
        ReviewReportView(reportID: 2041)
    }
    .environment(previewAdminStore())
    .preferredColorScheme(.dark)
}

/// A store with the sample data already loaded, for previews.
@MainActor
private func previewAdminStore() -> AdminStore {
    let store = AdminStore()
    Task { await store.load() }
    return store
}
