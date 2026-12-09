import Foundation

public enum AutoEQParserError: Error, LocalizedError, Equatable {
    case noValidFiltersFound
    case invalidJSON(String)

    public var errorDescription: String? {
        switch self {
        case .noValidFiltersFound:
            return String(localized: "No valid parametric filters found in the EqualizerAPO / AutoEQ text.")
        case .invalidJSON(let message):
            return String(localized: "Invalid profile JSON file: \(message)")
        }
    }
}

/// Imports and exports EQ profiles in EqualizerAPO / AutoEQ `.txt` format and Kymiq JSON format.
public enum AutoEQParser {
    public static let maxSupportedBands = EQProfile.maxBands

    public static func parseEqualizerAPO(
        _ text: String,
        profileName: String = "Imported AutoEQ"
    ) throws -> EQProfile {
        var parsedPreamp: Double?
        var bands: [EQBand] = []

        let lines = text.components(separatedBy: .newlines)
        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") { continue }

            if let preamp = parsePreampLine(line) {
                parsedPreamp = preamp
                continue
            }

            if let band = parseFilterLine(line) {
                bands.append(band)
                if bands.count >= maxSupportedBands {
                    break
                }
            }
        }

        guard !bands.isEmpty else {
            throw AutoEQParserError.noValidFiltersFound
        }

        let trimmedName = profileName.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmedName.isEmpty ? "Imported AutoEQ" : trimmedName

        return EQProfile(
            id: UUID(),
            name: finalName,
            isBuiltIn: false,
            preampDB: parsedPreamp ?? 0.0,
            autoPreamp: parsedPreamp == nil,
            balance: 0.0,
            limiterEnabled: true,
            bands: bands,
            notes: String(localized: "Imported from EqualizerAPO / AutoEQ format")
        )
    }

    public static func exportEqualizerAPO(
        _ profile: EQProfile,
        sampleRate: Double = 44_100
    ) -> String {
        var lines: [String] = []
        let posix = Locale(identifier: "en_US_POSIX")
        let preamp = profile.effectivePreampDB(sampleRate: sampleRate)
        lines.append(String(format: "Preamp: %.1f dB", locale: posix, preamp))

        for (index, band) in profile.bands.enumerated() {
            let state = band.isEnabled ? "ON" : "OFF"
            let code = band.filterType.apoCode
            let freqStr = String(format: "%.1f", locale: posix, band.frequency)
            let qStr = String(format: "%.2f", locale: posix, band.q)

            if band.filterType.usesGain {
                let gainStr = String(format: "%.1f", locale: posix, band.gainDB)
                lines.append("Filter \(index + 1): \(state) \(code) Fc \(freqStr) Hz Gain \(gainStr) dB Q \(qStr)")
            } else {
                lines.append("Filter \(index + 1): \(state) \(code) Fc \(freqStr) Hz Q \(qStr)")
            }
        }

        return lines.joined(separator: "\n") + "\n"
    }

    public static func parseJSON(_ data: Data) throws -> EQProfile {
        do {
            var profile = try JSONDecoder().decode(EQProfile.self, from: data)
            profile.id = UUID()
            profile.isBuiltIn = false
            return profile
        } catch {
            throw AutoEQParserError.invalidJSON(error.localizedDescription)
        }
    }

    public static func exportJSON(_ profile: EQProfile) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(profile)
    }

    // MARK: - Line Parsers

    private static func parsePreampLine(_ line: String) -> Double? {
        let pattern = #"^Preamp\s*:\s*([+-]?\d+(?:[.,]\d+)?)\s*dB"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
              let range = Range(match.range(at: 1), in: line) else {
            return nil
        }
        let numeric = line[range].replacingOccurrences(of: ",", with: ".")
        return Double(numeric)
    }

    private static func parseFilterLine(_ line: String) -> EQBand? {
        // Examples:
        // Filter 1: ON PK Fc 105 Hz Gain 3.2 dB Q 0.70
        // Filter 2: ON LSC Fc 105.0 Hz Gain 5.5 dB Q 0.71
        // Filter 3: OFF HP Fc 30 Hz
        let pattern = #"^Filter\s*\d*\s*:\s*(ON|OFF)\s+(PK|LSC|LS|HSC|HS|LPQ|LP|HPQ|HP)\s+Fc\s+(\d+(?:[.,]\d+)?)\s*Hz(?:\s+Gain\s+([+-]?\d+(?:[.,]\d+)?)\s*dB)?(?:\s+Q\s+(\d+(?:[.,]\d+)?))?"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) else {
            return nil
        }

        guard let stateRange = Range(match.range(at: 1), in: line),
              let typeRange = Range(match.range(at: 2), in: line),
              let freqRange = Range(match.range(at: 3), in: line) else {
            return nil
        }

        let isEnabled = line[stateRange].uppercased() == "ON"
        let typeCode = line[typeRange].uppercased()
        guard let filterType = mapFilterCode(typeCode),
              let frequency = Double(line[freqRange].replacingOccurrences(of: ",", with: ".")) else {
            return nil
        }

        var gainDB = 0.0
        if match.range(at: 4).location != NSNotFound,
           let gainRange = Range(match.range(at: 4), in: line),
           let parsedGain = Double(line[gainRange].replacingOccurrences(of: ",", with: ".")) {
            gainDB = parsedGain
        }

        var q = 0.707
        if match.range(at: 5).location != NSNotFound,
           let qRange = Range(match.range(at: 5), in: line),
           let parsedQ = Double(line[qRange].replacingOccurrences(of: ",", with: ".")) {
            q = parsedQ
        }

        return EQBand(
            frequency: frequency,
            gainDB: gainDB,
            q: q,
            filterType: filterType,
            isEnabled: isEnabled
        )
    }

    private static func mapFilterCode(_ code: String) -> FilterType? {
        switch code {
        case "PK": return .peaking
        case "LSC", "LS": return .lowShelf
        case "HSC", "HS": return .highShelf
        case "LPQ", "LP": return .lowPass
        case "HPQ", "HP": return .highPass
        default: return nil
        }
    }
}
