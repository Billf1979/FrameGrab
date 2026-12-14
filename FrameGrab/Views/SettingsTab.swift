import SwiftUI

/// Tab 3: export quality. Defaults to "Original" = same resolution/quality as the video.
struct SettingsTab: View {
    @Environment(VideoStore.self) private var store

    var body: some View {
        @Bindable var store = store
        let settings = store.settings

        NavigationStack {
            Form {
                Section {
                    Picker("Quality", selection: $store.settings.preset) {
                        ForEach(QualityPreset.allCases) { preset in
                            Text(preset.label).tag(preset)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text("Quality")
                } footer: {
                    Text(settings.preset.detail)
                }

                if settings.preset == .custom {
                    Section("Custom") {
                        Picker("Resolution", selection: $store.settings.customScale) {
                            Text("100%").tag(1.0)
                            Text("75%").tag(0.75)
                            Text("50%").tag(0.5)
                            Text("25%").tag(0.25)
                        }
                        VStack(alignment: .leading) {
                            HStack {
                                Text("Image quality")
                                Spacer()
                                Text("\(Int((settings.customCompression * 100).rounded()))%")
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                            Slider(value: $store.settings.customCompression, in: 0.1...1.0, step: 0.05)
                                .disabled(settings.format.isLossless)
                        }
                    }
                }

                Section {
                    Picker("Format", selection: $store.settings.format) {
                        ForEach(ImageFormat.allCases) { format in
                            Text(format.label).tag(format)
                        }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("File Format")
                } footer: {
                    if settings.usesHDR(for: store.info) {
                        Text("HDR export is on, so photos from this video are saved as HEIC.")
                    } else if settings.format == .heic && !ImageEncoder.supportsHEIC {
                        Text("This device can't write HEIC, so JPEG will be used.")
                    } else if settings.format.isLossless {
                        Text(settings.format.detail + " The quality setting only affects resolution.")
                    } else {
                        Text(settings.format.detail)
                    }
                }

                // Only for HDR videos, and only where HDR photos can be written (iOS 18+ with HEIC).
                if let info = store.info, info.isHDR, HDRExport.isSupported {
                    Section {
                        Toggle("Export HDR", isOn: $store.settings.exportHDR)
                    } header: {
                        Text("HDR")
                    } footer: {
                        if settings.exportHDR {
                            Text("Photos keep the video's HDR brightness and show in HDR in Photos, like your HDR photos. They're saved as HEIC and look normal on screens without HDR.")
                        } else {
                            Text("Off: photos are converted to standard dynamic range, like a screenshot of the video.")
                        }
                    }
                }

                Section("Save To") {
                    Picker("Destination", selection: $store.settings.destination) {
                        ForEach(ExportDestination.allCases) { dest in
                            Label(dest.label, systemImage: dest.systemImage).tag(dest)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                if let info = store.info {
                    Section("Output Preview") {
                        LabeledContent("Video", value: "\(info.resolutionLabel) · \(info.fpsLabel)")
                        let out = settings.outputSize(for: info.displaySize)
                        LabeledContent("Each photo", value: "\(Int(out.width))×\(Int(out.height))")
                        let hdr = settings.usesHDR(for: info)
                        LabeledContent("Format", value: settings.outputFormat(for: info).label + (hdr ? " (HDR)" : ""))
                        if info.isHDR && !hdr {
                            Text(HDRExport.isSupported
                                 ? "This is an HDR video. Exported photos are converted to standard dynamic range unless Export HDR is on."
                                 : "This is an HDR video. Exported photos are converted to standard dynamic range. HDR export needs iOS 18 or later.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section {
                    Button("Reset to Defaults") { store.settings = ExportSettings() }
                        .disabled(settings == ExportSettings())
                }
            }
            .navigationTitle("Export Quality")
        }
    }
}
