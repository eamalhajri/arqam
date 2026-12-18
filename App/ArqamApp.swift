import SwiftUI

@main
struct ArqamApp: App {
    var body: some Scene {
        WindowGroup {
            if let shot = ShotMode.standalone {
                ShotRoot(name: shot)   // Simulator screenshots only (see ShotMode)
            } else {
                ContentView()
            }
        }
    }
}
