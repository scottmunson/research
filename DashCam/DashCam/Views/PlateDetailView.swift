import SwiftUI
import MapKit

struct PlateDetailView: View {
    let plate: DetectedPlate
    @EnvironmentObject var viewModel: DashCamViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var showDeleteConfirmation = false
    @State private var mapRegion: MKCoordinateRegion?

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 20) {
                    // Plate Header
                    PlateHeaderCard(plate: plate)

                    // Location Map (if available)
                    if let location = plate.location {
                        LocationCard(coordinate: location)
                    }

                    // Lookup Result
                    if let result = plate.lookupResult {
                        LookupResultCard(result: result)
                    } else if plate.isLookingUp {
                        LookupLoadingCard()
                    } else {
                        LookupPromptCard {
                            viewModel.performLookup(for: plate)
                        }
                    }

                    // Actions
                    ActionsCard(
                        plate: plate,
                        onLookup: { viewModel.refreshLookup(for: plate) },
                        onOpenInBrowser: openInBrowser,
                        onDelete: { showDeleteConfirmation = true }
                    )
                }
                .padding()
            }
            .navigationTitle("Plate Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
            .alert("Delete Plate", isPresented: $showDeleteConfirmation) {
                Button("Cancel", role: .cancel) {}
                Button("Delete", role: .destructive) {
                    viewModel.deletePlate(plate)
                    dismiss()
                }
            } message: {
                Text("Are you sure you want to delete this plate from history?")
            }
        }
    }

    private func openInBrowser() {
        if let url = viewModel.lookupService.getLookupURL(for: plate.plateNumber) {
            openURL(url)
        }
    }
}

struct PlateHeaderCard: View {
    let plate: DetectedPlate

    var body: some View {
        VStack(spacing: 16) {
            // Thumbnail or placeholder
            if let thumbnailData = plate.thumbnailData,
               let uiImage = UIImage(data: thumbnailData) {
                Image(uiImage: uiImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxHeight: 150)
                    .cornerRadius(12)
            }

            // Plate number
            Text(plate.plateNumber)
                .font(.system(size: 36, weight: .bold, design: .monospaced))
                .foregroundColor(.primary)
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.gray, lineWidth: 2)
                        .background(Color.white)
                )

            // Detection info
            HStack(spacing: 20) {
                InfoItem(
                    icon: "clock",
                    title: "Detected",
                    value: plate.detectedAt.formatted(date: .abbreviated, time: .shortened)
                )

                if plate.confidence > 0 {
                    InfoItem(
                        icon: "checkmark.seal",
                        title: "Confidence",
                        value: "\(Int(plate.confidence * 100))%"
                    )
                }
            }
        }
        .padding()
        .background(Color(.systemBackground))
        .cornerRadius(16)
        .shadow(color: .black.opacity(0.1), radius: 5, x: 0, y: 2)
    }
}

struct InfoItem: View {
    let icon: String
    let title: String
    let value: String

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .foregroundColor(.secondary)

            Text(title)
                .font(.caption2)
                .foregroundColor(.secondary)

            Text(value)
                .font(.caption)
                .fontWeight(.medium)
        }
    }
}

struct LocationCard: View {
    let coordinate: CLLocationCoordinate2D

    @State private var region: MKCoordinateRegion

    init(coordinate: CLLocationCoordinate2D) {
        self.coordinate = coordinate
        _region = State(initialValue: MKCoordinateRegion(
            center: coordinate,
            span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
        ))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "location.fill")
                    .foregroundColor(.blue)
                Text("Detection Location")
                    .font(.headline)
            }

            Map(coordinateRegion: $region, annotationItems: [LocationAnnotation(coordinate: coordinate)]) { item in
                MapMarker(coordinate: item.coordinate, tint: .red)
            }
            .frame(height: 150)
            .cornerRadius(12)

            Text("\(coordinate.latitude, specifier: "%.6f"), \(coordinate.longitude, specifier: "%.6f")")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding()
        .background(Color(.systemBackground))
        .cornerRadius(16)
        .shadow(color: .black.opacity(0.1), radius: 5, x: 0, y: 2)
    }
}

struct LocationAnnotation: Identifiable {
    let id = UUID()
    let coordinate: CLLocationCoordinate2D
}

struct LookupResultCard: View {
    let result: PlateLookupResult

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.blue)
                Text("Lookup Result")
                    .font(.headline)

                Spacer()

                Text(result.status)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(result.statusColor)
                    .cornerRadius(8)
            }

            // Vehicle info
            if let vehicleInfo = result.vehicleInfo {
                VehicleInfoView(info: vehicleInfo)
            }

            // Alerts
            if !result.alerts.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Alerts")
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundColor(.orange)

                    ForEach(result.alerts, id: \.self) { alert in
                        HStack {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.orange)
                            Text(alert)
                                .font(.subheadline)
                        }
                    }
                }
                .padding()
                .background(Color.orange.opacity(0.1))
                .cornerRadius(8)
            }

            // Lookup date
            Text("Looked up: \(result.lookupDate.formatted())")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding()
        .background(Color(.systemBackground))
        .cornerRadius(16)
        .shadow(color: .black.opacity(0.1), radius: 5, x: 0, y: 2)
    }
}

struct VehicleInfoView: View {
    let info: VehicleInfo

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Vehicle Information")
                .font(.subheadline)
                .fontWeight(.semibold)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                if let year = info.year {
                    VehicleInfoRow(label: "Year", value: year)
                }
                if let make = info.make {
                    VehicleInfoRow(label: "Make", value: make)
                }
                if let model = info.model {
                    VehicleInfoRow(label: "Model", value: model)
                }
                if let color = info.color {
                    VehicleInfoRow(label: "Color", value: color)
                }
                if let state = info.state {
                    VehicleInfoRow(label: "State", value: state)
                }
                if let status = info.registrationStatus {
                    VehicleInfoRow(label: "Registration", value: status)
                }
            }
        }
        .padding()
        .background(Color.gray.opacity(0.1))
        .cornerRadius(8)
    }
}

struct VehicleInfoRow: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
            Text(value)
                .font(.subheadline)
                .fontWeight(.medium)
        }
    }
}

struct LookupLoadingCard: View {
    var body: some View {
        HStack(spacing: 12) {
            ProgressView()

            Text("Looking up plate...")
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(Color(.systemBackground))
        .cornerRadius(16)
        .shadow(color: .black.opacity(0.1), radius: 5, x: 0, y: 2)
    }
}

struct LookupPromptCard: View {
    let onLookup: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.largeTitle)
                .foregroundColor(.gray)

            Text("Plate not yet looked up")
                .font(.headline)
                .foregroundColor(.secondary)

            Button(action: onLookup) {
                Text("Look Up Now")
                    .fontWeight(.semibold)
                    .foregroundColor(.white)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 10)
                    .background(Color.blue)
                    .cornerRadius(8)
            }
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(Color(.systemBackground))
        .cornerRadius(16)
        .shadow(color: .black.opacity(0.1), radius: 5, x: 0, y: 2)
    }
}

struct ActionsCard: View {
    let plate: DetectedPlate
    let onLookup: () -> Void
    let onOpenInBrowser: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Button(action: onLookup) {
                HStack {
                    Image(systemName: "arrow.clockwise")
                    Text("Refresh Lookup")
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.blue)
                .foregroundColor(.white)
                .cornerRadius(10)
            }

            Button(action: onOpenInBrowser) {
                HStack {
                    Image(systemName: "safari")
                    Text("Open in Browser")
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.gray.opacity(0.2))
                .foregroundColor(.primary)
                .cornerRadius(10)
            }

            Button(action: onDelete) {
                HStack {
                    Image(systemName: "trash")
                    Text("Delete from History")
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.red.opacity(0.1))
                .foregroundColor(.red)
                .cornerRadius(10)
            }
        }
        .padding()
        .background(Color(.systemBackground))
        .cornerRadius(16)
        .shadow(color: .black.opacity(0.1), radius: 5, x: 0, y: 2)
    }
}

#Preview {
    PlateDetailView(plate: DetectedPlate(
        plateNumber: "ABC1234",
        detectedAt: Date(),
        confidence: 0.95,
        location: CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194),
        lookupResult: PlateLookupResult(
            status: "Clear",
            vehicleInfo: VehicleInfo(
                make: "Toyota",
                model: "Camry",
                year: "2020",
                color: "Silver",
                state: "CA",
                registrationStatus: "Valid",
                ownerInfo: nil
            ),
            alerts: []
        )
    ))
    .environmentObject(DashCamViewModel())
}
