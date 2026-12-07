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

    var summary: String {
        var parts = [effectiveFormat.label]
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
