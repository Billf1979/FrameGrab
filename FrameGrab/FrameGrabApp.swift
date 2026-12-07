import SwiftUI

@main
struct FrameGrabApp: App {
    @State private var store = VideoStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
        }
    }
}
