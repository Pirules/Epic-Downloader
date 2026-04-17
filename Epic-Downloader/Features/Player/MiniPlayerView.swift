import SwiftUI

struct MiniPlayerView: View {
    @State private var player = PlayerViewModel.shared
    @State private var audioEngine = AudioEngine.shared

    var body: some View {
        if player.isVisible {
            VStack(spacing: 0) {
                // Progress bar at top
                GeometryReader { geo in
                    Rectangle()
                        .fill(Color.theme.accent)
                        .frame(
                            width: geo.size.width * audioEngine.progress,
                            height: 2
                        )
                        .animation(.linear(duration: 0.1), value: audioEngine.progress)
                }
                .frame(height: 2)

                HStack(spacing: 12) {
                    // Album art
                    AlbumArtView(
                        url: player.currentAlbumArtURL,
                        size: 44,
                        cornerRadius: 8
                    )

                    // Track info
                    VStack(alignment: .leading, spacing: 2) {
                        Text(player.currentTrackTitle ?? "")
                            .font(.theme.headline())
                            .foregroundStyle(Color.theme.primaryText)
                            .lineLimit(1)

                        HStack(spacing: 4) {
                            Text(player.currentTrackArtist ?? "")
                                .font(.theme.caption())
                                .foregroundStyle(Color.theme.secondary)
                                .lineLimit(1)

                            if audioEngine.semitoneOffset != 0 {
                                Text("(\(audioEngine.semitoneOffset > 0 ? "+" : "")\(audioEngine.semitoneOffset))")
                                    .font(.system(.caption2, design: .monospaced))
                                    .foregroundStyle(Color.theme.accent)
                            }
                        }
                    }

                    Spacer()

                    // Play/Pause
                    Button {
                        player.togglePlayback()
                    } label: {
                        Image(systemName: audioEngine.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 20))
                            .foregroundStyle(Color.theme.primaryText)
                            .frame(width: 36, height: 36)
                    }

                    // Close
                    Button {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            player.stop()
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Color.theme.secondary)
                            .frame(width: 28, height: 28)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            .background(
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .shadow(color: Color.black.opacity(0.08), radius: 12, y: -4)
            )
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}
