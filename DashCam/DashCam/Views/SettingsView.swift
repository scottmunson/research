import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var viewModel: DashCamViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var showClearCacheAlert = false
    @State private var showDeleteVideosAlert = false

    // US States for lookup
    let usStates = [
        "AL", "AK", "AZ", "AR", "CA", "CO", "CT", "DE", "FL", "GA",
        "HI", "ID", "IL", "IN", "IA", "KS", "KY", "LA", "ME", "MD",
        "MA", "MI", "MN", "MS", "MO", "MT", "NE", "NV", "NH", "NJ",
        "NM", "NY", "NC", "ND", "OH", "OK", "OR", "PA", "RI", "SC",
        "SD", "TN", "TX", "UT", "VT", "VA", "WA", "WV", "WI", "WY"
    ]

    var body: some View {
        NavigationView {
            Form {
                // Recording Settings
                Section {
                    Toggle("Auto-start recording", isOn: $viewModel.settings.autoRecord)

                    Toggle("Record audio", isOn: $viewModel.settings.recordAudio)

                    Picker("Video quality", selection: $viewModel.settings.videoQuality) {
                        ForEach(StorageManager.AppSettings.VideoQuality.allCases, id: \.self) { quality in
                            Text(quality.rawValue).tag(quality)
                        }
                    }
                } header: {
                    Text("Recording")
                }

                // Detection Settings
                Section {
                    Toggle("Enable plate detection", isOn: $viewModel.settings.plateDetectionEnabled)

                    Toggle("Auto-lookup detected plates", isOn: $viewModel.settings.autoLookupEnabled)
                } header: {
                    Text("Detection")
                } footer: {
                    Text("When enabled, detected plates will automatically be looked up on the selected service.")
                }

                // Lookup Settings
                Section {
                    Picker("Default state", selection: $viewModel.settings.selectedState) {
                        ForEach(usStates, id: \.self) { state in
                            Text(state).tag(state)
                        }
                    }

                    Picker("Lookup service", selection: $viewModel.settings.lookupProvider) {
                        ForEach(PlateLookupService.LookupProvider.allCases, id: \.self) { provider in
                            Text(provider.rawValue).tag(provider.rawValue)
                        }
                    }

                    if viewModel.settings.lookupProvider == "Custom URL" {
                        TextField("Custom lookup URL", text: $viewModel.settings.customLookupURL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()

                        Text("Use {PLATE} and {STATE} as placeholders")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                } header: {
                    Text("Lookup")
                }

                // Storage Settings
                Section {
                    HStack {
                        Text("Max storage")
                        Spacer()
                        Text("\(Int(viewModel.settings.maxStorageGB)) GB")
                            .foregroundColor(.secondary)
                    }

                    Slider(value: $viewModel.settings.maxStorageGB, in: 1...50, step: 1)

                    Toggle("Auto-delete old videos", isOn: $viewModel.settings.autoDeleteOldVideos)

                    StorageUsageView()
                } header: {
                    Text("Storage")
                } footer: {
                    Text("When storage limit is reached, oldest videos will be automatically deleted if auto-delete is enabled.")
                }

                // Data Management
                Section {
                    Button("Clear lookup cache") {
                        showClearCacheAlert = true
                    }

                    Button("Delete all videos", role: .destructive) {
                        showDeleteVideosAlert = true
                    }
                } header: {
                    Text("Data Management")
                }

                // About
                Section {
                    HStack {
                        Text("Version")
                        Spacer()
                        Text("1.0.0")
                            .foregroundColor(.secondary)
                    }

                    Link("Privacy Policy", destination: URL(string: "https://example.com/privacy")!)

                    Link("Terms of Service", destination: URL(string: "https://example.com/terms")!)
                } header: {
                    Text("About")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        viewModel.saveSettings()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .alert("Clear Cache", isPresented: $showClearCacheAlert) {
                Button("Cancel", role: .cancel) {}
                Button("Clear") {
                    viewModel.lookupService.clearCache()
                }
            } message: {
                Text("This will clear all cached lookup results. Plates will be looked up again when viewed.")
            }
            .alert("Delete Videos", isPresented: $showDeleteVideosAlert) {
                Button("Cancel", role: .cancel) {}
                Button("Delete All", role: .destructive) {
                    deleteAllVideos()
                }
            } message: {
                Text("This will permanently delete all recorded videos. This cannot be undone.")
            }
        }
    }

    private func deleteAllVideos() {
        let videos = StorageManager.shared.getVideoURLs()
        for video in videos {
            try? StorageManager.shared.deleteVideo(at: video)
        }
    }
}

struct StorageUsageView: View {
    @State private var storageUsage: (videos: Int64, thumbnails: Int64, total: Int64) = (0, 0, 0)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Storage used")
                Spacer()
                Text(StorageManager.shared.formatBytes(storageUsage.total))
                    .foregroundColor(.secondary)
            }

            // Storage bar
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(Color.gray.opacity(0.3))
                        .frame(height: 8)
                        .cornerRadius(4)

                    HStack(spacing: 0) {
                        Rectangle()
                            .fill(Color.blue)
                            .frame(width: videoBarWidth(in: geometry.size.width), height: 8)

                        Rectangle()
                            .fill(Color.green)
                            .frame(width: thumbnailBarWidth(in: geometry.size.width), height: 8)
                    }
                    .cornerRadius(4)
                }
            }
            .frame(height: 8)

            // Legend
            HStack(spacing: 16) {
                HStack(spacing: 4) {
                    Circle()
                        .fill(Color.blue)
                        .frame(width: 8, height: 8)
                    Text("Videos")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }

                HStack(spacing: 4) {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 8, height: 8)
                    Text("Thumbnails")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
        .onAppear {
            storageUsage = StorageManager.shared.getStorageUsage()
        }
    }

    private func videoBarWidth(in totalWidth: CGFloat) -> CGFloat {
        guard storageUsage.total > 0 else { return 0 }
        return CGFloat(storageUsage.videos) / CGFloat(storageUsage.total) * totalWidth
    }

    private func thumbnailBarWidth(in totalWidth: CGFloat) -> CGFloat {
        guard storageUsage.total > 0 else { return 0 }
        return CGFloat(storageUsage.thumbnails) / CGFloat(storageUsage.total) * totalWidth
    }
}

#Preview {
    SettingsView()
        .environmentObject(DashCamViewModel())
}
