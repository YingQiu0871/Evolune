import Foundation

/// Lexical duplicate-key scan matching Android `JsonObjectKeyScanner`.
enum JsonObjectKeyScanner {
    static func hasDuplicateKeys(_ text: String) -> Bool {
        var scanner = Scanner(text: text)
        return scanner.scan()
    }

    private struct Scanner {
        let chars: [Character]
        var index = 0
        var duplicateFound = false

        init(text: String) {
            chars = Array(text)
        }

        mutating func scan() -> Bool {
            if !scanValue() { return false }
            skipWhitespace()
            return index == chars.count && duplicateFound
        }

        mutating func scanValue() -> Bool {
            skipWhitespace()
            if index >= chars.count { return false }
            switch chars[index] {
            case "\"": return readString() != nil
            case "{": return scanObject()
            case "[": return scanArray()
            default: return scanPrimitive()
            }
        }

        mutating func scanObject() -> Bool {
            index += 1
            skipWhitespace()
            if consume("}") { return true }

            var keys = Set<String>()
            while true {
                skipWhitespace()
                guard let key = readString() else { return false }
                if !keys.insert(key).inserted { duplicateFound = true }
                skipWhitespace()
                if !consume(":") { return false }
                if !scanValue() { return false }
                skipWhitespace()
                if consume("}") { return true }
                if consume(",") { continue }
                return false
            }
        }

        mutating func scanArray() -> Bool {
            index += 1
            skipWhitespace()
            if consume("]") { return true }
            while true {
                if !scanValue() { return false }
                skipWhitespace()
                if consume("]") { return true }
                if consume(",") { continue }
                return false
            }
        }

        mutating func scanPrimitive() -> Bool {
            let start = index
            while index < chars.count && !" \t\r\n,]}".contains(chars[index]) {
                index += 1
            }
            return index > start
        }

        mutating func readString() -> String? {
            if !consume("\"") { return nil }
            var value = ""
            while index < chars.count {
                let character = chars[index]
                index += 1
                if character == "\"" { return value }
                if character == "\\" {
                    if !readEscape(into: &value) { return nil }
                    continue
                }
                if character.unicodeScalars.first?.value ?? 0 < 0x20 { return nil }
                value.append(character)
            }
            return nil
        }

        mutating func readEscape(into value: inout String) -> Bool {
            if index >= chars.count { return false }
            let escape = chars[index]
            index += 1
            switch escape {
            case "\"", "\\", "/":
                value.append(escape)
            case "b":
                value.append("\u{0008}")
            case "f":
                value.append("\u{000C}")
            case "n":
                value.append("\n")
            case "r":
                value.append("\r")
            case "t":
                value.append("\t")
            case "u":
                if index + 4 > chars.count { return false }
                var codePoint = 0
                for _ in 0..<4 {
                    guard let digit = chars[index].hexDigitValue else { return false }
                    index += 1
                    codePoint = (codePoint << 4) | digit
                }
                if let scalar = UnicodeScalar(codePoint) {
                    value.append(Character(scalar))
                } else {
                    return false
                }
            default:
                return false
            }
            return true
        }

        mutating func skipWhitespace() {
            while index < chars.count && " \t\r\n".contains(chars[index]) {
                index += 1
            }
        }

        mutating func consume(_ expected: Character) -> Bool {
            if index < chars.count && chars[index] == expected {
                index += 1
                return true
            }
            return false
        }
    }
}
