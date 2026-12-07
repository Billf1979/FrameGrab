import SwiftUI

/// Tab 1: step through the video frame by frame and pick individual frames.
struct FramesTab: View {
    @Environment(VideoStore.self) private var store

    var body: some View {
        VideoScreen(title: "Frames") { info in
            PlayerPanel(info: info)
            VideoInfoBar(info: info)
            FrameControls(info: info)
            selectButton
            selectedStrip
        } bottom: {
            ExportBar(count: store.selectedFrames.count, emptyText: "Select frames to export") {
                store.exportSelected()
            }
        }
    }

    private var selectButton: some View {
        let isSelected = store.selectedFrames.contains(store.currentFrame)
        return Button {
            store.toggleSelection(store.currentFrame)
        } label: {
            Label(isSelected ? "Frame Selected" : "Select This Frame",
                  systemImage: isSelected ? "checkmark.circle.fill" : "plus.circle")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .tint(isSelected ? .green : .accentColor)
        .controlSize(.large)
        .padding(.horizontal)
        .sensoryFeedback(.selection, trigger: store.selectedFrames)
    }

    @ViewBuilder
    private var selectedStrip: some View {
        if !store.selectedFrames.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Selected (\(store.selectedFrames.count))").font(.headline)
                    Spacer()
                    Button("Clear All", role: .destructive) { store.selectedFrames.removeAll() }
                        .font(.subheadline)
                }
                .padding(.horizontal)

                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 10) {
                        ForEach(store.sortedSelection, id: \.self) { frame in
                            FrameThumbnail(frame: frame, isCurrent: frame == store.currentFrame)
                                .onTapGesture { store.seek(toFrame: frame) }
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 4)
                }
                .frame(height: 80)

                Text("Tap a thumbnail to jump to it. Tap × to remove.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)
            }
        }
    }
}

struct FrameThumbnail: View {
    @Environment(VideoStore.self) private var store
    let frame: Int
    let isCurrent: Bool
    @State private var image: UIImage?

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Group {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Rectangle().fill(.quaternary)
                }
            }
            .frame(width: 100, height: 66)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            Text("#\(frame + 1)")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.white)
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
                .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 4))
                .padding(4)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(isCurrent ? Color.accentColor : .clear, lineWidth: 3)
        )
        .overlay(alignment: .topTrailing) {
            Button {
                store.selectedFrames.remove(frame)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .black.opacity(0.6))
                    .font(.title3)
            }
            .offset(x: 6, y: -6)
        }
        .task(id: frame) {
            image = await store.thumbnail(forFrame: frame)
        }
    }
}
