import SwiftUI

/// Form tips for one exercise, shown from the Library and during a workout.
struct FormGuideSheet: View {
    let exercise: Exercise
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.cardGap) {
                    Text(exercise.muscleGroup)
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)

                    ForEach(Array(exercise.formCues.enumerated()), id: \.offset) { index, cue in
                        HStack(alignment: .firstTextBaseline, spacing: Spacing.cardGap) {
                            Text(verbatim: "\(index + 1)")
                                .font(.haraka.headline)
                                .foregroundStyle(.textLink)
                                .frame(minWidth: 20)
                            Text(cue)
                                .font(.haraka.body)
                                .foregroundStyle(.textPrimary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .padding(Spacing.screenMargin)
            }
            .background(.appBackground)
            .navigationTitle(exercise.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
