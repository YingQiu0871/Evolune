import EvoluneCore
import Foundation

enum KotlinBridge {
    static func doubles(from list: Any) -> [Double] {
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

    static func extrasMap(_ extras: [String: Double]) -> [DoseEvent.ExtraKey: KotlinDouble] {
        var mapped: [DoseEvent.ExtraKey: KotlinDouble] = [:]
        for (wire, value) in extras {
            guard let key = SharedPkMapping.extraKey(from: wire) else { continue }
            mapped[key] = KotlinDouble(double: value)
        }
        return mapped
    }

    static func extraValue(_ extras: [DoseEvent.ExtraKey: KotlinDouble], key: DoseEvent.ExtraKey) -> Double? {
        extras[key]?.doubleValue
    }
}
