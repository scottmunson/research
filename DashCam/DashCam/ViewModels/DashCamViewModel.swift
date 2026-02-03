import SwiftUI
import Combine
import CoreLocation

@MainActor
class DashCamViewModel: ObservableObject {
    // MARK: - Published Properties

    @Published var isRecording = false
    @Published var recordingDuration = "00:00"
    @Published var isDetectingPlates = false
    @Published var detectedPlatesCount = 0
    @Published var hasLocation = false

    @Published var currentFramePlates: [DetectedPlateInfo] = []
    @Published var latestDetectedPlate: DetectedPlate?
    @Published var selectedPlate: DetectedPlate?

    @Published var detectedPlatesHistory: [DetectedPlate] = []
    @Published var settings: StorageManager.AppSettings

    // MARK: - Services

    let cameraManager = CameraManager()
    let plateDetector = LicensePlateDetector()
    let lookupService = PlateLookupService()

    // MARK: - Private Properties

    private var cancellables = Set<AnyCancellable>()
    private var recordingTimer: Timer?
    private var recordingStartTime: Date?
    private var currentSession: RecordingSession?

    // Plate deduplication
    private var recentlyDetectedPlates: Set<String> = []
    private var plateDeduplicationInterval: TimeInterval = 30 // Don't re-detect same plate within 30 seconds

    init() {
        self.settings = StorageManager.shared.loadSettings()
        setupBindings()
        loadHistory()
    }

    private func setupBindings() {
        // Camera manager bindings
        cameraManager.$isRecording
            .receive(on: DispatchQueue.main)
            .assign(to: &$isRecording)

        cameraManager.$currentLocation
            .receive(on: DispatchQueue.main)
            .map { $0 != nil }
            .assign(to: &$hasLocation)

        // Plate detector bindings
        plateDetector.$isProcessing
            .receive(on: DispatchQueue.main)
            .assign(to: &$isDetectingPlates)

        // Setup delegates
        cameraManager.delegate = self
        plateDetector.delegate = self

        // Apply settings
        applySettings()
    }

    private func loadHistory() {
        detectedPlatesHistory = StorageManager.shared.loadDetectedPlates()
        detectedPlatesCount = detectedPlatesHistory.count
    }

    func applySettings() {
        plateDetector.detectionEnabled = settings.plateDetectionEnabled
        lookupService.autoLookup = settings.autoLookupEnabled
        lookupService.selectedState = settings.selectedState

        if let provider = PlateLookupService.LookupProvider(rawValue: settings.lookupProvider) {
            lookupService.selectedProvider = provider
        }
        lookupService.customLookupURL = settings.customLookupURL
    }

    func saveSettings() {
        StorageManager.shared.saveSettings(settings)
        applySettings()
    }

    // MARK: - Camera Control

    func startCamera() {
        cameraManager.checkPermissions { [weak self] granted in
            guard granted else {
                print("Camera permission denied")
                return
            }
            self?.cameraManager.setupSession()
            self?.cameraManager.startRunning()
        }
    }

    func stopCamera() {
        if isRecording {
            stopRecording()
        }
        cameraManager.stopRunning()
    }

    // MARK: - Recording Control

    func toggleRecording() {
        if isRecording {
            stopRecording()
        } else {
            startRecording()
        }
    }

    func startRecording() {
        recordingStartTime = Date()
        currentSession = RecordingSession(startTime: recordingStartTime!)

        cameraManager.startRecording()

        // Start duration timer
        recordingTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.updateRecordingDuration()
            }
        }
    }

    func stopRecording() {
        recordingTimer?.invalidate()
        recordingTimer = nil

        cameraManager.stopRecording()

        recordingDuration = "00:00"
        recordingStartTime = nil
    }

    private func updateRecordingDuration() {
        guard let startTime = recordingStartTime else { return }

        let elapsed = Date().timeIntervalSince(startTime)
        let minutes = Int(elapsed) / 60
        let seconds = Int(elapsed) % 60
        recordingDuration = String(format: "%02d:%02d", minutes, seconds)
    }

    // MARK: - Plate Detection

    private func processDetectedPlate(_ plateInfo: DetectedPlateInfo) {
        let plateNumber = plateInfo.plateNumber

        // Check for recent duplicates
        if recentlyDetectedPlates.contains(plateNumber) {
            return
        }

        // Add to deduplication set
        recentlyDetectedPlates.insert(plateNumber)

        // Remove from deduplication after interval
        DispatchQueue.main.asyncAfter(deadline: .now() + plateDeduplicationInterval) { [weak self] in
            self?.recentlyDetectedPlates.remove(plateNumber)
        }

        // Create detected plate object
        var detectedPlate = DetectedPlate(
            plateNumber: plateNumber,
            boundingBox: plateInfo.boundingBox,
            confidence: plateInfo.confidence,
            location: cameraManager.currentLocation?.coordinate
        )

        // Add to history
        detectedPlatesHistory.insert(detectedPlate, at: 0)
        detectedPlatesCount = detectedPlatesHistory.count
        StorageManager.shared.addDetectedPlate(detectedPlate)

        // Update latest plate for UI banner
        latestDetectedPlate = detectedPlate

        // Add to current session if recording
        currentSession?.detectedPlates.append(detectedPlate)

        // Auto-dismiss banner after 5 seconds
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            if self?.latestDetectedPlate?.id == detectedPlate.id {
                withAnimation {
                    self?.latestDetectedPlate = nil
                }
            }
        }

        // Perform lookup if enabled
        if settings.autoLookupEnabled {
            performLookup(for: detectedPlate)
        }
    }

    // MARK: - Plate Lookup

    func performLookup(for plate: DetectedPlate) {
        // Mark as looking up
        if let index = detectedPlatesHistory.firstIndex(where: { $0.id == plate.id }) {
            detectedPlatesHistory[index].isLookingUp = true
        }
        if latestDetectedPlate?.id == plate.id {
            latestDetectedPlate?.isLookingUp = true
        }

        Task {
            do {
                let result = try await lookupService.lookupPlate(plate.plateNumber, state: settings.selectedState)

                await MainActor.run {
                    updatePlateWithLookupResult(plate, result: result)
                }
            } catch {
                print("Lookup failed: \(error)")

                await MainActor.run {
                    // Mark lookup as complete (failed)
                    if let index = detectedPlatesHistory.firstIndex(where: { $0.id == plate.id }) {
                        detectedPlatesHistory[index].isLookingUp = false
                    }
                    if latestDetectedPlate?.id == plate.id {
                        latestDetectedPlate?.isLookingUp = false
                    }
                }
            }
        }
    }

    private func updatePlateWithLookupResult(_ plate: DetectedPlate, result: PlateLookupResult) {
        // Update in history
        if let index = detectedPlatesHistory.firstIndex(where: { $0.id == plate.id }) {
            detectedPlatesHistory[index].lookupResult = result
            detectedPlatesHistory[index].isLookingUp = false
        }

        // Update latest plate
        if latestDetectedPlate?.id == plate.id {
            latestDetectedPlate?.lookupResult = result
            latestDetectedPlate?.isLookingUp = false
        }

        // Update selected plate
        if selectedPlate?.id == plate.id {
            selectedPlate?.lookupResult = result
            selectedPlate?.isLookingUp = false
        }

        // Save updated history
        StorageManager.shared.saveDetectedPlates(detectedPlatesHistory)
    }

    // MARK: - History Management

    func deletePlate(_ plate: DetectedPlate) {
        detectedPlatesHistory.removeAll { $0.id == plate.id }
        detectedPlatesCount = detectedPlatesHistory.count
        StorageManager.shared.deleteDetectedPlate(plate)
    }

    func clearHistory() {
        detectedPlatesHistory.removeAll()
        detectedPlatesCount = 0
        StorageManager.shared.clearAllDetectedPlates()
    }

    func refreshLookup(for plate: DetectedPlate) {
        lookupService.clearCache()
        performLookup(for: plate)
    }
}

// MARK: - CameraManagerDelegate
extension DashCamViewModel: CameraManagerDelegate {
    nonisolated func cameraManager(_ manager: CameraManager, didCaptureFrame image: CGImage) {
        Task { @MainActor in
            plateDetector.processFrame(image)
        }
    }

    nonisolated func cameraManager(_ manager: CameraManager, didUpdateLocation location: CLLocation) {
        Task { @MainActor in
            // Update current session with location
            currentSession?.locationPath.append(location.coordinate)
        }
    }

    nonisolated func cameraManagerDidStartRecording(_ manager: CameraManager) {
        // Recording started
    }

    nonisolated func cameraManagerDidStopRecording(_ manager: CameraManager, fileURL: URL?) {
        Task { @MainActor in
            if let url = fileURL {
                currentSession?.videoFileURL = url
                currentSession?.endTime = Date()

                // Save session
                if let session = currentSession {
                    var sessions = StorageManager.shared.loadRecordingSessions()
                    sessions.insert(session, at: 0)
                    StorageManager.shared.saveRecordingSessions(sessions)
                }
            }

            currentSession = nil

            // Cleanup old videos if needed
            if settings.autoDeleteOldVideos {
                StorageManager.shared.cleanupOldVideos(keepingWithinGB: settings.maxStorageGB)
            }
        }
    }
}

// MARK: - LicensePlateDetectorDelegate
extension DashCamViewModel: LicensePlateDetectorDelegate {
    nonisolated func licensePlateDetector(_ detector: LicensePlateDetector, didDetectPlates plates: [DetectedPlateInfo]) {
        Task { @MainActor in
            // Update current frame plates for overlay
            currentFramePlates = plates

            // Process each detected plate
            for plateInfo in plates {
                processDetectedPlate(plateInfo)
            }

            // Clear overlay after a short delay
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                self?.currentFramePlates = []
            }
        }
    }
}
