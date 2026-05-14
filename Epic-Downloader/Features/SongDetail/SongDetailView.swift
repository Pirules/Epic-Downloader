import SwiftUI
import SwiftData

struct SongDetailView: View {
    let track: SpotifyTrack

    @Environment(\.modelContext) private var modelContext
    @State private var viewModel: SongDetailViewModel
    @State private var hasAppeared = false
    @State private var artVisible = false

    init(track: SpotifyTrack) {
        self.track = track
        self._viewModel = State(initialValue: SongDetailViewModel(track: track))
    }

    var body: some View {
        ZStack {
            Color.theme.background
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 28) {
                    albumArtSection
                    trackInfoSection
                    waveformSection
                    previewPlayerSection
                    transposeSection
                    backingTrackSection
                }
                .padding(.top, 20)
                .padding(.bottom, 120)
                .padding(.horizontal, 24)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.theme.background, for: .navigationBar)
        .onAppear {
            PlayerViewModel.shared.isDetailViewActive = true
            viewModel.setModelContext(modelContext)
            if !hasAppeared {
                hasAppeared = true
                if track.previewURL != nil {
                    PlayerViewModel.shared.setNowPlaying(
                        title: track.name,
                        artist: track.artistName,
                        albumArtURL: track.albumArtURL
                    )
                    Task { await viewModel.playPreview() }
                }
            }
        }
        .onDisappear {
            PlayerViewModel.shared.isDetailViewActive = false
            viewModel.cancelBackingTrack()
        }
    }

    // MARK: - Album Art

    private var albumArtSection: some View {
        AlbumArtView(
            url: track.albumArtURL,
            size: 280,
            cornerRadius: 20
        )
        .shadow(color: Color.black.opacity(0.15), radius: 24, y: 12)
        .scaleEffect(artVisible ? 1 : 0.6)
        .opacity(artVisible ? 1 : 0)
        .animation(.spring(response: 0.45, dampingFraction: 0.75), value: artVisible)
        .onAppear { artVisible = true }
        .padding(.top, 8)
    }

    // MARK: - Track Info

    private var trackInfoSection: some View {
        VStack(spacing: 6) {
            Text(track.name)
                .font(.theme.title())
                .foregroundStyle(Color.theme.primaryText)
                .multilineTextAlignment(.center)
                .lineLimit(2)

            Text(track.artistName)
                .font(.theme.callout())
                .foregroundStyle(Color.theme.accent)

            Text(track.albumName)
                .font(.theme.caption())
                .foregroundStyle(Color.theme.secondary)
        }
    }

    // MARK: - Waveform

    private var waveformSection: some View {
        WaveformView(
            isPlaying: viewModel.isPlaying,
            progress: viewModel.progress,
            levels: viewModel.spectrumLevels,
            barCount: 50,
            height: 40
        )
        .padding(.horizontal, 8)
    }

    // MARK: - Preview Player

    private var previewPlayerSection: some View {
        VStack(spacing: 12) {
            HStack {
                Text(viewModel.formatTime(viewModel.currentTime))
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(Color.theme.secondary)
                Spacer()
                Text(viewModel.formatTime(viewModel.duration))
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(Color.theme.secondary)
            }

            HStack(spacing: 40) {
                Spacer()

                Button {
                    if viewModel.isPlaying {
                        viewModel.togglePlayback()
                    } else if viewModel.duration > 0 {
                        viewModel.togglePlayback()
                    } else if track.previewURL != nil {
                        Task { await viewModel.playPreview() }
                    }
                } label: {
                    ZStack {
                        Circle()
                            .fill(track.previewURL == nil ? Color.theme.accent.opacity(0.3) : Color.theme.accent)
                            .frame(width: 60, height: 60)
                            .shadow(color: Color.theme.accent.opacity(0.3), radius: 12, y: 4)

                        if viewModel.isLoadingPreview {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Image(systemName: viewModel.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 24))
                                .foregroundStyle(.white)
                                .offset(x: viewModel.isPlaying ? 0 : 2)
                        }
                    }
                }
                .disabled(viewModel.isLoadingPreview || track.previewURL == nil)
                .sensoryFeedback(.impact(weight: .light), trigger: viewModel.isPlaying)

                Spacer()
            }

            if track.previewURL == nil {
                Label("No preview available", systemImage: "info.circle")
                    .font(.theme.caption())
                    .foregroundStyle(Color.theme.secondary.opacity(0.7))
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: - Transpose

    private var transposeSection: some View {
        TransposeControl(
            semitoneOffset: viewModel.semitoneOffset,
            onDecrement: {
                withAnimation(.snappy(duration: 0.2)) {
                    viewModel.decrementSemitone()
                }
            },
            onIncrement: {
                withAnimation(.snappy(duration: 0.2)) {
                    viewModel.incrementSemitone()
                }
            },
            onReset: {
                withAnimation(.snappy(duration: 0.2)) {
                    viewModel.resetTranspose()
                }
            }
        )
        .sensoryFeedback(.selection, trigger: viewModel.semitoneOffset)
    }

    // MARK: - Backing Track Download

    private var backingTrackSection: some View {
        VStack(spacing: 16) {
            if viewModel.backingTrackProgress.isProcessing {
                processingView
            } else if viewModel.backingTrackProgress == .completed {
                completedView
            } else {
                downloadButton
            }

            if case .failed(let msg) = viewModel.backingTrackProgress {
                VStack(spacing: 8) {
                    Label(msg, systemImage: "exclamationmark.triangle")
                        .font(.theme.caption())
                        .foregroundStyle(.red.opacity(0.8))
                        .multilineTextAlignment(.center)

                    Button("Try Again") {
                        viewModel.requestBackingTrack()
                    }
                    .font(.theme.caption())
                    .foregroundStyle(Color.theme.accent)
                }
            }
        }
    }

    private var downloadButton: some View {
        Button {
            viewModel.requestBackingTrack()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "arrow.down.circle")
                    .font(.system(size: 18))
                Text("Get Backing Track")
                    .font(.theme.headline())
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color.theme.accent)
                    .shadow(color: Color.theme.accent.opacity(0.25), radius: 12, y: 4)
            )
        }
        .disabled(viewModel.isLoadingBackingTrack)
    }

    private var processingView: some View {
        VStack(spacing: 14) {
            ProgressView(value: viewModel.backingTrackProgress.progressValue)
                .tint(Color.theme.accent)
                .animation(.easeInOut(duration: 0.5), value: viewModel.backingTrackProgress.progressValue)

            HStack(spacing: 8) {
                ProgressView()
                    .scaleEffect(0.8)
                    .tint(Color.theme.accent)

                Text(viewModel.backingTrackProgress.description)
                    .font(.theme.caption())
                    .foregroundStyle(Color.theme.secondary)
            }

            stageIndicator
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.theme.cardBackground)
        )
    }

    private var stageIndicator: some View {
        HStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(stageColor(for: index))
                    .frame(width: 8, height: 8)
            }
        }
    }

    private func stageColor(for index: Int) -> Color {
        let currentStage: Int
        switch viewModel.backingTrackProgress {
        case .searchingAudio: currentStage = 0
        case .removingVocals: currentStage = 1
        case .downloading: currentStage = 2
        default: currentStage = -1
        }

        if index <= currentStage {
            return Color.theme.accent
        }
        return Color.theme.secondary.opacity(0.3)
    }

    private var completedView: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.system(size: 22))
                Text("Backing track ready!")
                    .font(.theme.headline())
                    .foregroundStyle(Color.theme.primaryText)
            }

            Text("Saved to your library")
                .font(.theme.caption())
                .foregroundStyle(Color.theme.secondary)

            HStack(spacing: 16) {
                Button {
                    // Navigate to library (future enhancement)
                } label: {
                    Label("View in Library", systemImage: "music.note.house")
                        .font(.theme.caption())
                        .foregroundStyle(Color.theme.accent)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.theme.cardBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(Color.green.opacity(0.2), lineWidth: 1)
                )
        )
    }
}
