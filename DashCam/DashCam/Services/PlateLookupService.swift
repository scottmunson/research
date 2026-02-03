import Foundation

enum PlateLookupError: Error, LocalizedError {
    case invalidPlate
    case networkError(Error)
    case parsingError
    case serviceUnavailable
    case rateLimited

    var errorDescription: String? {
        switch self {
        case .invalidPlate:
            return "Invalid license plate format"
        case .networkError(let error):
            return "Network error: \(error.localizedDescription)"
        case .parsingError:
            return "Failed to parse response"
        case .serviceUnavailable:
            return "Lookup service is unavailable"
        case .rateLimited:
            return "Too many requests. Please wait before trying again."
        }
    }
}

class PlateLookupService: ObservableObject {
    @Published var isLookingUp = false
    @Published var lastError: PlateLookupError?

    // Configuration
    var lookupEnabled = true
    var autoLookup = true
    var selectedState = "CA" // Default state for lookup

    // Rate limiting
    private var lastLookupTime = Date.distantPast
    private let minimumLookupInterval: TimeInterval = 5.0 // 5 seconds between lookups

    // Cache to avoid repeated lookups
    private var lookupCache: [String: PlateLookupResult] = [:]
    private let cacheExpirationInterval: TimeInterval = 3600 // 1 hour

    // Available lookup services (user can configure which to use)
    enum LookupProvider: String, CaseIterable {
        case findByPlate = "FindByPlate"
        case carfax = "Carfax"
        case autoCheck = "AutoCheck"
        case custom = "Custom URL"

        var baseURL: String {
            switch self {
            case .findByPlate:
                return "https://findbyplate.com/US/"
            case .carfax:
                return "https://www.carfax.com/vehicle-history-reports/"
            case .autoCheck:
                return "https://www.autocheck.com/vehiclehistory/search"
            case .custom:
                return ""
            }
        }
    }

    var selectedProvider: LookupProvider = .findByPlate
    var customLookupURL: String = ""

    private let session: URLSession

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 60
        self.session = URLSession(configuration: config)
    }

    func lookupPlate(_ plateNumber: String, state: String? = nil) async throws -> PlateLookupResult {
        let cleanedPlate = cleanPlateNumber(plateNumber)

        guard isValidPlate(cleanedPlate) else {
            throw PlateLookupError.invalidPlate
        }

        // Check cache first
        if let cached = getCachedResult(for: cleanedPlate) {
            return cached
        }

        // Rate limiting
        let now = Date()
        if now.timeIntervalSince(lastLookupTime) < minimumLookupInterval {
            throw PlateLookupError.rateLimited
        }
        lastLookupTime = now

        await MainActor.run {
            isLookingUp = true
        }

        defer {
            Task { @MainActor in
                isLookingUp = false
            }
        }

        let lookupState = state ?? selectedState

        do {
            let result = try await performLookup(plate: cleanedPlate, state: lookupState)
            cacheResult(result, for: cleanedPlate)
            return result
        } catch {
            await MainActor.run {
                if let lookupError = error as? PlateLookupError {
                    lastError = lookupError
                } else {
                    lastError = .networkError(error)
                }
            }
            throw error
        }
    }

    private func performLookup(plate: String, state: String) async throws -> PlateLookupResult {
        let url = buildLookupURL(plate: plate, state: state)

        guard let requestURL = URL(string: url) else {
            throw PlateLookupError.serviceUnavailable
        }

        var request = URLRequest(url: requestURL)
        request.httpMethod = "GET"
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw PlateLookupError.networkError(NSError(domain: "HTTP", code: -1))
        }

        switch httpResponse.statusCode {
        case 200...299:
            return try parseResponse(data: data, plate: plate)
        case 429:
            throw PlateLookupError.rateLimited
        case 500...599:
            throw PlateLookupError.serviceUnavailable
        default:
            throw PlateLookupError.networkError(
                NSError(domain: "HTTP", code: httpResponse.statusCode)
            )
        }
    }

    private func buildLookupURL(plate: String, state: String) -> String {
        switch selectedProvider {
        case .findByPlate:
            // FindByPlate URL format
            return "\(selectedProvider.baseURL)\(state)/\(plate.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? plate)"
        case .carfax:
            return "\(selectedProvider.baseURL)"
        case .autoCheck:
            return "\(selectedProvider.baseURL)?licensePlate=\(plate)&state=\(state)"
        case .custom:
            // Replace placeholders in custom URL
            return customLookupURL
                .replacingOccurrences(of: "{PLATE}", with: plate)
                .replacingOccurrences(of: "{STATE}", with: state)
        }
    }

    private func parseResponse(data: Data, plate: String) throws -> PlateLookupResult {
        // Try to parse as HTML and extract relevant information
        guard let htmlString = String(data: data, encoding: .utf8) else {
            throw PlateLookupError.parsingError
        }

        // Basic HTML parsing to extract vehicle information
        // In a production app, you would use a proper HTML parser
        var vehicleInfo: VehicleInfo?
        var alerts: [String] = []
        var status = "Found"

        // Look for common patterns in the response
        if htmlString.lowercased().contains("not found") ||
           htmlString.lowercased().contains("no results") ||
           htmlString.lowercased().contains("no records") {
            status = "Not Found"
        } else {
            // Try to extract vehicle details
            let make = extractPattern(from: htmlString, pattern: "(?:Make|Manufacturer)[:\\s]+([A-Za-z]+)")
            let model = extractPattern(from: htmlString, pattern: "(?:Model)[:\\s]+([A-Za-z0-9\\s]+)")
            let year = extractPattern(from: htmlString, pattern: "(?:Year)[:\\s]+(\\d{4})")
            let color = extractPattern(from: htmlString, pattern: "(?:Color)[:\\s]+([A-Za-z]+)")

            if make != nil || model != nil || year != nil {
                vehicleInfo = VehicleInfo(
                    make: make,
                    model: model,
                    year: year,
                    color: color,
                    state: nil,
                    registrationStatus: nil,
                    ownerInfo: nil
                )
            }

            // Check for alerts
            if htmlString.lowercased().contains("stolen") {
                alerts.append("STOLEN VEHICLE ALERT")
                status = "Stolen"
            }
            if htmlString.lowercased().contains("recall") {
                alerts.append("Vehicle has open recalls")
            }
            if htmlString.lowercased().contains("accident") || htmlString.lowercased().contains("collision") {
                alerts.append("Accident history reported")
            }
        }

        return PlateLookupResult(
            status: status,
            vehicleInfo: vehicleInfo,
            alerts: alerts,
            rawResponse: String(htmlString.prefix(2000)), // Store first 2000 chars
            lookupDate: Date()
        )
    }

    private func extractPattern(from text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            return nil
        }

        let range = NSRange(location: 0, length: text.utf16.count)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              match.numberOfRanges > 1,
              let matchRange = Range(match.range(at: 1), in: text) else {
            return nil
        }

        return String(text[matchRange]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func cleanPlateNumber(_ plate: String) -> String {
        return plate.uppercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "-", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func isValidPlate(_ plate: String) -> Bool {
        // Basic validation
        let alphanumeric = CharacterSet.alphanumerics
        return plate.count >= 2 && plate.count <= 8 &&
               plate.unicodeScalars.allSatisfy { alphanumeric.contains($0) }
    }

    private func getCachedResult(for plate: String) -> PlateLookupResult? {
        guard let cached = lookupCache[plate] else { return nil }

        // Check if cache is still valid
        if Date().timeIntervalSince(cached.lookupDate) < cacheExpirationInterval {
            return cached
        }

        // Remove expired cache
        lookupCache.removeValue(forKey: plate)
        return nil
    }

    private func cacheResult(_ result: PlateLookupResult, for plate: String) {
        lookupCache[plate] = result
    }

    func clearCache() {
        lookupCache.removeAll()
    }

    // Generate a lookup URL that can be opened in Safari
    func getLookupURL(for plate: String, state: String? = nil) -> URL? {
        let cleanedPlate = cleanPlateNumber(plate)
        let lookupState = state ?? selectedState
        let urlString = buildLookupURL(plate: cleanedPlate, state: lookupState)
        return URL(string: urlString)
    }
}
