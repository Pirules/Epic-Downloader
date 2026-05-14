import Foundation
import Observation

@Observable
class SearchViewModel {
    var searchText = ""
    var tracks: [SpotifyTrack] = []
    var isLoading = false
    var errorMessage: String?

    private var searchTask: Task<Void, Never>?

    private static let debounceMs: Int = 300

    func onSearchTextChanged() {
        searchTask?.cancel()

        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            tracks = []
            isLoading = false
            return
        }

        isLoading = true
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(Self.debounceMs))

            guard !Task.isCancelled else { return }

            do {
                let results = try await SpotifyService.shared.search(query: query)
                guard !Task.isCancelled else { return }
                tracks = results
                errorMessage = nil
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
            }

            isLoading = false
        }
    }
}
