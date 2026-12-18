import SwiftData
import SwiftUI

/// Los gastos que se repiten: la comunidad cada trimestre, el seguro cada año…
struct RecurringExpensesView: View {
    /// Solo los de este inmueble, o todos con `nil`.
    let property: Property?
    @Environment(\.modelContext) private var context
    @Query(sort: \RecurringExpense.createdAt) private var all: [RecurringExpense]
    @State private var editing: RecurringExpense?
    @State private var isAdding = false

    private var templates: [RecurringExpense] {
        guard let property else { return all }
        return all.filter { $0.property?.id == property.id }
    }

    var body: some View {
        let active = templates.filter { $0.isActive() }
        let finished = templates.filter { !$0.isActive() }
        List {
            if !active.isEmpty {
                Section {
                    HeroCard {
                        HeroAmount(
                            title: "Gastos periódicos al año",
                            value: Format.money(RecurringService.annualTotal(active)),
                            detail: "Unos \(Format.shortMoney((RecurringService.annualTotal(active) / 12).rounded(scale: 0))) al mes"
                        )
                    }
                    .heroRow()
                }
                Section("Activos") {
                    ForEach(active) { row($0) }
                }
            }
            if !finished.isEmpty {
                Section("Terminados") {
                    ForEach(finished) { row($0) }
                }
            }
        }
        .overlay {
            if templates.isEmpty {
                ContentUnavailableView {
                    Label("Sin gastos periódicos", systemImage: "repeat")
                } description: {
                    Text("La comunidad, el seguro, el IBI o la hipoteca se apuntan solos cada vez que toca: cada mes, cada trimestre o cada año.")
                } actions: {
                    Button("Añadir gasto periódico") { isAdding = true }.buttonStyle(.borderedProminent)
                }
            }
        }
        .navigationTitle("Gastos periódicos")
        .toolbar {
            Button("Añadir gasto periódico", systemImage: "plus") { isAdding = true }
        }
        .sheet(isPresented: $isAdding) { RecurringExpenseEditor(template: nil, property: property) }
        .sheet(item: $editing) { RecurringExpenseEditor(template: $0, property: $0.property) }
    }

    private func row(_ template: RecurringExpense) -> some View {
        Button { editing = template } label: {
            RecurringExpenseRow(template: template, showsProperty: property == nil)
        }
        .tint(.primary)
    }
}

struct RecurringExpenseRow: View {
    let template: RecurringExpense
    var showsProperty = true

    var body: some View {
        HStack(spacing: 12) {
            SymbolBadge(symbol: template.category.symbol, color: template.isActive() ? Theme.color(template.category) : .secondary)
            VStack(alignment: .leading, spacing: 3) {
                Text(template.title).font(.headline).lineLimit(1)
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 3) {
                Text(Format.money(template.amount)).font(.system(.headline, design: .rounded, weight: .semibold)).monospacedDigit()
                Text(template.frequency.name).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        var parts: [String] = []
        if showsProperty, let name = template.property?.name { parts.append(name) }
        if template.isActive(), let next = template.nextDate() {
            parts.append("Próximo: \(Format.shortDate(next))")
        } else if let end = template.endDate {
            parts.append("Hasta \(Format.shortMonth(end))")
        }
        parts.append(template.nature.name)
        return parts.joined(separator: " · ")
    }
}

/// Crear o cambiar un gasto periódico. Los cambios valen para los próximos; los ya apuntados se quedan como están.
struct RecurringExpenseEditor: View {
    let template: RecurringExpense?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Property.createdAt) private var properties: [Property]
    @State private var propertyID: UUID?
    @State private var amount: Decimal?
    @State private var category = ExpenseCategory.community
    @State private var nature = ExpenseNature.fixed
    @State private var concept = ""
    @State private var frequency = ExpenseFrequency.quarterly
    @State private var startDate = Date.now
    @State private var endDate: Date?
    @State private var confirmsDelete = false

    init(template: RecurringExpense?, property: Property?) {
        self.template = template
        _propertyID = State(initialValue: property?.id)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    AmountField("Importe", amount: $amount)
                    Picker("Se repite", selection: $frequency) {
                        ForEach(ExpenseFrequency.allCases) { Text($0.name).tag($0) }
                    }
                    Picker("Inmueble", selection: $propertyID) {
                        if propertyID == nil { Text("Elige").tag(UUID?.none) }
                        ForEach(properties) { Text($0.name).tag(UUID?.some($0.id)) }
                    }
                } footer: {
                    if let amount, amount > 0 {
                        Text("Son \(Format.money(amount * Decimal(12 / frequency.months))) al año.")
                    }
                }
                Section {
                    Picker("Categoría", selection: $category) {
                        ForEach(ExpenseCategory.allCases) { Label($0.name, systemImage: $0.symbol).tag($0) }
                    }
                    .pickerStyle(.navigationLink)
                    TextField("Concepto, p. ej. «Comunidad»", text: $concept)
                    Picker("Tipo", selection: $nature) {
                        ForEach(ExpenseNature.allCases) { Text($0.name).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                Section {
                    DatePicker(template == nil ? "Primer pago" : "Desde", selection: $startDate, displayedComponents: .date)
                        .disabled(template != nil)
                    OptionalDatePicker(title: "Termina", date: $endDate)
                } header: {
                    Text("Fechas")
                } footer: {
                    Text(template == nil
                         ? "Se apunta un gasto en cada fecha desde el primer pago hasta hoy, y después cada vez que toque. Si ya los tenías apuntados a mano, pon como primer pago el siguiente."
                         : "Los cambios valen para los próximos gastos. Los ya apuntados se quedan como están y se pueden cambiar uno a uno.")
                }
                if template != nil {
                    Section {
                        if endDate == nil {
                            Button("Dejar de repetir desde hoy", systemImage: "stop.circle") { endDate = .now }
                        }
                        Button("Eliminar gasto periódico", role: .destructive) { confirmsDelete = true }
                    }
                }
            }
            .navigationTitle(template == nil ? "Nuevo gasto periódico" : "Gasto periódico")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { save() }.disabled((amount ?? 0) <= 0 || propertyID == nil)
                }
            }
            .onAppear(perform: load)
            .onChange(of: category) { _, newValue in
                if template == nil { nature = newValue.defaultNature }
            }
            .confirmationDialog("¿Eliminar este gasto periódico?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                Button("Eliminar", role: .destructive) { delete() }
            } message: {
                Text("Dejará de apuntarse. Los gastos que ya se apuntaron se quedan.")
            }
        }
    }

    private func load() {
        if propertyID == nil, properties.count == 1 { propertyID = properties[0].id }
        guard let template else { return }
        amount = template.amount
        category = template.category
        nature = template.nature
        concept = template.concept
        frequency = template.frequency
        startDate = template.startDate
        endDate = template.endDate
        propertyID = template.property?.id
    }

    private func save() {
        guard let amount, let property = properties.first(where: { $0.id == propertyID }) else { return }
        let target = template ?? RecurringExpense(amount: amount, category: category, frequency: frequency, startDate: startDate)
        if template == nil { context.insert(target) }
        target.amount = amount
        target.category = category
        target.nature = nature
        target.concept = concept.trimmed
        target.frequency = frequency
        target.endDate = endDate
        target.property = property
        RecurringService.generate(target, in: context)
        try? context.save()
        dismiss()
    }

    private func delete() {
        if let template { context.delete(template) }
        try? context.save()
        dismiss()
    }
}

#Preview {
    NavigationStack { RecurringExpensesView(property: nil) }.modelContainer(AppDatabase.preview)
}
