import Foundation
import SwiftData

/// Tipo de inmueble. Se guarda como texto (`Property.kindRaw`) para poder añadir tipos sin migrar la base de datos.
enum PropertyKind: String, Codable, CaseIterable, Identifiable {
    case flat, house, room, commercial, garage, storage

    var id: String { rawValue }

    var name: String {
        switch self {
        case .flat: "Piso"
        case .house: "Casa"
        case .room: "Habitación"
        case .commercial: "Local"
        case .garage: "Garaje"
        case .storage: "Trastero"
        }
    }

    var symbol: String {
        switch self {
        case .flat: "building.2"
        case .house: "house"
        case .room: "bed.double"
        case .commercial: "storefront"
        case .garage: "car"
        case .storage: "shippingbox"
        }
    }
}

/// Un inmueble que se alquila.
@Model
final class Property {
    @Attribute(.unique) var id: UUID
    var name: String
    var kindRaw: String
    var address: String
    var city: String
    /// Porcentaje del inmueble que es tuyo, de 0 a 100. Reparte ingresos y gastos en el resumen fiscal.
    var ownershipPercent: Decimal
    var notes: String
    var createdAt: Date
    /// Inmueble de los datos de ejemplo de Ajustes: se borra con ellos.
    var isSample: Bool = false
    /// Lo que costó comprarlo: precio más notaría, registro e impuestos (ITP o IVA). Para la amortización.
    var acquisitionCost: Decimal? = nil
    /// Valor catastral total, del recibo del IBI.
    var cadastralValue: Decimal? = nil
    /// Parte del valor catastral que corresponde a la construcción. El suelo no se amortiza.
    var cadastralConstructionValue: Decimal? = nil
    var acquisitionDate: Date? = nil

    @Relationship(deleteRule: .cascade, inverse: \Tenant.property) var tenants: [Tenant] = []
    @Relationship(deleteRule: .cascade, inverse: \Expense.property) var expenses: [Expense] = []
    @Relationship(deleteRule: .cascade, inverse: \RecurringExpense.property) var recurringExpenses: [RecurringExpense] = []

    init(name: String, kind: PropertyKind = .flat, address: String = "", city: String = "", ownershipPercent: Decimal = 100) {
        self.id = UUID()
        self.name = name
        self.kindRaw = kind.rawValue
        self.address = address
        self.city = city
        self.ownershipPercent = ownershipPercent
        self.notes = ""
        self.createdAt = .now
    }

    var kind: PropertyKind {
        get { PropertyKind(rawValue: kindRaw) ?? .flat }
        set { kindRaw = newValue.rawValue }
    }

    func activeTenants(on date: Date = .now) -> [Tenant] {
        tenants.filter { $0.isActive(on: date) }.sorted { $0.startDate < $1.startDate }
    }

    var isRented: Bool { !activeTenants().isEmpty }

    /// Renta mensual de los inquilinos actuales.
    var monthlyRent: Decimal { activeTenants().reduce(0) { $0 + $1.monthlyRent } }

    /// «Calle Mayor 3, Madrid»
    var location: String {
        [address, city].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// Un inquilino con su contrato: cuánto paga, qué día y desde cuándo.
@Model
final class Tenant {
    @Attribute(.unique) var id: UUID
    var name: String
    var phone: String
    var email: String
    var monthlyRent: Decimal
    /// Día del mes en que toca cobrar, de 1 a 28 para que exista en todos los meses.
    var dueDay: Int
    var startDate: Date
    /// Fin del contrato o fecha de salida. `nil` mientras siga.
    var endDate: Date?
    var deposit: Decimal?
    var notes: String
    var property: Property?

    @Relationship(deleteRule: .cascade, inverse: \RentPayment.tenant) var payments: [RentPayment] = []

    init(name: String, monthlyRent: Decimal, dueDay: Int = 1, startDate: Date = .now, property: Property? = nil) {
        self.id = UUID()
        self.name = name
        self.phone = ""
        self.email = ""
        self.monthlyRent = monthlyRent
        self.dueDay = min(max(dueDay, 1), 28)
        self.startDate = startDate
        self.endDate = nil
        self.deposit = nil
        self.notes = ""
        self.property = property
    }

    /// Vive en el inmueble ese día: ha entrado y no ha salido.
    func isActive(on date: Date = .now) -> Bool {
        let calendar = Calendar.current
        if calendar.startOfDay(for: startDate) > date { return false }
        if let endDate, calendar.startOfDay(for: endDate) < calendar.startOfDay(for: date) { return false }
        return true
    }

    /// Paga la mensualidad de ese mes (primer día del mes): el contrato la cubre al menos un día.
    func owesRent(forMonth month: Date) -> Bool {
        let calendar = Calendar.current
        guard let nextMonth = calendar.date(byAdding: .month, value: 1, to: month) else { return false }
        if startDate >= nextMonth { return false }
        if let endDate, endDate < month { return false }
        return true
    }

    func payment(forMonth month: Date) -> RentPayment? {
        payments.first { Calendar.current.isDate($0.month, equalTo: month, toGranularity: .month) }
    }
}

enum PaymentStatus: String, CaseIterable, Identifiable {
    case late, partial, pending, paid

    var id: String { rawValue }

    var title: String {
        switch self {
        case .late: "Con retraso"
        case .partial: "Pagado en parte"
        case .pending: "Pendiente"
        case .paid: "Cobrado"
        }
    }

    var sectionTitle: String {
        switch self {
        case .late: "Con retraso"
        case .partial: "Pagados en parte"
        case .pending: "Pendientes"
        case .paid: "Cobrados"
        }
    }

    var symbol: String {
        switch self {
        case .late: "exclamationmark.circle.fill"
        case .partial: "circle.lefthalf.filled"
        case .pending: "clock"
        case .paid: "checkmark.circle.fill"
        }
    }
}

/// La mensualidad de un inquilino en un mes: cuánto debía pagar y cuánto ha pagado.
@Model
final class RentPayment {
    @Attribute(.unique) var id: UUID
    /// Primer día del mes al que corresponde.
    var month: Date
    var amountDue: Decimal
    var amountPaid: Decimal
    /// Cuándo se cobró la última parte.
    var paidAt: Date?
    var notes: String
    var tenant: Tenant?

    init(month: Date, amountDue: Decimal, tenant: Tenant? = nil) {
        self.id = UUID()
        self.month = month
        self.amountDue = amountDue
        self.amountPaid = 0
        self.paidAt = nil
        self.notes = ""
        self.tenant = tenant
    }

    /// Día en que toca cobrar: el día de cobro del inquilino dentro del mes.
    var dueDate: Date {
        let day = (tenant?.dueDay ?? 1) - 1
        return Calendar.current.date(byAdding: .day, value: day, to: month) ?? month
    }

    var remaining: Decimal { max(amountDue - amountPaid, 0) }
    var isPaid: Bool { amountPaid >= amountDue }

    /// Con retraso cuando ha pasado el día de cobro sin pagarse entera.
    func status(on date: Date = .now) -> PaymentStatus {
        if isPaid { return .paid }
        if Calendar.current.startOfDay(for: date) > dueDate { return .late }
        return amountPaid > 0 ? .partial : .pending
    }

    func markPaid(on date: Date = .now) {
        amountPaid = amountDue
        paidAt = date
    }

    func markUnpaid() {
        amountPaid = 0
        paidAt = nil
    }
}

/// Categorías de gasto pensadas para el IRPF de un inmueble alquilado.
enum ExpenseCategory: String, Codable, CaseIterable, Identifiable {
    case taxes, community, insurance, mortgageInterest, repairs, supplies, management, agency, legal, improvement, other

    var id: String { rawValue }

    var name: String {
        switch self {
        case .taxes: "IBI y tasas"
        case .community: "Comunidad"
        case .insurance: "Seguros"
        case .mortgageInterest: "Intereses de hipoteca"
        case .repairs: "Reparación y conservación"
        case .supplies: "Suministros"
        case .management: "Administración y gestoría"
        case .agency: "Agencia inmobiliaria"
        case .legal: "Abogados y contratos"
        case .improvement: "Mejoras y reformas"
        case .other: "Otros"
        }
    }

    var symbol: String {
        switch self {
        case .taxes: "building.columns"
        case .community: "person.3"
        case .insurance: "shield.lefthalf.filled"
        case .mortgageInterest: "percent"
        case .repairs: "wrench.and.screwdriver"
        case .supplies: "bolt"
        case .management: "doc.text"
        case .agency: "key"
        case .legal: "scale.3d"
        case .improvement: "hammer"
        case .other: "ellipsis.circle"
        }
    }

    /// Índice en la paleta de `Theme`.
    var colorIndex: Int { Self.allCases.firstIndex(of: self) ?? 0 }

    /// Las mejoras no se deducen el año en que se pagan: aumentan el valor del inmueble y se amortizan.
    var isDeductible: Bool { self != .improvement }

    /// Si suele ser un gasto fijo (se repite y se sabe cuánto es) o variable. Cada gasto lo puede cambiar.
    var defaultNature: ExpenseNature {
        switch self {
        case .taxes, .community, .insurance, .mortgageInterest, .supplies, .management: .fixed
        case .repairs, .agency, .legal, .improvement, .other: .variable
        }
    }

    /// Intereses y reparaciones juntos no pueden superar los ingresos del inmueble en el año.
    var isCappedByIncome: Bool { self == .mortgageInterest || self == .repairs }

    var hint: String? {
        switch self {
        case .mortgageInterest: "Solo los intereses, no la parte de capital que devuelves."
        case .repairs: "Arreglos que mantienen el inmueble como estaba: pintura, fontanería, electrodomésticos…"
        case .improvement: "Obras que aumentan el valor o la vida del inmueble. No se deducen ese año: se amortizan."
        case .supplies: "Solo si los pagas tú y no se los repercutes al inquilino."
        default: nil
        }
    }
}

/// Un gasto de un inmueble, con la foto del ticket o la factura si la hay.
@Model
final class Expense {
    @Attribute(.unique) var id: UUID
    var date: Date
    var amount: Decimal
    var categoryRaw: String
    var concept: String
    var notes: String
    @Attribute(.externalStorage) var receipt: Data?
    var property: Property?
    /// «fixed» o «variable». Vacío: lo que toque por la categoría.
    var natureRaw: String = ""
    /// El gasto periódico que lo ha creado, si viene de uno.
    var recurring: RecurringExpense?

    init(date: Date = .now, amount: Decimal, category: ExpenseCategory, concept: String = "", property: Property? = nil) {
        self.id = UUID()
        self.date = date
        self.amount = amount
        self.categoryRaw = category.rawValue
        self.concept = concept
        self.notes = ""
        self.receipt = nil
        self.property = property
    }

    var category: ExpenseCategory {
        get { ExpenseCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }

    var nature: ExpenseNature {
        get { ExpenseNature(rawValue: natureRaw) ?? category.defaultNature }
        set { natureRaw = newValue.rawValue }
    }

    var title: String { concept.isEmpty ? category.name : concept }
}

/// Gasto fijo o variable, para la cuenta de resultados.
enum ExpenseNature: String, Codable, CaseIterable, Identifiable {
    case fixed, variable

    var id: String { rawValue }

    var name: String {
        switch self {
        case .fixed: "Fijo"
        case .variable: "Variable"
        }
    }

    var pluralName: String {
        switch self {
        case .fixed: "Gastos fijos"
        case .variable: "Gastos variables"
        }
    }
}

/// Cada cuánto se repite un gasto periódico.
enum ExpenseFrequency: String, Codable, CaseIterable, Identifiable {
    case monthly, bimonthly, quarterly, semiannual, annual

    var id: String { rawValue }

    var months: Int {
        switch self {
        case .monthly: 1
        case .bimonthly: 2
        case .quarterly: 3
        case .semiannual: 6
        case .annual: 12
        }
    }

    var name: String {
        switch self {
        case .monthly: "Mensual"
        case .bimonthly: "Bimestral"
        case .quarterly: "Trimestral"
        case .semiannual: "Semestral"
        case .annual: "Anual"
        }
    }

    /// «cada trimestre»
    var everyName: String {
        switch self {
        case .monthly: "cada mes"
        case .bimonthly: "cada dos meses"
        case .quarterly: "cada trimestre"
        case .semiannual: "cada seis meses"
        case .annual: "cada año"
        }
    }
}

/// Un gasto que se repite: la comunidad cada trimestre, el seguro cada año…
/// Cada vez que llega su fecha se apunta solo como un `Expense` normal, que luego se puede cambiar o borrar.
@Model
final class RecurringExpense {
    @Attribute(.unique) var id: UUID
    var amount: Decimal
    var categoryRaw: String
    var concept: String
    var natureRaw: String = ""
    var frequencyRaw: String
    /// Fecha del primer pago. Los siguientes caen el mismo día cada `frequency.months` meses.
    var startDate: Date
    /// Último pago, si deja de repetirse.
    var endDate: Date?
    /// Hasta qué día ya se han apuntado los gastos. Lo que se borre a mano antes de esa fecha no vuelve.
    var generatedThrough: Date?
    var createdAt: Date
    var property: Property?

    @Relationship(deleteRule: .nullify, inverse: \Expense.recurring) var occurrences: [Expense] = []

    init(amount: Decimal, category: ExpenseCategory, concept: String = "", frequency: ExpenseFrequency, startDate: Date, property: Property? = nil) {
        self.id = UUID()
        self.amount = amount
        self.categoryRaw = category.rawValue
        self.concept = concept
        self.frequencyRaw = frequency.rawValue
        self.startDate = Calendar.current.startOfDay(for: startDate)
        self.endDate = nil
        self.generatedThrough = nil
        self.createdAt = .now
        self.property = property
    }

    var category: ExpenseCategory {
        get { ExpenseCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }

    var frequency: ExpenseFrequency {
        get { ExpenseFrequency(rawValue: frequencyRaw) ?? .monthly }
        set { frequencyRaw = newValue.rawValue }
    }

    var nature: ExpenseNature {
        get { ExpenseNature(rawValue: natureRaw) ?? .fixed }
        set { natureRaw = newValue.rawValue }
    }

    var title: String { concept.isEmpty ? category.name : concept }

    /// Lo que cuesta en un año entero.
    var annualAmount: Decimal { amount * Decimal(12 / frequency.months) }

    func isActive(on date: Date = .now) -> Bool {
        guard let endDate else { return true }
        return Calendar.current.startOfDay(for: endDate) >= Calendar.current.startOfDay(for: date)
    }

    /// Las fechas de pago desde el principio hasta `limit` (incluido), sin pasar del final.
    func dueDates(through limit: Date, calendar: Calendar = .current) -> [Date] {
        var last = limit
        if let endDate {
            last = min(last, calendar.date(bySettingHour: 23, minute: 59, second: 59, of: endDate) ?? endDate)
        }
        var result: [Date] = []
        for index in 0..<1_200 {
            guard let date = calendar.date(byAdding: .month, value: index * frequency.months, to: startDate), date <= last else { break }
            result.append(date)
        }
        return result
    }

    /// Próximo pago que todavía no se ha apuntado.
    func nextDate(calendar: Calendar = .current) -> Date? {
        let after = generatedThrough ?? .distantPast
        for index in 0..<1_200 {
            guard let date = calendar.date(byAdding: .month, value: index * frequency.months, to: startDate) else { return nil }
            if let endDate, date > endDate { return nil }
            if date > after { return date }
        }
        return nil
    }
}
