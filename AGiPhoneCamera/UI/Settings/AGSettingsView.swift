import SwiftUI

public struct AGSettingsView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var settings: AGSettingsStore
    @EnvironmentObject private var camera: AGCameraEngine
    @Environment(\.dismiss) private var dismiss

    public init() {}

    public var body: some View {
        NavigationStack {
            List {
                Section("Camera & Storage") {
                    Toggle("Preserve Untouched Originals", isOn: $settings.preserveOriginals).tint(AGTheme.amber)
                    Toggle("Haptic Detents", isOn: $settings.hapticsEnabled).tint(AGTheme.amber)
                    Toggle("Mirror Front Camera", isOn: $settings.mirrorFrontCamera).tint(AGTheme.amber)
                    Toggle("Zero Shutter Lag Priority", isOn: $settings.useZeroShutterLag).tint(AGTheme.amber)
                    Picker("Timer", selection: $settings.timerSeconds) {
                        Text("Off").tag(0)
                        Text("3s").tag(3)
                        Text("5s").tag(5)
                        Text("10s").tag(10)
                    }
                    Picker("Grid", selection: $settings.overlays.gridMode) {
                        ForEach(AGGridMode.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Toggle("Gyro Horizon Level", isOn: $settings.overlays.showLevel).tint(AGTheme.amber)
                }

                Section("Runtime Hardware Capability Report") {
                    let r = camera.capabilityReport
                    LabeledContent("Model ID", value: r.deviceModelName)
                    LabeledContent("OS", value: r.osVersionString)
                    LabeledContent("GPU / Renderer", value: r.metalDeviceName)
                    LabeledContent("Preview Pixel Format", value: camera.activePixelFormatName)
                    LabeledContent("Thermal State", value: thermalLabel(r.thermalState))
                    LabeledContent("48MP Capture", value: r.supports48MP ? "Supported" : "Unavailable")
                    LabeledContent("Bayer RAW (DNG)", value: r.supportsBayerRAW ? "Supported" : "Unavailable")
                    LabeledContent("Apple ProRAW", value: r.supportsAppleProRAW ? "Supported" : "Unavailable")
                    LabeledContent("Live Photos", value: r.supportsLivePhotos ? "Supported" : "Unavailable")
                    LabeledContent("Depth Delivery", value: r.supportsDepthDelivery ? "Supported" : "Unavailable")
                    LabeledContent("Apple Log", value: r.supportsAppleLog ? "Supported" : "Unavailable")
                    LabeledContent("Apple Log 2", value: r.supportsAppleLog2 ? "Supported" : "Unavailable")
                    LabeledContent("ProRes", value: r.supportsProRes ? "Supported" : "Unavailable")
                }

                Section("Detected Cameras") {
                    ForEach(camera.capabilityReport.availableLenses) { lens in
                        HStack {
                            VStack(alignment: .leading) {
                                Text("\(lens.displayName) · \(AGMath.formatFocalLength(lens.focalLengthMM)) \(lens.fStopLabel)")
                                    .font(.subheadline.weight(.semibold))
                                Text(lens.isOpticalSensorCrop ? "Optical-quality sensor crop" : "Physical camera · \(lens.maxPhotoMegapixels)MP max")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if lens.supportsBayerRAW {
                                Text("RAW").font(AGTheme.readoutFont(size: 9, weight: .bold))
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(AGTheme.amber, in: Capsule())
                                    .foregroundStyle(.black)
                            }
                        }
                    }
                }

                Section("Honest Hardware & API Limitations") {
                    ForEach(camera.capabilityReport.limitations, id: \.self) { note in
                        Text("• \(note)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("About AG iPhone Camera") {
                    LabeledContent("Version", value: "1.0.0 (Build 1)")
                    LabeledContent("Bundle ID", value: "com.mindgrind.agiphonecamera")
                    LabeledContent("Privacy", value: "100% On-Device Processing")
                    LabeledContent("Signing", value: "Unsigned IPA Release")
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        settings.save()
                        dismiss()
                    }
                }
            }
        }
    }

    private func thermalLabel(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: return "Nominal"
        case .fair: return "Fair"
        case .serious: return "Serious (Throttled)"
        case .critical: return "Critical (Low Res)"
        @unknown default: return "Unknown"
        }
    }
}
