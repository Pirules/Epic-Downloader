import SwiftUI

struct WaveformView: View {
    let isPlaying: Bool
    let progress: Double
    var levels: [Float] = []
    var barCount: Int = 40
    var height: CGFloat = 32

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 2) {
                ForEach(0..<barCount, id: \.self) { index in
                    let barProgress = Double(index) / Double(barCount)
                    let isPast = barProgress <= progress
                    let barWidth = max(1, (geo.size.width - CGFloat(barCount - 1) * 2) / CGFloat(barCount))
                    let barH = barHeight(for: index)

                    RoundedRectangle(cornerRadius: 1)
                        .fill(isPast ? Color.theme.accent : Color.theme.secondary.opacity(0.25))
                        .frame(width: barWidth, height: barH)
                        .animation(.easeOut(duration: 0.08), value: barH)
                }
            }
            .frame(height: height, alignment: .center)
        }
        .frame(height: height)
    }

    private func barHeight(for index: Int) -> CGFloat {
        let minH = height * 0.12
        if isPlaying && !levels.isEmpty {
            let levelIndex = min(index, levels.count - 1)
            return max(minH, height * CGFloat(levels[levelIndex]))
        }
        let seed = sin(Double(index) * 0.3) * 0.3 + 0.4
        return height * CGFloat(seed)
    }
}
