import SwiftUI

struct TransposeControl: View {
    let semitoneOffset: Int
    let onDecrement: () -> Void
    let onIncrement: () -> Void
    let onReset: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Text("Transpose")
                .font(.theme.caption())
                .foregroundStyle(Color.theme.secondary)
                .textCase(.uppercase)
                .tracking(1.2)

            HStack(spacing: 24) {
                Button(action: onDecrement) {
                    Image(systemName: "minus.circle.fill")
                        .font(.system(size: 36))
                        .foregroundStyle(
                            semitoneOffset > -12
                            ? Color.theme.accent
                            : Color.theme.secondary.opacity(0.3)
                        )
                }
                .disabled(semitoneOffset <= -12)

                VStack(spacing: 2) {
                    Text(semitoneLabel)
                        .font(.system(size: 32, weight: .light, design: .serif))
                        .foregroundStyle(Color.theme.primaryText)
                        .monospacedDigit()
                        .contentTransition(.numericText())

                    Text("semitones")
                        .font(.theme.caption())
                        .foregroundStyle(Color.theme.secondary)
                }
                .frame(minWidth: 80)
                .onTapGesture(perform: onReset)

                Button(action: onIncrement) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 36))
                        .foregroundStyle(
                            semitoneOffset < 12
                            ? Color.theme.accent
                            : Color.theme.secondary.opacity(0.3)
                        )
                }
                .disabled(semitoneOffset >= 12)
            }
        }
        .padding(.vertical, 16)
        .padding(.horizontal, 24)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.theme.cardBackground)
        )
    }

    private var semitoneLabel: String {
        if semitoneOffset > 0 {
            return "+\(semitoneOffset)"
        }
        return "\(semitoneOffset)"
    }
}
