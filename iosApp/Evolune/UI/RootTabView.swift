import SwiftUI

struct RootTabView: View {
    @EnvironmentObject private var session: AppSession

    var body: some View {
        TabView {
            RecordsView()
                .tabItem { Label("记录", systemImage: "list.bullet.clipboard") }
            PkCurveView()
                .tabItem { Label("趋势", systemImage: "chart.xyaxis.line") }
            PlansView()
                .tabItem { Label("计划", systemImage: "calendar") }
            LabsView()
                .tabItem { Label("化验", systemImage: "cross.vial") }
            SettingsView()
                .tabItem { Label("设置", systemImage: "gearshape") }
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
