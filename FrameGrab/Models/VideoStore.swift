import AVFoundation
import CoreTransferable
import Observation
import PhotosUI
import SwiftUI
import UIKit

/// A video picked from Photos, copied into the app's temp folder untouched.
struct MovieFile: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ImportedVideos", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let ext = received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension
            let dest = dir.appendingPathComponent(UUID().uuidString).appendingPathExtension(ext)
            try FileManager.default.copyItem(at: received.file, to: dest)
            return MovieFile(url: dest)
        }
    }
}

struct ExportProgress: Equatable {
    var completed: Int
    var total: Int
}

struct ExportedFiles: Identifiable {
    let id = UUID()
    let urls: [URL]
}

@MainActor
@Observable
final class VideoStore {
    // MARK: Video
    private(set) var asset: AVURLAsset?
    private(set) var info: VideoInfo?
    private(set) var baseName = "Video"
    var isLoading = false

    @ObservationIgnored let player = AVPlayer()
    private(set) var isPlaying = false
    private(set) var currentFrame = 0

    // MARK: Frames tab
    var selectedFrames: Set<Int> = []
    var sortedSelection: [Int] { selectedFrames.sorted() }

    // MARK: Range tab
    var rangeStart = 0
    var rangeEnd = 0
    var photosPerSecond = 1

    // MARK: Export
    var settings = ExportSettings.loadSaved() {
        didSet { settings.save() }
    }
    var exportProgress: ExportProgress?
    var exportedFiles: ExportedFiles?
    var message: String?

    @ObservationIgnored private var exportTask: Task<Void, Never>?
    @ObservationIgnored private var thumbGenerator: AVAssetImageGenerator?
    @ObservationIgnored private var thumbCache: [Int: UIImage] = [:]
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var endObserver: NSObjectProtocol?
    @ObservationIgnored private var isSeeking = false
    @ObservationIgnored private var pendingSeek: CMTime?

    // MARK: Loading

    func load(item: PhotosPickerItem) async {
        isLoading = true
        defer { isLoading = false }
        do {
            guard let movie = try await item.loadTransferable(type: MovieFile.self) else {
                throw VideoError.couldNotLoad
            }
            try await load(url: movie.url)
        } catch {
            message = error.localizedDescription
        }
    }

    func load(url: URL) async throws {
        let newAsset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        let newInfo = try await VideoInfo.load(from: newAsset)

        player.pause()
        isPlaying = false
        if let old = asset?.url, old != url { try? FileManager.default.removeItem(at: old) }

        asset = newAsset
        info = newInfo
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        baseName = "FrameGrab_\(formatter.string(from: .now))"

        selectedFrames = []
        rangeStart = 0
        rangeEnd = newInfo.totalFrames - 1
        photosPerSecond = min(max(1, photosPerSecond), newInfo.maxPhotosPerSecond)

        thumbCache = [:]
        let generator = AVAssetImageGenerator(asset: newAsset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        generator.maximumSize = CGSize(width: 240, height: 240)
        thumbGenerator = generator

        player.replaceCurrentItem(with: AVPlayerItem(asset: newAsset))
        installObservers()
        currentFrame = 0
        seek(toFrame: 0)
    }

    // MARK: Playback & frame stepping

    func seek(toFrame frame: Int) {
        guard let info else { return }
        if isPlaying {
            player.pause()
            isPlaying = false
        }
        currentFrame = info.clampFrame(frame)
        chaseSeek(to: info.time(forFrame: currentFrame))
    }

    func step(_ delta: Int) {
        seek(toFrame: currentFrame + delta)
    }

    func togglePlay() {
        guard let info else { return }
        if isPlaying {
            let frame = info.frame(at: player.currentTime().seconds)
            seek(toFrame: frame) // pauses and snaps exactly onto a frame
        } else {
            if currentFrame >= info.totalFrames - 1 { seek(toFrame: 0) }
            player.play()
            isPlaying = true
        }
    }

    /// Smooth scrubbing: only one seek in flight; always finish on the latest requested time.
    private func chaseSeek(to time: CMTime) {
        pendingSeek = time
        guard !isSeeking else { return }
        performNextSeek()
    }

    private func performNextSeek() {
        guard let time = pendingSeek else { return }
        pendingSeek = nil
        isSeeking = true
        player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in
                self?.isSeeking = false
                self?.performNextSeek()
            }
        }
    }

    private func installObservers() {
        if timeObserver == nil {
            timeObserver = player.addPeriodicTimeObserver(
                forInterval: CMTime(value: 1, timescale: 30), queue: .main
            ) { [weak self] time in
                MainActor.assumeIsolated {
                    guard let self, self.isPlaying, let info = self.info else { return }
                    self.currentFrame = info.frame(at: time.seconds)
                }
            }
        }
        if endObserver == nil {
            endObserver = NotificationCenter.default.addObserver(
                forName: .AVPlayerItemDidPlayToEndTime, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, let info = self.info else { return }
                    self.isPlaying = false
                    self.currentFrame = info.totalFrames - 1
                }
            }
        }
    }

    // MARK: Selection

    func toggleSelection(_ frame: Int) {
        if selectedFrames.contains(frame) {
            selectedFrames.remove(frame)
        } else {
            selectedFrames.insert(frame)
        }
    }

    func thumbnail(forFrame frame: Int) async -> UIImage? {
        if let cached = thumbCache[frame] { return cached }
        guard let generator = thumbGenerator, let info,
              let result = try? await generator.image(at: info.time(forFrame: frame))
        else { return nil }
        let image = UIImage(cgImage: result.image)
        thumbCache[frame] = image
        return image
    }

    // MARK: Range

    /// Frames that a range export will produce, evenly spaced at `photosPerSecond`.
    var rangeFrames: [Int] {
        guard let info else { return [] }
        let lo = min(rangeStart, rangeEnd), hi = max(rangeStart, rangeEnd)
        let pps = min(max(1, photosPerSecond), info.maxPhotosPerSecond)
        if pps >= info.maxPhotosPerSecond { return Array(lo...hi) } // every frame

        let step = info.fps / Double(pps)
        var frames: [Int] = []
        var position = Double(lo)
        while true {
            let frame = Int(position.rounded())
            if frame > hi { break }
            if frames.last != frame { frames.append(frame) }
            position += step
        }
        return frames
    }

    // MARK: Export

    func exportSelected() { export(frames: sortedSelection) }
    func exportRange() { export(frames: rangeFrames) }

    func cancelExport() { exportTask?.cancel() }

    private func export(frames: [Int]) {
        guard let asset, let info, !frames.isEmpty, exportProgress == nil else { return }
        if isPlaying { togglePlay() }

        let settings = self.settings
        let baseName = self.baseName
        let store = self
        exportProgress = ExportProgress(completed: 0, total: frames.count)

        exportTask = Task {
            do {
                if settings.destination == .photos { try await PhotoLibrarySaver.requestAccess() }

                // Heavy lifting off the main thread.
                let worker = Task.detached(priority: .userInitiated) {
                    try await FrameExporter.export(
                        frames: frames, asset: asset, info: info,
                        settings: settings, baseName: baseName
                    ) { done in
                        await MainActor.run { store.exportProgress?.completed = done }
                    }
                }
                let result = try await withTaskCancellationHandler {
                    try await worker.value
                } onCancel: {
                    worker.cancel()
                }

                switch result.destination {
                case .photos:
                    message = "Saved \(result.count) photo\(result.count == 1 ? "" : "s") to your Photos library."
                case .files:
                    exportedFiles = ExportedFiles(urls: result.fileURLs)
                }
            } catch is CancellationError {
                message = "Export cancelled. Frames finished before cancelling were kept."
            } catch {
                message = error.localizedDescription
            }
            exportProgress = nil
        }
    }
}
