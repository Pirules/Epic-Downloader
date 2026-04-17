import SwiftUI

struct SongRowView: View {
    let title: String
    let artist: String
    let albumArtURL: URL?
    let duration: String
    var namespace: Namespace.ID?
    var trackId: String = ""

    var body: some View {
        HStack(spacing: 14) {
            albumArt

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.theme.headline())
                    .foregroundStyle(Color.theme.primaryText)
                    .lineLimit(1)

                Text(artist)
                    .font(.theme.caption())
                    .foregroundStyle(Color.theme.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Text(duration)
                .font(.theme.caption())
                .foregroundStyle(Color.theme.secondary)
                .monospacedDigit()
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var albumArt: some View {
        if let ns = namespace {
            AlbumArtView(url: albumArtURL, size: 52, cornerRadius: 10)
                .matchedGeometryEffect(id: "albumArt_\(trackId)", in: ns)
        } else {
            AlbumArtView(url: albumArtURL, size: 52, cornerRadius: 10)
        }
    }
}
