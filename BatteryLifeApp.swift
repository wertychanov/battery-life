import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class AppModel: ObservableObject {
    @Published var pendingFileURL: URL?
    @Published var fileError: String?

    func receiveFile(_ url: URL) {
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
        do {
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard values.isRegularFile == true else { throw CocoaError(.fileReadUnsupportedScheme) }
            if let size = values.fileSize, size > AnalyticsParser.maximumFileSize {
                fileError = "tooLarge"
                return
            }
            let destination = FileManager.default.temporaryDirectory
                .appendingPathComponent("BatteryLife-\(UUID().uuidString)-\(url.lastPathComponent)")
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.copyItem(at: url, to: destination)
            pendingFileURL = destination
        } catch {
            fileError = "parseError"
        }
    }
}

@main
struct BatteryLifeApp: App {
    @StateObject private var language = LanguageStore()
    @StateObject private var model = AppModel()
    @State private var showSplash = true
    @State private var integrityOK = SecurityGuard.shared.validateRuntime()

    var body: some Scene {
        WindowGroup {
            ZStack {
                if !integrityOK {
                    IntegrityFailureView(language: language)
                } else if showSplash {
                    SplashView(language: language)
                        .transition(.opacity)
                } else {
                    ContentView(model: model, language: language)
                        .transition(.opacity)
                }
            }
            .preferredColorScheme(.dark)
            .onAppear {
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 1_200_000_000)
                    withAnimation(.easeInOut(duration: 0.35)) { showSplash = false }
                }
            }
            .onOpenURL { url in model.receiveFile(url) }
        }
    }
}

private struct SplashView: View {
    @ObservedObject var language: LanguageStore
    @State private var pulse = false

    var body: some View {
        ZStack {
            GlassBackground()
            VStack(spacing: 18) {
                Image(systemName: "battery.100percent.bolt")
                    .font(.system(size: 66, weight: .semibold))
                    .foregroundStyle(.cyan, .white)
                    .scaleEffect(pulse ? 1.08 : 0.92)
                    .shadow(color: .cyan.opacity(0.55), radius: 24)
                Text("Battery Life")
                    .font(.system(size: 31, weight: .bold, design: .rounded))
                AuthorCapsule()
            }
        }
        .ignoresSafeArea()
        .onAppear {
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}

private struct IntegrityFailureView: View {
    @ObservedObject var language: LanguageStore
    var body: some View {
        ZStack {
            GlassBackground()
            VStack(spacing: 16) {
                Image(systemName: "lock.trianglebadge.exclamationmark.fill")
                    .font(.system(size: 54))
                    .foregroundStyle(.red)
                Text(L10n.text("integrity", language: language.language))
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
                Text("Battery Life")
                    .foregroundStyle(.secondary)
            }
            .padding(32)
            .glassCard()
            .padding(24)
        }
        .ignoresSafeArea()
    }
}
