import AVFoundation
import PhotosUI
import SwiftUI
import UIKit

// MARK: - Screen scaffold (empty state, video picker, bottom export bar)

struct VideoScreen<Content: View, Bottom: View>: View {
    @Environment(VideoStore.self) private var store
    let title: String
    @ViewBuilder let content: (VideoInfo) -> Content
    @ViewBuilder let bottom: () -> Bottom

    var body: some View {
        NavigationStack {
            Group {
                if let info = store.info {
                    ScrollView {
                        VStack(spacing: 16) { content(info) }
                            .padding(.vertical, 12)
                    }
                    .safeAreaInset(edge: .bottom) { bottom() }
                } else {
                    ContentUnavailableView {
                        Label("No Video", systemImage: "film")
                    } description: {
                        Text("Choose a video from your library to pull photos out of it.")
                    } actions: {
                        VideoPickerButton(title: "Choose Video")
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            .overlay {
                if store.isLoading {
                    ProgressView("Loading video…")
                        .padding(24)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if store.info != nil {
                        VideoPickerButton(title: "Change Video")
                    }
                }
            }
        }
    }
}

struct VideoPickerButton: View {
    @Environment(VideoStore.self) private var store
    @State private var item: PhotosPickerItem?
    var title: String

    var body: some View {
        // `.current` = hand us the original file. `.automatic` may transcode to H.264
        // and lose quality, which is exactly what we don't want.
        PhotosPicker(selection: $item, matching: .videos, preferredItemEncoding: .current) {
            Label(title, systemImage: "video.badge.plus")
        }
        .onChange(of: item) { _, newItem in
            guard let newItem else { return }
            Task {
                await store.load(item: newItem)
                item = nil
            }
        }
    }
}

// MARK: - Player

struct PlayerView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerUIView {
        let view = PlayerUIView()
        view.backgroundColor = .black
        view.playerLayer.videoGravity = .resizeAspect
        view.playerLayer.player = player
        return view
    }

    func updateUIView(_ view: PlayerUIView, context: Context) {
        view.playerLayer.player = player
    }

    final class PlayerUIView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}

struct PlayerPanel: View {
    @Environment(VideoStore.self) private var store
    let info: VideoInfo

    var body: some View {
        PlayerView(player: store.player)
            .aspectRatio(info.aspectRatio, contentMode: .fit)
            .frame(maxWidth: .infinity, maxHeight: 360)
            .background(Color.black)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal)
    }
}

// MARK: - Video info (frame rate etc.)

struct VideoInfoBar: View {
    let info: VideoInfo

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                InfoChip(systemImage: "speedometer", text: info.fpsLabel, highlighted: true)
                InfoChip(systemImage: "aspectratio", text: info.resolutionLabel)
                InfoChip(systemImage: "clock", text: Timecode.string(info.duration))
                InfoChip(systemImage: "film.stack", text: "\(info.totalFrames) frames")
                InfoChip(systemImage: "cpu", text: info.codec)
                if info.isHDR {
                    InfoChip(systemImage: "sun.max", text: "HDR")
                }
            }
            .padding(.horizontal)
        }
    }
}

struct InfoChip: View {
    let systemImage: String
    let text: String
    var highlighted = false

    var body: some View {
        Label(text, systemImage: systemImage)
            .font(.subheadline.weight(highlighted ? .semibold : .regular).monospacedDigit())
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(highlighted ? Color.accentColor.opacity(0.18) : Color(.secondarySystemBackground),
                        in: Capsule())
            .foregroundStyle(highlighted ? Color.accentColor : .primary)
    }
}

// MARK: - Frame-accurate scrubber

struct FrameControls: View {
    @Environment(VideoStore.self) private var store
    let info: VideoInfo

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Frame \(store.currentFrame + 1) of \(info.totalFrames)")
                    .font(.headline.monospacedDigit())
                Spacer()
                Text(Timecode.string(info.timestamp(forFrame: store.currentFrame)))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Slider(
                value: Binding(
                    get: { Double(store.currentFrame) },
                    set: { store.seek(toFrame: Int($0.rounded())) }
                ),
                in: 0...Double(max(1, info.totalFrames - 1))
            )

            HStack(spacing: 0) {
                stepButton("chevron.left.2", label: "10", delta: -10)
                stepButton("chevron.left", label: "1", delta: -1)
                Button {
                    store.togglePlay()
                } label: {
                    Image(systemName: store.isPlaying ? "pause.fill" : "play.fill")
                        .font(.title2)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                stepButton("chevron.right", label: "1", delta: 1)
                stepButton("chevron.right.2", label: "10", delta: 10)
            }
            .buttonStyle(.bordered)
        }
        .padding(.horizontal)
    }

    private func stepButton(_ icon: String, label: String, delta: Int) -> some View {
        Button {
            store.step(delta)
        } label: {
            VStack(spacing: 2) {
                Image(systemName: icon)
                Text(label).font(.caption2)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonRepeatBehavior(.enabled) // hold to keep stepping
        .padding(.horizontal, 2)
    }
}

// MARK: - Export bar

struct ExportBar: View {
    @Environment(VideoStore.self) private var store
    let count: Int
    let emptyText: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            Button(action: action) {
                Label(count == 0 ? emptyText : "Export \(count) Photo\(count == 1 ? "" : "s")",
                      systemImage: "square.and.arrow.down.on.square")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(count == 0)

            Text(store.settings.summary(for: store.info))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.bar)
    }
}

// MARK: - Progress overlay

struct ExportProgressView: View {
    let progress: ExportProgress
    let onCancel: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(spacing: 14) {
                Text("Exporting…").font(.headline)
                ProgressView(value: Double(progress.completed), total: Double(max(1, progress.total)))
                Text("\(progress.completed) of \(progress.total)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                Button("Cancel", role: .cancel, action: onCancel)
                    .buttonStyle(.bordered)
            }
            .padding(24)
            .frame(maxWidth: 300)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
        }
    }
}

// MARK: - Save to Files

struct DocumentExporter: UIViewControllerRepresentable {
    let urls: [URL]
    let onFinish: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forExporting: urls, asCopy: true)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onFinish: () -> Void
        init(onFinish: @escaping () -> Void) { self.onFinish = onFinish }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onFinish()
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onFinish()
        }
    }
}
