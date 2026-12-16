import Foundation
import SwiftData

enum AppDatabase {
    static let schema = Schema([Property.self, Tenant.self, RentPayment.self, Expense.self])

    @MainActor static let shared: ModelContainer = {
        do {
            return try ModelContainer(for: schema)
        } catch {
            fatalError("No se pudo abrir la base de datos: \(error)")
        }
    }()

    /// La que usa la app. En Debug, con el argumento `-muestras`, arranca con los ejemplos sin tocar tus datos.
    @MainActor static var current: ModelContainer {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-muestras") { return preview }
        #endif
        return shared
    }

    /// Base de datos en memoria con unos ejemplos, para las vistas previas de Xcode.
    @MainActor static let preview: ModelContainer = {
        let container = try! ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        for property in Property.samples { context.insert(property) }
        RentService.generatePayments(in: context)
        let calendar = Calendar.current
        let previousMonth = calendar.date(byAdding: .month, value: -1, to: calendar.startOfMonth(for: .now))!
        for tenant in (try? context.fetch(FetchDescriptor<Tenant>())) ?? [] {
            RentService.markPastMonthsPaid(for: tenant)
        }
        // Un mes atrasado y el actual cobrado, para ver todos los estados.
        let payments = (try? context.fetch(FetchDescriptor<RentPayment>())) ?? []
        payments.first { $0.tenant?.name == "Pablo Ruiz" && $0.month == previousMonth }?.markUnpaid()
        payments.first { $0.tenant?.name == "Lucía Martín" && calendar.isDate($0.month, equalTo: .now, toGranularity: .month) }?.markPaid()
        return container
    }()
}

extension Property {
    static var samples: [Property] {
        let calendar = Calendar.current
        let yearStart = calendar.date(from: calendar.dateComponents([.year], from: .now))!

        let flat = Property(name: "Piso Chamberí", kind: .flat, address: "Calle de Fuencarral 120, 3º B", city: "Madrid")
        let lucia = Tenant(name: "Lucía Martín", monthlyRent: 1_150, dueDay: 5, startDate: calendar.date(byAdding: .month, value: -14, to: yearStart)!)
        lucia.deposit = 1_150
        flat.tenants = [lucia]
        flat.expenses = [
            Expense(date: calendar.date(byAdding: .day, value: 40, to: yearStart)!, amount: 412.36, category: .taxes, concept: "IBI"),
            Expense(date: calendar.date(byAdding: .day, value: 70, to: yearStart)!, amount: 85, category: .repairs, concept: "Fontanero"),
            Expense(date: calendar.date(byAdding: .day, value: 10, to: yearStart)!, amount: 240, category: .insurance, concept: "Seguro de hogar"),
        ]

        let garage = Property(name: "Plaza de garaje", kind: .garage, address: "Calle de Alonso Cano 8", city: "Madrid", ownershipPercent: 50)
        let pablo = Tenant(name: "Pablo Ruiz", monthlyRent: 90, dueDay: 1, startDate: calendar.date(byAdding: .month, value: -3, to: .now)!)
        garage.tenants = [pablo]

        let beach = Property(name: "Apartamento Cullera", kind: .flat, city: "Cullera")
        beach.expenses = [Expense(date: calendar.date(byAdding: .day, value: 20, to: yearStart)!, amount: 65, category: .community, concept: "Cuota de enero")]
        return [flat, garage, beach]
    }
}
