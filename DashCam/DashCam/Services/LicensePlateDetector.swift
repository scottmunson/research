import Vision
import UIKit
import CoreImage

protocol LicensePlateDetectorDelegate: AnyObject {
    func licensePlateDetector(_ detector: LicensePlateDetector, didDetectPlates plates: [DetectedPlateInfo])
}

struct DetectedPlateInfo {
    let plateNumber: String
    let boundingBox: CGRect
    let confidence: Double
    let image: CGImage?
}

class LicensePlateDetector: ObservableObject {
    @Published var isProcessing = false
    @Published var detectionEnabled = true

    weak var delegate: LicensePlateDetectorDelegate?

    private let processingQueue = DispatchQueue(label: "com.dashcam.plateDetection", qos: .userInitiated)
    private var lastProcessingTime = Date()
    private let minimumProcessingInterval: TimeInterval = 0.5 // Process every 0.5 seconds

    private var textRecognitionRequest: VNRecognizeTextRequest?
    private var rectangleDetectionRequest: VNDetectRectanglesRequest?

    // Plate number patterns for various countries
    private let platePatterns: [NSRegularExpression] = {
        let patterns = [
            // US patterns (various states)
            "^[A-Z0-9]{5,8}$",
            "^[A-Z]{2,3}[- ]?[0-9]{3,4}$",
            "^[0-9]{1,3}[- ]?[A-Z]{3}$",
            "^[A-Z]{3}[- ]?[0-9]{3,4}$",
            // European patterns
            "^[A-Z]{2}[- ]?[0-9]{2}[- ]?[A-Z]{3}$",
            "^[A-Z]{1,3}[- ]?[0-9]{1,4}[- ]?[A-Z]{0,3}$",
            // Generic alphanumeric (6-8 chars)
            "^[A-Z0-9]{6,8}$"
        ]
        return patterns.compactMap { try? NSRegularExpression(pattern: $0, options: .caseInsensitive) }
    }()

    init() {
        setupVisionRequests()
    }

    private func setupVisionRequests() {
        // Text recognition request
        textRecognitionRequest = VNRecognizeTextRequest { [weak self] request, error in
            self?.handleTextRecognition(request: request, error: error)
        }
        textRecognitionRequest?.recognitionLevel = .accurate
        textRecognitionRequest?.usesLanguageCorrection = false
        textRecognitionRequest?.recognitionLanguages = ["en-US"]

        // Rectangle detection for finding plate-like regions
        rectangleDetectionRequest = VNDetectRectanglesRequest()
        rectangleDetectionRequest?.minimumAspectRatio = 0.3
        rectangleDetectionRequest?.maximumAspectRatio = 0.8
        rectangleDetectionRequest?.minimumSize = 0.05
        rectangleDetectionRequest?.maximumObservations = 10
    }

    func processFrame(_ cgImage: CGImage) {
        guard detectionEnabled else { return }

        let now = Date()
        guard now.timeIntervalSince(lastProcessingTime) >= minimumProcessingInterval else { return }
        lastProcessingTime = now

        processingQueue.async { [weak self] in
            self?.detectPlates(in: cgImage)
        }
    }

    private func detectPlates(in cgImage: CGImage) {
        DispatchQueue.main.async {
            self.isProcessing = true
        }

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])

        do {
            // First, detect text in the image
            if let textRequest = textRecognitionRequest {
                try handler.perform([textRequest])
            }
        } catch {
            print("Vision request failed: \(error)")
        }

        DispatchQueue.main.async {
            self.isProcessing = false
        }
    }

    private func handleTextRecognition(request: VNRequest, error: Error?) {
        guard let observations = request.results as? [VNRecognizedTextObservation] else { return }

        var detectedPlates: [DetectedPlateInfo] = []

        for observation in observations {
            guard let topCandidate = observation.topCandidates(1).first else { continue }

            let text = topCandidate.string.uppercased()
                .replacingOccurrences(of: " ", with: "")
                .replacingOccurrences(of: "-", with: "")

            // Check if text matches plate patterns
            if isValidPlateNumber(text) {
                let plateInfo = DetectedPlateInfo(
                    plateNumber: formatPlateNumber(topCandidate.string.uppercased()),
                    boundingBox: observation.boundingBox,
                    confidence: Double(topCandidate.confidence),
                    image: nil
                )
                detectedPlates.append(plateInfo)
            }
        }

        if !detectedPlates.isEmpty {
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.delegate?.licensePlateDetector(self, didDetectPlates: detectedPlates)
            }
        }
    }

    private func isValidPlateNumber(_ text: String) -> Bool {
        // Basic validation: length between 5 and 8 characters
        guard text.count >= 5 && text.count <= 8 else { return false }

        // Must contain at least one letter and one number
        let hasLetter = text.rangeOfCharacter(from: .letters) != nil
        let hasNumber = text.rangeOfCharacter(from: .decimalDigits) != nil
        guard hasLetter && hasNumber else { return false }

        // Check against known patterns
        let range = NSRange(location: 0, length: text.utf16.count)
        for pattern in platePatterns {
            if pattern.firstMatch(in: text, options: [], range: range) != nil {
                return true
            }
        }

        return false
    }

    private func formatPlateNumber(_ text: String) -> String {
        // Clean up and format the plate number
        var formatted = text.uppercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)

        // Remove any non-alphanumeric characters except spaces and hyphens
        formatted = formatted.filter { $0.isLetter || $0.isNumber || $0 == " " || $0 == "-" }

        return formatted
    }

    func extractPlateThumbnail(from cgImage: CGImage, boundingBox: CGRect) -> Data? {
        let imageWidth = CGFloat(cgImage.width)
        let imageHeight = CGFloat(cgImage.height)

        // Convert normalized bounding box to pixel coordinates
        // Vision bounding box origin is bottom-left
        let x = boundingBox.origin.x * imageWidth
        let y = (1 - boundingBox.origin.y - boundingBox.height) * imageHeight
        let width = boundingBox.width * imageWidth
        let height = boundingBox.height * imageHeight

        // Add some padding
        let padding: CGFloat = 20
        let cropRect = CGRect(
            x: max(0, x - padding),
            y: max(0, y - padding),
            width: min(imageWidth - x, width + padding * 2),
            height: min(imageHeight - y, height + padding * 2)
        )

        guard let croppedImage = cgImage.cropping(to: cropRect) else { return nil }

        let uiImage = UIImage(cgImage: croppedImage)
        return uiImage.jpegData(compressionQuality: 0.8)
    }
}
