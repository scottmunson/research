import Foundation
import SwiftUI
import CoreLocation

struct DetectedPlate: Identifiable, Codable, Hashable {
    let id: UUID
    let plateNumber: String
    let detectedAt: Date
    var boundingBox: CGRect
    var confidence: Double
    var location: CLLocationCoordinate2D?
    var thumbnailData: Data?
    var lookupResult: PlateLookupResult?
    var isLookingUp: Bool = false

    init(
        id: UUID = UUID(),
        plateNumber: String,
        detectedAt: Date = Date(),
        boundingBox: CGRect = .zero,
        confidence: Double = 0.0,
        location: CLLocationCoordinate2D? = nil,
        thumbnailData: Data? = nil,
        lookupResult: PlateLookupResult? = nil
    ) {
        self.id = id
        self.plateNumber = plateNumber
        self.detectedAt = detectedAt
        self.boundingBox = boundingBox
        self.confidence = confidence
        self.location = location
        self.thumbnailData = thumbnailData
        self.lookupResult = lookupResult
    }

    // Custom Codable implementation for CGRect and CLLocationCoordinate2D
    enum CodingKeys: String, CodingKey {
        case id, plateNumber, detectedAt, confidence, thumbnailData, lookupResult, isLookingUp
        case boundingBoxX, boundingBoxY, boundingBoxWidth, boundingBoxHeight
        case locationLatitude, locationLongitude
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        plateNumber = try container.decode(String.self, forKey: .plateNumber)
        detectedAt = try container.decode(Date.self, forKey: .detectedAt)
        confidence = try container.decode(Double.self, forKey: .confidence)
        thumbnailData = try container.decodeIfPresent(Data.self, forKey: .thumbnailData)
        lookupResult = try container.decodeIfPresent(PlateLookupResult.self, forKey: .lookupResult)
        isLookingUp = try container.decodeIfPresent(Bool.self, forKey: .isLookingUp) ?? false

        let x = try container.decode(CGFloat.self, forKey: .boundingBoxX)
        let y = try container.decode(CGFloat.self, forKey: .boundingBoxY)
        let width = try container.decode(CGFloat.self, forKey: .boundingBoxWidth)
        let height = try container.decode(CGFloat.self, forKey: .boundingBoxHeight)
        boundingBox = CGRect(x: x, y: y, width: width, height: height)

        if let lat = try container.decodeIfPresent(Double.self, forKey: .locationLatitude),
           let lon = try container.decodeIfPresent(Double.self, forKey: .locationLongitude) {
            location = CLLocationCoordinate2D(latitude: lat, longitude: lon)
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(plateNumber, forKey: .plateNumber)
        try container.encode(detectedAt, forKey: .detectedAt)
        try container.encode(confidence, forKey: .confidence)
        try container.encodeIfPresent(thumbnailData, forKey: .thumbnailData)
        try container.encodeIfPresent(lookupResult, forKey: .lookupResult)
        try container.encode(isLookingUp, forKey: .isLookingUp)

        try container.encode(boundingBox.origin.x, forKey: .boundingBoxX)
        try container.encode(boundingBox.origin.y, forKey: .boundingBoxY)
        try container.encode(boundingBox.size.width, forKey: .boundingBoxWidth)
        try container.encode(boundingBox.size.height, forKey: .boundingBoxHeight)

        try container.encodeIfPresent(location?.latitude, forKey: .locationLatitude)
        try container.encodeIfPresent(location?.longitude, forKey: .locationLongitude)
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    static func == (lhs: DetectedPlate, rhs: DetectedPlate) -> Bool {
        lhs.id == rhs.id
    }
}

struct PlateLookupResult: Codable, Hashable {
    let status: String
    let vehicleInfo: VehicleInfo?
    let alerts: [String]
    let rawResponse: String?
    let lookupDate: Date

    var statusColor: Color {
        switch status.lowercased() {
        case "clear", "valid", "registered":
            return .green
        case "expired", "warning":
            return .yellow
        case "stolen", "wanted", "alert":
            return .red
        default:
            return .gray
        }
    }

    init(
        status: String,
        vehicleInfo: VehicleInfo? = nil,
        alerts: [String] = [],
        rawResponse: String? = nil,
        lookupDate: Date = Date()
    ) {
        self.status = status
        self.vehicleInfo = vehicleInfo
        self.alerts = alerts
        self.rawResponse = rawResponse
        self.lookupDate = lookupDate
    }
}

struct VehicleInfo: Codable, Hashable {
    let make: String?
    let model: String?
    let year: String?
    let color: String?
    let state: String?
    let registrationStatus: String?
    let ownerInfo: String?

    var displayDescription: String {
        var parts: [String] = []
        if let year = year { parts.append(year) }
        if let make = make { parts.append(make) }
        if let model = model { parts.append(model) }
        if let color = color { parts.append("(\(color))") }
        return parts.isEmpty ? "Unknown Vehicle" : parts.joined(separator: " ")
    }
}

struct RecordingSession: Identifiable, Codable {
    let id: UUID
    let startTime: Date
    var endTime: Date?
    var videoFileURL: URL?
    var detectedPlates: [DetectedPlate]
    var locationPath: [CLLocationCoordinate2D]

    init(
        id: UUID = UUID(),
        startTime: Date = Date(),
        endTime: Date? = nil,
        videoFileURL: URL? = nil,
        detectedPlates: [DetectedPlate] = [],
        locationPath: [CLLocationCoordinate2D] = []
    ) {
        self.id = id
        self.startTime = startTime
        self.endTime = endTime
        self.videoFileURL = videoFileURL
        self.detectedPlates = detectedPlates
        self.locationPath = locationPath
    }

    enum CodingKeys: String, CodingKey {
        case id, startTime, endTime, videoFileURL, detectedPlates, locationPath
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        startTime = try container.decode(Date.self, forKey: .startTime)
        endTime = try container.decodeIfPresent(Date.self, forKey: .endTime)
        videoFileURL = try container.decodeIfPresent(URL.self, forKey: .videoFileURL)
        detectedPlates = try container.decode([DetectedPlate].self, forKey: .detectedPlates)

        let coordPairs = try container.decode([[Double]].self, forKey: .locationPath)
        locationPath = coordPairs.map { CLLocationCoordinate2D(latitude: $0[0], longitude: $0[1]) }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(startTime, forKey: .startTime)
        try container.encodeIfPresent(endTime, forKey: .endTime)
        try container.encodeIfPresent(videoFileURL, forKey: .videoFileURL)
        try container.encode(detectedPlates, forKey: .detectedPlates)

        let coordPairs = locationPath.map { [$0.latitude, $0.longitude] }
        try container.encode(coordPairs, forKey: .locationPath)
    }
}
