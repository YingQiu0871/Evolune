import Foundation

enum DisplayFormat {
    static let routes: [(wire: String, title: String)] = [
        ("INJECTION", "注射"),
        ("ORAL", "口服"),
        ("SUBLINGUAL", "舌下"),
        ("GEL", "凝胶"),
        ("PATCH_APPLY", "贴片贴上"),
        ("PATCH_REMOVE", "贴片揭下"),
        ("ANTIANDROGEN", "抗雄药物")
    ]

    static let esters: [(wire: String, title: String)] = [
        ("E2", "雌二醇"),
        ("EB", "苯甲酸雌二醇"),
        ("EV", "戊酸雌二醇"),
        ("EC", "环戊丙酸雌二醇"),
        ("EN", "庚酸雌二醇")
    ]

    static let scheduleTypes: [(wire: String, title: String)] = [
        ("DAILY", "每天"),
        ("WEEKLY", "每周"),
        ("CUSTOM", "间隔天数")
    ]

    static let labUnits: [(wire: String, title: String)] = [
        ("PG_PER_ML", "pg/mL"),
        ("PMOL_PER_L", "pmol/L"),
        ("NG_PER_DL", "ng/dL"),
        ("NMOL_PER_L", "nmol/L")
    ]

    static let antiAndrogens: [(code: Double, title: String)] = [
        (0, "醋酸环丙孕酮"),
        (1, "醋酸甲羟孕酮"),
        (2, "比卡鲁胺"),
        (3, "螺内酯")
    ]

    static let weekdays: [(java: Int, title: String)] = [
        (1, "周一"), (2, "周二"), (3, "周三"), (4, "周四"),
        (5, "周五"), (6, "周六"), (7, "周日")
    ]

    static let doseUnit = "mg"
    static let weightUnit = "kg"
    static let maxBodyWeightKg = 300.0

    static func routeTitle(_ wire: String) -> String {
        routes.first(where: { $0.wire == wire })?.title ?? wire
    }

    static func esterTitle(_ wire: String) -> String {
        esters.first(where: { $0.wire == wire })?.title ?? wire
    }

    static func labUnitTitle(_ wire: String) -> String {
        labUnits.first(where: { $0.wire == wire })?.title ?? wire
    }

    static func antiAndrogenTitle(_ code: Double?) -> String {
        let value = (code ?? 0).rounded()
        return antiAndrogens.first(where: { $0.code == value })?.title ?? antiAndrogens[0].title
    }

    /// Antiandrogen rows store an estradiol ester placeholder; show the selected compound instead.
    static func compoundTitle(route: String, ester: String, extras: [String: Double]) -> String {
        if route == "ANTIANDROGEN" {
            return antiAndrogenTitle(extras["ANTI_ANDROGEN_TYPE"])
        }
        return esterTitle(ester)
    }

    static func medicationSummary(route: String, ester: String, doseMG: Double, extras: [String: Double]) -> String {
        "\(routeTitle(route)) · \(compoundTitle(route: route, ester: ester, extras: extras)) · \(doseLabel(doseMG))"
    }

    static func doseLabel(_ doseMG: Double) -> String {
        if doseMG == floor(doseMG) {
            return String(format: "%.0f %@", doseMG, doseUnit)
        }
        return String(format: "%g %@", doseMG, doseUnit)
    }

    static func weightLabel(_ kg: Double) -> String {
        if kg == floor(kg) {
            return String(format: "%.0f %@", kg, weightUnit)
        }
        return String(format: "%g %@", kg, weightUnit)
    }

    static func weightText(_ kg: Double) -> String {
        if kg == floor(kg) {
            return String(format: "%.0f", kg)
        }
        return String(format: "%g", kg)
    }

    static func isValidBodyWeight(_ kg: Double) -> Bool {
        kg.isFinite && kg > 0 && kg <= maxBodyWeightKg
    }

    static func dateTime(_ epochMillis: Int64) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(epochMillis) / 1000.0))
    }

    static func dayHeader(_ epochMillis: Int64) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年M月d日 EEEE"
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(epochMillis) / 1000.0))
    }

    /// Compact chart tick such as `12/28` or `1/1`, short enough that axis labels never truncate.
    static func chartDay(_ date: Date, calendar: Calendar = .current) -> String {
        let components = calendar.dateComponents([.month, .day], from: date)
        return "\(components.month ?? 0)/\(components.day ?? 0)"
    }

    static func chartDayStride(for windowDays: Int) -> Int {
        switch windowDays {
        case ...7: return 1
        case ...30: return 5
        default: return 14
        }
    }

    static func localDateString(from date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func localTimeString(from date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    static func date(fromLocalTime value: String, calendar: Calendar = .current, on day: Date = Date()) -> Date {
        let canonical = BackupTime.canonicalLocalTime(value) ?? "08:00"
        let parts = canonical.split(separator: ":")
        var components = calendar.dateComponents([.year, .month, .day], from: day)
        components.hour = Int(parts[0])
        components.minute = Int(parts[1])
        components.second = 0
        return calendar.date(from: components) ?? day
    }

    static func epochMillis(_ date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1000.0).rounded())
    }

    static func newId() -> String {
        UUID().uuidString.lowercased()
    }
}

enum BackupUserMessage {
    static func from(_ error: Error) -> String {
        if let backup = error as? EvoluneBackupError {
            switch backup {
            case .wrongPassword:
                return "密码不正确，无法打开这份备份。"
            case .corrupted:
                return "备份文件已损坏，或不是 Evolune 加密备份。"
            case .unsupportedVersion:
                return "这份备份的版本不受当前应用支持。"
            case .invalidSecret:
                return "请输入备份密码。"
            case .invalidPayload:
                return "备份内容无效，无法导入。"
            case .cryptoFailure:
                return "加密或解密失败，请稍后重试。"
            }
        }
        if error is LocalStoreError {
            return "本地数据读写失败。"
        }
        return "操作失败，请稍后重试。"
    }
}
