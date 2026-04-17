import SwiftUI
import SwiftData

@main
struct Epic_DownloaderApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: BackingTrack.self)
    }
}
