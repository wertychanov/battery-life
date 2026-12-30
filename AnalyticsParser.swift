import Foundation

struct BatterySnapshot: Codable, Equatable, Sendable {
    var sourceFileName: String
    var logDate: Date?
    var checkedAt: Date
    var cycleCount: Int?
    var designCapacity: Double?
    var nominalChargeCapacity: Double?
    var appleRawMaxCapacity: Double?
    var maximumCapacityPercent: Double?
    var temperatureCelsius: Double?
    var voltageMillivolts: Double?
    var averageCurrentMilliamps: Double?

    var calculatedHealth: Double? {
        guard let nominalChargeCapacity, let designCapacity, designCapacity > 0 else { return nil }
        return min(max(nominalChargeCapacity / designCapacity * 100, 0), 100)
    }
}

enum AnalyticsParserError: LocalizedError {
    case fileTooLarge
    case unreadable
    case noBatteryData

    var errorDescription: String? {
        switch self {
        case .fileTooLarge: return "tooLarge"
        case .unreadable: return "parseError"
        case .noBatteryData: return "parseError"
        }
    }
}

@MainActor
final class AnalyticsParser: ObservableObject {
    static let maximumFileSize: Int64 = 50 * 1024 * 1024
    @Published private(set) var current: BatterySnapshot?
    @Published private(set) var history: [BatterySnapshot] = []
    @Published private(set) var isParsing = false
    @Published private(set) var progress: Double = 0
    @Published var errorKey: String?

    private var parsingTask: Task<Void, Never>?
    private let historyKey = "batteryLife.analytics.history"

    init() { loadHistory() }

    func startParsing(url: URL) {
        parsingTask?.cancel()
        isParsing = true
        progress = 0
        errorKey = nil
        let fileURL = url
        parsingTask = Task { [weak self] in
            do {
                let result = try await Task.detached(priority: .userInitiated) { () -> BatterySnapshot in
                    try AnalyticsParser.parseFile(at: fileURL) { value in
                        Task { @MainActor [weak self] in self?.progress = value }
                    }
                }.value
                guard !Task.isCancelled else { return }
                self?.current = result
                self?.history.insert(result, at: 0)
                self?.saveHistory()
                self?.progress = 1
                self?.isParsing = false
            } catch let error as AnalyticsParserError {
                self?.errorKey = error.errorDescription
                self?.isParsing = false
            } catch {
                self?.errorKey = AnalyticsParserError.unreadable.errorDescription
                self?.isParsing = false
            }
        }
    }

    func clearHistory() {
        history.removeAll()
        UserDefaults.standard.removeObject(forKey: historyKey)
    }

    private func loadHistory() {
        guard let data = UserDefaults.standard.data(forKey: historyKey),
              let saved = try? JSONDecoder().decode([BatterySnapshot].self, from: data) else { return }
        history = saved
        current = saved.first
    }

    private func saveHistory() {
        guard let data = try? JSONEncoder().encode(history) else { return }
        UserDefaults.standard.set(data, forKey: historyKey)
    }

    nonisolated private static func parseFile(at url: URL, progress: @escaping @Sendable (Double) -> Void) throws -> BatterySnapshot {
        let values = try parseStream(at: url, progress: progress)
        let snapshot = BatterySnapshot(
            sourceFileName: url.lastPathComponent,
            logDate: dateFromFileName(url.lastPathComponent),
            checkedAt: Date(),
            cycleCount: values.int("CycleCount"),
            designCapacity: values.number("DesignCapacity"),
            nominalChargeCapacity: values.number("NominalChargeCapacity"),
            appleRawMaxCapacity: values.number("AppleRawMaxCapacity"),
            maximumCapacityPercent: values.number("MaximumCapacityPercent"),
            temperatureCelsius: values.number("TemperatureCelsius") ?? values.number("BatteryTemperature"),
            voltageMillivolts: values.number("VoltageMillivolts") ?? values.number("BatteryVoltage"),
            averageCurrentMilliamps: values.number("AverageCurrentMilliamps") ?? values.number("AverageCurrent")
        )
        guard snapshot.cycleCount != nil || snapshot.designCapacity != nil || snapshot.nominalChargeCapacity != nil || snapshot.maximumCapacityPercent != nil else {
            throw AnalyticsParserError.noBatteryData
        }
        return snapshot
    }

    private struct ExtractedValues: Sendable {
        var data: [String: Double] = [:]
        mutating func set(_ key: String, _ value: Double) {
            if data[key] == nil || key == "NominalChargeCapacity" { data[key] = value }
        }
        func number(_ key: String) -> Double? { data[key] }
        func int(_ key: String) -> Int? { data[key].map { Int($0.rounded()) } }
    }

    nonisolated private static func parseStream(at url: URL, progress: @escaping @Sendable (Double) -> Void) throws -> ExtractedValues {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard let fileSize = attributes[.size] as? NSNumber else { throw AnalyticsParserError.unreadable }
        guard fileSize.int64Value <= maximumFileSize else { throw AnalyticsParserError.fileTooLarge }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        let keys = ["CycleCount", "DesignCapacity", "NominalChargeCapacity", "AppleRawMaxCapacity", "MaximumCapacityPercent", "TemperatureCelsius", "BatteryTemperature", "VoltageMillivolts", "BatteryVoltage", "AverageCurrentMilliamps", "AverageCurrent"]
        let patterns = keys.reduce(into: [String: NSRegularExpression]()) { result, key in
            result[key] = try? NSRegularExpression(pattern: "[\\\"']?(?:[A-Za-z0-9_-]+\\.)*" + NSRegularExpression.escapedPattern(for: key) + "[\\\"']?\\s*[:=]\\s*(-?[0-9]+(?:[.,][0-9]+)?)", options: [.caseInsensitive])
        }
        var extracted = ExtractedValues()
        var lineBuffer = Data()
        var bytesRead: Int64 = 0
        let total = max(fileSize.int64Value, 1)
        let chunkSize = 128 * 1024

        while true {
            let chunk = try handle.read(upToCount: chunkSize) ?? Data()
            if chunk.isEmpty { break }
            bytesRead += Int64(chunk.count)
            lineBuffer.append(chunk)
            while let newline = lineBuffer.firstIndex(of: 10) {
                let lineData = lineBuffer.prefix(upTo: newline)
                lineBuffer.removeSubrange(0..<(newline + 1))
                consume(lineData: lineData, patterns: patterns, values: &extracted)
            }
            progress(min(Double(bytesRead) / Double(total), 1))
        }
        if !lineBuffer.isEmpty { consume(lineData: lineBuffer, patterns: patterns, values: &extracted) }
        progress(1)
        return extracted
    }

    nonisolated private static func consume(lineData: Data, patterns: [String: NSRegularExpression], values: inout ExtractedValues) {
        let line = String(decoding: lineData, as: UTF8.self)
        let range = NSRange(line.startIndex..<line.endIndex, in: line)
        for (key, expression) in patterns {
            guard let match = expression.firstMatch(in: line, options: [], range: range), match.numberOfRanges > 1,
                  let valueRange = Range(match.range(at: 1), in: line) else { continue }
            let normalized = line[valueRange].replacingOccurrences(of: ",", with: ".")
            if let number = Double(normalized) { values.set(key, number) }
        }
        if let data = line.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data),
           let object = json as? [String: Any] {
            collectJSONNumbers(object, values: &values)
        }
    }

    nonisolated private static func collectJSONNumbers(_ object: [String: Any], values: inout ExtractedValues) {
        for (key, rawValue) in object {
            if let number = rawValue as? NSNumber { values.set(key, number.doubleValue) }
            if let child = rawValue as? [String: Any] { collectJSONNumbers(child, values: &values) }
            if let children = rawValue as? [[String: Any] ] { children.forEach { collectJSONNumbers($0, values: &values) } }
        }
    }

    nonisolated private static func dateFromFileName(_ fileName: String) -> Date? {
        let pattern = "(20\\d{2})[-_](\\d{2})[-_](\\d{2})"
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: fileName, range: NSRange(fileName.startIndex..<fileName.endIndex, in: fileName)),
              let yearRange = Range(match.range(at: 1), in: fileName),
              let monthRange = Range(match.range(at: 2), in: fileName),
              let dayRange = Range(match.range(at: 3), in: fileName) else { return nil }
        var components = DateComponents()
        components.year = Int(fileName[yearRange])
        components.month = Int(fileName[monthRange])
        components.day = Int(fileName[dayRange])
        return Calendar(identifier: .gregorian).date(from: components)
    }
 }