import SwiftUI

struct PlateHistoryView: View {
    @EnvironmentObject var viewModel: DashCamViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var searchText = ""
    @State private var selectedFilter: HistoryFilter = .all
    @State private var showDeleteConfirmation = false

    enum HistoryFilter: String, CaseIterable {
        case all = "All"
        case today = "Today"
        case withAlerts = "Alerts"
        case pending = "Pending"
    }

    var filteredPlates: [DetectedPlate] {
        var plates = viewModel.detectedPlatesHistory

        // Apply search filter
        if !searchText.isEmpty {
            plates = plates.filter { plate in
                plate.plateNumber.localizedCaseInsensitiveContains(searchText) ||
                plate.lookupResult?.vehicleInfo?.make?.localizedCaseInsensitiveContains(searchText) == true ||
                plate.lookupResult?.vehicleInfo?.model?.localizedCaseInsensitiveContains(searchText) == true
            }
        }

        // Apply category filter
        switch selectedFilter {
        case .all:
            break
        case .today:
            let calendar = Calendar.current
            plates = plates.filter { calendar.isDateInToday($0.detectedAt) }
        case .withAlerts:
            plates = plates.filter { !($0.lookupResult?.alerts.isEmpty ?? true) }
        case .pending:
            plates = plates.filter { $0.lookupResult == nil && !$0.isLookingUp }
        }

        return plates
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Filter pills
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(HistoryFilter.allCases, id: \.self) { filter in
                            FilterPill(
                                title: filter.rawValue,
                                isSelected: selectedFilter == filter
                            ) {
                                withAnimation {
                                    selectedFilter = filter
                                }
                            }
                        }
                    }
                    .padding(.horizontal)
                }
                .padding(.vertical, 8)

                // Plates list
                if filteredPlates.isEmpty {
                    EmptyHistoryView(filter: selectedFilter, searchText: searchText)
                } else {
                    List {
                        ForEach(filteredPlates) { plate in
                            PlateHistoryRow(plate: plate)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    viewModel.selectedPlate = plate
                                    dismiss()
                                }
                        }
                        .onDelete(perform: deletePlates)
                    }
                    .listStyle(PlainListStyle())
                }
            }
            .navigationTitle("Detection History")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "Search plates...")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Close") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button(role: .destructive, action: { showDeleteConfirmation = true }) {
                            Label("Clear All History", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .alert("Clear History", isPresented: $showDeleteConfirmation) {
                Button("Cancel", role: .cancel) {}
                Button("Clear All", role: .destructive) {
                    viewModel.clearHistory()
                }
            } message: {
                Text("Are you sure you want to delete all detected plates history? This cannot be undone.")
            }
        }
    }

    private func deletePlates(at offsets: IndexSet) {
        for index in offsets {
            let plate = filteredPlates[index]
            viewModel.deletePlate(plate)
        }
    }
}

struct PlateHistoryRow: View {
    let plate: DetectedPlate

    var body: some View {
        HStack(spacing: 12) {
            // Plate thumbnail or icon
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.gray.opacity(0.2))
                    .frame(width: 60, height: 40)

                if let thumbnailData = plate.thumbnailData,
                   let uiImage = UIImage(data: thumbnailData) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 60, height: 40)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    Image(systemName: "rectangle.inset.filled")
                        .foregroundColor(.gray)
                }
            }

            // Plate info
            VStack(alignment: .leading, spacing: 4) {
                Text(plate.plateNumber)
                    .font(.system(.headline, design: .monospaced))

                HStack(spacing: 8) {
                    Text(plate.detectedAt.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption)
                        .foregroundColor(.secondary)

                    if plate.location != nil {
                        Image(systemName: "location.fill")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }

                // Vehicle info if available
                if let vehicleInfo = plate.lookupResult?.vehicleInfo {
                    Text(vehicleInfo.displayDescription)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            // Status indicator
            VStack(alignment: .trailing, spacing: 4) {
                if plate.isLookingUp {
                    ProgressView()
                        .scaleEffect(0.7)
                } else if let result = plate.lookupResult {
                    StatusBadge(status: result.status, color: result.statusColor)

                    if !result.alerts.isEmpty {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.orange)
                            .font(.caption)
                    }
                } else {
                    Text("Not looked up")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

struct StatusBadge: View {
    let status: String
    let color: Color

    var body: some View {
        Text(status)
            .font(.caption2)
            .fontWeight(.medium)
            .foregroundColor(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color)
            .cornerRadius(4)
    }
}

struct FilterPill: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline)
                .fontWeight(isSelected ? .semibold : .regular)
                .foregroundColor(isSelected ? .white : .primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(isSelected ? Color.blue : Color.gray.opacity(0.2))
                .cornerRadius(16)
        }
    }
}

struct EmptyHistoryView: View {
    let filter: PlateHistoryView.HistoryFilter
    let searchText: String

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "rectangle.inset.filled")
                .font(.system(size: 50))
                .foregroundColor(.gray)

            if !searchText.isEmpty {
                Text("No plates match \"\(searchText)\"")
                    .font(.headline)
                    .foregroundColor(.secondary)
            } else {
                Text(emptyMessage)
                    .font(.headline)
                    .foregroundColor(.secondary)

                Text(emptySubtitle)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    var emptyMessage: String {
        switch filter {
        case .all:
            return "No plates detected yet"
        case .today:
            return "No plates detected today"
        case .withAlerts:
            return "No plates with alerts"
        case .pending:
            return "No pending lookups"
        }
    }

    var emptySubtitle: String {
        switch filter {
        case .all:
            return "Start recording to detect license plates automatically"
        case .today:
            return "Plates detected today will appear here"
        case .withAlerts:
            return "Plates with stolen or warning alerts will appear here"
        case .pending:
            return "Plates awaiting lookup will appear here"
        }
    }
}

#Preview {
    PlateHistoryView()
        .environmentObject(DashCamViewModel())
}
