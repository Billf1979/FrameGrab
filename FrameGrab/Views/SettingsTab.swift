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
                    if settings.format == .heic && !ImageEncoder.supportsHEIC {
                        Text("This device can't write HEIC, so JPEG will be used.")
                    } else if settings.format.isLossless {
                        Text(settings.format.detail + " The quality setting only affects resolution.")
                    } else {
                        Text(settings.format.detail)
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
                        LabeledContent("Format", value: settings.effectiveFormat.label)
                        if info.isHDR {
                            Text("This is an HDR video. Exported photos are converted to standard dynamic range, like a screenshot of the video.")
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
