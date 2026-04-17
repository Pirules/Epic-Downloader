import SwiftUI

struct SearchBarView: View {
    @Binding var text: String
    @FocusState private var isFocused: Bool
    var onCommit: () -> Void = {}

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 20, weight: .light))
                .foregroundStyle(
                    text.isEmpty ? Color.theme.secondary : Color.theme.accent
                )

            TextField("Search for a song...", text: $text)
                .font(.theme.body())
                .foregroundStyle(Color.theme.primaryText)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .focused($isFocused)
                .onSubmit(onCommit)

            if !text.isEmpty {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        text = ""
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(Color.theme.secondary)
                }
                .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.theme.cardBackground)
                .shadow(
                    color: Color.black.opacity(0.06),
                    radius: 12, x: 0, y: 4
                )
        )
        .animation(.easeInOut(duration: 0.2), value: text.isEmpty)
    }
}
