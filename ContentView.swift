import SwiftUI
import Combine
import UIKit
import UniformTypeIdentifiers

struct ContentView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var language: LanguageStore
    @StateObject private var parser = AnalyticsParser()
    @State private var selectedTab = 0
    @State private var importerPresented = false
    @State private var showError = false

    private var title: String {
        selectedTab == 0 ? L10n.text("device", language: language.language) : L10n.text("battery", language: language.language)
    }

    var body: some View {
        ZStack {
            GlassBackground()
            VStack(spacing: 0) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Battery Life")
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                        Text(title)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    LanguageToggle(language: language)
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 10)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        AuthorCapsule()
                        if selectedTab == 0 {
                            DeviceView(language: language)
                        } else {
                            BatteryView(parser: parser, language: language, importerPresented: $importerPresented)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                }

                GlassTabBar(selectedTab: $selectedTab, language: language)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 8)
            }
        }
        .ignoresSafeArea(edges: .bottom)
        .sheet(isPresented: $importerPresented) {
            DocumentPicker { url in
                model.receiveFile(url)
            }
            .ignoresSafeArea()
        }
        .onAppear {
            if let url = model.pendingFileURL, !parser.isParsing {
                selectedTab = 1
                parser.startParsing(url: url)
                model.pendingFileURL = nil
            }
        }
        .onChange(of: model.pendingFileURL) { newURL in
            guard let newURL else { return }
            selectedTab = 1
            parser.startParsing(url: newURL)
            model.pendingFileURL = nil
        }
        .onChange(of: model.fileError) { value in showError = value != nil }
        .onChange(of: parser.errorKey) { value in showError = value != nil }
        .alert(L10n.text("parseError", language: language.language), isPresented: $showError) {
            Button("OK") { model.fileError = nil; parser.errorKey = nil }
        } message: {
            Text(L10n.text(model.fileError ?? parser.errorKey ?? "parseError", language: language.language))
        }
    }
}

private struct DocumentPicker: UIViewControllerRepresentable {
    let onPick: (URL) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.data, .content, .item], asCopy: true)
        picker.allowsMultipleSelection = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let onPick: (URL) -> Void

        init(onPick: @escaping (URL) -> Void) {
            self.onPick = onPick
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else { return }
            onPick(url)
        }
    }
}

private struct LanguageToggle: View {
    @ObservedObject var language: LanguageStore
    var body: some View {
        Button { language.toggle() } label: {
            HStack(spacing: 4) {
                Text(language.language.rawValue).font(.caption.bold())
                Image(systemName: "arrow.triangle.2.circlepath").font(.caption2)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Language")
    }
}

struct AuthorCapsule: View {
    @Environment(\.openURL) private var openURL
    var body: some View {
        Button {
            if let url = URL(string: SecurityGuard.shared.telegramURLString) { openURL(url) }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "paperplane.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.cyan)
                Text("by khasanov • \(SecurityGuard.shared.authorHandle)")
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

struct DeviceView: View {
    @ObservedObject var language: LanguageStore
    private let info = DeviceInfo.current()

    var body: some View {
        VStack(spacing: 14) {
            InfoCard(icon: "cpu", title: L10n.text("deviceModel", language: language.language)) {
                ValueRow(label: L10n.text("deviceModel", language: language.language), value: info.modelName)
                ValueRow(label: "Identifier", value: info.identifier)
            }
            InfoCard(icon: "gearshape.2", title: L10n.text("system", language: language.language)) {
                ValueRow(label: "iOS", value: info.systemVersion)
                ValueRow(label: "Build", value: info.build)
                ValueRow(label: L10n.text("uptime", language: language.language), value: info.uptime)
            }
            InfoCard(icon: "memorychip", title: L10n.text("memory", language: language.language)) {
                ValueRow(label: "RAM", value: info.ram)
                StorageBar(info: info, language: language)
            }
            InfoCard(icon: "thermometer.medium", title: L10n.text("thermal", language: language.language)) {
                ValueRow(label: L10n.text("thermal", language: language.language), value: info.thermal.localized(language.language))
                ValueRow(label: L10n.text("powerSaving", language: language.language), value: info.lowPower ? L10n.text("on", language: language.language) : L10n.text("off", language: language.language))
            }
        }
    }
}

private struct BatteryView: View {
    @ObservedObject var parser: AnalyticsParser
    @ObservedObject var language: LanguageStore
    @Binding var importerPresented: Bool
    @State private var batteryLevel = UIDevice.current.batteryLevel
    @State private var batteryState = UIDevice.current.batteryState
    private let refresh = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 14) {
            BatteryTopCard(level: batteryLevel, state: batteryState, language: language)
            Button { importerPresented = true } label: {
                HStack {
                    Image(systemName: "arrow.up.doc.fill")
                    Text(L10n.text("upload", language: language.language)).fontWeight(.semibold)
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption.bold())
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
                .background(Color.cyan.gradient, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .shadow(color: .cyan.opacity(0.25), radius: 16, y: 7)
            }
            .buttonStyle(.plain)

            if parser.isParsing {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        ProgressView().tint(.cyan)
                        Text(L10n.text("loading", language: language.language))
                        Spacer()
                        Text("\(Int(parser.progress * 100))%")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    ProgressView(value: parser.progress).tint(.cyan)
                }
                .glassCard()
            }

            if let snapshot = parser.current {
                SnapshotView(snapshot: snapshot, language: language)
                HistoryView(history: parser.history, parser: parser, language: language)
            } else {
                InstructionsView(language: language)
            }
        }
        .onAppear { UIDevice.current.isBatteryMonitoringEnabled = true; updateBattery() }
        .onReceive(refresh) { _ in updateBattery() }
    }

    private func updateBattery() {
        batteryLevel = UIDevice.current.batteryLevel
        batteryState = UIDevice.current.batteryState
    }
}

private struct BatteryTopCard: View {
    let level: Float
    let state: UIDevice.BatteryState
    @ObservedObject var language: LanguageStore
    var body: some View {
        HStack(spacing: 18) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.1), lineWidth: 10)
                Circle().trim(from: 0, to: CGFloat(max(level, 0))).stroke(Color.cyan.gradient, style: StrokeStyle(lineWidth: 10, lineCap: .round)).rotationEffect(.degrees(-90))
                Text(level >= 0 ? "\(Int(level * 100))%" : "—").font(.title3.bold())
            }
            .frame(width: 92, height: 92)
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.text("charge", language: language.language)).font(.headline)
                Label(state == .charging || state == .full ? L10n.text("charging", language: language.language) : L10n.text("notCharging", language: language.language), systemImage: state == .charging || state == .full ? "bolt.fill" : "powerplug")
                    .font(.subheadline)
                    .foregroundStyle(state == .charging || state == .full ? .green : .secondary)
                Label(ProcessInfo.processInfo.isLowPowerModeEnabled ? L10n.text("on", language: language.language) : L10n.text("off", language: language.language), systemImage: "leaf.fill")
                    .font(.caption)
                    .foregroundStyle(ProcessInfo.processInfo.isLowPowerModeEnabled ? .yellow : .secondary)
            }
            Spacer()
        }
        .glassCard()
    }
}

private struct InstructionsView: View {
    @ObservedObject var language: LanguageStore
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(L10n.text("instructions", language: language.language), systemImage: "list.number")
                .font(.headline)
            InstructionRow(number: 1, text: L10n.text("step1", language: language.language))
            InstructionRow(number: 2, text: L10n.text("step2", language: language.language))
            InstructionRow(number: 3, text: L10n.text("step3", language: language.language))
            InstructionRow(number: 4, text: L10n.text("step4", language: language.language))
            InstructionRow(number: 5, text: L10n.text("step5", language: language.language))
        }
        .glassCard()
    }
}

private struct InstructionRow: View {
    let number: Int
    let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(number)").font(.caption.bold()).frame(width: 24, height: 24).background(Color.cyan.opacity(0.22), in: Circle()).foregroundStyle(.cyan)
            Text(text).font(.subheadline).foregroundStyle(.secondary)
            Spacer()
        }
    }
}

private struct SnapshotView: View {
    let snapshot: BatterySnapshot
    @ObservedObject var language: LanguageStore
    private var healthColor: Color {
        guard let health = snapshot.calculatedHealth else { return .gray }
        return health > 85 ? .green : health >= 75 ? .yellow : .red
    }
    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 18) {
                RingChart(value: snapshot.calculatedHealth ?? snapshot.maximumCapacityPercent ?? 0, color: healthColor)
                    .frame(width: 120, height: 120)
                VStack(alignment: .leading, spacing: 7) {
                    Text(L10n.text("health", language: language.language)).font(.headline)
                    Text(snapshot.calculatedHealth.map { String(format: "%.1f%%", $0) } ?? "—")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(healthColor)
                    if let official = snapshot.maximumCapacityPercent {
                        Text("\(L10n.text("official", language: language.language)): \(String(format: "%.0f%%", official))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }
            CapacityComparison(snapshot: snapshot, language: language)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                MetricTile(title: L10n.text("cycles", language: language.language), value: formatInt(snapshot.cycleCount))
                MetricTile(title: L10n.text("temperature", language: language.language), value: format(snapshot.temperatureCelsius, suffix: "°C"))
                MetricTile(title: L10n.text("voltage", language: language.language), value: format(snapshot.voltageMillivolts, suffix: " mV"))
                MetricTile(title: L10n.text("current", language: language.language), value: format(snapshot.averageCurrentMilliamps, suffix: " mA"))
            }
        }
        .glassCard()
    }

    private func format(_ value: Double?, suffix: String) -> String { value.map { String(format: "%.0f", $0) + suffix } ?? "—" }
    private func formatInt(_ value: Int?) -> String { value.map { String($0) } ?? "—" }
}

private struct CapacityComparison: View {
    let snapshot: BatterySnapshot
    @ObservedObject var language: LanguageStore
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.text("design", language: language.language)).font(.caption).foregroundStyle(.secondary)
            CapacityBar(value: snapshot.nominalChargeCapacity, max: snapshot.designCapacity, color: .cyan)
            HStack {
                Text(snapshot.nominalChargeCapacity.map { String(format: "%.0f mAh", $0) } ?? "—")
                Spacer()
                Text(snapshot.designCapacity.map { String(format: "%.0f mAh", $0) } ?? "—")
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
    }
}

private struct HistoryView: View {
    let history: [BatterySnapshot]
    @ObservedObject var parser: AnalyticsParser
    @ObservedObject var language: LanguageStore
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L10n.text("history", language: language.language)).font(.headline)
                Spacer()
                if !history.isEmpty { Button(L10n.text("clear", language: language.language)) { parser.clearHistory() }.font(.caption).foregroundStyle(.red) }
            }
            if history.isEmpty {
                Text(L10n.text("noHistory", language: language.language)).font(.subheadline).foregroundStyle(.secondary)
            } else {
                ForEach(Array(history.prefix(8).enumerated()), id: \.offset) { _, item in
                    HStack {
                        Image(systemName: "clock.arrow.circlepath").foregroundStyle(.cyan)
                        Text(item.checkedAt.formatted(date: .abbreviated, time: .shortened)).font(.caption)
                        Spacer()
                        Text(item.calculatedHealth.map { String(format: "%.1f%%", $0) } ?? "—").font(.caption.bold())
                        Text(item.cycleCount.map { String($0) } ?? "—").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 3)
                }
            }
        }
        .glassCard()
    }
}

private struct RingChart: View {
    let value: Double
    let color: Color
    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.08), lineWidth: 12)
            Circle().trim(from: 0, to: CGFloat(min(max(value / 100, 0), 1))).stroke(color.gradient, style: StrokeStyle(lineWidth: 12, lineCap: .round)).rotationEffect(.degrees(-90))
        }
    }
}

private struct MetricTile: View {
    let title: String
    let value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 5) { Text(title).font(.caption).foregroundStyle(.secondary); Text(value).font(.headline.monospacedDigit()) }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(11)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct CapacityBar: View {
    let value: Double?
    let max: Double?
    let color: Color
    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08))
                Capsule().fill(color.gradient).frame(width: proxy.size.width * CGFloat(min(Swift.max((value ?? 0) / (max ?? 1), 0), 1)))
            }
        }.frame(height: 8)
    }
}

private struct InfoCard<Content: View>: View {
    let icon: String
    let title: String
    let content: Content

    init(icon: String, title: String, @ViewBuilder content: () -> Content) {
        self.icon = icon
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: icon).font(.headline)
            content
        }
        .glassCard()
    }
}

private struct ValueRow: View {
    let label: String
    let value: String
    var body: some View { HStack { Text(label).foregroundStyle(.secondary); Spacer(); Text(value).fontWeight(.medium).multilineTextAlignment(.trailing) } .font(.subheadline) }
}

private struct StorageBar: View {
    let info: DeviceInfo
    @ObservedObject var language: LanguageStore
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    Capsule().fill(Color.cyan.gradient).frame(width: proxy.size.width * info.usedStorageRatio)
                }
            }.frame(height: 8)
            HStack { Text(info.storageUsed); Spacer(); Text(info.storageFree + " " + L10n.text("free", language: language.language)) }
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct GlassTabBar: View {
    @Binding var selectedTab: Int
    @ObservedObject var language: LanguageStore
    var body: some View {
        HStack(spacing: 8) {
            TabButton(index: 0, icon: "cpu", title: L10n.text("device", language: language.language), selectedTab: $selectedTab)
            TabButton(index: 1, icon: "battery.100percent", title: L10n.text("battery", language: language.language), selectedTab: $selectedTab)
        }
        .padding(7)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 23, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 23, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))
    }
}

private struct TabButton: View {
    let index: Int
    let icon: String
    let title: String
    @Binding var selectedTab: Int
    var body: some View {
        Button { withAnimation(.easeInOut(duration: 0.2)) { selectedTab = index } } label: {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .foregroundStyle(selectedTab == index ? .white : .secondary)
                .background(selectedTab == index ? Color.white.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        }.buttonStyle(.plain)
    }
}

struct DeviceInfo {
    enum Thermal {
        case normal, elevated, heating, critical
        func localized(_ language: LanguageStore.Language) -> String {
            switch self {
            case .normal: return L10n.text("normal", language: language)
            case .elevated: return L10n.text("elevated", language: language)
            case .heating: return L10n.text("heating", language: language)
            case .critical: return L10n.text("critical", language: language)
            }
        }
    }
    let identifier: String
    let modelName: String
    let systemVersion: String
    let build: String
    let ram: String
    let storageUsed: String
    let storageFree: String
    let usedStorageRatio: CGFloat
    let uptime: String
    let thermal: Thermal
    let lowPower: Bool

    static func current() -> DeviceInfo {
        UIDevice.current.isBatteryMonitoringEnabled = true
        var systemInfo = utsname()
        uname(&systemInfo)
        let identifier = withUnsafePointer(to: &systemInfo.machine) { pointer in
            pointer.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
        let names: [String: String] = [
            "iPhone11,2": "iPhone XS", "iPhone11,4": "iPhone XS Max", "iPhone11,6": "iPhone XS Max", "iPhone11,8": "iPhone XR",
            "iPhone12,1": "iPhone 11", "iPhone12,3": "iPhone 11 Pro", "iPhone12,5": "iPhone 11 Pro Max",
            "iPhone12,8": "iPhone SE (2nd generation)", "iPhone13,1": "iPhone 12 mini", "iPhone13,2": "iPhone 12",
            "iPhone13,3": "iPhone 12 Pro", "iPhone13,4": "iPhone 12 Pro Max", "iPhone14,2": "iPhone 13 Pro",
            "iPhone14,3": "iPhone 13 Pro Max", "iPhone14,4": "iPhone 13 mini", "iPhone14,5": "iPhone 13",
            "iPhone14,6": "iPhone SE (3rd generation)", "iPhone14,7": "iPhone 14", "iPhone14,8": "iPhone 14 Plus",
            "iPhone15,2": "iPhone 14 Pro", "iPhone15,3": "iPhone 14 Pro Max", "iPhone15,4": "iPhone 15",
            "iPhone15,5": "iPhone 15 Plus", "iPhone16,1": "iPhone 15 Pro", "iPhone16,2": "iPhone 15 Pro Max",
            "iPhone17,1": "iPhone 16 Pro", "iPhone17,2": "iPhone 16 Pro Max", "iPhone17,3": "iPhone 16",
            "iPhone17,4": "iPhone 16 Plus", "iPhone17,5": "iPhone 16e", "iPhone18,1": "iPhone 17",
            "iPhone18,2": "iPhone 17 Air", "iPhone18,3": "iPhone 17 Pro", "iPhone18,4": "iPhone 17 Pro Max"
        ]
        let modelName = names[identifier] ?? "iPhone (\(identifier))"
        let physicalMemory = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824
        let storage = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory())
        let total = (storage?[.systemSize] as? NSNumber)?.doubleValue ?? 1
        let free = (storage?[.systemFreeSize] as? NSNumber)?.doubleValue ?? 0
        let used = max(total - free, 0)
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        let uptimeSeconds = Int(ProcessInfo.processInfo.systemUptime)
        let days = uptimeSeconds / 86_400
        let hours = (uptimeSeconds % 86_400) / 3_600
        let minutes = (uptimeSeconds % 3_600) / 60
        let uptime = "\(days) д  \(hours) ч  \(minutes) мин"
        let thermal: Thermal
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: thermal = .normal
        case .fair: thermal = .elevated
        case .serious: thermal = .heating
        case .critical: thermal = .critical
        @unknown default: thermal = .elevated
        }
        return DeviceInfo(identifier: identifier, modelName: modelName, systemVersion: UIDevice.current.systemVersion,
                          build: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—",
                          ram: String(format: "%.1f GB", physicalMemory), storageUsed: formatter.string(fromByteCount: Int64(used)),
                          storageFree: formatter.string(fromByteCount: Int64(free)), usedStorageRatio: CGFloat(min(max(used / total, 0), 1)),
                          uptime: uptime, thermal: thermal, lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
    }
}

struct GlassBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.015, green: 0.02, blue: 0.055), Color(red: 0.025, green: 0.045, blue: 0.09)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(Color.cyan.opacity(0.17)).frame(width: 270).blur(radius: 70).offset(x: -150, y: -280)
            Circle().fill(Color.purple.opacity(0.17)).frame(width: 260).blur(radius: 80).offset(x: 160, y: 240)
            Circle().fill(Color.blue.opacity(0.11)).frame(width: 220).blur(radius: 70).offset(x: 100, y: -100)
        }
        .ignoresSafeArea()
    }
}

extension View {
    func glassCard() -> some View {
        self.padding(16)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))
    }
}