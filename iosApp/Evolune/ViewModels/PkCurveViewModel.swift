import Combine
import Foundation

@MainActor
final class PkCurveViewModel: ObservableObject {
    private let session: AppSession

    @Published var window: PkTimeWindow = .days7
    @Published private(set) var snapshot = PkCurveSnapshot(
        e2Points: [],
        cpaPoints: [],
        currentE2PgMl: nil,
        currentCpaNgMl: nil,
        calibrationScale: 1.0,
        calibrationLabCount: 0,
        calibrated: false,
        emptyReason: nil
    )

    init(session: AppSession) {
        self.session = session
    }

    var calibrateEnabled: Bool { session.settings.calibrateE2Curve }

    func refresh(now: Date = Date()) {
        snapshot = PkCurveService.snapshot(
            events: session.events,
            labs: session.settings.calibrateE2Curve ? session.labs : [],
            settings: session.settings,
            window: window,
            now: now
        )
    }

    func setWindow(_ window: PkTimeWindow) {
        self.window = window
        refresh()
    }

    func setCalibrationDisplay(_ enabled: Bool) {
        var settings = session.settings
        settings.calibrateE2Curve = enabled
        session.saveSettings(settings)
        refresh()
    }
}
