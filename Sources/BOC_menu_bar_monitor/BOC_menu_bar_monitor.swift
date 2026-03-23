import AppKit
import Charts
import ServiceManagement
import SwiftUI
import UserNotifications
import UniformTypeIdentifiers

struct CurrencyDefinition: Identifiable, Hashable {
    var id: String { code }
    let code: String
    let flag: String
    let chineseName: String
}

struct BOCRate: Hashable {
    let code: String
    let buyingRate: Double
    let sellingRate: Double
    let updateTimeText: String
}

enum TrendDirection: String {
    case up
    case down
    case flat
    case unknown

    var symbol: String {
        switch self {
        case .up:
            return "↑"
        case .down:
            return "↓"
        case .flat:
            return "→"
        case .unknown:
            return "·"
        }
    }

    var text: String {
        switch self {
        case .up:
            return "Rising"
        case .down:
            return "Falling"
        case .flat:
            return "Flat"
        case .unknown:
            return "Unknown"
        }
    }
}

enum AlertSide: String, CaseIterable, Identifiable {
    case buying
    case selling

    var id: String { rawValue }

    var title: String {
        switch self {
        case .buying:
            return "BoC Buying Rate"
        case .selling:
            return "BoC Selling Rate"
        }
    }
}

enum AlertCondition: String, CaseIterable, Identifiable {
    case dropBelow
    case riseAbove

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dropBelow:
            return "Drop Below Threshold"
        case .riseAbove:
            return "Rise Above Threshold"
        }
    }
}

enum ChartScaleMode: String, CaseIterable, Identifiable {
    case autoScale
    case fullRange

    var id: String { rawValue }

    var title: String {
        switch self {
        case .autoScale:
            return "Auto Scale"
        case .fullRange:
            return "Full Range"
        }
    }
}

enum BOCRateServiceError: LocalizedError {
    case invalidResponse
    case parseFailed

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Failed to fetch data from BoC."
        case .parseFailed:
            return "Failed to parse BoC exchange rates."
        }
    }
}

struct BOCRateService {
    private static let sourceURL = URL(string: "https://www.boc.cn/sourcedb/whpj/")!

    func fetchRates() async throws -> [String: BOCRate] {
        let (data, response) = try await URLSession.shared.data(from: Self.sourceURL)
        guard let httpResponse = response as? HTTPURLResponse, 200..<300 ~= httpResponse.statusCode else {
            throw BOCRateServiceError.invalidResponse
        }

        guard let html = String(data: data, encoding: .utf8) else {
            throw BOCRateServiceError.invalidResponse
        }

        let supported = Dictionary(uniqueKeysWithValues: AppConfig.supportedCurrencies.map { ($0.chineseName, $0.code) })
        let allRows = parseRows(from: html)
        var output: [String: BOCRate] = [:]

        for columns in allRows {
            guard columns.count >= 7 else { continue }
            let chineseName = columns[0]
            guard let code = supported[chineseName] else { continue }
            guard
                let buying = Double(columns[1]),
                let selling = Double(columns[3])
            else { continue }

            output[code] = BOCRate(
                code: code,
                buyingRate: buying,
                sellingRate: selling,
                updateTimeText: columns[6]
            )
        }

        guard !output.isEmpty else {
            throw BOCRateServiceError.parseFailed
        }
        return output
    }

    private func parseRows(from html: String) -> [[String]] {
        guard let rowRegex = try? NSRegularExpression(pattern: "(?is)<tr[^>]*>(.*?)</tr>"),
              let columnRegex = try? NSRegularExpression(pattern: "(?is)<td[^>]*>(.*?)</td>") else {
            return []
        }

        let htmlRange = NSRange(html.startIndex..<html.endIndex, in: html)
        let rowMatches = rowRegex.matches(in: html, range: htmlRange)
        var rows: [[String]] = []

        for rowMatch in rowMatches {
            guard let rowRange = Range(rowMatch.range(at: 1), in: html) else { continue }
            let rowContent = String(html[rowRange])
            let rowContentRange = NSRange(rowContent.startIndex..<rowContent.endIndex, in: rowContent)
            let colMatches = columnRegex.matches(in: rowContent, range: rowContentRange)
            if colMatches.isEmpty { continue }

            let values: [String] = colMatches.compactMap { match in
                guard let valueRange = Range(match.range(at: 1), in: rowContent) else { return nil }
                let raw = String(rowContent[valueRange])
                return sanitizeCell(raw)
            }
            rows.append(values)
        }
        return rows
    }

    private func sanitizeCell(_ value: String) -> String {
        let noTags = value.replacingOccurrences(of: "(?is)<[^>]+>", with: "", options: .regularExpression)
        let replacedEntities = noTags
            .replacingOccurrences(of: "&nbsp;", with: "")
            .replacingOccurrences(of: "&amp;", with: "&")
        return replacedEntities.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

enum AppConfig {
    static let autoRefreshIntervalSeconds: Double = 8
    static let historyDays = 7
    static let appFolderName = "BOCRateMonitor"
    static let bOCURL = URL(string: "https://www.boc.cn/sourcedb/whpj/")!

    static let supportedCurrencies: [CurrencyDefinition] = [
        .init(code: "AUD", flag: "🇦🇺", chineseName: "澳大利亚元"),
        .init(code: "USD", flag: "🇺🇸", chineseName: "美元"),
        .init(code: "EUR", flag: "🇪🇺", chineseName: "欧元"),
        .init(code: "GBP", flag: "🇬🇧", chineseName: "英镑"),
        .init(code: "JPY", flag: "🇯🇵", chineseName: "日元"),
        .init(code: "HKD", flag: "🇭🇰", chineseName: "港币"),
        .init(code: "CAD", flag: "🇨🇦", chineseName: "加拿大元"),
        .init(code: "NZD", flag: "🇳🇿", chineseName: "新西兰元"),
    ]
}

struct StoredSettings: Codable {
    var selectedCode: String
    var alertSideRaw: String
    var alertConditionRaw: String
    var alertEnabled: Bool
    var alertThresholdText: String
    var launchAtLoginEnabled: Bool
    var dashboardSideRaw: String
    var chartScaleModeRaw: String

    init(
        selectedCode: String,
        alertSideRaw: String,
        alertConditionRaw: String,
        alertEnabled: Bool,
        alertThresholdText: String,
        launchAtLoginEnabled: Bool,
        dashboardSideRaw: String,
        chartScaleModeRaw: String
    ) {
        self.selectedCode = selectedCode
        self.alertSideRaw = alertSideRaw
        self.alertConditionRaw = alertConditionRaw
        self.alertEnabled = alertEnabled
        self.alertThresholdText = alertThresholdText
        self.launchAtLoginEnabled = launchAtLoginEnabled
        self.dashboardSideRaw = dashboardSideRaw
        self.chartScaleModeRaw = chartScaleModeRaw
    }

    enum CodingKeys: String, CodingKey {
        case selectedCode
        case alertSideRaw
        case alertConditionRaw
        case alertEnabled
        case alertThresholdText
        case launchAtLoginEnabled
        case dashboardSideRaw
        case chartScaleModeRaw
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        selectedCode = try container.decodeIfPresent(String.self, forKey: .selectedCode) ?? "AUD"
        alertSideRaw = try container.decodeIfPresent(String.self, forKey: .alertSideRaw) ?? AlertSide.selling.rawValue
        alertConditionRaw = try container.decodeIfPresent(String.self, forKey: .alertConditionRaw) ?? AlertCondition.dropBelow.rawValue
        alertEnabled = try container.decodeIfPresent(Bool.self, forKey: .alertEnabled) ?? false
        alertThresholdText = try container.decodeIfPresent(String.self, forKey: .alertThresholdText) ?? ""
        launchAtLoginEnabled = try container.decodeIfPresent(Bool.self, forKey: .launchAtLoginEnabled) ?? false
        dashboardSideRaw = try container.decodeIfPresent(String.self, forKey: .dashboardSideRaw) ?? AlertSide.selling.rawValue
        chartScaleModeRaw = try container.decodeIfPresent(String.self, forKey: .chartScaleModeRaw) ?? ChartScaleMode.autoScale.rawValue
    }
}

struct RateHistoryPoint: Codable, Hashable {
    let timestamp: Date
    let buyingRate: Double
    let sellingRate: Double
}

struct StoredHistory: Codable {
    var pointsByCode: [String: [RateHistoryPoint]]
}

@MainActor
final class LocalDataStore {
    private let fileManager = FileManager.default

    private var appDirectory: URL {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent(AppConfig.appFolderName, isDirectory: true)
    }

    private var settingsURL: URL {
        appDirectory.appendingPathComponent("settings.json")
    }

    private var historyURL: URL {
        appDirectory.appendingPathComponent("history.json")
    }

    init() {
        ensureDirectory()
    }

    func loadSettings() -> StoredSettings? {
        guard let data = try? Data(contentsOf: settingsURL) else { return nil }
        return try? JSONDecoder().decode(StoredSettings.self, from: data)
    }

    func saveSettings(_ settings: StoredSettings) {
        do {
            let data = try JSONEncoder().encode(settings)
            try data.write(to: settingsURL, options: .atomic)
        } catch {
            // Persist failure should not crash menu app.
        }
    }

    func loadHistory() -> [String: [RateHistoryPoint]] {
        guard let data = try? Data(contentsOf: historyURL) else { return [:] }
        let stored = try? JSONDecoder().decode(StoredHistory.self, from: data)
        return stored?.pointsByCode ?? [:]
    }

    func saveHistory(_ pointsByCode: [String: [RateHistoryPoint]]) {
        do {
            let payload = StoredHistory(pointsByCode: pointsByCode)
            let data = try JSONEncoder().encode(payload)
            try data.write(to: historyURL, options: .atomic)
        } catch {
            // Persist failure should not crash menu app.
        }
    }

    private func ensureDirectory() {
        if !fileManager.fileExists(atPath: appDirectory.path) {
            try? fileManager.createDirectory(at: appDirectory, withIntermediateDirectories: true)
        }
    }
}

struct HistoryExporter {
    static func makeCSV(points: [RateHistoryPoint]) -> String {
        var lines = ["timestamp,buying_rate,selling_rate,spread"]
        let formatter = ISO8601DateFormatter()
        for point in points {
            let spread = point.sellingRate - point.buyingRate
            lines.append("\(formatter.string(from: point.timestamp)),\(point.buyingRate),\(point.sellingRate),\(spread)")
        }
        return lines.joined(separator: "\n")
    }

    static func makeChartPNG(
        points: [RateHistoryPoint],
        currency: CurrencyDefinition,
        side: AlertSide
    ) -> Data? {
        guard points.count >= 2 else { return nil }

        let values = points.map { side == .buying ? $0.buyingRate : $0.sellingRate }
        guard let minValue = values.min(), let maxValue = values.max() else { return nil }
        let range = max(maxValue - minValue, 0.001)
        let yPadding = range * 0.15
        let yMin = minValue - yPadding
        let yMax = maxValue + yPadding

        let size = NSSize(width: 1400, height: 860)
        let image = NSImage(size: size)
        image.lockFocus()
        defer { image.unlockFocus() }

        NSColor.white.setFill()
        NSBezierPath(rect: NSRect(origin: .zero, size: size)).fill()

        let left: CGFloat = 110
        let right: CGFloat = 80
        let top: CGFloat = 90
        let bottom: CGFloat = 130
        let plot = NSRect(
            x: left,
            y: bottom,
            width: size.width - left - right,
            height: size.height - top - bottom
        )

        NSColor(calibratedWhite: 0.93, alpha: 1).setStroke()
        for idx in 0...4 {
            let y = plot.minY + (plot.height * CGFloat(idx) / 4)
            let path = NSBezierPath()
            path.move(to: CGPoint(x: plot.minX, y: y))
            path.line(to: CGPoint(x: plot.maxX, y: y))
            path.lineWidth = 1
            path.stroke()
        }

        NSColor(calibratedWhite: 0.75, alpha: 1).setStroke()
        let frame = NSBezierPath(rect: plot)
        frame.lineWidth = 1
        frame.stroke()

        func toPoint(index: Int, value: Double) -> CGPoint {
            let xRatio = CGFloat(index) / CGFloat(max(values.count - 1, 1))
            let yRatio = CGFloat((value - yMin) / (yMax - yMin))
            return CGPoint(
                x: plot.minX + xRatio * plot.width,
                y: plot.minY + yRatio * plot.height
            )
        }

        let line = NSBezierPath()
        for (idx, value) in values.enumerated() {
            let point = toPoint(index: idx, value: value)
            if idx == 0 {
                line.move(to: point)
            } else {
                line.line(to: point)
            }
        }
        NSColor.systemBlue.setStroke()
        line.lineWidth = 3
        line.stroke()

        if let regression = regressionLine(values: values), values.count >= 2 {
            let startValue = regression.intercept
            let endValue = regression.slope * Double(values.count - 1) + regression.intercept
            let startPoint = toPoint(index: 0, value: startValue)
            let endPoint = toPoint(index: values.count - 1, value: endValue)
            let trend = NSBezierPath()
            trend.move(to: startPoint)
            trend.line(to: endPoint)
            trend.setLineDash([8, 8], count: 2, phase: 0)
            trend.lineWidth = 2
            NSColor.systemRed.setStroke()
            trend.stroke()
        }

        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.boldSystemFont(ofSize: 28),
            .foregroundColor: NSColor.black
        ]
        let subtitleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 18),
            .foregroundColor: NSColor.darkGray
        ]
        let labelAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 15),
            .foregroundColor: NSColor.gray
        ]

        let title = "\(currency.flag) \(currency.code) - 7D \(side.title)"
        title.draw(at: CGPoint(x: left, y: size.height - 54), withAttributes: titleAttrs)
        "Generated at \(displayTime(Date()))".draw(at: CGPoint(x: left, y: size.height - 82), withAttributes: subtitleAttrs)

        String(format: "%.2f", yMax).draw(
            at: CGPoint(x: 26, y: plot.maxY - 8),
            withAttributes: labelAttrs
        )
        String(format: "%.2f", yMin).draw(
            at: CGPoint(x: 26, y: plot.minY - 8),
            withAttributes: labelAttrs
        )

        if let first = points.first?.timestamp, let last = points.last?.timestamp {
            displayDate(first).draw(
                at: CGPoint(x: plot.minX, y: plot.minY - 52),
                withAttributes: labelAttrs
            )
            let endText = displayDate(last)
            let sizeHint = endText.size(withAttributes: labelAttrs)
            endText.draw(
                at: CGPoint(x: plot.maxX - sizeHint.width, y: plot.minY - 52),
                withAttributes: labelAttrs
            )
        }

        let legendBlue = NSBezierPath()
        legendBlue.move(to: CGPoint(x: plot.minX, y: 44))
        legendBlue.line(to: CGPoint(x: plot.minX + 30, y: 44))
        legendBlue.lineWidth = 3
        NSColor.systemBlue.setStroke()
        legendBlue.stroke()
        "Rate".draw(at: CGPoint(x: plot.minX + 38, y: 36), withAttributes: labelAttrs)

        let legendRed = NSBezierPath()
        legendRed.move(to: CGPoint(x: plot.minX + 120, y: 44))
        legendRed.line(to: CGPoint(x: plot.minX + 150, y: 44))
        legendRed.setLineDash([8, 8], count: 2, phase: 0)
        legendRed.lineWidth = 2
        NSColor.systemRed.setStroke()
        legendRed.stroke()
        "Linear Regression".draw(at: CGPoint(x: plot.minX + 158, y: 36), withAttributes: labelAttrs)

        guard let tiffData = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiffData) else {
            return nil
        }
        return rep.representation(using: .png, properties: [:])
    }

    static func regressionLine(values: [Double]) -> (slope: Double, intercept: Double)? {
        guard values.count >= 2 else { return nil }
        let n = Double(values.count)
        let x = values.indices.map(Double.init)
        let sumX = x.reduce(0, +)
        let sumY = values.reduce(0, +)
        let sumXY = zip(x, values).map(*).reduce(0, +)
        let sumX2 = x.map { $0 * $0 }.reduce(0, +)
        let denominator = n * sumX2 - (sumX * sumX)
        guard abs(denominator) > 0.00001 else { return nil }
        let slope = (n * sumXY - sumX * sumY) / denominator
        let intercept = (sumY - slope * sumX) / n
        return (slope, intercept)
    }

    private static func displayDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter.string(from: date)
    }

    private static func displayTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: date)
    }
}

enum NotificationPermissionState: Equatable {
    case unavailable
    case notDetermined
    case denied
    case authorized

    var text: String {
        switch self {
        case .unavailable:
            return "Unavailable in swift run"
        case .notDetermined:
            return "Not requested yet"
        case .denied:
            return "Denied in System Settings"
        case .authorized:
            return "Authorized"
        }
    }
}

@MainActor
final class LaunchAtLoginManager {
    private let service = SMAppService.mainApp

    var isEnabled: Bool {
        service.status == .enabled
    }

    func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try service.register()
        } else {
            try service.unregister()
        }
    }
}

@MainActor
final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    private let center: UNUserNotificationCenter? = {
        // `swift run` launches from .build/... and may crash on macOS 26 when
        // requesting notification center without an app bundle proxy.
        guard Bundle.main.bundleURL.pathExtension == "app" else {
            return nil
        }
        return UNUserNotificationCenter.current()
    }()

    var isAvailable: Bool {
        center != nil
    }

    override init() {
        super.init()
        center?.delegate = self
    }

    func currentPermissionState() async -> NotificationPermissionState {
        guard let center else { return .unavailable }
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return .authorized
        case .notDetermined:
            return .notDetermined
        case .denied:
            return .denied
        @unknown default:
            return .denied
        }
    }

    @discardableResult
    func requestPermissionIfNeeded() async -> NotificationPermissionState {
        guard let center else { return .unavailable }
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .notDetermined else {
            return await currentPermissionState()
        }
        _ = try? await center.requestAuthorization(options: [.alert, .badge, .sound])
        return await currentPermissionState()
    }

    func sendAlert(title: String, body: String) {
        guard let center else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )
        center.add(request) { _ in
            // Keep silent; UI already shows state and test button.
        }
    }

    func openSystemNotificationSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.notifications") else { return }
        NSWorkspace.shared.open(url)
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        // Ensure banners can appear while app is active/in foreground.
        [.banner, .list, .sound]
    }
}

@MainActor
final class RateStore: ObservableObject {
    @Published var selectedCode: String = "AUD"
    @Published var alertSide: AlertSide = .selling
    @Published var dashboardSide: AlertSide = .selling
    @Published var alertCondition: AlertCondition = .dropBelow
    @Published var alertEnabled: Bool = false
    @Published var alertThresholdText: String = ""
    @Published var chartScaleMode: ChartScaleMode = .autoScale
    @Published var launchAtLoginEnabled: Bool = false
    @Published private(set) var rates: [String: BOCRate] = [:]
    @Published private(set) var lastRefreshDate: Date?
    @Published private(set) var lastSourceUpdateText: String = "--"
    @Published private(set) var errorMessage: String?
    @Published private(set) var infoMessage: String?
    @Published private(set) var sevenDaySamplesCount: Int = 0
    @Published private(set) var notificationStatusText: String = "Checking..."
    @Published private(set) var notificationPermissionState: NotificationPermissionState = .notDetermined

    private let service = BOCRateService()
    private let notifier = NotificationManager()
    private let localStore = LocalDataStore()
    private let launchManager = LaunchAtLoginManager()
    private var autoRefreshTask: Task<Void, Never>?
    private var lastAlertAt: Date = .distantPast
    private let minAlertInterval: TimeInterval = 180
    private var historyByCode: [String: [RateHistoryPoint]] = [:]
    private var alertZoneStateByKey: [String: Bool] = [:]
    private var sellingTrendByCode: [String: TrendDirection] = [:]

    init() {
        restoreLocalData()
        Task {
            await updateNotificationStatus()
            await refreshRates()
            startAutoRefresh()
        }
        refreshLaunchAtLoginStatus()
    }

    deinit {
        autoRefreshTask?.cancel()
    }

    var selectedCurrency: CurrencyDefinition {
        AppConfig.supportedCurrencies.first(where: { $0.code == selectedCode }) ?? AppConfig.supportedCurrencies[0]
    }

    var selectedRate: BOCRate? {
        rates[selectedCode]
    }

    var selectedSellingTrend: TrendDirection {
        sellingTrendByCode[selectedCode] ?? .unknown
    }

    var statusBarText: String {
        guard let rate = selectedRate else {
            return "\(selectedCurrency.flag) -- \(TrendDirection.unknown.symbol)"
        }
        return "\(selectedCurrency.flag) \(format(rate: rate.sellingRate)) \(selectedSellingTrend.symbol)"
    }

    var buyingText: String {
        guard let rate = selectedRate else { return "--" }
        return format(rate: rate.buyingRate)
    }

    var sellingText: String {
        guard let rate = selectedRate else { return "--" }
        return format(rate: rate.sellingRate)
    }

    var spreadText: String {
        guard let rate = selectedRate else { return "--" }
        let spread = rate.sellingRate - rate.buyingRate
        let pct = rate.buyingRate > 0 ? (spread / rate.buyingRate) * 100 : 0
        return "\(format(rate: spread)) (\(String(format: "%.2f", pct))%)"
    }

    var lastUpdateText: String {
        guard let date = lastRefreshDate else { return "--" }
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: date)
    }

    func refreshRates() async {
        do {
            await updateNotificationStatus()
            let fetched = try await service.fetchRates()
            updateSellingTrends(oldRates: rates, newRates: fetched)
            rates = fetched
            lastRefreshDate = Date()
            lastSourceUpdateText = selectedRate?.updateTimeText ?? "--"
            appendHistory(from: fetched)
            pruneOldHistory()
            localStore.saveHistory(historyByCode)
            sevenDaySamplesCount = sevenDayPoints(for: selectedCode).count
            errorMessage = nil
            infoMessage = nil
            maybeSendAlert()
        } catch {
            errorMessage = error.localizedDescription
            infoMessage = nil
        }
    }

    func onSelectedCurrencyChanged() {
        lastSourceUpdateText = selectedRate?.updateTimeText ?? "--"
        sevenDaySamplesCount = sevenDayPoints(for: selectedCode).count
        resetCurrentAlertBaseline()
        saveSettings()
        maybeSendAlert()
    }

    func onAlertSideChanged(_ side: AlertSide) {
        alertSide = side
        resetCurrentAlertBaseline()
        saveSettings()
        maybeSendAlert()
    }

    func onAlertConditionChanged(_ condition: AlertCondition) {
        alertCondition = condition
        resetCurrentAlertBaseline()
        saveSettings()
        maybeSendAlert()
    }

    func onAlertEnabledChanged(_ enabled: Bool) {
        alertEnabled = enabled
        if enabled {
            resetCurrentAlertBaseline()
        }
        saveSettings()
        if enabled {
            Task {
                await requestNotificationPermission()
                maybeSendAlert()
            }
        }
    }

    func onAlertThresholdChanged(_ text: String) {
        alertThresholdText = text
        resetCurrentAlertBaseline()
        saveSettings()
    }

    func promptCustomAlertThreshold() {
        let alert = NSAlert()
        alert.messageText = "Set Alert Threshold"
        alert.informativeText = "Enter target rate, e.g. 483.50"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")

        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
        field.placeholderString = "483.50"
        field.stringValue = alertThresholdText
        alert.accessoryView = field

        let response = alert.runModal()
        guard response == .alertFirstButtonReturn else { return }
        onAlertThresholdChanged(field.stringValue)
        infoMessage = "Threshold updated to \(thresholdDisplayText)"
        errorMessage = nil
    }

    var thresholdDisplayText: String {
        guard let threshold = parseThreshold(alertThresholdText) else { return "Not Set" }
        return String(format: "%.2f", threshold)
    }

    func onChartScaleModeChanged(_ mode: ChartScaleMode) {
        chartScaleMode = mode
        saveSettings()
    }

    func onDashboardSideChanged(_ side: AlertSide) {
        dashboardSide = side
        saveSettings()
    }

    func onLaunchAtLoginChanged(_ enabled: Bool) {
        do {
            try launchManager.setEnabled(enabled)
            launchAtLoginEnabled = launchManager.isEnabled
            saveSettings()
            errorMessage = nil
            infoMessage = launchAtLoginEnabled ? "Launch at login enabled." : "Launch at login disabled."
        } catch {
            launchAtLoginEnabled = launchManager.isEnabled
            errorMessage = "Failed to update launch at login: \(error.localizedDescription)"
            infoMessage = nil
        }
    }

    func sendTestNotification() {
        notifier.sendAlert(
            title: "BOC-Rate-Monitor Test",
            body: "Notifications are working for \(selectedCurrency.code)."
        )
        infoMessage = "Test notification sent."
        errorMessage = nil
    }

    func openNotificationSettings() {
        notifier.openSystemNotificationSettings()
    }

    func requestNotificationPermission() async {
        let state = await notifier.requestPermissionIfNeeded()
        notificationPermissionState = state
        notificationStatusText = state.text
        if state == .denied {
            errorMessage = "Notification permission denied. Open System Settings to allow."
            infoMessage = nil
        } else if state == .authorized {
            infoMessage = "Notification permission authorized."
            errorMessage = nil
        } else if state == .unavailable {
            errorMessage = "Notifications unavailable in swift run. Use packaged app."
            infoMessage = nil
        }
    }

    func chartDataForSelected() -> [RateHistoryPoint] {
        sevenDayPoints(for: selectedCode)
    }

    func chartRegressionDataForSelected() -> [RateHistoryPoint] {
        let points = chartDataForSelected()
        guard points.count >= 2 else { return [] }
        let values = points.map { dashboardSide == .buying ? $0.buyingRate : $0.sellingRate }
        guard let regression = HistoryExporter.regressionLine(values: values) else { return [] }
        var output: [RateHistoryPoint] = []
        for (idx, point) in points.enumerated() {
            let value = regression.slope * Double(idx) + regression.intercept
            if dashboardSide == .buying {
                output.append(.init(timestamp: point.timestamp, buyingRate: value, sellingRate: value))
            } else {
                output.append(.init(timestamp: point.timestamp, buyingRate: value, sellingRate: value))
            }
        }
        return output
    }

    func exportSevenDayCSV() {
        let points = sevenDayPoints(for: selectedCode)
        guard !points.isEmpty else {
            errorMessage = "No history data in last 7 days. Keep app running to collect."
            infoMessage = nil
            return
        }

        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "BOC_\(selectedCode)_7d.csv"
        panel.allowedContentTypes = [.commaSeparatedText]

        guard panel.runModal() == .OK, let outputURL = panel.url else { return }

        do {
            let csv = HistoryExporter.makeCSV(points: points)
            try csv.write(to: outputURL, atomically: true, encoding: .utf8)
            errorMessage = nil
            infoMessage = "CSV exported: \(outputURL.lastPathComponent)"
            NSWorkspace.shared.activateFileViewerSelecting([outputURL])
        } catch {
            errorMessage = "Failed to export CSV: \(error.localizedDescription)"
            infoMessage = nil
        }
    }

    func exportSevenDayChartPNG() {
        let points = sevenDayPoints(for: selectedCode)
        guard points.count >= 2 else {
            errorMessage = "Need at least 2 points for chart export."
            infoMessage = nil
            return
        }

        guard let pngData = HistoryExporter.makeChartPNG(
            points: points,
            currency: selectedCurrency,
            side: alertSide
        ) else {
            errorMessage = "Failed to render chart PNG."
            infoMessage = nil
            return
        }

        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "BOC_\(selectedCode)_7d_regression.png"
        panel.allowedContentTypes = [.png]

        guard panel.runModal() == .OK, let outputURL = panel.url else { return }

        do {
            try pngData.write(to: outputURL, options: .atomic)
            errorMessage = nil
            infoMessage = "PNG exported: \(outputURL.lastPathComponent)"
            NSWorkspace.shared.activateFileViewerSelecting([outputURL])
        } catch {
            errorMessage = "Failed to export chart: \(error.localizedDescription)"
            infoMessage = nil
        }
    }

    private func startAutoRefresh() {
        autoRefreshTask?.cancel()
        autoRefreshTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(AppConfig.autoRefreshIntervalSeconds))
                await refreshRates()
            }
        }
    }

    private func maybeSendAlert() {
        guard alertEnabled, let threshold = parseThreshold(alertThresholdText), threshold > 0, let rate = selectedRate else { return }
        guard notificationPermissionState == .authorized else { return }

        let key = "\(selectedCode)-\(alertSide.rawValue)"
        let value = (alertSide == .buying) ? rate.buyingRate : rate.sellingRate

        let inTargetZone: Bool
        switch alertCondition {
        case .dropBelow:
            inTargetZone = value <= threshold
        case .riseAbove:
            inTargetZone = value >= threshold
        }

        let wasInTargetZone = alertZoneStateByKey[key] ?? false
        alertZoneStateByKey[key] = inTargetZone
        guard inTargetZone, !wasInTargetZone else { return }
        guard Date().timeIntervalSince(lastAlertAt) > minAlertInterval else { return }

        lastAlertAt = Date()
        let sideTitle = (alertSide == .buying) ? "Buying" : "Selling"
        let conditionText = (alertCondition == .dropBelow) ? "reached or fell below" : "reached or rose above"
        notifier.sendAlert(
            title: "\(selectedCurrency.code) \(sideTitle) Alert",
            body: "Current \(sideTitle.lowercased()) rate \(format(rate: value)) \(conditionText) \(format(rate: threshold))."
        )
        infoMessage = "Alert triggered at \(format(rate: value)) for threshold \(format(rate: threshold))."
        errorMessage = nil
    }

    private func format(rate: Double) -> String {
        String(format: "%.2f", rate)
    }

    private func updateSellingTrends(oldRates: [String: BOCRate], newRates: [String: BOCRate]) {
        let epsilon = 0.0001
        for (code, newRate) in newRates {
            guard let oldRate = oldRates[code] else {
                sellingTrendByCode[code] = .unknown
                continue
            }
            let delta = newRate.sellingRate - oldRate.sellingRate
            if delta > epsilon {
                sellingTrendByCode[code] = .up
            } else if delta < -epsilon {
                sellingTrendByCode[code] = .down
            } else {
                sellingTrendByCode[code] = .flat
            }
        }
    }

    private func restoreLocalData() {
        historyByCode = localStore.loadHistory()
        pruneOldHistory()
        sevenDaySamplesCount = sevenDayPoints(for: selectedCode).count

        guard let settings = localStore.loadSettings() else { return }
        if AppConfig.supportedCurrencies.contains(where: { $0.code == settings.selectedCode }) {
            selectedCode = settings.selectedCode
        }
        alertSide = AlertSide(rawValue: settings.alertSideRaw) ?? .selling
        dashboardSide = AlertSide(rawValue: settings.dashboardSideRaw) ?? .selling
        chartScaleMode = ChartScaleMode(rawValue: settings.chartScaleModeRaw) ?? .autoScale
        alertCondition = AlertCondition(rawValue: settings.alertConditionRaw) ?? .dropBelow
        alertEnabled = settings.alertEnabled
        alertThresholdText = settings.alertThresholdText
        launchAtLoginEnabled = settings.launchAtLoginEnabled
    }

    private func saveSettings() {
        let settings = StoredSettings(
            selectedCode: selectedCode,
            alertSideRaw: alertSide.rawValue,
            alertConditionRaw: alertCondition.rawValue,
            alertEnabled: alertEnabled,
            alertThresholdText: alertThresholdText,
            launchAtLoginEnabled: launchAtLoginEnabled,
            dashboardSideRaw: dashboardSide.rawValue,
            chartScaleModeRaw: chartScaleMode.rawValue
        )
        localStore.saveSettings(settings)
    }

    private func appendHistory(from fetched: [String: BOCRate]) {
        let now = Date()
        for (code, rate) in fetched {
            let point = RateHistoryPoint(timestamp: now, buyingRate: rate.buyingRate, sellingRate: rate.sellingRate)
            historyByCode[code, default: []].append(point)
        }
    }

    private func pruneOldHistory() {
        let cutoff = Date().addingTimeInterval(-Double(AppConfig.historyDays) * 24 * 3600)
        for code in historyByCode.keys {
            historyByCode[code] = historyByCode[code, default: []]
                .filter { $0.timestamp >= cutoff }
                .sorted { $0.timestamp < $1.timestamp }
        }
    }

    private func sevenDayPoints(for code: String) -> [RateHistoryPoint] {
        let cutoff = Date().addingTimeInterval(-Double(AppConfig.historyDays) * 24 * 3600)
        return historyByCode[code, default: []]
            .filter { $0.timestamp >= cutoff }
            .sorted { $0.timestamp < $1.timestamp }
    }

    private func resetCurrentAlertBaseline() {
        let key = "\(selectedCode)-\(alertSide.rawValue)"
        alertZoneStateByKey.removeValue(forKey: key)
    }

    private func parseThreshold(_ text: String) -> Double? {
        let normalized = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        return Double(normalized)
    }

    private func refreshLaunchAtLoginStatus() {
        launchAtLoginEnabled = launchManager.isEnabled
    }

    private func updateNotificationStatus() async {
        let state = await notifier.currentPermissionState()
        notificationPermissionState = state
        notificationStatusText = state.text
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}

struct MenuContentView: View {
    @Environment(\.openWindow) private var openWindow
    @ObservedObject var store: RateStore

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button("Open Dashboard") {
                openWindow(id: "dashboard")
            }

            Menu("📐 Chart Scale: \(store.chartScaleMode.title)") {
                ForEach(ChartScaleMode.allCases) { mode in
                    Button {
                        store.onChartScaleModeChanged(mode)
                    } label: {
                        Label(
                            title: { Text(mode.title) },
                            icon: {
                                if store.chartScaleMode == mode {
                                    Image(systemName: "checkmark")
                                }
                            }
                        )
                    }
                }
            }

            Menu("💹 Monitoring: \(store.selectedCurrency.code)") {
                ForEach(AppConfig.supportedCurrencies) { currency in
                    Button {
                        store.selectedCode = currency.code
                        store.onSelectedCurrencyChanged()
                    } label: {
                        Label(
                            title: { Text("\(currency.flag) \(currency.code)") },
                            icon: {
                                if store.selectedCode == currency.code {
                                    Image(systemName: "checkmark")
                                }
                            }
                        )
                    }
                }
            }

            Menu("🎚 Alert Side: \(store.alertSide.title)") {
                ForEach(AlertSide.allCases) { side in
                    Button {
                        store.onAlertSideChanged(side)
                    } label: {
                        Label(
                            title: { Text(side.title) },
                            icon: {
                                if store.alertSide == side {
                                    Image(systemName: "checkmark")
                                }
                            }
                        )
                    }
                }
            }

            Menu("🎯 Alert Trigger: \(store.alertCondition.title)") {
                ForEach(AlertCondition.allCases) { condition in
                    Button {
                        store.onAlertConditionChanged(condition)
                    } label: {
                        Label(
                            title: { Text(condition.title) },
                            icon: {
                                if store.alertCondition == condition {
                                    Image(systemName: "checkmark")
                                }
                            }
                        )
                    }
                }
            }

            Menu("🔔 Alerts") {
                Toggle(
                    "Enable Alerts",
                    isOn: Binding(
                        get: { store.alertEnabled },
                        set: { store.onAlertEnabledChanged($0) }
                    )
                )
                Button("Set Custom Threshold...") {
                    store.promptCustomAlertThreshold()
                }
                Text("Current Threshold: \(store.thresholdDisplayText)")
                Divider()
                Button("Request Notification Permission") {
                    Task {
                        await store.requestNotificationPermission()
                    }
                }
                Button("Refresh Notification Status") {
                    Task {
                        await store.requestNotificationPermission()
                    }
                }
                Button("Send Test Notification") {
                    store.sendTestNotification()
                }
                Button("Open Notification Settings") {
                    store.openNotificationSettings()
                }
            }

            Toggle(
                "Launch at Login",
                isOn: Binding(
                    get: { store.launchAtLoginEnabled },
                    set: { store.onLaunchAtLoginChanged($0) }
                )
            )

            Divider()

            Text("Current Buying Rate: \(store.buyingText)")
            Text("Current Selling Rate: \(store.sellingText)")
            Text("Spread: \(store.spreadText)")
            Text("Trend: \(store.selectedSellingTrend.text) \(store.selectedSellingTrend.symbol)")
                .foregroundStyle(.secondary)
            Text("BoC Source Time: \(store.lastSourceUpdateText)")
                .foregroundStyle(.secondary)
            Text("7D Samples: \(store.sevenDaySamplesCount)")
                .foregroundStyle(.secondary)
            Text("Auto Refresh: every \(Int(AppConfig.autoRefreshIntervalSeconds))s")
                .foregroundStyle(.secondary)
            Text("Chart Scale: \(store.chartScaleMode.title)")
                .foregroundStyle(.secondary)
            Text("Notifications: \(store.notificationStatusText)")
                .foregroundStyle(.secondary)

            Divider()

            Text("🕒 Last Update: \(store.lastUpdateText)")
                .foregroundStyle(.secondary)

            if let error = store.errorMessage {
                Text("⚠️ \(error)")
                    .foregroundStyle(.red)
                    .font(.footnote)
            }
            if let info = store.infoMessage {
                Text("✅ \(info)")
                    .foregroundStyle(.green)
                    .font(.footnote)
            }

            Button("Open BoC Official Site") {
                NSWorkspace.shared.open(AppConfig.bOCURL)
            }

            Button("Manual Refresh") {
                Task {
                    await store.refreshRates()
                }
            }

            Button("Export 7-Day Data (CSV)") {
                store.exportSevenDayCSV()
            }

            Button("Export 7-Day Trend + Regression (PNG)") {
                store.exportSevenDayChartPNG()
            }

            Divider()

            Button("Quit BOC-Rate-Monitor") {
                NSApp.terminate(nil)
            }
        }
        .padding(12)
        .frame(width: 320)
    }
}

struct MainDashboardView: View {
    @ObservedObject var store: RateStore

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("BOC Rate Dashboard")
                    .font(.title2.bold())
                Spacer()
                Text("Auto \(Int(AppConfig.autoRefreshIntervalSeconds))s")
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                Picker("Currency", selection: Binding(
                    get: { store.selectedCode },
                    set: {
                        store.selectedCode = $0
                        store.onSelectedCurrencyChanged()
                    }
                )) {
                    ForEach(AppConfig.supportedCurrencies) { currency in
                        Text("\(currency.flag) \(currency.code)").tag(currency.code)
                    }
                }
                .frame(width: 220)

                Picker("Chart Side", selection: Binding(
                    get: { store.dashboardSide },
                    set: { store.onDashboardSideChanged($0) }
                )) {
                    Text("Selling").tag(AlertSide.selling)
                    Text("Buying").tag(AlertSide.buying)
                }
                .pickerStyle(.segmented)
                .frame(width: 220)

                Picker("Y-Axis", selection: Binding(
                    get: { store.chartScaleMode },
                    set: { store.onChartScaleModeChanged($0) }
                )) {
                    Text("Auto Scale").tag(ChartScaleMode.autoScale)
                    Text("Full Range").tag(ChartScaleMode.fullRange)
                }
                .pickerStyle(.segmented)
                .frame(width: 240)

                Spacer()

                Button("Refresh") {
                    Task {
                        await store.refreshRates()
                    }
                }
            }

            ChartCardView(store: store)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(spacing: 16) {
                Text("Selling: \(store.sellingText)")
                Text("Buying: \(store.buyingText)")
                Text("Spread: \(store.spreadText)")
                Text("Trend: \(store.selectedSellingTrend.symbol)")
                Text("Last: \(store.lastUpdateText)")
                    .foregroundStyle(.secondary)
            }
            .font(.callout)

            HStack(spacing: 16) {
                Toggle(
                    "Launch at Login",
                    isOn: Binding(
                        get: { store.launchAtLoginEnabled },
                        set: { store.onLaunchAtLoginChanged($0) }
                    )
                )
                .toggleStyle(.switch)

                Toggle(
                    "Enable Notifications",
                    isOn: Binding(
                        get: { store.alertEnabled },
                        set: { store.onAlertEnabledChanged($0) }
                    )
                )
                .toggleStyle(.switch)

                Text("Notifications: \(store.notificationStatusText)")
                    .foregroundStyle(.secondary)

                Spacer()

                Button("Request Permission") {
                    Task { await store.requestNotificationPermission() }
                }
                Button("Test Notification") {
                    store.sendTestNotification()
                }
            }

            HStack(spacing: 12) {
                Picker("Alert Side", selection: Binding(
                    get: { store.alertSide },
                    set: { store.onAlertSideChanged($0) }
                )) {
                    Text("Selling").tag(AlertSide.selling)
                    Text("Buying").tag(AlertSide.buying)
                }
                .pickerStyle(.segmented)
                .frame(width: 220)

                Picker("Trigger", selection: Binding(
                    get: { store.alertCondition },
                    set: { store.onAlertConditionChanged($0) }
                )) {
                    Text("Drop Below").tag(AlertCondition.dropBelow)
                    Text("Rise Above").tag(AlertCondition.riseAbove)
                }
                .pickerStyle(.segmented)
                .frame(width: 260)

                TextField(
                    "Threshold",
                    text: Binding(
                        get: { store.alertThresholdText },
                        set: { store.onAlertThresholdChanged($0) }
                    )
                )
                .textFieldStyle(.roundedBorder)
                .frame(width: 140)

                Text("Current: \(store.thresholdDisplayText)")
                    .foregroundStyle(.secondary)

                Spacer()
            }

            HStack(spacing: 10) {
                Button("Export CSV") {
                    store.exportSevenDayCSV()
                }
                Button("Export PNG") {
                    store.exportSevenDayChartPNG()
                }
                Spacer()
                Button("Open BoC Official Site") {
                    NSWorkspace.shared.open(AppConfig.bOCURL)
                }
            }

            if let error = store.errorMessage {
                Text("⚠️ \(error)")
                    .foregroundStyle(.red)
                    .font(.footnote)
            }
            if let info = store.infoMessage {
                Text("✅ \(info)")
                    .foregroundStyle(.green)
                    .font(.footnote)
            }
        }
        .padding(18)
        .frame(minWidth: 900, minHeight: 620)
    }
}

struct ChartCardView: View {
    @ObservedObject var store: RateStore

    var body: some View {
        let points = store.chartDataForSelected()
        let regPoints = store.chartRegressionDataForSelected()
        let yDomain: ClosedRange<Double> = {
            switch store.chartScaleMode {
            case .autoScale:
                return smartYDomain(points: points, regressionPoints: regPoints, side: store.dashboardSide)
            case .fullRange:
                return fullRangeYDomain(points: points, regressionPoints: regPoints, side: store.dashboardSide)
            }
        }()

        GroupBox {
            if points.count < 2 {
                VStack(spacing: 8) {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.system(size: 28))
                        .foregroundStyle(.secondary)
                    Text("Not enough samples")
                        .font(.headline)
                    Text("Collecting data... keep app running for a while.")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 260)
            } else {
                Chart {
                    ForEach(points, id: \.timestamp) { point in
                        LineMark(
                            x: .value("Time", point.timestamp),
                            y: .value("Rate", chartValue(point: point, side: store.dashboardSide))
                        )
                        .foregroundStyle(.blue)
                        .interpolationMethod(.catmullRom)
                    }

                    ForEach(regPoints, id: \.timestamp) { point in
                        LineMark(
                            x: .value("Time", point.timestamp),
                            y: .value("Regression", point.sellingRate)
                        )
                        .foregroundStyle(.red)
                        .lineStyle(StrokeStyle(lineWidth: 2, dash: [8, 8]))
                    }
                }
                .chartYScale(domain: yDomain)
                .chartYAxis {
                    AxisMarks(position: .leading)
                }
                .chartLegend(position: .bottom, alignment: .leading)
            }
        } label: {
            Text("7-Day Trend + Regression")
                .font(.headline)
        }
    }

    private func chartValue(point: RateHistoryPoint, side: AlertSide) -> Double {
        side == .buying ? point.buyingRate : point.sellingRate
    }

    private func smartYDomain(
        points: [RateHistoryPoint],
        regressionPoints: [RateHistoryPoint],
        side: AlertSide
    ) -> ClosedRange<Double> {
        let rateValues = points.map { chartValue(point: $0, side: side) }
        let regressionValues = regressionPoints.map { $0.sellingRate }
        let allValues = rateValues + regressionValues
        guard !allValues.isEmpty else { return 0...1 }

        let sorted = allValues.sorted()
        let recent = Array(rateValues.suffix(min(80, rateValues.count)))

        let coreMin: Double
        let coreMax: Double
        if sorted.count >= 40 {
            coreMin = percentile(sorted, 0.05)
            coreMax = percentile(sorted, 0.95)
        } else {
            coreMin = sorted.first ?? 0
            coreMax = sorted.last ?? 1
        }

        let recentMin = recent.min() ?? coreMin
        let recentMax = recent.max() ?? coreMax

        var lower = min(coreMin, recentMin)
        var upper = max(coreMax, recentMax)

        let mean = allValues.reduce(0, +) / Double(allValues.count)
        let variance = allValues.map { pow($0 - mean, 2) }.reduce(0, +) / Double(allValues.count)
        let sigma = sqrt(variance)
        let observedSpan = max(upper - lower, 0)
        let minSpan = max(abs(mean) * 0.0008, sigma * 6, 0.08)
        let targetSpan = max(observedSpan, minSpan)
        let center = (upper + lower) / 2
        let padding = max(targetSpan * 0.15, 0.02)

        lower = center - targetSpan / 2 - padding
        upper = center + targetSpan / 2 + padding
        if lower == upper {
            lower -= 0.5
            upper += 0.5
        }
        return lower...upper
    }

    private func fullRangeYDomain(
        points: [RateHistoryPoint],
        regressionPoints: [RateHistoryPoint],
        side: AlertSide
    ) -> ClosedRange<Double> {
        let rateValues = points.map { chartValue(point: $0, side: side) }
        let regressionValues = regressionPoints.map { $0.sellingRate }
        let allValues = rateValues + regressionValues
        guard let minValue = allValues.min(), let maxValue = allValues.max() else { return 0...1 }
        let span = max(maxValue - minValue, 0.06)
        let pad = max(span * 0.18, 0.02)
        return (minValue - pad)...(maxValue + pad)
    }

    private func percentile(_ sortedValues: [Double], _ p: Double) -> Double {
        guard !sortedValues.isEmpty else { return 0 }
        let clamped = min(max(p, 0), 1)
        let index = clamped * Double(sortedValues.count - 1)
        let lowerIndex = Int(floor(index))
        let upperIndex = Int(ceil(index))
        if lowerIndex == upperIndex {
            return sortedValues[lowerIndex]
        }
        let weight = index - Double(lowerIndex)
        return sortedValues[lowerIndex] * (1 - weight) + sortedValues[upperIndex] * weight
    }
}

@main
struct BOCMenuBarMonitorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = RateStore()

    var body: some Scene {
        MenuBarExtra {
            MenuContentView(store: store)
        } label: {
            Text(store.statusBarText)
        }
        .menuBarExtraStyle(.menu)

        Window("BOC-Rate-Monitor Dashboard", id: "dashboard") {
            MainDashboardView(store: store)
        }
        .windowResizability(.contentSize)
    }
}
