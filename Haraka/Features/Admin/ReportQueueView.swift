import SwiftUI

/// The Reports tab, also opened from "Review" on the Overview: every open report, riskiest first.
/// Tapping one opens Review Report (Screen 15.2).
struct ReportQueueView: View {
    @Environment(AdminStore.self) private var store
    @Environment(\.floatingTabBarHeight) private var tabBarHeight

    @State private var showsHighRiskOnly = false

    private var reports: [ModerationReport] {
        showsHighRiskOnly ? store.openReports.filter { $0.aiRisk == .high } : store.openReports
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                if !store.hasLoaded {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.top, Spacing.cardGap * 3)
                } else if store.didFailToLoad {
                    ContentUnavailableView {
                        Label("Couldn't load the reports", symbol: .reports)
                    } description: {
                        Text("Please try again.")
                    } actions: {
                        Button("Try Again") { Task { await store.load() } }
                    }
                } else {
                    Picker("Show", selection: $showsHighRiskOnly) {
                        Text("All \(store.openReports.count)").tag(false)
                        Text("High risk \(store.highRiskCount)").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("reports.filter")

                    if reports.isEmpty {
                        ContentUnavailableView {
                            Label("All caught up", symbol: .done)
                        } description: {
                            Text(showsHighRiskOnly ? "No high-risk reports are waiting." : "No reports are waiting for review.")
                        }
                    } else {
                        CardGrid {
                            ForEach(reports) { report in
                                NavigationLink(value: AdminRoute.report(report.id)) {
                                    ReportRow(report: report)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("reports.row.\(report.id)")
                            }
                        }
                    }
                }
            }
            .screenMargins()
            .padding(.vertical, Spacing.small)
        }
        .contentMargins(.bottom, tabBarHeight, for: .scrollContent)
        .background(.appBackground)
        .navigationTitle("Reports")
        .navigationBarTitleDisplayMode(.large)
        // Pull down, or tap Refresh, for reports sent since the list was loaded.
        .refreshable { await store.load() }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Refresh", systemImage: "arrow.clockwise") {
                    Task { await refresh() }
                }
                .disabled(isRefreshing)
                .accessibilityIdentifier("reports.refresh")
            }
        }
        .task {
            if !store.hasLoaded { await store.load() }
        }
    }

    @State private var isRefreshing = false

    private func refresh() async {
        isRefreshing = true
        await store.load()
        isRefreshing = false
    }
}

/// One report in the queue: risk and type, the start of the content, and who wrote it.
private struct ReportRow: View {
    let report: ModerationReport

    var body: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.small) {
                AccessibleRow(spacing: Spacing.small) {
                    ReportPill(text: report.aiRisk.pillText, style: report.aiRisk.pillStyle)
                    ReportPill(text: Text(report.kindTitle))
                    Spacer(minLength: 0)
                    Image(symbol: .disclosure)
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                        .accessibilityHidden(true)
                }
                Group {
                    if report.text.isEmpty && report.hasPhoto {
                        Label("Photo post", symbol: .photo)
                    } else {
                        Text(verbatim: report.text)
                    }
                }
                .font(.haraka.body)
                .foregroundStyle(.textPrimary)
                .multilineTextAlignment(.leading)
                .lineLimit(2)
                Text("\(report.authorHandle) · \(reporterCountText(report)) · \(report.postedAt, format: .relative(presentation: .numeric, unitsStyle: .abbreviated))")
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the report")
    }
}

#Preview("Report queue") {
    NavigationStack {
        ReportQueueView()
    }
    .environment(AdminStore())
}

#Preview("Report queue — Dark") {
    NavigationStack {
        ReportQueueView()
    }
    .environment(AdminStore())
    .preferredColorScheme(.dark)
}

private extension ReportRow {
    /// "1 report" or "3 reports".
    func reporterCountText(_ report: ModerationReport) -> String {
        report.reporterCount == 1 ? String(localized: "1 report") : String(localized: "\(report.reporterCount) reports")
    }
}
