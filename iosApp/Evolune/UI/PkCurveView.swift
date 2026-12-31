import Charts
import SwiftUI

struct PkCurveView: View {
    @EnvironmentObject private var session: AppSession
    @State private var model: PkCurveViewModel?

    var body: some View {
        Group {
            if let model {
                PkCurveScreen(model: model)
            } else {
                ProgressView()
            }
        }
        .onAppear {
            if model == nil {
                model = PkCurveViewModel(session: session)
            }
            model?.refresh()
        }
    }
}

private struct PkCurveScreen: View {
    @EnvironmentObject private var session: AppSession
    @ObservedObject var model: PkCurveViewModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Picker("时间窗", selection: Binding(
                        get: { model.window },
                        set: { model.setWindow($0) }
                    )) {
                        ForEach(PkTimeWindow.allCases) { window in
                            Text(window.title).tag(window)
                        }
                    }
                    .pickerStyle(.segmented)

                    Toggle("按化验校准 E2 曲线", isOn: Binding(
                        get: { model.calibrateEnabled },
                        set: { model.setCalibrationDisplay($0) }
                    ))

                    if let current = model.snapshot.currentE2PgMl {
                        LabeledContent("当前估算 E2", value: String(format: "%.2f pg/mL", current))
                            .font(.title3.weight(.semibold))
                    }
                    if session.settings.showCpaCurve, let current = model.snapshot.currentCpaNgMl {
                        LabeledContent("当前估算 CPA", value: String(format: "%.2f ng/mL", current))
                    }

                    if model.snapshot.calibrated {
                        Text(String(format: "已按化验做幅度校准（×%.2f，%d 条可比化验）。校准后仍是模型估算，不是实测浓度。", model.snapshot.calibrationScale, model.snapshot.calibrationLabCount))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("曲线来自 SimulationEngine 模型估算，不是实测浓度。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    if let reason = model.snapshot.emptyReason {
                        Text(reason).foregroundStyle(.secondary)
                    } else {
                        if !model.snapshot.e2Points.isEmpty {
                            Text("E2").font(.headline)
                            Chart(model.snapshot.e2Points) { point in
                                LineMark(
                                    x: .value("时间", point.date),
                                    y: .value("E2", point.concentration)
                                )
                                .foregroundStyle(Color.accentColor)
                            }
                            .chartYAxisLabel("pg/mL")
                            .frame(height: 240)
                        }
                        if !model.snapshot.cpaPoints.isEmpty {
                            Text("CPA").font(.headline)
                            Chart(model.snapshot.cpaPoints) { point in
                                LineMark(
                                    x: .value("时间", point.date),
                                    y: .value("CPA", point.concentration)
                                )
                                .foregroundStyle(.orange)
                            }
                            .chartYAxisLabel("ng/mL")
                            .frame(height: 200)
                            Text("CPA 曲线为单室模型估算，会低估单次峰值。")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("PK 趋势")
            .onAppear { model.refresh() }
            .onChange(of: session.events) { _, _ in model.refresh() }
            .onChange(of: session.labs) { _, _ in model.refresh() }
            .onChange(of: session.settings) { _, _ in model.refresh() }
        }
    }
}
