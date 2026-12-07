import SwiftUI

/// Tab 2: pick a start and end point, choose photos per second, batch export.
struct RangeTab: View {
    @Environment(VideoStore.self) private var store

    var body: some View {
        let frames = store.rangeFrames

        VideoScreen(title: "Range") { info in
            PlayerPanel(info: info)
            VideoInfoBar(info: info)
            FrameControls(info: info)
            rangeBox(info)
            rateBox(info, count: frames.count)
        } bottom: {
            ExportBar(count: frames.count, emptyText: "Set a range to export") {
                store.exportRange()
            }
        }
    }

    // MARK: Start / end

    private func rangeBox(_ info: VideoInfo) -> some View {
        @Bindable var store = store
        let lo = min(store.rangeStart, store.rangeEnd)
        let hi = max(store.rangeStart, store.rangeEnd)
        let length = Double(hi - lo + 1) / info.fps
        let upper = Double(max(1, info.totalFrames - 1))

        return GroupBox {
            VStack(spacing: 14) {
                endpointRow(
                    title: "Start", frame: store.rangeStart, info: info,
                    slider: Binding(
                        get: { Double(store.rangeStart) },
                        set: {
                            store.rangeStart = Int($0.rounded())
                            if store.rangeEnd < store.rangeStart { store.rangeEnd = store.rangeStart }
                            store.seek(toFrame: store.rangeStart)
                        }),
                    upper: upper,
                    setToCurrent: {
                        store.rangeStart = store.currentFrame
                        if store.rangeEnd < store.rangeStart { store.rangeEnd = store.rangeStart }
                    }
                )
                Divider()
                endpointRow(
                    title: "End", frame: store.rangeEnd, info: info,
                    slider: Binding(
                        get: { Double(store.rangeEnd) },
                        set: {
                            store.rangeEnd = Int($0.rounded())
                            if store.rangeStart > store.rangeEnd { store.rangeStart = store.rangeEnd }
                            store.seek(toFrame: store.rangeEnd)
                        }),
                    upper: upper,
                    setToCurrent: {
                        store.rangeEnd = store.currentFrame
                        if store.rangeStart > store.rangeEnd { store.rangeStart = store.rangeEnd }
                    }
                )
                HStack {
                    Text("Length")
                    Spacer()
                    Text("\(Timecode.string(length)) · \(hi - lo + 1) frames")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline)
                Button("Use Whole Video") {
                    store.rangeStart = 0
                    store.rangeEnd = info.totalFrames - 1
                }
                .font(.subheadline)
            }
        } label: {
            Label("Range", systemImage: "timeline.selection")
        }
        .padding(.horizontal)
    }

    private func endpointRow(title: String, frame: Int, info: VideoInfo,
                             slider: Binding<Double>, upper: Double,
                             setToCurrent: @escaping () -> Void) -> some View {
        VStack(spacing: 6) {
            HStack {
                Text(title).font(.subheadline.weight(.semibold))
                Text("Frame \(frame + 1) · \(Timecode.string(info.timestamp(forFrame: frame)))")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Set to Current", action: setToCurrent)
                    .font(.caption)
                    .buttonStyle(.bordered)
            }
            Slider(value: slider, in: 0...upper)
        }
    }

    // MARK: Photos per second

    private func rateBox(_ info: VideoInfo, count: Int) -> some View {
        @Bindable var store = store
        let maxRate = info.maxPhotosPerSecond
        let quickPicks = Array(Set([1, 2, 5, 10, 15, 24, 30, maxRate].filter { $0 <= maxRate })).sorted()

        return GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                Stepper(value: $store.photosPerSecond, in: 1...maxRate) {
                    if store.photosPerSecond >= maxRate {
                        Text("Every frame (\(info.fpsLabel))")
                    } else {
                        Text("\(store.photosPerSecond) per second")
                    }
                }
                .font(.body.monospacedDigit())

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(quickPicks, id: \.self) { rate in
                            let isOn = store.photosPerSecond == rate
                            Button(rate == maxRate ? "All" : "\(rate)") { store.photosPerSecond = rate }
                                .buttonStyle(.bordered)
                                .tint(isOn ? .accentColor : .secondary)
                                .fontWeight(isOn ? .semibold : .regular)
                        }
                    }
                }

                Text("This range will export **\(count) photo\(count == 1 ? "" : "s")**.")
                    .font(.subheadline)
                if store.photosPerSecond < maxRate {
                    Text("One photo every \(String(format: "%.2f", info.fps / Double(store.photosPerSecond))) frames.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } label: {
            Label("Photos per Second", systemImage: "square.stack.3d.down.right")
        }
        .padding(.horizontal)
    }
}
