import AVFoundation
import CoreGraphics

enum VideoError: LocalizedError {
    case couldNotLoad
    case noVideoTrack

    var errorDescription: String? {
        switch self {
        case .couldNotLoad: "That video couldn't be loaded."
        case .noVideoTrack: "That file doesn't contain a video track."
        }
    }
}

/// Everything we need to know about the loaded video.
struct VideoInfo: Sendable, Equatable {
    let fps: Double
    let duration: Double          // seconds
    let displaySize: CGSize       // pixel size after rotation is applied
    let codec: String
    let isHDR: Bool
    let totalFrames: Int

    /// Highest "photos per second" value that still means something (one per frame).
    var maxPhotosPerSecond: Int { max(1, Int(fps.rounded())) }

    var aspectRatio: CGFloat {
        displaySize.height > 0 ? displaySize.width / displaySize.height : 16.0 / 9.0
    }

    var fpsLabel: String {
        abs(fps - fps.rounded()) < 0.01
            ? "\(Int(fps.rounded())) fps"
            : String(format: "%.2f fps", fps)
    }

    var resolutionLabel: String {
        "\(Int(displaySize.width))×\(Int(displaySize.height))"
    }

    /// Time to request for a given frame. We aim at the *middle* of the frame's
    /// display interval so zero-tolerance seeks always land on exactly that frame,
    /// even for fractional rates like 29.97 fps.
    func time(forFrame frame: Int) -> CMTime {
        let seconds = min((Double(frame) + 0.5) / fps, max(0, duration - 0.0001))
        return CMTime(seconds: seconds, preferredTimescale: 600_000)
    }

    /// Start time of a frame (for display).
    func timestamp(forFrame frame: Int) -> Double {
        Double(frame) / fps
    }

    func frame(at seconds: Double) -> Int {
        clampFrame(Int((seconds * fps).rounded(.down)))
    }

    func clampFrame(_ frame: Int) -> Int {
        min(max(0, frame), totalFrames - 1)
    }

    static func load(from asset: AVAsset) async throws -> VideoInfo {
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw VideoError.noVideoTrack
        }
        let (nominalRate, minFrameDuration, naturalSize, transform, formats, characteristics) =
            try await track.load(.nominalFrameRate, .minFrameDuration, .naturalSize,
                                 .preferredTransform, .formatDescriptions, .mediaCharacteristics)
        let duration = try await asset.load(.duration).seconds

        var fps = Double(nominalRate)
        if fps <= 0, minFrameDuration.isValid, minFrameDuration.seconds > 0 {
            fps = 1 / minFrameDuration.seconds
        }
        if fps <= 0 { fps = 30 }

        let rect = CGRect(origin: .zero, size: naturalSize).applying(transform)
        let size = CGSize(width: abs(rect.width).rounded(), height: abs(rect.height).rounded())

        let codec = formats.first.map { codecName(CMFormatDescriptionGetMediaSubType($0)) } ?? "Unknown"

        return VideoInfo(
            fps: fps,
            duration: duration,
            displaySize: size,
            codec: codec,
            isHDR: characteristics.contains(.containsHDRVideo),
            totalFrames: max(1, Int((duration * fps).rounded()))
        )
    }

    private static func codecName(_ code: FourCharCode) -> String {
        let bytes = [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: code >> UInt32($0)) }
        let fourCC = (String(bytes: bytes, encoding: .ascii) ?? "?").trimmingCharacters(in: .whitespaces)
        switch fourCC {
        case "avc1", "avc3": return "H.264"
        case "hvc1", "hev1": return "HEVC"
        case "dvh1", "dvhe": return "HEVC (Dolby Vision)"
        case "apch", "apcn", "apcs", "apco", "ap4h", "ap4x", "aprn", "aprh": return "ProRes"
        default: return fourCC
        }
    }
}

enum Timecode {
    /// e.g. 0:04.100 or 1:02:03.250
    static func string(_ seconds: Double) -> String {
        let s = max(0, seconds)
        let whole = Int(s)
        let ms = Int(((s - Double(whole)) * 1000).rounded(.down))
        let h = whole / 3600, m = (whole % 3600) / 60, sec = whole % 60
        return h > 0
            ? String(format: "%d:%02d:%02d.%03d", h, m, sec, ms)
            : String(format: "%d:%02d.%03d", m, sec, ms)
    }
}
