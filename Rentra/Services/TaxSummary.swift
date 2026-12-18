import Foundation

/// Estimación del rendimiento de un inmueble en un año, como base para el IRPF.
///
/// Sigue las reglas generales del rendimiento del capital inmobiliario: ingresos de las rentas del año
/// (aunque alguna esté sin cobrar), gastos deducibles y el límite de intereses y reparaciones,
/// que juntos no pueden superar los ingresos, y la amortización del inmueble y de las mejoras de años anteriores.
/// Todo se reparte según el porcentaje de titularidad.
/// No incluye la amortización del mobiliario, reducciones por vivienda habitual ni imputación de rentas de los días vacío.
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
    /// Si el inmueble tiene los datos de compra y catastro que hacen falta para amortizarlo.
    let hasAcquisitionData: Bool
    /// Amortización del inmueble en el año, tu parte.
    let buildingAmortization: Decimal
    /// Amortización de las mejoras de años anteriores, tu parte.
    let improvementAmortization: Decimal

    /// Porcentaje anual de amortización de inmuebles y mejoras.
    static let amortizationRate: Decimal = 0.03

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

        // Amortización: el 3 % anual, solo por la parte del año en que estuvo alquilado. Como aproximación
        // a los días, se cuentan los meses del año con alguna mensualidad devengada (y, si se sabe,
        // desde el mes de compra), divididos entre 12.
        let acquisitionMonth = property.acquisitionDate.flatMap { calendar.dateInterval(of: .month, for: $0)?.start }
        let rentedMonths = Set(payments.filter { $0.amountDue > 0 }.compactMap { calendar.dateInterval(of: .month, for: $0.month)?.start })
            .filter { month in acquisitionMonth.map { month >= $0 } ?? true }
        let rentedMonthCount = Decimal(rentedMonths.count)

        let base = TaxSummary.amortizationBase(of: property)
        hasAcquisitionData = base != nil
        buildingAmortization = (base ?? 0) * TaxSummary.amortizationRate * rentedMonthCount / 12 * share

        // Las mejoras se amortizan desde el año siguiente al que se pagan, hasta completar su importe.
        let pastImprovements = property.expenses.filter {
            guard $0.category == .improvement else { return false }
            let paidIn = calendar.year(of: $0.date)
            return paidIn < year && Decimal(year - paidIn) * TaxSummary.amortizationRate <= 1
        }
        improvementAmortization = pastImprovements.reduce(Decimal(0)) { $0 + $1.amount }
            * TaxSummary.amortizationRate * rentedMonthCount / 12 * share
    }

    /// Base de la amortización: el mayor entre el coste de compra que corresponde a la construcción
    /// (en la proporción del valor catastral) y el valor catastral de la construcción. El suelo no se amortiza.
    /// `nil` si falta alguno de los datos.
    static func amortizationBase(of property: Property) -> Decimal? {
        guard let cost = property.acquisitionCost, let cadastral = property.cadastralValue,
              let construction = property.cadastralConstructionValue,
              cost > 0, cadastral > 0, construction > 0 else { return nil }
        return max(cost * construction / cadastral, construction)
    }

    /// Amortización anual del inmueble si está alquilado todo el año, del inmueble entero (sin titularidad).
    static func yearlyAmortization(of property: Property) -> Decimal? {
        amortizationBase(of: property).map { $0 * amortizationRate }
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

    /// Amortización del año: inmueble y mejoras de años anteriores. No cuenta para el límite de intereses y reparaciones.
    var amortization: Decimal { buildingAmortization + improvementAmortization }

    /// Rendimiento neto estimado: ingresos menos gastos deducibles y amortización. Puede ser negativo.
    var net: Decimal { income - deductible - amortization }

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
        if buildingAmortization > 0 { text += "\nAmortización del inmueble (3 %): \(Format.money(buildingAmortization))" }
        if improvementAmortization > 0 { text += "\nAmortización de mejoras de años anteriores: \(Format.money(improvementAmortization))" }
        if !hasAcquisitionData { text += "\nAmortización del inmueble: faltan los datos de compra y catastro" }
        text += "\nRendimiento neto estimado: \(Format.money(net))"
        text += "\n\nEstimación sin amortización del mobiliario ni reducciones. No sustituye a la declaración ni a un asesor."
        return text
    }
}
