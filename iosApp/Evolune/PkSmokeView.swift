import EvoluneCore
import SwiftUI

struct PkSmokeView: View {
    @State private var summary = PkSmokeSummary.pending

    var body: some View {
        NavigationStack {
            List {
                Section("Status") {
                    LabeledContent("Interop", value: summary.status)
                    LabeledContent("Dose", value: summary.doseLabel)
                }
                Section("Sample E2 curve") {
                    LabeledContent("Points", value: summary.pointCount)
                    LabeledContent("Peak", value: summary.peakLabel)
                    LabeledContent("AUC", value: summary.aucLabel)
                    ForEach(summary.samples) { sample in
                        LabeledContent(sample.timeLabel, value: sample.concLabel)
                    }
                }
                Section {
                    Text("Values are SimulationEngine model estimates from EvoluneCore, not measured lab results.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Evolune")
        }
        .task {
            summary = PkSmokeRunner.runSyntheticImEv()
        }
    }
}

private struct PkSmokeSample: Identifiable {
    let id: Int
    let timeLabel: String
    let concLabel: String
}

private struct PkSmokeSummary {
    let status: String
    let doseLabel: String
    let pointCount: String
    let peakLabel: String
    let aucLabel: String
    let samples: [PkSmokeSample]

    static let pending = PkSmokeSummary(
        status: "Running Kotlin SimulationEngine…",
        doseLabel: "5 mg IM EV",
        pointCount: "—",
        peakLabel: "—",
        aucLabel: "—",
        samples: []
    )
}

private enum PkSmokeRunner {
    static func runSyntheticImEv() -> PkSmokeSummary {
        let dose = PkSwiftInteropKt.createPkDoseEvent(
            route: Route.injection,
            timeH: 0.0,
            doseMG: 5.0,
            ester: Ester.ev
        )
        let engine = SimulationEngine(
            events: [dose],
            bodyWeightKG: 60.0,
            startTimeH: -24.0,
            endTimeH: 24.0 * 14.0,
            numberOfSteps: 200,
            cancellationCheck: {}
        )
        let result = engine.run()
        let times = doublesFromKotlinList(result.timeH)
        let concs = doublesFromKotlinList(result.concPGmL)
        guard times.count == concs.count, !concs.isEmpty else {
            return PkSmokeSummary(
                status: "SimulationEngine returned an empty curve",
                doseLabel: "5 mg IM EV · 60 kg",
                pointCount: "0",
                peakLabel: "—",
                aucLabel: "—",
                samples: []
            )
        }

        let peak = concs.max() ?? 0
        let sampleIndexes = [0, concs.count / 4, concs.count / 2, (concs.count * 3) / 4, concs.count - 1]
        let samples = sampleIndexes.enumerated().map { offset, index in
            PkSmokeSample(
                id: offset,
                timeLabel: String(format: "t = %.1f h", times[index]),
                concLabel: String(format: "%.1f pg/mL", concs[index])
            )
        }
        let ok = peak > 0 && result.auc > 0
        return PkSmokeSummary(
            status: ok ? "Kotlin → Swift interop OK" : "SimulationEngine returned a non-positive curve",
            doseLabel: "5 mg IM EV · 60 kg",
            pointCount: "\(concs.count)",
            peakLabel: String(format: "%.1f pg/mL", peak),
            aucLabel: String(format: "%.1f pg·h/mL", result.auc),
            samples: samples
        )
    }
}

private func doublesFromKotlinList(_ list: Any) -> [Double] {
    guard let array = list as? NSArray else { return [] }
    var values: [Double] = []
    values.reserveCapacity(array.count)
    for item in array {
        if let boxed = item as? KotlinDouble {
            values.append(boxed.doubleValue)
        } else if let number = item as? NSNumber {
            values.append(number.doubleValue)
        } else if let value = item as? Double {
            values.append(value)
        }
    }
    return values
}

#Preview {
    PkSmokeView()
}
