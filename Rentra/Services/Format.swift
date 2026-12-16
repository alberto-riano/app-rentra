import Foundation

enum Format {
    static let locale = Locale(identifier: "es_ES")
    static let currency = "EUR"

    static func money(_ amount: Decimal) -> String {
        amount.formatted(.currency(code: currency).locale(locale))
    }

    /// «1.150 €» sin decimales cuando el importe es redondo.
    static func shortMoney(_ amount: Decimal) -> String {
        let rounded = amount.rounded(scale: 0)
        if rounded == amount {
            return amount.formatted(.currency(code: currency).precision(.fractionLength(0)).locale(locale))
        }
        return money(amount)
    }

    /// Para rellenar un campo de importe: sin símbolo ni puntos de millar.
    static func editable(_ amount: Decimal) -> String {
        if amount.rounded(scale: 0) == amount {
            return amount.formatted(.number.precision(.fractionLength(0)).grouping(.never).locale(locale))
        }
        return amount.formatted(.number.precision(.fractionLength(2)).grouping(.never).locale(locale))
    }

    static func percent(_ value: Decimal) -> String {
        "\(value.formatted(.number.precision(.fractionLength(0...2)).locale(locale))) %"
    }

    static func date(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).year().locale(locale))
    }

    static func shortDate(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).locale(locale))
    }

    /// «Diciembre de 2026»
    static func month(_ date: Date) -> String {
        date.formatted(.dateTime.month(.wide).year().locale(locale)).capitalizedFirst
    }

    /// «nov 2026»
    static func shortMonth(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).year().locale(locale))
    }

    /// «diciembre»
    static func monthName(_ date: Date) -> String {
        date.formatted(.dateTime.month(.wide).locale(locale))
    }

    /// Lee lo que se escribe en un campo de importe: «1.150», «1150,50», «85.5»…
    static func amount(from text: String) -> Decimal? {
        var digits = text.filter { ("0"..."9").contains($0) || $0 == "," || $0 == "." }
        digits = digits.trimmingCharacters(in: CharacterSet(charactersIn: ",."))
        guard digits.contains(where: \.isNumber) else { return nil }

        // El último separador es decimal si le siguen una o dos cifras («1.150» son mil ciento cincuenta).
        var normalized = digits.filter(\.isNumber)
        if let separator = digits.lastIndex(where: { $0 == "," || $0 == "." }) {
            let decimals = digits.distance(from: separator, to: digits.endIndex) - 1
            if decimals <= 2 {
                normalized.insert(".", at: normalized.index(normalized.endIndex, offsetBy: -decimals))
            }
        }
        return Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX"))
    }
}

extension Decimal {
    func rounded(scale: Int) -> Decimal {
        var value = self, result = Decimal()
        NSDecimalRound(&result, &value, scale, .plain)
        return result
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

extension Calendar {
    func startOfMonth(for date: Date) -> Date {
        self.date(from: dateComponents([.year, .month], from: date)) ?? date
    }

    func year(of date: Date) -> Int { component(.year, from: date) }
}
