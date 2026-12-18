import Foundation
import SwiftData

enum RecurringService {
    /// Apunta los gastos periódicos que ya tocan, hasta `date`. Se puede llamar tantas veces como se quiera: no duplica.
    @MainActor
    static func generate(in context: ModelContext, through date: Date = .now, calendar: Calendar = .current) {
        guard let templates = try? context.fetch(FetchDescriptor<RecurringExpense>()) else { return }
        for template in templates {
            generate(template, in: context, through: date, calendar: calendar)
        }
        try? context.save()
    }

    /// Crea los gastos de un periódico desde el último apuntado hasta `date`.
    @MainActor
    static func generate(_ template: RecurringExpense, in context: ModelContext, through date: Date = .now, calendar: Calendar = .current) {
        let already = template.generatedThrough ?? .distantPast
        guard date > already else { return }
        for due in template.dueDates(through: date, calendar: calendar) where due > already {
            let expense = Expense(date: due, amount: template.amount, category: template.category, concept: template.concept)
            context.insert(expense)
            expense.natureRaw = template.natureRaw
            expense.property = template.property
            expense.recurring = template
        }
        template.generatedThrough = date
    }

    /// Lo que suman al año los periódicos que siguen activos.
    static func annualTotal(_ templates: [RecurringExpense], on date: Date = .now) -> Decimal {
        templates.filter { $0.isActive(on: date) }.reduce(0) { $0 + $1.annualAmount }
    }
}
