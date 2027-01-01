import SwiftUI

@main
struct EvoluneApp: App {
    @StateObject private var launch = AppLaunchState()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            switch launch.phase {
            case .ready(let session):
                RootTabView()
                    .environmentObject(session)
                    .preferredColorScheme(session.colorScheme)
                    .task {
                        #if DEBUG
                        ScreenshotSeed.applyIfNeeded(to: session)
                        #endif
                        await session.rescheduleReminders()
                    }
                    .onChange(of: scenePhase) { _, phase in
                        guard phase == .active else { return }
                        Task { await session.rescheduleReminders() }
                    }
            case .failed(let message):
                StorageErrorView(message: message) {
                    launch.retry()
                }
            }
        }
    }
}

@MainActor
final class AppLaunchState: ObservableObject {
    enum Phase {
        case ready(AppSession)
        case failed(String)
    }

    @Published private(set) var phase: Phase

    init() {
        phase = Self.openLiveSession()
    }

    func retry() {
        phase = Self.openLiveSession()
    }

    private static func openLiveSession() -> Phase {
        do {
            return .ready(try AppSession.live())
        } catch {
            return .failed("无法打开本地用药数据库。记录不会被保存到临时存储。请重试，或检查设备存储空间。")
        }
    }
}

struct StorageErrorView: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Text("无法打开本地数据")
                .font(.title2.weight(.semibold))
            Text(message)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button("重试", action: retry)
                .buttonStyle(.borderedProminent)
        }
        .padding(24)
    }
}
