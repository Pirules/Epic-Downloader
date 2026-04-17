import SwiftUI

struct WaveformView: View {
    let isPlaying: Bool
    let progress: Double
    var barCount: Int = 40
    var height: CGFloat = 32

    @State private var animationValues: [CGFloat] = []

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 2) {
                ForEach(0..<barCount, id: \.self) { index in
                    let barProgress = Double(index) / Double(barCount)
                    let isPast = barProgress <= progress

                    RoundedRectangle(cornerRadius: 1)
                        .fill(isPast ? Color.theme.accent : Color.theme.secondary.opacity(0.25))
                        .frame(
                            width: max(1, (geo.size.width - CGFloat(barCount - 1) * 2) / CGFloat(barCount)),
                            height: barHeight(for: index)
                        )
                        .animation(
                            isPlaying
                            ? .easeInOut(duration: Double.random(in: 0.3...0.8))
                              .repeatForever(autoreverses: true)
                              .delay(Double(index) * 0.02)
                            : .easeOut(duration: 0.3),
                            value: isPlaying
                        )
                }
            }
            .frame(height: height, alignment: .center)
        }
        .frame(height: height)
        .onAppear {
            animationValues = (0..<barCount).map { _ in CGFloat.random(in: 0.3...1.0) }
        }
    }

    private func barHeight(for index: Int) -> CGFloat {
        if isPlaying {
            let seed = sin(Double(index) * 0.5) * 0.5 + 0.5
            return height * CGFloat(seed * 0.7 + 0.3)
        } else {
            let seed = sin(Double(index) * 0.3) * 0.3 + 0.4
            return height * CGFloat(seed)
        }
    }
}
