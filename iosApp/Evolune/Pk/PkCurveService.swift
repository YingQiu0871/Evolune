import EvoluneCore
import Foundation

enum PkTimeWindow: Int, CaseIterable, Identifiable {
    case days7 = 7
    case days30 = 30
    case days90 = 90

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .days7: return "7天"
        case .days30: return "30天"
        case .days90: return "90天"
        }
    }
}

struct PkCurvePoint: Identifiable, Equatable {
    var id: Double { timeH }
    var timeH: Double
    var date: Date
    var concentration: Double
}

struct PkCurveSnapshot: Equatable {
    var e2Points: [PkCurvePoint]
    var cpaPoints: [PkCurvePoint]
    var currentE2PgMl: Double?
    var currentCpaNgMl: Double?
    var calibrationScale: Double
    var calibrationLabCount: Int
    var calibrated: Bool
    var emptyReason: String?
}

/// Display-layer PK curves. `SimulationEngine` math is never modified; calibration only
/// multiplies the already-computed E2 series when the user turns the setting on.
enum PkCurveService {
    static func snapshot(
        events: [LocalDoseEvent],
        labs: [LocalLabResult],
        settings: LocalSettings,
        window: PkTimeWindow,
        now: Date = Date()
    ) -> PkCurveSnapshot {
        let nowH = SharedPkMapping.epochMillisToTimeH(Int64((now.timeIntervalSince1970 * 1000.0).rounded()))
        // Keep a short forecast so a just-recorded IM dose is visible on the chart.
        let forecastH = min(Double(window.rawValue) * 8.0, 14.0 * 24.0)
        let startH = nowH - Double(window.rawValue) * 24.0
        let endH = nowH + forecastH
        let pkEvents = events.compactMap(SharedPkMapping.pkDoseEvent(from:)).sorted { $0.timeH < $1.timeH }
        let e2Events = pkEvents.filter { $0.route != .antiandrogen }
        let cpaEvents = pkEvents.filter { event in
            event.route == .antiandrogen && KotlinBridge.extraValue(event.extras, key: .antiAndrogenType) == 0.0
        }

        guard !e2Events.isEmpty || (settings.showCpaCurve && !cpaEvents.isEmpty) else {
            return PkCurveSnapshot(
                e2Points: [],
                cpaPoints: [],
                currentE2PgMl: nil,
                currentCpaNgMl: nil,
                calibrationScale: 1.0,
                calibrationLabCount: 0,
                calibrated: false,
                emptyReason: "还没有可用于估算的用药记录。"
            )
        }

        let steps = max(window.rawValue * 8, 64)
        var e2Points: [PkCurvePoint] = []
        var currentE2: Double?
        var scale = 1.0
        var labCount = 0
        var calibrated = false

        if !e2Events.isEmpty {
            let engine = SimulationEngine(
                events: e2Events,
                bodyWeightKG: settings.bodyWeightKg,
                startTimeH: startH,
                endTimeH: endH,
                numberOfSteps: Int32(steps),
                cancellationCheck: {}
            )
            let result = engine.run()
            let times = KotlinBridge.doubles(from: result.timeH)
            var concs = KotlinBridge.doubles(from: result.concPGmL)

            if settings.calibrateE2Curve {
                let calibration = fitCalibration(
                    events: e2Events,
                    labs: labs,
                    bodyWeightKg: settings.bodyWeightKg
                )
                scale = calibration.scale
                labCount = Int(calibration.labCount)
                calibrated = labCount > 0 && scale != 1.0
                concs = concs.map { $0 * scale }
            }

            e2Points = zip(times, concs).map { timeH, conc in
                PkCurvePoint(timeH: timeH, date: date(fromTimeH: timeH), concentration: conc)
            }
            currentE2 = evaluateE2(events: e2Events, bodyWeightKg: settings.bodyWeightKg, at: nowH).map { $0 * scale }
        }

        var cpaPoints: [PkCurvePoint] = []
        var currentCpa: Double?
        if settings.showCpaCurve, !cpaEvents.isEmpty {
            let series = CpaSimulator.shared.simulate(
                events: cpaEvents,
                bodyWeightKG: settings.bodyWeightKg,
                startTimeH: startH,
                endTimeH: endH,
                numberOfSteps: Int32(steps),
                cancellationCheck: {}
            )
            let times = KotlinBridge.doubles(from: series.timeH)
            let concs = KotlinBridge.doubles(from: series.concNgMl)
            cpaPoints = zip(times, concs).map { timeH, conc in
                PkCurvePoint(timeH: timeH, date: date(fromTimeH: timeH), concentration: conc)
            }
            currentCpa = evaluateCpa(events: cpaEvents, bodyWeightKg: settings.bodyWeightKg, at: nowH)
        }

        return PkCurveSnapshot(
            e2Points: e2Points,
            cpaPoints: cpaPoints,
            currentE2PgMl: currentE2,
            currentCpaNgMl: currentCpa,
            calibrationScale: scale,
            calibrationLabCount: labCount,
            calibrated: calibrated,
            emptyReason: e2Points.isEmpty && cpaPoints.isEmpty ? "当前时间窗内没有可绘制的曲线。" : nil
        )
    }

    /// Fits the personal amplitude from the full recorded history, matching Android
    /// `E2CurveCalibrationCalculator`. The uncalibrated `SimulationEngine` is probed at each
    /// lab draw; only the displayed series is scaled afterwards.
    static func fitCalibration(
        events: [DoseEvent],
        labs: [LocalLabResult],
        bodyWeightKg: Double
    ) -> E2Calibration {
        let e2Labs = labs.compactMap(SharedPkMapping.e2Lab(from:))
        if e2Labs.isEmpty || events.isEmpty {
            return E2Calibration.companion.NONE
        }
        let points = E2Calibrator.shared.points(labs: e2Labs) { timeH in
            let predicted = SimulationEngine(
                events: events,
                bodyWeightKG: bodyWeightKg,
                startTimeH: timeH.doubleValue,
                endTimeH: timeH.doubleValue + 1.0,
                numberOfSteps: 2,
                cancellationCheck: {}
            ).run().concPGmL
            return KotlinBridge.doubles(from: predicted).first.map { KotlinDouble(double: $0) }
        }
        return E2Calibrator.shared.fit(points: points)
    }

    /// Evaluates the uncalibrated model at `hour`, independent of chart sampling.
    static func evaluateE2(events: [DoseEvent], bodyWeightKg: Double, at hour: Double) -> Double? {
        let predicted = SimulationEngine(
            events: events,
            bodyWeightKG: bodyWeightKg,
            startTimeH: hour,
            endTimeH: hour + 1.0,
            numberOfSteps: 2,
            cancellationCheck: {}
        ).run().concPGmL
        return KotlinBridge.doubles(from: predicted).first
    }

    static func evaluateCpa(events: [DoseEvent], bodyWeightKg: Double, at hour: Double) -> Double? {
        let series = CpaSimulator.shared.simulate(
            events: events,
            bodyWeightKG: bodyWeightKg,
            startTimeH: hour,
            endTimeH: hour + 1.0,
            numberOfSteps: 2,
            cancellationCheck: {}
        )
        return KotlinBridge.doubles(from: series.concNgMl).first
    }

    static func interpolate(times: [Double], values: [Double], at hour: Double) -> Double? {
        guard times.count == values.count, let first = times.first, let last = times.last else { return nil }
        if hour <= first { return values.first }
        if hour >= last { return values.last }
        var low = 0
        var high = times.count - 1
        while high - low > 1 {
            let mid = (low + high) / 2
            if times[mid] == hour { return values[mid] }
            if times[mid] < hour { low = mid } else { high = mid }
        }
        let t0 = times[low]
        let t1 = times[high]
        if t1 <= t0 { return values[low] }
        let ratio = (hour - t0) / (t1 - t0)
        return values[low] + (values[high] - values[low]) * ratio
    }

    private static func date(fromTimeH timeH: Double) -> Date {
        Date(timeIntervalSince1970: timeH * 3600.0)
    }
}
