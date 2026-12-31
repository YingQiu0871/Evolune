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

    /// Matches Android `EvoluneBackupCodec.isValidZoneId` / Java `ZoneId.of`.
    static func isValidZoneId(_ value: String) -> Bool {
        JavaZoneId.isValid(value)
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

/// Java `ZoneId.of` acceptance used by the Android backup codec.
private enum JavaZoneId {
    static func isValid(_ zoneId: String) -> Bool {
        if zoneId == "Z" { return true }
        if zoneId.hasPrefix("+") || zoneId.hasPrefix("-") {
            return isOffset(zoneId)
        }
        if zoneId.hasPrefix("UTC") || zoneId.hasPrefix("GMT") {
            return prefixed(zoneId, prefixLength: 3)
        }
        if zoneId.hasPrefix("UT") {
            return prefixed(zoneId, prefixLength: 2)
        }
        return isRegion(zoneId)
    }

    private static func prefixed(_ zoneId: String, prefixLength: Int) -> Bool {
        if zoneId.count == prefixLength {
            return isRegion(zoneId)
        }
        let remainder = String(zoneId.dropFirst(prefixLength))
        guard remainder.hasPrefix("+") || remainder.hasPrefix("-") else { return false }
        return isOffset(remainder)
    }

    /// Java `ZoneOffset.of` formats only.
    private static func isOffset(_ offsetId: String) -> Bool {
        if offsetId == "Z" { return true }
        guard let first = offsetId.first, first == "+" || first == "-" else { return false }
        let body = String(offsetId.dropFirst())
        let hour: Int
        let minute: Int
        let second: Int
        switch body.count {
        case 1, 2:
            guard body.allSatisfy(\.isNumber), let parsed = Int(body) else { return false }
            hour = parsed; minute = 0; second = 0
        case 4:
            guard body.allSatisfy(\.isNumber),
                  let parsedHour = Int(body.prefix(2)),
                  let parsedMinute = Int(body.suffix(2))
            else { return false }
            hour = parsedHour; minute = parsedMinute; second = 0
        case 5:
            let parts = body.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count == 2, parts[0].count == 2, parts[1].count == 2,
                  let parsedHour = Int(parts[0]), let parsedMinute = Int(parts[1])
            else { return false }
            hour = parsedHour; minute = parsedMinute; second = 0
        case 6:
            guard body.allSatisfy(\.isNumber),
                  let parsedHour = Int(body.prefix(2)),
                  let parsedMinute = Int(body.dropFirst(2).prefix(2)),
                  let parsedSecond = Int(body.suffix(2))
            else { return false }
            hour = parsedHour; minute = parsedMinute; second = parsedSecond
        case 8:
            let parts = body.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count == 3, parts[0].count == 2, parts[1].count == 2, parts[2].count == 2,
                  let parsedHour = Int(parts[0]), let parsedMinute = Int(parts[1]), let parsedSecond = Int(parts[2])
            else { return false }
            hour = parsedHour; minute = parsedMinute; second = parsedSecond
        default:
            return false
        }
        if hour > 18 || minute > 59 || second > 59 { return false }
        if hour == 18 && (minute != 0 || second != 0) { return false }
        return true
    }

    private static func isRegion(_ zoneId: String) -> Bool {
        guard zoneId.count >= 2, let first = zoneId.first, first.isLetter else { return false }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "/~_+-"))
        guard zoneId.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return false }
        // TimeZone(identifier:) also resolves Apple abbreviations such as PST.
        // Android ZoneId.of rejects those, so require a canonical known identifier.
        return TimeZone.knownTimeZoneIdentifiers.contains(zoneId)
    }
}
