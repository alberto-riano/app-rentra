import SwiftData
import SwiftUI

struct PropertiesView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Property.createdAt) private var properties: [Property]
    @State private var isAdding = false

    var body: some View {
        NavigationStack {
            List {
                if !properties.isEmpty {
                    Section { hero.heroRow() }
                }
                ForEach(properties) { property in
                    NavigationLink(value: property) { PropertyRow(property: property) }
                }
            }
            .overlay {
                if properties.isEmpty {
                    ContentUnavailableView {
                        Label("Sin inmuebles", systemImage: "building.2")
                    } description: {
                        Text("Añade tu primer piso, local o garaje y después sus inquilinos.")
                    } actions: {
                        Button("Añadir inmueble") { isAdding = true }.buttonStyle(.borderedProminent)
                    }
                }
            }
            .navigationTitle("Inmuebles")
            .navigationDestination(for: Property.self) { PropertyDetailView(property: $0) }
            .navigationDestination(for: Tenant.self) { TenantDetailView(tenant: $0) }
            .navigationDestination(for: Expense.self) { ExpenseDetailView(expense: $0) }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Añadir inmueble", systemImage: "plus") { isAdding = true }
                }
            }
            .sheet(isPresented: $isAdding) { PropertyEditor(property: nil) }
        }
    }

    private var hero: some View {
        let rented = properties.filter(\.isRented).count
        let rent = properties.reduce(Decimal(0)) { $0 + $1.monthlyRent * $1.ownershipPercent / 100 }
        let occupancy = properties.isEmpty ? 0 : Double(rented) / Double(properties.count)
        let year = Calendar.current.year(of: .now)
        let pnl = ProfitAndLoss(properties: properties, year: year)
        return HeroCard {
            HeroAmount(title: "Renta al mes", value: Format.money(rent), detail: "Tu parte, según la titularidad")
            VStack(alignment: .leading, spacing: 10) {
                HeroProgress(value: occupancy)
                HStack {
                    HeroMetric(value: "\(rented) de \(properties.count)", title: "Alquilados")
                    HeroMetric(value: Format.percent(Decimal(occupancy * 100).rounded(scale: 0)), title: "Ocupación")
                    HeroMetric(value: Format.shortMoney(pnl.netResult), title: "Resultado \(String(year))")
                }
            }
        }
    }
}

struct PropertyRow: View {
    let property: Property

    var body: some View {
        HStack(spacing: 12) {
            SymbolBadge(symbol: property.kind.symbol, color: property.isRented ? .accentColor : .secondary)
            VStack(alignment: .leading, spacing: 3) {
                Text(property.name).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if property.isRented {
                VStack(alignment: .trailing, spacing: 3) {
                    Text(Format.shortMoney(property.monthlyRent))
                        .font(.system(.headline, design: .rounded, weight: .semibold)).monospacedDigit()
                    Text("al mes").font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Text("Libre")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(.quaternary, in: .capsule)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    private var detail: String {
        let tenants = property.activeTenants().map(\.name)
        if !tenants.isEmpty { return tenants.joined(separator: ", ") }
        return property.location.isEmpty ? property.kind.name : property.location
    }
}

struct PropertyDetailView: View {
    @Bindable var property: Property
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var isEditing = false
    @State private var isAddingTenant = false
    @State private var isAddingExpense = false
    @State private var confirmsDelete = false

    private var year: Int { Calendar.current.year(of: .now) }

    var body: some View {
        let pnl = ProfitAndLoss(property: property, year: year)
        List {
            Section {
                LabeledContent("Tipo", value: property.kind.name)
                if !property.location.isEmpty {
                    LabeledContent("Dirección", value: property.location)
                }
                if property.ownershipPercent != 100 {
                    LabeledContent("Titularidad", value: Format.percent(property.ownershipPercent))
                }
                if let yearly = TaxSummary.yearlyAmortization(of: property) {
                    LabeledContent("Amortización al año", value: Format.money(yearly * min(max(property.ownershipPercent, 0), 100) / 100))
                }
                if !property.notes.isEmpty {
                    Text(property.notes).foregroundStyle(.secondary)
                }
            }

            Section {
                ForEach(property.activeTenants()) { tenant in
                    NavigationLink(value: tenant) { TenantRow(tenant: tenant) }
                }
                Button("Añadir inquilino", systemImage: "person.badge.plus") { isAddingTenant = true }
            } header: {
                Text("Inquilinos")
            }

            let past = pastTenants
            if !past.isEmpty {
                Section("Inquilinos anteriores") {
                    ForEach(past) { tenant in
                        NavigationLink(value: tenant) { TenantRow(tenant: tenant) }
                    }
                }
            }

            Section {
                NavigationLink {
                    PropertyProfitAndLossView(property: property, year: year)
                } label: {
                    HStack {
                        StatTile(value: Format.shortMoney(pnl.income), title: "Ingresos", color: Theme.income)
                        StatTile(value: Format.shortMoney(pnl.operatingExpenses + pnl.financial), title: "Gastos", color: Theme.expense)
                        StatTile(value: Format.shortMoney(pnl.netResult), title: "Resultado", color: Theme.result(pnl.netResult))
                    }
                    .padding(.vertical, 4)
                }
            } header: {
                Text("En \(String(year))")
            } footer: {
                Text("Rentas del año menos gastos fijos, variables e intereses. Las mejoras van aparte.")
            }

            Section {
                ForEach(recentExpenses) { expense in
                    NavigationLink(value: expense) { ExpenseRow(expense: expense, showsProperty: false) }
                }
                Button("Añadir gasto", systemImage: "plus.circle") { isAddingExpense = true }
            } header: {
                Text("Últimos gastos")
            }

            Section {
                Button("Eliminar inmueble", role: .destructive) { confirmsDelete = true }
            }
        }
        .navigationTitle(property.name)
        .toolbar {
            Button("Editar") { isEditing = true }
        }
        .sheet(isPresented: $isEditing) { PropertyEditor(property: property) }
        .sheet(isPresented: $isAddingTenant) { TenantEditor(tenant: nil, property: property) }
        .sheet(isPresented: $isAddingExpense) { ExpenseEditor(expense: nil, property: property) }
        .confirmationDialog("¿Eliminar «\(property.name)»?", isPresented: $confirmsDelete, titleVisibility: .visible) {
            Button("Eliminar", role: .destructive) {
                dismiss()
                context.delete(property)
                try? context.save()
                Task { await RentNotifier.reschedule(in: context) }
            }
        } message: {
            Text("Se borrarán también sus inquilinos, cobros y gastos.")
        }
    }

    private var pastTenants: [Tenant] {
        let active = Set(property.activeTenants().map(\.id))
        return property.tenants.filter { !active.contains($0.id) }.sorted { $0.startDate > $1.startDate }
    }

    private var recentExpenses: [Expense] {
        Array(property.expenses.sorted { $0.date > $1.date }.prefix(5))
    }
}

struct PropertyEditor: View {
    let property: Property?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var kind = PropertyKind.flat
    @State private var address = ""
    @State private var city = ""
    @State private var ownership: Decimal = 100
    @State private var notes = ""
    @State private var acquisitionCost: Decimal?
    @State private var cadastralValue: Decimal?
    @State private var cadastralConstructionValue: Decimal?
    @State private var acquisitionDate: Date?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nombre, p. ej. «Piso Chamberí»", text: $name)
                    Picker("Tipo", selection: $kind) {
                        ForEach(PropertyKind.allCases) { Label($0.name, systemImage: $0.symbol).tag($0) }
                    }
                }
                Section("Dirección") {
                    TextField("Calle, número y piso", text: $address)
                    TextField("Municipio", text: $city)
                }
                Section {
                    LabeledField("Titularidad") {
                        HStack(spacing: 4) {
                            TextField("100", value: $ownership, format: .number.precision(.fractionLength(0...2)))
                                .keyboardType(.decimalPad)
                            Text("%").foregroundStyle(.secondary)
                        }
                    }
                } footer: {
                    Text("Qué parte del inmueble es tuya. Si es a medias con otra persona, pon 50: el resumen fiscal te asigna esa parte de ingresos y gastos.")
                }
                Section {
                    AmountField("Coste de compra", amount: $acquisitionCost)
                    AmountField("Valor catastral", amount: $cadastralValue)
                    AmountField("De ello, construcción", amount: $cadastralConstructionValue)
                    OptionalDatePicker(title: "Fecha de compra", date: $acquisitionDate)
                } header: {
                    Text("Compra y catastro")
                } footer: {
                    Text("El coste es el precio de la escritura más notaría, registro e impuestos de la compra. El valor catastral y su parte de construcción vienen en el recibo del IBI. Sirven para la amortización del 3 % anual en la renta.")
                }
                Section("Notas") {
                    TextField("Referencia catastral, administrador, llaves…", text: $notes, axis: .vertical).lineLimit(3...)
                }
            }
            .navigationTitle(property == nil ? "Nuevo inmueble" : "Editar inmueble")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { save() }.disabled(name.trimmed.isEmpty)
                }
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard let property else { return }
        name = property.name
        kind = property.kind
        address = property.address
        city = property.city
        ownership = property.ownershipPercent
        notes = property.notes
        acquisitionCost = property.acquisitionCost
        cadastralValue = property.cadastralValue
        cadastralConstructionValue = property.cadastralConstructionValue
        acquisitionDate = property.acquisitionDate
    }

    private func save() {
        let target = property ?? Property(name: name.trimmed)
        if property == nil { context.insert(target) }
        target.name = name.trimmed
        target.kind = kind
        target.address = address.trimmed
        target.city = city.trimmed
        target.ownershipPercent = min(max(ownership, 0), 100)
        target.notes = notes.trimmed
        target.acquisitionCost = acquisitionCost.flatMap { $0 > 0 ? $0 : nil }
        target.cadastralValue = cadastralValue.flatMap { $0 > 0 ? $0 : nil }
        target.cadastralConstructionValue = cadastralConstructionValue.flatMap { $0 > 0 ? $0 : nil }
        target.acquisitionDate = acquisitionDate
        try? context.save()
        dismiss()
    }
}

#Preview {
    PropertiesView().modelContainer(AppDatabase.preview)
}
