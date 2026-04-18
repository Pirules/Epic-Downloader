import SwiftUI

struct SongRowView: View {
    let title: String
    let artist: String
    let albumArtURL: URL?
    let duration: String
    var hasPreview: Bool = true
    var namespace: Namespace.ID? = nil
    var trackId: String = ""

    var body: some View {
        HStack(spacing: 14) {
            AlbumArtView(url: albumArtURL, size: 52, cornerRadius: 10)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.theme.headline())
                    .foregroundStyle(Color.theme.primaryText)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Text(artist)
                        .font(.theme.caption())
                        .foregroundStyle(Color.theme.secondary)
                        .lineLimit(1)

                    if !hasPreview {
                        Text("No Preview")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(Color.theme.secondary.opacity(0.6))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(
                                Capsule()
                                    .fill(Color.theme.secondary.opacity(0.12))
                            )
                    }
                }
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
}
