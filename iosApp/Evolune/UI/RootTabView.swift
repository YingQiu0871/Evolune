import SwiftUI

enum RootTab: String, CaseIterable, Identifiable, Hashable {
    case records
    case trend
    case plans
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .records: return "记录"
        case .trend: return "趋势"
        case .plans: return "计划"
        case .settings: return "设置"
        }
    }

    var systemImage: String {
        switch self {
        case .records: return "list.bullet.clipboard"
        case .trend: return "chart.xyaxis.line"
        case .plans: return "calendar"
        case .settings: return "gearshape"
        }
    }
}

struct RootTabView: View {
    @EnvironmentObject private var session: AppSession

    var body: some View {
        TabView {
            RecordsView()
                .tabItem { Label(RootTab.records.title, systemImage: RootTab.records.systemImage) }
            PkCurveView()
                .tabItem { Label(RootTab.trend.title, systemImage: RootTab.trend.systemImage) }
            PlansView()
                .tabItem { Label(RootTab.plans.title, systemImage: RootTab.plans.systemImage) }
            SettingsView()
                .tabItem { Label(RootTab.settings.title, systemImage: RootTab.settings.systemImage) }
        }
        .alert("出错了", isPresented: Binding(
            get: { session.lastError != nil },
            set: { if !$0 { session.lastError = nil } }
        )) {
            Button("好", role: .cancel) { session.lastError = nil }
        } message: {
            Text(session.lastError ?? "")
        }
    }
}
