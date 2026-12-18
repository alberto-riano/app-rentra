import Foundation
import SwiftData

enum AppDatabase {
    static let schema = Schema([Property.self, Tenant.self, RentPayment.self, Expense.self, RecurringExpense.self])

    @MainActor static let shared: ModelContainer = {
        do {
            return try ModelContainer(for: schema)
        } catch {
            fatalError("No se pudo abrir la base de datos: \(error)")
        }
    }()

    /// La que usa la app. En Debug, con el argumento `-muestras`, arranca con los datos de ejemplo en memoria, sin tocar tus datos.
    @MainActor static var current: ModelContainer {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-muestras") { return preview }
        #endif
        return shared
    }

    /// Base de datos en memoria con unos ejemplos, para las vistas previas de Xcode.
    @MainActor static let preview: ModelContainer = {
        let container = try! ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        SampleData.insert(into: container.mainContext)
        return container
    }()
}
