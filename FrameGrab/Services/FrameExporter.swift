import AVFoundation
import ImageIO
import Photos
import UniformTypeIdentifiers

enum ExportError: LocalizedError {
    case photosAccessDenied
    case encodingFailed

    var errorDescription: String? {
        switch self {
        case .photosAccessDenied:
            "FrameGrab doesn't have permission to add photos. Turn it on in Settings › Privacy & Security › Photos › FrameGrab."
        case .encodingFailed:
            "An image couldn't be encoded."
        }
    }
}

struct ExportResult: Sendable {
    let count: Int
    let destination: ExportDestination
    let fileURLs: [URL]
}

enum HDRExport {
    /// Reading HDR frames (`AVAssetImageGenerator.dynamicRangePolicy`) and writing
    /// ISO gain-map HEIC (which Photos shows as HDR) both need iOS 18.
    static var isSupported: Bool {
        if #available(iOS 18.0, *) { return ImageEncoder.supportsHEIC }
        return false
    }
}

enum ImageEncoder {
    static let supportsHEIC: Bool = {
        let types = CGImageDestinationCopyTypeIdentifiers() as? [String] ?? []
        return types.contains(UTType.heic.identifier)
    }()

    /// `hdrGainMap`: `image` is an HDR frame; write an SDR base image plus an ISO gain map,
    /// the HDR format Photos displays with HDR brightness (and shows normally on SDR screens).
    static func encode(_ image: CGImage, format: ImageFormat, quality: Double, hdrGainMap: Bool = false) throws -> Data {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, format.utType.identifier as CFString, 1, nil) else {
            throw ExportError.encodingFailed
        }
        var props: [CFString: Any] = [:]
        if !format.isLossless {
            props[kCGImageDestinationLossyCompressionQuality] = quality
        }
        if hdrGainMap, #available(iOS 18.0, *) {
            props[kCGImageDestinationEncodeRequest] = kCGImageDestinationEncodeToISOGainmap
        }
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw ExportError.encodingFailed }
        return data as Data
    }
}

enum PhotoLibrarySaver {
    static func requestAccess() async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw ExportError.photosAccessDenied }
    }

    static func save(_ data: Data, filename: String, uti: String) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            let options = PHAssetResourceCreationOptions()
            options.originalFilename = filename
            options.uniformTypeIdentifier = uti
            PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: options)
        }
    }
}

enum FrameExporter {
    /// Pulls each frame out of the video at exactly that frame (zero tolerance),
    /// encodes it, and saves it to Photos or a temp folder for the Files exporter.
    static func export(
        frames: [Int],
        asset: AVAsset,
        info: VideoInfo,
        settings: ExportSettings,
        baseName: String,
        progress: @Sendable (Int) async -> Void
    ) async throws -> ExportResult {
        let hdr = settings.usesHDR(for: info)
        let format = settings.outputFormat(for: info)

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        if hdr, #available(iOS 18.0, *) {
            generator.dynamicRangePolicy = .matchSource // HDR frames instead of tone-mapped SDR
        }
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        if settings.resolutionScale < 1 {
            // Square bounding box keeps the aspect ratio regardless of orientation.
            let side = max(info.displaySize.width, info.displaySize.height) * settings.resolutionScale
            generator.maximumSize = CGSize(width: side, height: side)
        } // .zero (default) = full native resolution

        var folder: URL?
        if settings.destination == .files {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("FrameGrab Export", isDirectory: true)
            try? FileManager.default.removeItem(at: dir)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            folder = dir
        }

        var urls: [URL] = []
        for (index, frame) in frames.enumerated() {
            try Task.checkCancellation()

            let image = try await generator.image(at: info.time(forFrame: frame)).image
            let data = try autoreleasepool {
                try ImageEncoder.encode(image, format: format, quality: settings.compressionQuality, hdrGainMap: hdr)
            }
            let name = "\(baseName)_frame\(String(format: "%06d", frame + 1))\(hdr ? "_HDR" : "").\(format.fileExtension)"

            if let folder {
                let url = folder.appendingPathComponent(name)
                try data.write(to: url)
                urls.append(url)
            } else {
                try await PhotoLibrarySaver.save(data, filename: name, uti: format.utType.identifier)
            }
            await progress(index + 1)
        }
        return ExportResult(count: frames.count, destination: settings.destination, fileURLs: urls)
    }
}
