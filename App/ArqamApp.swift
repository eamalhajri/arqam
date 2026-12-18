import SwiftUI

@main
struct ArqamApp: App {
    init() { ShotMode.prepare() }   // does nothing outside simulator screenshots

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
