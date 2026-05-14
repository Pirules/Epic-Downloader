import SwiftUI
import SwiftData

struct BackingTrackEditView: View {
    let track: BackingTrack

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: BackingTrackEditViewModel
    @State private var isScrubbing = false
    @State private var scrubPosition: Double = 0

    init(track: BackingTrack) {
        self.track = track
        self._viewModel = State(initialValue: BackingTrackEditViewModel(track: track))
    }

    var body: some View {
        ZStack {
            Color.theme.background
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 24) {
                    headerSection
                    waveformSection
                    scrubberSection
                    playButton
                    transposeSection
                    cutSection
                    saveSection
                }
                .padding(.top, 20)
                .padding(.bottom, 120)
                .padding(.horizontal, 24)
            }
        }
        .navigationTitle("Edit Track")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.theme.background, for: .navigationBar)
        .onAppear {
            viewModel.setModelContext(modelContext)
            viewModel.loadTrack()
        }
        .onDisappear {
            viewModel.stopPlayback()
        }
        .onChange(of: viewModel.currentTime) { _, newValue in
            if !isScrubbing { scrubPosition = newValue }
        }
        .onChange(of: viewModel.didSave) { _, saved in
            if saved { dismiss() }
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        VStack(spacing: 12) {
            AlbumArtView(
                url: track.albumArtURL,
                size: 180,
                cornerRadius: 16
            )
            .shadow(color: Color.black.opacity(0.15), radius: 16, y: 8)

            VStack(spacing: 4) {
                Text(track.title)
                    .font(.theme.title3())
                    .foregroundStyle(Color.theme.primaryText)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)

                Text(track.artistName)
                    .font(.theme.callout())
                    .foregroundStyle(Color.theme.accent)
            }
        }
    }

    // MARK: - Waveform

    private var waveformSection: some View {
        WaveformView(
            isPlaying: viewModel.isPlaying,
            progress: viewModel.progress,
            levels: viewModel.spectrumLevels,
            barCount: 50,
            height: 36
        )
        .padding(.horizontal, 4)
    }

    // MARK: - Scrubber

    private var scrubberSection: some View {
        VStack(spacing: 4) {
            Slider(
                value: $scrubPosition,
                in: 0...max(0.01, viewModel.duration),
                onEditingChanged: { editing in
                    isScrubbing = editing
                    if !editing {
                        viewModel.seek(to: scrubPosition)
                    }
                }
            )
            .tint(Color.theme.accent)

            HStack {
                Text(viewModel.formatTime(isScrubbing ? scrubPosition : viewModel.currentTime))
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(Color.theme.secondary)
                Spacer()
                Text(viewModel.formatTime(viewModel.duration))
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(Color.theme.secondary)
            }
        }
    }

    // MARK: - Play Button

    private var playButton: some View {
        Button {
            viewModel.togglePlayback()
        } label: {
            ZStack {
                Circle()
                    .fill(Color.theme.accent)
                    .frame(width: 60, height: 60)
                    .shadow(color: Color.theme.accent.opacity(0.3), radius: 12, y: 4)

                Image(systemName: viewModel.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(.white)
                    .offset(x: viewModel.isPlaying ? 0 : 2)
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: viewModel.isPlaying)
    }

    // MARK: - Transpose

    private var transposeSection: some View {
        TransposeControl(
            semitoneOffset: viewModel.semitones,
            onDecrement: {
                withAnimation(.snappy(duration: 0.2)) { viewModel.decrementSemitone() }
            },
            onIncrement: {
                withAnimation(.snappy(duration: 0.2)) { viewModel.incrementSemitone() }
            },
            onReset: {
                withAnimation(.snappy(duration: 0.2)) { viewModel.resetSemitone() }
            }
        )
        .sensoryFeedback(.selection, trigger: viewModel.semitones)
    }

    // MARK: - Cut (A/B)

    private var cutSection: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Cut Range")
                    .font(.theme.caption())
                    .foregroundStyle(Color.theme.secondary)
                    .textCase(.uppercase)
                    .tracking(1.2)
                Spacer()
                Text("New duration: \(viewModel.formatTime(viewModel.newDuration))")
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(Color.theme.primaryText)
            }

            VStack(spacing: 4) {
                HStack {
                    Text("A")
                        .font(.theme.caption())
                        .foregroundStyle(Color.theme.accent)
                        .frame(width: 16, alignment: .leading)
                    Slider(
                        value: Binding(
                            get: { viewModel.pointA },
                            set: { viewModel.setPointA($0) }
                        ),
                        in: 0...max(0.01, viewModel.duration)
                    )
                    .tint(Color.theme.accent)
                    Text(viewModel.formatTime(viewModel.pointA))
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(Color.theme.secondary)
                        .frame(width: 40, alignment: .trailing)
                }

                HStack {
                    Text("B")
                        .font(.theme.caption())
                        .foregroundStyle(Color.theme.accent)
                        .frame(width: 16, alignment: .leading)
                    Slider(
                        value: Binding(
                            get: { viewModel.pointB },
                            set: { viewModel.setPointB($0) }
                        ),
                        in: 0...max(0.01, viewModel.duration)
                    )
                    .tint(Color.theme.accent)
                    Text(viewModel.formatTime(viewModel.pointB))
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(Color.theme.secondary)
                        .frame(width: 40, alignment: .trailing)
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.theme.cardBackground)
        )
    }

    // MARK: - Save

    private var saveSection: some View {
        VStack(spacing: 8) {
            Button {
                Task { await viewModel.saveAsNew() }
            } label: {
                HStack(spacing: 10) {
                    if viewModel.isSaving {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: "square.and.arrow.down")
                            .font(.system(size: 18))
                    }
                    Text(viewModel.isSaving ? "Saving…" : "Save as New Track")
                        .font(.theme.headline())
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(viewModel.hasChanges ? Color.theme.accent : Color.theme.secondary.opacity(0.4))
                        .shadow(
                            color: viewModel.hasChanges ? Color.theme.accent.opacity(0.25) : .clear,
                            radius: 12, y: 4
                        )
                )
            }
            .disabled(!viewModel.hasChanges || viewModel.isSaving)

            if let error = viewModel.saveError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.theme.caption())
                    .foregroundStyle(.red.opacity(0.8))
                    .multilineTextAlignment(.center)
            } else if !viewModel.hasChanges {
                Text("Change pitch or cut range to enable saving")
                    .font(.theme.caption())
                    .foregroundStyle(Color.theme.secondary.opacity(0.7))
            }
        }
    }
}
