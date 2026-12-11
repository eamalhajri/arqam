import Foundation

/// Converts the digits in text between number types: 2026 ↔ ٢٠٢٦ ↔ ۲۰۲۶ ↔ २०२६ …
/// Works for the positional types (all except Roman and Greek alphabetic, which have no zero).
enum NumberConverter {
    static let targets: [NumeralSystem] = NumeralSystem.allCases.filter(\.isPositional)

    /// Every digit of every positional type → its value 0…9.
    private static let values: [Character: Int] = {
        var table: [Character: Int] = [:]
        for system in targets {
            for (i, d) in system.digits.enumerated() { if let c = d.first { table[c] = (i + 1) % 10 } }
        }
        return table
    }()

    private static let separators: Set<Character> = [".", ",", "٫", "٬"]

    static func isDigit(_ c: Character) -> Bool { values[c] != nil }

    static func containsDigits(_ s: String) -> Bool { s.contains(where: isDigit) }

    /// Which type the text's digits are in (the first digit decides), if any.
    static func sourceSystem(of s: String) -> NumeralSystem? {
        guard let c = s.first(where: isDigit) else { return nil }
        return targets.first { $0.digits.contains(String(c)) }
    }

    static func convert(_ s: String, to target: NumeralSystem) -> String {
        guard target.isPositional else { return s }
        let chars = Array(s)
        let arabicSeparators = target == .arabicIndic || target == .persian
        var out = ""
        for (i, c) in chars.enumerated() {
            if let v = values[c] {
                out += target.digits[(v + 9) % 10]
                continue
            }
            // Decimal/thousands separators between two digits follow the target style: 3.5 ↔ ٣٫٥
            let between = i > 0 && i + 1 < chars.count && isDigit(chars[i - 1]) && isDigit(chars[i + 1])
            if between && separators.contains(c) {
                switch c {
                case ".", "٫": out.append(arabicSeparators ? "٫" : ".")
                default:       out.append(arabicSeparators ? "٬" : ",")
                }
                continue
            }
            out.append(c)
        }
        return out
    }

    /// The number written just before the cursor ("…total 1,250" → "1,250"), if the cursor
    /// sits right after a digit.
    static func trailingNumber(in before: String) -> String? {
        let chars = Array(before)
        guard let last = chars.last, isDigit(last) else { return nil }
        var i = chars.count
        while i > 0, isDigit(chars[i - 1]) || separators.contains(chars[i - 1]) { i -= 1 }
        var run = Array(chars[i...])
        while let f = run.first, !isDigit(f) { run.removeFirst() }   // no leading separator
        return run.isEmpty ? nil : String(run)
    }
}
