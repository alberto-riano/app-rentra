import Foundation

/// Cuenta de resultados (PyG) de uno o varios inmuebles en un año: cuánto deja el alquiler de verdad,
/// no lo que se declara. Separa los gastos fijos de los variables, deja aparte los intereses de la hipoteca
/// (gasto financiero) y las mejoras (inversión, no gasto del año). Todo según el porcentaje de titularidad.
struct ProfitAndLoss {
    struct Line: Identifiable {
        let category: ExpenseCategory
        let amount: Decimal
        var id: ExpenseCategory { category }
    }

    let year: Int
    /// Rentas de los meses del año, cobradas o no.
    let income: Decimal
    let collected: Decimal
    let fixed: [Line]
    let variable: [Line]
    /// Intereses de la hipoteca.
    let financial: Decimal
    /// Mejoras y reformas: se pagan este año pero son inversión.
    let investment: Decimal

    init(properties: [Property], year: Int, calendar: Calendar = .current) {
        self.year = year
        var income: Decimal = 0, collected: Decimal = 0, financial: Decimal = 0, investment: Decimal = 0
        var fixed: [ExpenseCategory: Decimal] = [:], variable: [ExpenseCategory: Decimal] = [:]

        for property in properties {
            let share = min(max(property.ownershipPercent, 0), 100) / 100
            for payment in property.tenants.flatMap(\.payments) where calendar.year(of: payment.month) == year {
                income += payment.amountDue * share
                collected += min(payment.amountPaid, payment.amountDue) * share
            }
            for expense in property.expenses where calendar.year(of: expense.date) == year {
                let amount = expense.amount * share
                switch expense.category {
                case .mortgageInterest: financial += amount
                case .improvement: investment += amount
                default:
                    if expense.nature == .fixed {
                        fixed[expense.category, default: 0] += amount
                    } else {
                        variable[expense.category, default: 0] += amount
                    }
                }
            }
        }

        func lines(_ totals: [ExpenseCategory: Decimal]) -> [Line] {
            totals.map { Line(category: $0.key, amount: $0.value) }.sorted { $0.amount > $1.amount }
        }
        self.income = income
        self.collected = collected
        self.fixed = lines(fixed)
        self.variable = lines(variable)
        self.financial = financial
        self.investment = investment
    }

    init(property: Property, year: Int, calendar: Calendar = .current) {
        self.init(properties: [property], year: year, calendar: calendar)
    }

    var fixedTotal: Decimal { fixed.reduce(0) { $0 + $1.amount } }
    var variableTotal: Decimal { variable.reduce(0) { $0 + $1.amount } }

    /// Gastos de explotación: fijos y variables.
    var operatingExpenses: Decimal { fixedTotal + variableTotal }

    /// Resultado de explotación: ingresos menos gastos fijos y variables, antes de la hipoteca.
    var operatingResult: Decimal { income - operatingExpenses }

    /// Resultado antes de impuestos: el de explotación menos los intereses.
    var netResult: Decimal { operatingResult - financial }

    /// Lo que queda después de pagar también las mejoras.
    var afterInvestment: Decimal { netResult - investment }

    /// Todo lo gastado en el año, incluidas hipoteca y mejoras.
    var totalSpent: Decimal { operatingExpenses + financial + investment }

    /// Rentas del año aún sin cobrar.
    var pending: Decimal { max(income - collected, 0) }

    /// Margen neto sobre ingresos, de 0 a 1. `nil` sin ingresos.
    var margin: Decimal? { income > 0 ? netResult / income : nil }

    /// Parte de los gastos de explotación que es fija, de 0 a 1.
    var fixedShare: Double {
        guard operatingExpenses > 0 else { return 0 }
        return NSDecimalNumber(decimal: fixedTotal / operatingExpenses).doubleValue
    }

    var isEmpty: Bool { income == 0 && totalSpent == 0 }
}

extension ProfitAndLoss {
    /// Texto para compartir.
    func report(title: String) -> String {
        var text = "Cuenta de resultados · \(title) · \(year)\n\n"
        text += "Ingresos por alquiler: \(Format.money(income))\n"
        if pending > 0 { text += "  (pendiente de cobro: \(Format.money(pending)))\n" }
        text += "\nGastos fijos: −\(Format.money(fixedTotal))\n"
        for line in fixed { text += "  · \(line.category.name): \(Format.money(line.amount))\n" }
        text += "Gastos variables: −\(Format.money(variableTotal))\n"
        for line in variable { text += "  · \(line.category.name): \(Format.money(line.amount))\n" }
        text += "\nResultado de explotación: \(Format.money(operatingResult))\n"
        text += "Intereses de hipoteca: −\(Format.money(financial))\n"
        text += "Resultado antes de impuestos: \(Format.money(netResult))\n"
        if let margin { text += "Margen: \(Format.percent((margin * 100).rounded(scale: 1)))\n" }
        if investment > 0 {
            text += "\nMejoras (inversión): −\(Format.money(investment))\n"
            text += "Después de mejoras: \(Format.money(afterInvestment))\n"
        }
        return text
    }
}
