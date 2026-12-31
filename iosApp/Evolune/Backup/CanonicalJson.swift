import Foundation

/// Compact JSON writer matching kotlinx.serialization `Json` default encoding of
/// `JsonElement` (no whitespace, insertion-order object keys, UTF-8, `null` literals).
enum CanonicalJson {
    static func encode(_ value: JsonValue) -> Data {
        Data(encodeToString(value).utf8)
    }

    static func encodeToString(_ value: JsonValue) -> String {
        var output = ""
        write(value, to: &output)
        return output
    }

    private static func write(_ value: JsonValue, to output: inout String) {
        switch value {
        case .null:
            output += "null"
        case .bool(let flag):
            output += flag ? "true" : "false"
        case .int(let number):
            output += String(number)
        case .int64(let number):
            output += String(number)
        case .double(let number):
            output += encodeDouble(number)
        case .string(let text):
            output += encodeString(text)
        case .array(let items):
            output += "["
            for (index, item) in items.enumerated() {
                if index > 0 { output += "," }
                write(item, to: &output)
            }
            output += "]"
        case .object(let fields):
            output += "{"
            for (index, field) in fields.enumerated() {
                if index > 0 { output += "," }
                output += encodeString(field.0)
                output += ":"
                write(field.1, to: &output)
            }
            output += "}"
        }
    }

    /// kotlinx / Java `Double.toString()` always keeps a decimal for whole numbers (`1.0`).
    static func encodeDouble(_ value: Double) -> String {
        if value.isNaN || value.isInfinite {
            return "null"
        }
        var text = String(value)
        if !text.contains(".") && !text.contains("e") && !text.contains("E") {
            text += ".0"
        }
        return text
    }

    static func encodeString(_ value: String) -> String {
        var output = "\""
        for scalar in value.unicodeScalars {
            switch scalar.value {
            case 0x22: output += "\\\""
            case 0x5C: output += "\\\\"
            case 0x08: output += "\\b"
            case 0x0C: output += "\\f"
            case 0x0A: output += "\\n"
            case 0x0D: output += "\\r"
            case 0x09: output += "\\t"
            case 0x00..<0x20:
                output += String(format: "\\u%04x", scalar.value)
            default:
                output.unicodeScalars.append(scalar)
            }
        }
        output += "\""
        return output
    }
}

indirect enum JsonValue: Equatable {
    case null
    case bool(Bool)
    case int(Int)
    case int64(Int64)
    case double(Double)
    case string(String)
    case array([JsonValue])
    case object([(String, JsonValue)])

    static func == (lhs: JsonValue, rhs: JsonValue) -> Bool {
        switch (lhs, rhs) {
        case (.null, .null): return true
        case (.bool(let a), .bool(let b)): return a == b
        case (.int(let a), .int(let b)): return a == b
        case (.int64(let a), .int64(let b)): return a == b
        case (.double(let a), .double(let b)): return a == b
        case (.string(let a), .string(let b)): return a == b
        case (.array(let a), .array(let b)): return a == b
        case (.object(let a), .object(let b)):
            return a.count == b.count && zip(a, b).allSatisfy { $0.0 == $1.0 && $0.1 == $1.1 }
        default:
            return false
        }
    }
}
