import SwiftUI
import FirebaseCore

@main
struct KelimeOyunuApp: App {
    init() {
        FirebaseApp.configure()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
