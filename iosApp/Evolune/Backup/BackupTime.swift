import Foundation

enum BackupTime {
    static func isPersistableInstant(_ value: String) -> Bool {
        epochMillis(from: value) != nil
    }

    static func canonicalInstant(_ value: String) -> String? {
        guard let millis = epochMillis(from: value) else { return nil }
        return canonicalInstant(epochMillis: millis)
    }

    static func epochMillis(from value: String) -> Int64? {
        InstantCanonicalizer.epochMillis(value)
    }

    /// Java `Instant.ofEpochMilli(ms).toString()`.
    static func canonicalInstant(epochMillis: Int64) -> String {
        InstantCanonicalizer.format(epochMillis: epochMillis)
    }

    static func isCanonicalLocalTime(_ value: String) -> Bool {
        canonicalLocalTime(value) == value
    }

    static func canonicalLocalTime(_ value: String) -> String? {
        let parts = value.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2,
              parts[0].count == 2,
              parts[1].count == 2,
              let hour = Int(parts[0]),
              let minute = Int(parts[1]),
              (0...23).contains(hour),
              (0...59).contains(minute)
        else { return nil }
        return String(format: "%02d:%02d", hour, minute)
    }

    static func isValidLocalDate(_ value: String) -> Bool {
        let parts = value.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
        else { return false }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        guard let date = calendar.date(from: components) else { return false }
        let resolved = calendar.dateComponents([.year, .month, .day], from: date)
        return resolved.year == year && resolved.month == month && resolved.day == day
    }

    static func isValidZoneId(_ value: String) -> Bool {
        TimeZone(identifier: value) != nil
    }

    static func isCanonicalUuid(_ value: String) -> Bool {
        guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let uuid = UUID(uuidString: value)
        else { return false }
        return uuid.uuidString.lowercased() == value
    }
}

/// Millisecond-precision ISO-8601 matching Java `Instant.parse` + persistable check.
private enum InstantCanonicalizer {
    static func epochMillis(_ value: String) -> Int64? {
        let pattern = #"^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(?:\.(\d{1,9}))?(Z|[+-]\d{2}:\d{2}(?::\d{2})?)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: value, range: NSRange(value.startIndex..., in: value))
        else { return nil }

        func group(_ index: Int) -> String? {
            let range = match.range(at: index)
            guard range.location != NSNotFound, let swift = Range(range, in: value) else { return nil }
            return String(value[swift])
        }

        guard let year = Int(group(1) ?? ""),
              let month = Int(group(2) ?? ""),
              let day = Int(group(3) ?? ""),
              let hour = Int(group(4) ?? ""),
              let minute = Int(group(5) ?? ""),
              let second = Int(group(6) ?? ""),
              let zone = group(8)
        else { return nil }

        var millis = 0
        if let fraction = group(7) {
            if fraction.count > 3 && fraction.dropFirst(3).contains(where: { $0 != "0" }) {
                return nil
            }
            let padded = fraction + String(repeating: "0", count: max(0, 3 - fraction.count))
            millis = Int(padded.prefix(3)) ?? 0
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        components.minute = minute
        components.second = second
        guard let utcGuess = calendar.date(from: components) else { return nil }
        let resolved = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: utcGuess)
        guard resolved.year == year, resolved.month == month, resolved.day == day,
              resolved.hour == hour, resolved.minute == minute, resolved.second == second
        else { return nil }

        var date = utcGuess
        if zone != "Z" {
            let sign = zone.hasPrefix("-") ? -1 : 1
            let body = zone.dropFirst()
            let parts = body.split(separator: ":")
            guard parts.count >= 2, let zh = Int(parts[0]), let zm = Int(parts[1]) else { return nil }
            let zs = parts.count == 3 ? (Int(parts[2]) ?? 0) : 0
            date = date.addingTimeInterval(TimeInterval(-sign * (zh * 3600 + zm * 60 + zs)))
        }
        let epoch = Int64((date.timeIntervalSince1970 * 1000.0).rounded()) + Int64(millis)
        return epoch
    }

    static func format(epochMillis: Int64) -> String {
        var seconds = epochMillis / 1000
        var millis = Int(epochMillis % 1000)
        if millis < 0 {
            seconds -= 1
            millis += 1000
        }
        let date = Date(timeIntervalSince1970: TimeInterval(seconds))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let base = String(
            format: "%04d-%02d-%02dT%02d:%02d:%02d",
            c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0, c.second ?? 0
        )
        if millis == 0 {
            return base + "Z"
        }
        return base + String(format: ".%03dZ", millis)
    }
}
