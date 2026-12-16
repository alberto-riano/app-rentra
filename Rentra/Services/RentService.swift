import Foundation
import SwiftData

enum RentService {
    /// Crea las mensualidades que falten, desde la entrada de cada inquilino hasta `month` (incluido).
    /// Se puede llamar tantas veces como se quiera: no duplica.
    @MainActor
    static func generatePayments(in context: ModelContext, through month: Date = .now, calendar: Calendar = .current) {
        guard let tenants = try? context.fetch(FetchDescriptor<Tenant>()) else { return }
        let last = calendar.startOfMonth(for: month)
        for tenant in tenants {
            for month in months(for: tenant, through: last, calendar: calendar) where tenant.payment(forMonth: month) == nil {
                let payment = RentPayment(month: month, amountDue: tenant.monthlyRent)
                context.insert(payment)
                payment.tenant = tenant
            }
        }
        try? context.save()
    }

    /// Los meses que el contrato cubre hasta `last`.
    static func months(for tenant: Tenant, through last: Date, calendar: Calendar = .current) -> [Date] {
        var result: [Date] = []
        var month = calendar.startOfMonth(for: tenant.startDate)
        while month <= last, tenant.owesRent(forMonth: month) {
            result.append(month)
            guard let next = calendar.date(byAdding: .month, value: 1, to: month) else { break }
            month = next
        }
        return result
    }

    /// Al cambiar la renta, actualiza lo que se debe en las mensualidades sin pagar desde este mes.
    /// Las de meses anteriores se quedan como estaban, que es lo que se pactó entonces.
    static func applyRentChange(to tenant: Tenant, from date: Date = .now, calendar: Calendar = .current) {
        let current = calendar.startOfMonth(for: date)
        for payment in tenant.payments where payment.month >= current && payment.amountPaid == 0 {
            payment.amountDue = tenant.monthlyRent
        }
    }

    /// Al dar de alta un inquilino que ya llevaba tiempo, da por cobrados los meses anteriores al actual.
    static func markPastMonthsPaid(for tenant: Tenant, before date: Date = .now, calendar: Calendar = .current) {
        let current = calendar.startOfMonth(for: date)
        for payment in tenant.payments where payment.month < current && !payment.isPaid {
            payment.markPaid(on: payment.dueDate)
        }
    }

    /// Mensualidades de un mes, de todos los inquilinos.
    static func payments(_ payments: [RentPayment], inMonth month: Date, calendar: Calendar = .current) -> [RentPayment] {
        payments.filter { calendar.isDate($0.month, equalTo: month, toGranularity: .month) }
    }

    /// Lo que se debe de meses anteriores a `month`.
    static func arrears(_ payments: [RentPayment], before month: Date, calendar: Calendar = .current) -> [RentPayment] {
        let start = calendar.startOfMonth(for: month)
        return payments.filter { $0.month < start && !$0.isPaid }.sorted { $0.month < $1.month }
    }
}

/// Cifras de cobro de un conjunto de mensualidades.
struct CollectionTotals {
    var expected: Decimal = 0
    var collected: Decimal = 0
    var outstanding: Decimal { max(expected - collected, 0) }

    init(_ payments: [RentPayment]) {
        for payment in payments {
            expected += payment.amountDue
            collected += min(payment.amountPaid, payment.amountDue)
        }
    }
}
