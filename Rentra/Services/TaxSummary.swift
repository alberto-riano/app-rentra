import Foundation

/// Estimación del rendimiento de un inmueble en un año, como base para el IRPF.
///
/// Sigue las reglas generales del rendimiento del capital inmobiliario: ingresos de las rentas del año
/// (aunque alguna esté sin cobrar), gastos deducibles y el límite de intereses y reparaciones,
/// que juntos no pueden superar los ingresos. Todo se reparte según el porcentaje de titularidad.
/// No incluye amortización, reducciones por vivienda habitual ni imputación de rentas de los días vacío.
struct TaxSummary {
    struct Line: Identifiable {
        let category: ExpenseCategory
        let amount: Decimal
        var id: ExpenseCategory { category }
    }

    let year: Int
    /// Parte del inmueble que es tuya, de 0 a 1.
    let share: Decimal
    /// Rentas de los meses del año, cobradas o no.
    let income: Decimal
    /// Lo que se ha cobrado de esas rentas.
    let collected: Decimal
    let lines: [Line]
    let expenseCount: Int
    /// Gastos sin foto del ticket o factura.
    let missingReceipts: Int

    init(property: Property, year: Int, calendar: Calendar = .current) {
        self.year = year
        let share = min(max(property.ownershipPercent, 0), 100) / 100
        self.share = share
        let payments = property.tenants.flatMap(\.payments).filter { calendar.year(of: $0.month) == year }
        let accrued = payments.reduce(Decimal(0)) { $0 + $1.amountDue }
        let paid = payments.reduce(Decimal(0)) { $0 + min($1.amountPaid, $1.amountDue) }
        income = accrued * share
        collected = paid * share

        let expenses = property.expenses.filter { calendar.year(of: $0.date) == year }
        expenseCount = expenses.count
        missingReceipts = expenses.filter { $0.receipt == nil }.count
        let byCategory = Dictionary(grouping: expenses, by: \.category)
        lines = ExpenseCategory.allCases.compactMap { category in
            guard let items = byCategory[category] else { return nil }
            return Line(category: category, amount: items.reduce(0) { $0 + $1.amount } * share)
        }
    }

    private func total(where include: (ExpenseCategory) -> Bool) -> Decimal {
        lines.filter { include($0.category) }.reduce(0) { $0 + $1.amount }
    }

    /// Todo lo gastado en el año, deducible o no.
    var totalSpent: Decimal { total { _ in true } }

    /// Intereses y reparaciones del año, antes de aplicar el límite.
    var cappedSpent: Decimal { total(where: \.isCappedByIncome) }

    /// Intereses y reparaciones que se pueden deducir este año: como mucho, los ingresos.
    var cappedDeductible: Decimal { min(cappedSpent, max(income, 0)) }

    /// Lo que pasa del límite. Se puede deducir en los cuatro años siguientes.
    var cappedExcess: Decimal { cappedSpent - cappedDeductible }

    var otherDeductible: Decimal { total { $0.isDeductible && !$0.isCappedByIncome } }

    var deductible: Decimal { cappedDeductible + otherDeductible }

    /// Mejoras: no se deducen este año, se amortizan.
    var improvements: Decimal { total { !$0.isDeductible } }

    /// Rendimiento neto estimado: ingresos menos gastos deducibles. Puede ser negativo.
    var net: Decimal { income - deductible }

    var isOwnedOutright: Bool { share == 1 }

    var isEmpty: Bool { income == 0 && expenseCount == 0 }
}

/// Ingresos y gastos de cada mes de un año, para el gráfico del resumen.
struct MonthlyFlow: Identifiable {
    let month: Date
    let income: Decimal
    let expenses: Decimal
    var id: Date { month }
    var result: Decimal { income - expenses }

    /// - Parameter includesInvestment: con `false` deja fuera las mejoras, como la cuenta de resultados.
    static func year(_ year: Int, properties: [Property], includesInvestment: Bool = true, calendar: Calendar = .current) -> [MonthlyFlow] {
        guard let start = calendar.date(from: DateComponents(year: year, month: 1, day: 1)) else { return [] }
        return (0..<12).compactMap { offset in
            guard let month = calendar.date(byAdding: .month, value: offset, to: start) else { return nil }
            var income: Decimal = 0, expenses: Decimal = 0
            for property in properties {
                let share = min(max(property.ownershipPercent, 0), 100) / 100
                for tenant in property.tenants {
                    if let payment = tenant.payment(forMonth: month) { income += payment.amountDue * share }
                }
                for expense in property.expenses where calendar.isDate(expense.date, equalTo: month, toGranularity: .month)
                    && (includesInvestment || expense.category != .improvement) {
                    expenses += expense.amount * share
                }
            }
            return MonthlyFlow(month: month, income: income, expenses: expenses)
        }
    }
}

extension TaxSummary {
    /// Texto para compartir con un asesor o pegar en notas.
    func report(for property: Property) -> String {
        var text = "\(property.name) · \(year)\n"
        if !isOwnedOutright { text += "Titularidad: \(Format.percent(share * 100))\n" }
        text += "\nIngresos íntegros: \(Format.money(income))"
        if collected < income { text += " (cobrado \(Format.money(collected)))" }
        text += "\n\nGastos:\n"
        for line in lines {
            text += "· \(line.category.name): \(Format.money(line.amount))\n"
        }
        if cappedExcess > 0 {
            text += "Intereses y reparaciones por encima de los ingresos (a deducir en los 4 años siguientes): \(Format.money(cappedExcess))\n"
        }
        if improvements > 0 {
            text += "Mejoras no deducidas este año (se amortizan): \(Format.money(improvements))\n"
        }
        text += "\nGastos deducibles: \(Format.money(deductible))"
        text += "\nRendimiento neto estimado: \(Format.money(net))"
        text += "\n\nEstimación sin amortización ni reducciones. No sustituye a la declaración ni a un asesor."
        return text
    }
}
