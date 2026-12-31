import EvoluneCore
import Foundation

/// Slice 4 mapping seam: local records → `:shared-pk` types. No SimulationEngine calls here.
enum SharedPkMapping {
    static func route(from wire: String) -> Route? {
        switch wire {
        case "INJECTION": return .injection
        case "ORAL": return .oral
        case "SUBLINGUAL": return .sublingual
        case "GEL": return .gel
        case "PATCH_APPLY": return .patchApply
        case "PATCH_REMOVE": return .patchRemove
        case "ANTIANDROGEN": return .antiandrogen
        default: return nil
        }
    }

    static func ester(from wire: String) -> Ester? {
        switch wire {
        case "E2": return .e2
        case "EB": return .eb
        case "EV": return .ev
        case "EC": return .ec
        case "EN": return .en
        default: return nil
        }
    }

    static func extraKey(from wire: String) -> DoseEvent.ExtraKey? {
        switch wire {
        case "CONCENTRATION_MG_ML": return .concentrationMgMl
        case "AREA_CM2": return .areaCm2
        case "RELEASE_RATE_UG_PER_DAY": return .releaseRateUgPerDay
        case "SUBLINGUAL_THETA": return .sublingualTheta
        case "SUBLINGUAL_TIER": return .sublingualTier
        case "ANTI_ANDROGEN_TYPE": return .antiAndrogenType
        default: return nil
        }
    }

    /// Builds a PK dose using the Slice 2 factory, then copies extras onto a full `DoseEvent`.
    /// `timeH` is the Room/legacy absolute hour value (`epochMillis / 3_600_000`).
    static func pkDoseEvent(from event: LocalDoseEvent) -> DoseEvent? {
        guard event.status == "RECORDED",
              let route = route(from: event.route),
              let ester = ester(from: event.ester)
        else {
            return nil
        }
        let base = PkSwiftInteropKt.createPkDoseEvent(
            route: route,
            timeH: event.timeH,
            doseMG: event.doseMG,
            ester: ester
        )
        let extras = KotlinBridge.extrasMap(event.extras)
        if extras.isEmpty {
            return base
        }
        return base.doCopy(
            id: base.id,
            route: base.route,
            timeH: base.timeH,
            doseMG: base.doseMG,
            ester: base.ester,
            extras: extras
        )
    }

    static func epochMillisToTimeH(_ epochMillis: Int64) -> Double {
        Double(epochMillis) / 3_600_000.0
    }

    static func timeHToEpochMillis(_ timeH: Double) -> Int64 {
        Int64((timeH * 3_600_000.0).rounded())
    }

    static func e2Lab(from lab: LocalLabResult) -> E2LabResult? {
        let unit: E2LabUnit
        switch lab.unit {
        case "PG_PER_ML": unit = .pgPerMl
        case "PMOL_PER_L": unit = .pmolPerL
        default: return nil
        }
        return E2LabResult(
            id: lab.id,
            timeH: epochMillisToTimeH(lab.measuredAtEpochMillis),
            value: lab.value,
            unit: unit
        )
    }
}
