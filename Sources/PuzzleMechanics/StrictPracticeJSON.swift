import Foundation

/// Shared bounded reader for strict input-only wire contracts.
enum StrictPracticeJSON {
    /// Bounded, strict JSON subset: objects, arrays, strings, unsuffixed
    /// nonnegative integer tokens, booleans and null. A custom structural
    /// reader is needed because Foundation's dictionary/decoder discard
    /// duplicate keys and may coerce numeric token shapes. Strings delegate
    /// to JSONDecoder for Unicode/escape validity, then compare decoded keys.
    indirect enum Value {
        case object([String: Value]), array([Value]), string(String), integer(Int), boolean(Bool), null
    }

    struct Parser {
        let bytes: [UInt8]
        private let maximumArrayElements: Int
        private let maximumInteger: Int
        var i = 0

        // The existing Check/picture-jigsaw contracts retain their exact
        // default of 49. A dedicated bounded history wire may opt into more.
        init(bytes: [UInt8], maximumArrayElements: Int = 49, maximumInteger: Int = Int.max) {
            self.bytes = bytes
            self.maximumArrayElements = maximumArrayElements
            self.maximumInteger = maximumInteger
        }

        mutating func whitespace() {
            while i < bytes.count && [9,10,13,32].contains(bytes[i]) { i += 1 }
        }
        mutating func take(_ byte: UInt8) -> Bool {
            whitespace()
            guard i < bytes.count, bytes[i] == byte else { return false }
            i += 1; return true
        }
        mutating func literal(_ word: String) -> Bool {
            let token = Array(word.utf8)
            guard token.count <= bytes.count - i, bytes[i..<(i + token.count)].elementsEqual(token) else { return false }
            i += token.count; return true
        }
        mutating func string() -> String? {
            whitespace()
            guard i < bytes.count, bytes[i] == 34 else { return nil }
            let start = i
            i += 1
            while i < bytes.count {
                let byte = bytes[i]; i += 1
                if byte == 34 {
                    return try? JSONDecoder().decode(String.self, from: Data(bytes[start..<i]))
                }
                if byte == 92 {
                    guard i < bytes.count else { return nil }
                    i += 1
                } else if byte < 32 { return nil }
            }
            return nil
        }
        mutating func document() -> Value? {
            guard let root = value(depth: 0) else { return nil }
            whitespace(); return i == bytes.count ? root : nil
        }
        mutating func value(depth: Int) -> Value? {
            whitespace()
            guard depth <= 4, i < bytes.count else { return nil }
            switch bytes[i] {
            case 123:
                i += 1
                var result: [String: Value] = [:]
                if take(125) { return .object(result) }
                repeat {
                    guard result.count < 11, let key = string(), result[key] == nil,
                          take(58), let item = value(depth: depth + 1) else { return nil }
                    result[key] = item
                    if take(125) { return .object(result) }
                } while take(44)
                return nil
            case 91:
                i += 1
                var result: [Value] = []
                if take(93) { return .array(result) }
                repeat {
                    // Each transport explicitly bounds its own array size.
                    guard result.count < maximumArrayElements, let item = value(depth: depth + 1) else { return nil }
                    result.append(item)
                    if take(93) { return .array(result) }
                } while take(44)
                return nil
            case 34: return string().map(Value.string)
            case 110: return literal("null") ? .null : nil
            case 116: return literal("true") ? .boolean(true) : nil
            case 102: return literal("false") ? .boolean(false) : nil
            case 48...57:
                let start = i
                i += 1
                if bytes[start] != 48 {
                    while i < bytes.count && (48...57).contains(bytes[i]) { i += 1 }
                }
                guard i - start <= 18, let number = Int(String(decoding: bytes[start..<i], as: UTF8.self)),
                      number <= maximumInteger else { return nil }
                return .integer(number)
            default: return nil
            }
        }
    }
}
