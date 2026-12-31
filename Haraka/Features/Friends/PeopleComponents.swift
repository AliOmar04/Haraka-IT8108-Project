import SwiftUI

// Small parts shared by Friends and a chat's Members list.

/// The field that finds someone to add: an "add person" icon, the name, and an X to clear it.
/// It says "add", so it isn't taken for a search through the people already listed below it.
struct AddPersonField: View {
    let prompt: LocalizedStringKey
    @Binding var text: String
    let identifier: String

    var body: some View {
        HStack(spacing: Spacing.small) {
            Image(symbol: .addUser)
                .foregroundStyle(.textLink)
                .accessibilityHidden(true)
            TextField(prompt, text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .accessibilityIdentifier(identifier)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(symbol: .close)
                        .symbolVariant(.circle.fill)
                        .foregroundStyle(.textSecondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Clear name")
            }
        }
    }
}

/// A round icon button at the end of a person's row, such as add, accept or decline.
/// The icon has no words, so it always needs a spoken label.
struct PersonIconButton: View {
    let symbol: AppSymbol
    /// Orange for the action people came for, grey for the other one.
    var isProminent = false
    let label: Text
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(symbol: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isProminent ? Color.textLink : Color.textPrimary)
                .frame(width: 36, height: 36)
                .background(isProminent ? Color.igniteTint : Color.border, in: .circle)
                .frame(width: Size.minTouchTarget, height: Size.minTouchTarget)
                .contentShape(.rect)
        }
        // Each button is its own target inside a list row.
        .buttonStyle(.borderless)
        .accessibilityLabel(label)
    }
}

#Preview("People buttons — Dark") {
    List {
        AddPersonField(prompt: "Add a friend by name", text: .constant("Om"), identifier: "preview")
        HStack {
            PersonIconButton(symbol: .close, label: Text(verbatim: "Decline")) {}
            PersonIconButton(symbol: .done, isProminent: true, label: Text(verbatim: "Accept")) {}
            PersonIconButton(symbol: .addUser, isProminent: true, label: Text(verbatim: "Add")) {}
        }
    }
    .preferredColorScheme(.dark)
}
