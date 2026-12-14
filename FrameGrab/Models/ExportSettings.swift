import CoreGraphics
import Foundation
import UniformTypeIdentifiers

enum ImageFormat: String, CaseIterable, Identifiable, Codable, Sendable {
    case heic, jpeg, png

    var id: Self { self }

    var label: String {
        switch self {
        case .heic: "HEIC"
        case .jpeg: "JPEG"
        case .png: "PNG"
        }
    }

    var detail: String {
        switch self {
        case .heic: "Same format as iPhone photos. Full quality at about half the size of JPEG."
        case .jpeg: "Works everywhere (Windows, email, web). Larger files than HEIC."
        case .png: "Lossless – no further compression at all. Very large files."
        }
    }

    var utType: UTType {
        switch self {
        case .heic: .heic
        case .jpeg: .jpeg
        case .png: .png
        }
    }

    var fileExtension: String {
        switch self {
        case .heic: "heic"
        case .jpeg: "jpg"
        case .png: "png"
        }
    }

    var isLossless: Bool { self == .png }
}

enum QualityPreset: String, CaseIterable, Identifiable, Codable, Sendable {
    case original, high, medium, low, custom

    var id: Self { self }

    var label: String {
        switch self {
        case .original: "Original (match video)"
        case .high: "High"
        case .medium: "Medium"
        case .low: "Low"
        case .custom: "Custom"
        }
    }

    var detail: String {
        switch self {
        case .original: "Full video resolution, maximum image quality. Nothing is lost beyond what's already in the video."
        case .high: "Full resolution, slightly compressed (80%). Noticeably smaller files, hard to tell apart."
        case .medium: "75% resolution, 60% quality. Good for sharing and messaging."
        case .low: "50% resolution, 40% quality. Smallest files, for previews or quick references."
        case .custom: "Choose resolution and compression yourself."
        }
    }

    var resolutionScale: Double {
        switch self {
        case .original, .high, .custom: 1.0
        case .medium: 0.75
        case .low: 0.5
        }
    }

    var compressionQuality: Double {
        switch self {
        case .original, .custom: 1.0
        case .high: 0.8
        case .medium: 0.6
        case .low: 0.4
        }
    }
}

enum ExportDestination: String, CaseIterable, Identifiable, Codable, Sendable {
    case photos, files

    var id: Self { self }

    var label: String {
        switch self {
        case .photos: "Photos"
        case .files: "Files"
        }
    }

    var systemImage: String {
        switch self {
        case .photos: "photo.on.rectangle"
        case .files: "folder"
        }
    }
}

struct ExportSettings: Codable, Equatable, Sendable {
    var preset: QualityPreset = .original
    var format: ImageFormat = .heic
    var customScale: Double = 1.0
    var customCompression: Double = 0.9
    var destination: ExportDestination = .photos
    /// Keep HDR brightness when the video is HDR. Off by default; only offered where `HDRExport.isSupported`.
    var exportHDR: Bool = false

    init() {}

    // Decode field by field so settings saved by older versions (without newer keys) still load.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        preset = try c.decodeIfPresent(QualityPreset.self, forKey: .preset) ?? .original
        format = try c.decodeIfPresent(ImageFormat.self, forKey: .format) ?? .heic
        customScale = try c.decodeIfPresent(Double.self, forKey: .customScale) ?? 1.0
        customCompression = try c.decodeIfPresent(Double.self, forKey: .customCompression) ?? 0.9
        destination = try c.decodeIfPresent(ExportDestination.self, forKey: .destination) ?? .photos
        exportHDR = try c.decodeIfPresent(Bool.self, forKey: .exportHDR) ?? false
    }

    /// True when this export will write HDR photos for the given video.
    func usesHDR(for info: VideoInfo?) -> Bool {
        exportHDR && (info?.isHDR ?? false) && HDRExport.isSupported
    }

    /// Format actually written for this video (HDR always writes HEIC).
    func outputFormat(for info: VideoInfo?) -> ImageFormat {
        usesHDR(for: info) ? .heic : effectiveFormat
    }

    var resolutionScale: Double {
        preset == .custom ? customScale : preset.resolutionScale
    }

    var compressionQuality: Double {
        preset == .custom ? customCompression : preset.compressionQuality
    }

    /// HEIC needs hardware support; fall back to JPEG if this device can't write it.
    var effectiveFormat: ImageFormat {
        format == .heic && !ImageEncoder.supportsHEIC ? .jpeg : format
    }

    func outputSize(for size: CGSize) -> CGSize {
        CGSize(width: (size.width * resolutionScale).rounded(),
               height: (size.height * resolutionScale).rounded())
    }

    func summary(for info: VideoInfo?) -> String {
        var parts = [outputFormat(for: info).label]
        if usesHDR(for: info) { parts.append("HDR") }
        parts.append(preset == .original ? "Original quality" : preset.label)
        if resolutionScale < 1 { parts.append("\(Int(resolutionScale * 100))% size") }
        parts.append("to \(destination.label)")
        return parts.joined(separator: " · ")
    }

    // MARK: Persistence

    private static let key = "exportSettings"

    static func loadSaved() -> ExportSettings {
        guard let data = UserDefaults.standard.data(forKey: key),
              let settings = try? JSONDecoder().decode(ExportSettings.self, from: data)
        else { return ExportSettings() }
        return settings
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
}
