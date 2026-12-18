import Foundation
import SwiftData
import UIKit

/// Datos de ejemplo para ver cómo queda la app: tres inmuebles con inquilinos, cobros y gastos típicos
/// de este año y el anterior. Van marcados con `Property.isSample`, así que se borran sin tocar los tuyos.
enum SampleData {
    @MainActor
    static func hasSamples(in context: ModelContext) -> Bool {
        let descriptor = FetchDescriptor<Property>(predicate: #Predicate { $0.isSample })
        return ((try? context.fetchCount(descriptor)) ?? 0) > 0
    }

    /// Añade los ejemplos. Si ya estaban, no hace nada.
    @MainActor
    static func insert(into context: ModelContext, now: Date = .now) {
        guard !hasSamples(in: context) else { return }
        let calendar = Calendar.current
        let thisMonth = calendar.startOfMonth(for: now)
        func monthsAgo(_ months: Int, day: Int = 1) -> Date {
            let month = calendar.date(byAdding: .month, value: -months, to: thisMonth)!
            return calendar.date(byAdding: .day, value: day - 1, to: month)!
        }

        // Piso alquilado entero, con hipoteca: una inquilina que paga siempre.
        let chamberi = Property(name: "Piso Chamberí", kind: .flat, address: "Calle de Fuencarral 120, 3º B", city: "Madrid")
        chamberi.notes = "Ref. catastral 0847106VK4704F0012XY. Administrador: Fincas Arapiles, 91 445 22 10."
        chamberi.acquisitionCost = 245_000
        chamberi.cadastralValue = 98_000
        chamberi.cadastralConstructionValue = 58_800
        chamberi.acquisitionDate = calendar.date(byAdding: .year, value: -8, to: thisMonth)
        let lucia = Tenant(name: "Lucía Martín", monthlyRent: 1_150, dueDay: 5, startDate: monthsAgo(27))
        lucia.phone = "612 345 678"
        lucia.email = "lucia.martin@example.com"
        lucia.deposit = 1_150
        lucia.notes = "Paga por transferencia. Avalista: su padre, Antonio Martín."

        // Ático alquilado por habitaciones, a medias con otra persona.
        let ruzafa = Property(name: "Ático Ruzafa", kind: .flat, address: "Carrer de Sueca 32, 6º", city: "Valencia", ownershipPercent: 50)
        ruzafa.notes = "A medias con mi hermana. Se alquila por habitaciones."
        ruzafa.acquisitionCost = 180_000
        ruzafa.cadastralValue = 72_000
        ruzafa.cadastralConstructionValue = 39_600
        ruzafa.acquisitionDate = calendar.date(byAdding: .year, value: -5, to: thisMonth)
        let marta = Tenant(name: "Marta Gil", monthlyRent: 520, dueDay: 1, startDate: monthsAgo(15))
        marta.phone = "634 112 908"
        marta.deposit = 520
        let elena = Tenant(name: "Elena Soler", monthlyRent: 460, dueDay: 1, startDate: monthsAgo(20))
        elena.endDate = monthsAgo(9, day: 30)
        let jorge = Tenant(name: "Jorge Navarro", monthlyRent: 480, dueDay: 1, startDate: monthsAgo(8))
        jorge.phone = "655 870 213"
        jorge.deposit = 480
        jorge.notes = "Suele pagar en dos veces."

        // Plaza de garaje con un inquilino que se retrasa.
        let garage = Property(name: "Plaza de garaje", kind: .garage, address: "Calle de Alonso Cano 8, plaza 14", city: "Madrid")
        let pablo = Tenant(name: "Pablo Ruiz", monthlyRent: 90, dueDay: 1, startDate: monthsAgo(22))
        pablo.phone = "699 004 551"

        for property in [chamberi, ruzafa, garage] {
            property.isSample = true
            context.insert(property)
        }
        for (tenant, property) in [(lucia, chamberi), (marta, ruzafa), (elena, ruzafa), (jorge, ruzafa), (pablo, garage)] {
            context.insert(tenant)
            tenant.property = property
        }

        // Gastos de los últimos 15 meses, solo los que ya han pasado.
        let expenses: [(Property, Int, Int, Decimal, ExpenseCategory, String, Bool)] = [
            (chamberi, 14, 10, 240, .insurance, "Seguro de hogar", true),
            (chamberi, 14, 12, 310, .insurance, "Seguro de impago", false),
            (chamberi, 12, 3, 540.20, .mortgageInterest, "Intereses hipoteca, trimestre", false),
            (chamberi, 9, 3, 531.75, .mortgageInterest, "Intereses hipoteca, trimestre", false),
            (chamberi, 6, 3, 523.10, .mortgageInterest, "Intereses hipoteca, trimestre", false),
            (chamberi, 3, 3, 514.40, .mortgageInterest, "Intereses hipoteca, trimestre", false),
            (chamberi, 11, 15, 412.36, .taxes, "IBI", true),
            (chamberi, 2, 15, 418.90, .taxes, "IBI", true),
            (chamberi, 5, 21, 85, .repairs, "Fontanero: cambio de grifo", true),
            (chamberi, 2, 8, 120, .repairs, "Revisión de la caldera", true),
            (chamberi, 2, 9, 2, .management, "Comisión de transferencia", false),
            (ruzafa, 13, 20, 3_200, .improvement, "Reforma del baño", true),
            (ruzafa, 8, 2, 580.80, .agency, "Agencia: nuevo inquilino", true),
            (ruzafa, 10, 15, 296.40, .taxes, "IBI", false),
            (ruzafa, 6, 5, 180, .community, "Comunidad, semestre", false),
            (ruzafa, 0, 5, 180, .community, "Comunidad, semestre", false),
            (ruzafa, 3, 11, 145, .repairs, "Lavadora: cambio de bomba", true),
            (ruzafa, 7, 25, 95, .insurance, "Seguro de hogar", false),
            (garage, 9, 15, 58.20, .taxes, "IBI", false),
            (garage, 6, 1, 42, .community, "Comunidad, semestre", false),
            (garage, 0, 2, 42, .community, "Comunidad, semestre", false),
            (garage, 2, 20, 35, .repairs, "Mando del portón", false),
        ]
        for (property, months, day, amount, category, concept, hasReceipt) in expenses {
            let date = monthsAgo(months, day: day)
            guard date <= now else { continue }
            let expense = Expense(date: date, amount: amount, category: category, concept: concept)
            if hasReceipt { expense.receipt = receipt(concept: concept, amount: amount, date: date) }
            context.insert(expense)
            expense.property = property
        }

        // Gastos periódicos: se apuntan solos cada vez que toca, hasta hoy.
        let periodic: [(Property, Int, Int, Decimal, ExpenseCategory, String, ExpenseFrequency)] = [
            (chamberi, 13, 1, 255, .community, "Comunidad", .quarterly),
            (ruzafa, 4, 18, 64.99, .supplies, "Fibra y móvil", .monthly),
        ]
        for (property, months, day, amount, category, concept, frequency) in periodic {
            let template = RecurringExpense(amount: amount, category: category, concept: concept, frequency: frequency, startDate: monthsAgo(months, day: day))
            context.insert(template)
            template.property = property
            RecurringService.generate(template, in: context, through: now)
        }

        RentService.generatePayments(in: context, through: now)

        // Todo lo anterior cobrado, con algún día de margen, y luego los casos que interesa ver.
        for (index, tenant) in [lucia, marta, elena, jorge, pablo].enumerated() {
            RentService.markPastMonthsPaid(for: tenant, before: now)
            for (offset, payment) in tenant.payments.enumerated() where payment.isPaid {
                payment.paidAt = calendar.date(byAdding: .day, value: (index + offset) % 4, to: payment.dueDate)
            }
        }
        let lastMonth = monthsAgo(1)
        // Pablo debe el mes pasado.
        pablo.payment(forMonth: lastMonth)?.markUnpaid()
        // Jorge pagó una parte el mes pasado y este mes aún nada.
        if let partial = jorge.payment(forMonth: lastMonth) {
            partial.amountPaid = 300
            partial.paidAt = calendar.date(byAdding: .day, value: 6, to: partial.dueDate)
            partial.notes = "Bizum. Dice que el resto a final de mes."
        }
        // Marta ya ha pagado este mes; Lucía, si ya ha pasado su día de cobro.
        marta.payment(forMonth: thisMonth)?.markPaid(on: min(now, monthsAgo(0, day: 2)))
        if let current = lucia.payment(forMonth: thisMonth), current.dueDate <= now {
            current.markPaid(on: current.dueDate)
        }
        try? context.save()
    }

    /// Borra los inmuebles de ejemplo y, con ellos, sus inquilinos, cobros y gastos.
    @MainActor
    static func remove(from context: ModelContext) {
        let descriptor = FetchDescriptor<Property>(predicate: #Predicate { $0.isSample })
        for property in (try? context.fetch(descriptor)) ?? [] {
            context.delete(property)
        }
        try? context.save()
    }

    /// Una foto de ticket de mentira, para ver cómo se ven los gastos con justificante.
    static func receipt(concept: String, amount: Decimal, date: Date) -> Data? {
        let size = CGSize(width: 600, height: 900)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(white: 0.85, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor.white.setFill()
            context.fill(CGRect(x: 60, y: 40, width: 480, height: 820))

            let mono = { (size: CGFloat, weight: UIFont.Weight) in UIFont.monospacedSystemFont(ofSize: size, weight: weight) }
            let lines: [(String, UIFont)] = [
                ("FACTURA SIMPLIFICADA", mono(24, .bold)),
                ("Ejemplo, S.L. · B00000000", mono(18, .regular)),
                (Format.date(date), mono(18, .regular)),
                ("", mono(18, .regular)),
                (concept, mono(20, .semibold)),
                ("", mono(18, .regular)),
                ("Base imponible   \(Format.money(amount / Decimal(string: "1.21")!))", mono(18, .regular)),
                ("IVA 21 %         \(Format.money(amount - amount / Decimal(string: "1.21")!))", mono(18, .regular)),
                ("", mono(18, .regular)),
                ("TOTAL            \(Format.money(amount))", mono(24, .bold)),
                ("", mono(18, .regular)),
                ("Gracias por su visita", mono(18, .regular)),
                ("DATOS DE EJEMPLO", mono(18, .bold)),
            ]
            var y: CGFloat = 90
            for (text, font) in lines {
                (text as NSString).draw(at: CGPoint(x: 90, y: y), withAttributes: [.font: font, .foregroundColor: UIColor.black])
                y += font.lineHeight + 14
            }
        }
        return image.jpegData(compressionQuality: 0.7)
    }
}
