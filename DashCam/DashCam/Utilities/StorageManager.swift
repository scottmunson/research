import Foundation
import UIKit

class StorageManager {
    static let shared = StorageManager()

    private let fileManager = FileManager.default
    private let userDefaults = UserDefaults.standard

    // Storage keys
    private let detectedPlatesKey = "detectedPlates"
    private let recordingSessionsKey = "recordingSessions"
    private let settingsKey = "appSettings"

    // Directories
    private lazy var documentsDirectory: URL = {
        fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }()

    private lazy var videosDirectory: URL = {
        let url = documentsDirectory.appendingPathComponent("Videos")
        createDirectoryIfNeeded(at: url)
        return url
    }()

    private lazy var thumbnailsDirectory: URL = {
        let url = documentsDirectory.appendingPathComponent("Thumbnails")
        createDirectoryIfNeeded(at: url)
        return url
    }()

    private init() {
        setupDirectories()
    }

    private func setupDirectories() {
        createDirectoryIfNeeded(at: videosDirectory)
        createDirectoryIfNeeded(at: thumbnailsDirectory)
    }

    private func createDirectoryIfNeeded(at url: URL) {
        if !fileManager.fileExists(atPath: url.path) {
            try? fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        }
    }

    // MARK: - Video Storage

    func generateVideoURL() -> URL {
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let filename = "dashcam_\(dateFormatter.string(from: Date())).mp4"
        return videosDirectory.appendingPathComponent(filename)
    }

    func getVideoURLs() -> [URL] {
        guard let contents = try? fileManager.contentsOfDirectory(
            at: videosDirectory,
            includingPropertiesForKeys: [.creationDateKey],
            options: .skipsHiddenFiles
        ) else { return [] }

        return contents
            .filter { $0.pathExtension == "mp4" }
            .sorted { url1, url2 in
                let date1 = (try? url1.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? Date.distantPast
                let date2 = (try? url2.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? Date.distantPast
                return date1 > date2
            }
    }

    func deleteVideo(at url: URL) throws {
        try fileManager.removeItem(at: url)
    }

    func getVideoSize(at url: URL) -> Int64 {
        guard let attributes = try? fileManager.attributesOfItem(atPath: url.path),
              let size = attributes[.size] as? Int64 else { return 0 }
        return size
    }

    func getTotalVideosSize() -> Int64 {
        return getVideoURLs().reduce(0) { $0 + getVideoSize(at: $1) }
    }

    // MARK: - Thumbnail Storage

    func saveThumbnail(_ data: Data, for plateId: UUID) -> URL? {
        let url = thumbnailsDirectory.appendingPathComponent("\(plateId.uuidString).jpg")
        do {
            try data.write(to: url)
            return url
        } catch {
            print("Failed to save thumbnail: \(error)")
            return nil
        }
    }

    func getThumbnail(for plateId: UUID) -> Data? {
        let url = thumbnailsDirectory.appendingPathComponent("\(plateId.uuidString).jpg")
        return try? Data(contentsOf: url)
    }

    func deleteThumbnail(for plateId: UUID) {
        let url = thumbnailsDirectory.appendingPathComponent("\(plateId.uuidString).jpg")
        try? fileManager.removeItem(at: url)
    }

    // MARK: - Detected Plates Storage

    func saveDetectedPlates(_ plates: [DetectedPlate]) {
        do {
            let data = try JSONEncoder().encode(plates)
            userDefaults.set(data, forKey: detectedPlatesKey)
        } catch {
            print("Failed to save detected plates: \(error)")
        }
    }

    func loadDetectedPlates() -> [DetectedPlate] {
        guard let data = userDefaults.data(forKey: detectedPlatesKey) else { return [] }
        do {
            return try JSONDecoder().decode([DetectedPlate].self, from: data)
        } catch {
            print("Failed to load detected plates: \(error)")
            return []
        }
    }

    func addDetectedPlate(_ plate: DetectedPlate) {
        var plates = loadDetectedPlates()
        plates.insert(plate, at: 0)
        // Keep only last 500 plates
        if plates.count > 500 {
            plates = Array(plates.prefix(500))
        }
        saveDetectedPlates(plates)
    }

    func deleteDetectedPlate(_ plate: DetectedPlate) {
        var plates = loadDetectedPlates()
        plates.removeAll { $0.id == plate.id }
        saveDetectedPlates(plates)
        deleteThumbnail(for: plate.id)
    }

    func clearAllDetectedPlates() {
        saveDetectedPlates([])
        // Clear all thumbnails
        if let contents = try? fileManager.contentsOfDirectory(at: thumbnailsDirectory, includingPropertiesForKeys: nil) {
            for url in contents {
                try? fileManager.removeItem(at: url)
            }
        }
    }

    // MARK: - Recording Sessions Storage

    func saveRecordingSessions(_ sessions: [RecordingSession]) {
        do {
            let data = try JSONEncoder().encode(sessions)
            userDefaults.set(data, forKey: recordingSessionsKey)
        } catch {
            print("Failed to save recording sessions: \(error)")
        }
    }

    func loadRecordingSessions() -> [RecordingSession] {
        guard let data = userDefaults.data(forKey: recordingSessionsKey) else { return [] }
        do {
            return try JSONDecoder().decode([RecordingSession].self, from: data)
        } catch {
            print("Failed to load recording sessions: \(error)")
            return []
        }
    }

    // MARK: - Settings Storage

    struct AppSettings: Codable {
        var autoRecord: Bool = false
        var recordAudio: Bool = true
        var videoQuality: VideoQuality = .high
        var plateDetectionEnabled: Bool = true
        var autoLookupEnabled: Bool = true
        var selectedState: String = "CA"
        var lookupProvider: String = "FindByPlate"
        var customLookupURL: String = ""
        var maxStorageGB: Double = 10.0
        var autoDeleteOldVideos: Bool = true

        enum VideoQuality: String, Codable, CaseIterable {
            case low = "720p"
            case medium = "1080p"
            case high = "1080p60"
        }
    }

    func saveSettings(_ settings: AppSettings) {
        do {
            let data = try JSONEncoder().encode(settings)
            userDefaults.set(data, forKey: settingsKey)
        } catch {
            print("Failed to save settings: \(error)")
        }
    }

    func loadSettings() -> AppSettings {
        guard let data = userDefaults.data(forKey: settingsKey) else {
            return AppSettings()
        }
        do {
            return try JSONDecoder().decode(AppSettings.self, from: data)
        } catch {
            print("Failed to load settings: \(error)")
            return AppSettings()
        }
    }

    // MARK: - Storage Management

    func getStorageUsage() -> (videos: Int64, thumbnails: Int64, total: Int64) {
        let videosSize = getTotalVideosSize()

        var thumbnailsSize: Int64 = 0
        if let contents = try? fileManager.contentsOfDirectory(at: thumbnailsDirectory, includingPropertiesForKeys: [.fileSizeKey]) {
            for url in contents {
                if let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize {
                    thumbnailsSize += Int64(size)
                }
            }
        }

        return (videosSize, thumbnailsSize, videosSize + thumbnailsSize)
    }

    func cleanupOldVideos(keepingWithinGB limit: Double) {
        let maxBytes = Int64(limit * 1_073_741_824) // GB to bytes
        var currentSize = getTotalVideosSize()

        guard currentSize > maxBytes else { return }

        let videos = getVideoURLs().reversed() // Oldest first
        for video in videos {
            if currentSize <= maxBytes { break }
            let size = getVideoSize(at: video)
            try? fileManager.removeItem(at: video)
            currentSize -= size
        }
    }

    func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}
