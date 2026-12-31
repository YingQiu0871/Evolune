import SwiftUI

@main
struct EvoluneApp: App {
    @StateObject private var session: AppSession

    init() {
        let liveSession: AppSession
        do {
            liveSession = try AppSession.live()
        } catch {
            let store = try! EvoluneLocalStore.inMemory()
            liveSession = AppSession(store: store, reminders: UserNotificationReminderScheduler())
        }
        _session = StateObject(wrappedValue: liveSession)
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(session)
                .preferredColorScheme(session.colorScheme)
                .task {
                    await session.rescheduleReminders()
                }
        }
    }
}
