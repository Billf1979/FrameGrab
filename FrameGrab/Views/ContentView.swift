import SwiftUI

struct ContentView: View {
    @Environment(VideoStore.self) private var store

    var body: some View {
        @Bindable var store = store

        TabView {
            FramesTab()
                .tabItem { Label("Frames", systemImage: "photo.on.rectangle.angled") }
            RangeTab()
                .tabItem { Label("Range", systemImage: "timeline.selection") }
            SettingsTab()
                .tabItem { Label("Quality", systemImage: "slider.horizontal.3") }
        }
        .overlay {
            if let progress = store.exportProgress {
                ExportProgressView(progress: progress) { store.cancelExport() }
            }
        }
        .alert(
            "FrameGrab",
            isPresented: Binding(
                get: { store.message != nil },
                set: { if !$0 { store.message = nil } }
            )
        ) {
            Button("OK") {}
        } message: {
            Text(store.message ?? "")
        }
        .sheet(item: $store.exportedFiles) { files in
            DocumentExporter(urls: files.urls) { store.exportedFiles = nil }
                .ignoresSafeArea()
        }
    }
}
