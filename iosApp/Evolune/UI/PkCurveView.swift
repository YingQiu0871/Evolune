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
                    GroupedCard {
                        VStack(alignment: .leading, spacing: 12) {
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
                        }
                    }

                    if let current = model.snapshot.currentE2PgMl {
                        GroupedCard {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("当前估算 E2")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Text(String(format: "%.2f pg/mL", current))
                                    .font(.title.weight(.semibold))
                                    .monospacedDigit()
                            }
                        }
                    }
                    if session.settings.showCpaCurve, let current = model.snapshot.currentCpaNgMl {
                        GroupedCard {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("当前估算 CPA")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Text(String(format: "%.2f ng/mL", current))
                                    .font(.title3.weight(.semibold))
                                    .monospacedDigit()
                            }
                        }
                    }

                    GroupedCard {
                        VStack(alignment: .leading, spacing: 8) {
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
                            }
                        }
                    }

                    if model.snapshot.emptyReason == nil {
                        if !model.snapshot.e2Points.isEmpty {
                            GroupedCard {
                                VStack(alignment: .leading, spacing: 12) {
                                    HStack(alignment: .firstTextBaseline) {
                                        Text("E2")
                                            .font(.headline)
                                        Spacer()
                                        Text("pg/mL")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    concentrationChart(
                                        points: model.snapshot.e2Points,
                                        yTitle: "E2",
                                        color: Color.accentColor
                                    )
                                    .frame(height: 240)
                                }
                            }
                        }
                        if !model.snapshot.cpaPoints.isEmpty {
                            GroupedCard {
                                VStack(alignment: .leading, spacing: 12) {
                                    HStack(alignment: .firstTextBaseline) {
                                        Text("CPA")
                                            .font(.headline)
                                        Spacer()
                                        Text("ng/mL")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    concentrationChart(
                                        points: model.snapshot.cpaPoints,
                                        yTitle: "CPA",
                                        color: .orange
                                    )
                                    .frame(height: 200)
                                    Text("CPA 曲线为单室模型估算，会低估单次峰值。")
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("PK 趋势")
            .onAppear { model.refresh() }
            .onChange(of: session.events) { _, _ in model.refresh() }
            .onChange(of: session.labs) { _, _ in model.refresh() }
            .onChange(of: session.settings) { _, _ in model.refresh() }
        }
    }

    private func concentrationChart(
        points: [PkCurvePoint],
        yTitle: String,
        color: Color
    ) -> some View {
        Chart(points) { point in
            LineMark(
                x: .value("时间", point.date),
                y: .value(yTitle, point.concentration)
            )
            .foregroundStyle(color)
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { value in
                AxisGridLine()
                AxisTick()
                AxisValueLabel {
                    if let date = value.as(Date.self) {
                        Text(DisplayFormat.chartDay(date))
                            .font(.caption2)
                            .monospacedDigit()
                            .fixedSize()
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let number = value.as(Double.self) {
                        Text(Self.axisConcentration(number))
                            .font(.caption2)
                            .monospacedDigit()
                    }
                }
            }
        }
    }

    private static func axisConcentration(_ value: Double) -> String {
        if abs(value) >= 100 {
            return String(format: "%.0f", value)
        }
        if abs(value) >= 10 {
            return String(format: "%.1f", value)
        }
        return String(format: "%.2f", value)
    }
}
