import SwiftUI

struct ContentView: View {
    @EnvironmentObject var viewModel: DashCamViewModel
    @State private var showHistory = false
    @State private var showSettings = false

    var body: some View {
        ZStack {
            // Camera preview background
            CameraPreviewView(cameraManager: viewModel.cameraManager)
                .ignoresSafeArea()

            // Plate detection overlay
            PlateOverlayView(detectedPlates: viewModel.currentFramePlates)

            // Main UI overlay
            VStack {
                // Top bar
                HStack {
                    // Recording indicator
                    HStack(spacing: 8) {
                        Circle()
                            .fill(viewModel.isRecording ? Color.red : Color.gray)
                            .frame(width: 12, height: 12)
                            .overlay(
                                Circle()
                                    .stroke(Color.white, lineWidth: 1)
                            )
                            .animation(
                                viewModel.isRecording
                                    ? Animation.easeInOut(duration: 0.5).repeatForever()
                                    : .default,
                                value: viewModel.isRecording
                            )

                        if viewModel.isRecording {
                            Text(viewModel.recordingDuration)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(.white)
                        }
                    }
                    .padding(8)
                    .background(Color.black.opacity(0.5))
                    .cornerRadius(8)

                    Spacer()

                    // Status indicators
                    HStack(spacing: 12) {
                        // Plate detection status
                        HStack(spacing: 4) {
                            Image(systemName: "rectangle.inset.filled")
                                .foregroundColor(viewModel.isDetectingPlates ? .green : .gray)
                            Text("\(viewModel.detectedPlatesCount)")
                                .font(.caption)
                                .foregroundColor(.white)
                        }

                        // GPS indicator
                        Image(systemName: viewModel.hasLocation ? "location.fill" : "location.slash")
                            .foregroundColor(viewModel.hasLocation ? .green : .orange)
                    }
                    .padding(8)
                    .background(Color.black.opacity(0.5))
                    .cornerRadius(8)
                }
                .padding()

                Spacer()

                // Latest detected plate banner
                if let latestPlate = viewModel.latestDetectedPlate {
                    LatestPlateBanner(plate: latestPlate)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .onTapGesture {
                            viewModel.selectedPlate = latestPlate
                        }
                }

                // Bottom controls
                HStack(spacing: 40) {
                    // History button
                    Button(action: { showHistory = true }) {
                        VStack(spacing: 4) {
                            Image(systemName: "clock.arrow.circlepath")
                                .font(.title2)
                            Text("History")
                                .font(.caption2)
                        }
                        .foregroundColor(.white)
                    }

                    // Record button
                    Button(action: { viewModel.toggleRecording() }) {
                        ZStack {
                            Circle()
                                .stroke(Color.white, lineWidth: 4)
                                .frame(width: 70, height: 70)

                            if viewModel.isRecording {
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(Color.red)
                                    .frame(width: 28, height: 28)
                            } else {
                                Circle()
                                    .fill(Color.red)
                                    .frame(width: 54, height: 54)
                            }
                        }
                    }

                    // Settings button
                    Button(action: { showSettings = true }) {
                        VStack(spacing: 4) {
                            Image(systemName: "gear")
                                .font(.title2)
                            Text("Settings")
                                .font(.caption2)
                        }
                        .foregroundColor(.white)
                    }
                }
                .padding(.bottom, 30)
            }
        }
        .sheet(isPresented: $showHistory) {
            PlateHistoryView()
                .environmentObject(viewModel)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .environmentObject(viewModel)
        }
        .sheet(item: $viewModel.selectedPlate) { plate in
            PlateDetailView(plate: plate)
                .environmentObject(viewModel)
        }
        .onAppear {
            viewModel.startCamera()
        }
        .onDisappear {
            viewModel.stopCamera()
        }
    }
}

struct LatestPlateBanner: View {
    let plate: DetectedPlate

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("PLATE DETECTED")
                    .font(.caption2)
                    .foregroundColor(.green)

                Text(plate.plateNumber)
                    .font(.system(.title2, design: .monospaced))
                    .fontWeight(.bold)
                    .foregroundColor(.white)
            }

            Spacer()

            if plate.isLookingUp {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
            } else if let result = plate.lookupResult {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Lookup Result")
                        .font(.caption2)
                        .foregroundColor(.gray)
                    Text(result.status)
                        .font(.caption)
                        .foregroundColor(result.statusColor)
                }
            }

            Image(systemName: "chevron.right")
                .foregroundColor(.gray)
        }
        .padding()
        .background(Color.black.opacity(0.8))
        .cornerRadius(12)
        .padding(.horizontal)
        .padding(.bottom, 10)
    }
}

#Preview {
    ContentView()
        .environmentObject(DashCamViewModel())
}
