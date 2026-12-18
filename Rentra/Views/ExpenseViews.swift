import PhotosUI
import SwiftData
import SwiftUI

struct ExpensesView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Expense.date, order: .reverse) private var expenses: [Expense]
    @Query(sort: \Property.createdAt) private var properties: [Property]
    @Query private var recurring: [RecurringExpense]
    @State private var propertyID: UUID?
    @State private var isAdding = false

    private var filtered: [Expense] {
        guard let propertyID else { return expenses }
        return expenses.filter { $0.property?.id == propertyID }
    }

    private var filteredRecurring: [RecurringExpense] {
        guard let propertyID else { return recurring }
        return recurring.filter { $0.property?.id == propertyID }
    }

    private var months: [(month: Date, expenses: [Expense])] {
        let calendar = Calendar.current
        let groups = Dictionary(grouping: filtered) { calendar.startOfMonth(for: $0.date) }
        return groups.keys.sorted(by: >).map { ($0, groups[$0]!) }
    }

    private var selectedProperty: Property? { properties.first { $0.id == propertyID } }

    var body: some View {
        NavigationStack {
            List {
                if !properties.isEmpty && !filtered.isEmpty {
                    Section { hero.heroRow() }
                }
                if !properties.isEmpty {
                    Section {
                        NavigationLink {
                            RecurringExpensesView(property: selectedProperty)
                        } label: {
                            recurringRow
                        }
                    }
                }
                ForEach(months, id: \.month) { group in
                    Section {
                        ForEach(group.expenses) { expense in
                            NavigationLink(value: expense) { ExpenseRow(expense: expense, showsProperty: propertyID == nil) }
                        }
                    } header: {
                        HStack {
                            Text(Format.month(group.month))
                            Spacer()
                            Text(Format.money(group.expenses.reduce(0) { $0 + $1.amount })).monospacedDigit()
                        }
                    }
                }
            }
            .overlay {
                if properties.isEmpty {
                    ContentUnavailableView(
                        "Primero, un inmueble",
                        systemImage: "building.2",
                        description: Text("Los gastos se apuntan en un inmueble. Añade uno en la pestaña Inmuebles.")
                    )
                } else if filtered.isEmpty && filteredRecurring.isEmpty {
                    ContentUnavailableView(
                        "Sin gastos",
                        systemImage: "receipt",
                        description: Text("Apunta el IBI, la comunidad, los seguros o las reparaciones con el botón +, con foto del ticket si la tienes. Los que se repiten, como la comunidad cada trimestre, se apuntan solos.")
                    )
                }
            }
            .navigationTitle(selectedProperty?.name ?? "Gastos")
            .navigationDestination(for: Expense.self) { ExpenseDetailView(expense: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu("Inmueble", systemImage: propertyID == nil ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill") {
                        Picker("Inmueble", selection: $propertyID) {
                            Text("Todos").tag(UUID?.none)
                            ForEach(properties) { Text($0.name).tag(UUID?.some($0.id)) }
                        }
                    }
                    .disabled(properties.count < 2)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Añadir gasto", systemImage: "plus") { isAdding = true }.disabled(properties.isEmpty)
                }
            }
            .sheet(isPresented: $isAdding) { ExpenseEditor(expense: nil, property: selectedProperty) }
            .onAppear { RecurringService.generate(in: context) }
        }
    }

    private var hero: some View {
        let year = Calendar.current.year(of: .now)
        let thisYear = filtered.filter { Calendar.current.year(of: $0.date) == year }
        let total = thisYear.reduce(Decimal(0)) { $0 + $1.amount }
        let fixed = thisYear.filter { $0.nature == .fixed }.reduce(Decimal(0)) { $0 + $1.amount }
        let share = total > 0 ? NSDecimalNumber(decimal: fixed / total).doubleValue : 0
        return HeroCard {
            HeroAmount(title: "Gastado en \(String(year))", value: Format.money(total))
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    HeroMetric(value: Format.shortMoney(fixed), title: "Fijos")
                    HeroMetric(value: Format.shortMoney(total - fixed), title: "Variables")
                    HeroMetric(value: Format.shortMoney(RecurringService.annualTotal(filteredRecurring)), title: "Periódicos al año")
                }
                HeroProgress(value: share)
            }
        }
    }

    private var recurringRow: some View {
        let active = filteredRecurring.filter { $0.isActive() }
        return HStack(spacing: 12) {
            SymbolBadge(symbol: "repeat", color: .accentColor)
            VStack(alignment: .leading, spacing: 3) {
                Text("Gastos periódicos").font(.headline)
                Text(active.isEmpty
                     ? "Comunidad, seguros, IBI… se apuntan solos"
                     : active.count == 1 ? "1 activo" : "\(active.count) activos")
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if !active.isEmpty {
                Text("\(Format.shortMoney(RecurringService.annualTotal(active)))/año")
                    .font(.system(.subheadline, design: .rounded, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

struct ExpenseRow: View {
    let expense: Expense
    var showsProperty = true

    var body: some View {
        HStack(spacing: 12) {
            SymbolBadge(symbol: expense.category.symbol, color: Theme.color(expense.category))
            VStack(alignment: .leading, spacing: 3) {
                Text(expense.title).font(.headline).lineLimit(1)
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 3) {
                Text(Format.money(expense.amount)).font(.system(.headline, design: .rounded, weight: .semibold)).monospacedDigit()
                HStack(spacing: 4) {
                    if expense.recurring != nil {
                        Image(systemName: "repeat").accessibilityLabel("Periódico")
                    }
                    if expense.receipt != nil {
                        Image(systemName: "paperclip").accessibilityLabel("Con ticket")
                    }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    private var subtitle: String {
        var parts = [Format.shortDate(expense.date)]
        if showsProperty, let name = expense.property?.name { parts.append(name) }
        if !expense.concept.isEmpty { parts.append(expense.category.name) }
        return parts.joined(separator: " · ")
    }
}

struct ExpenseDetailView: View {
    let expense: Expense
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var isEditing = false
    @State private var confirmsDelete = false
    @State private var showsReceipt = false

    var body: some View {
        List {
            Section {
                LabeledContent("Importe", value: Format.money(expense.amount))
                LabeledContent("Fecha", value: Format.date(expense.date))
                LabeledContent("Categoría") {
                    Label(expense.category.name, systemImage: expense.category.symbol)
                }
                LabeledContent("Inmueble", value: expense.property?.name ?? "")
                LabeledContent("Tipo", value: expense.nature.name)
                if let recurring = expense.recurring {
                    LabeledContent("Se repite", value: recurring.frequency.name)
                }
                if !expense.category.isDeductible {
                    Text("Las mejoras no se deducen el año en que se pagan: se amortizan.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            if !expense.notes.isEmpty {
                Section("Notas") { Text(expense.notes) }
            }
            if let data = expense.receipt, let image = UIImage(data: data) {
                Section("Ticket o factura") {
                    Button { showsReceipt = true } label: {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 320).frame(maxWidth: .infinity)
                    }
                    .accessibilityLabel("Ver el ticket")
                }
            }
            Section {
                Button("Eliminar gasto", role: .destructive) { confirmsDelete = true }
            }
        }
        .navigationTitle(expense.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Editar") { isEditing = true } }
        .sheet(isPresented: $isEditing) { ExpenseEditor(expense: expense, property: expense.property) }
        .fullScreenCover(isPresented: $showsReceipt) {
            if let data = expense.receipt, let image = UIImage(data: data) { ReceiptViewer(image: image) }
        }
        .confirmationDialog("¿Eliminar este gasto?", isPresented: $confirmsDelete, titleVisibility: .visible) {
            Button("Eliminar", role: .destructive) {
                dismiss()
                context.delete(expense)
                try? context.save()
            }
        }
    }
}

struct ExpenseEditor: View {
    let expense: Expense?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Property.createdAt) private var properties: [Property]
    @State private var propertyID: UUID?
    @State private var amount: Decimal?
    @State private var date = Date.now
    @State private var category = ExpenseCategory.repairs
    @State private var nature = ExpenseCategory.repairs.defaultNature
    @State private var natureChosen = false
    @State private var frequency: ExpenseFrequency?
    @State private var concept = ""
    @State private var notes = ""
    @State private var receipt: Data?
    @State private var photoItem: PhotosPickerItem?
    @State private var isTakingPhoto = false

    init(expense: Expense?, property: Property?) {
        self.expense = expense
        _propertyID = State(initialValue: property?.id)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    AmountField("Importe", amount: $amount)
                    DatePicker("Fecha", selection: $date, displayedComponents: .date)
                    Picker("Inmueble", selection: $propertyID) {
                        if propertyID == nil { Text("Elige").tag(UUID?.none) }
                        ForEach(properties) { Text($0.name).tag(UUID?.some($0.id)) }
                    }
                }
                Section {
                    Picker("Categoría", selection: $category) {
                        ForEach(ExpenseCategory.allCases) { Label($0.name, systemImage: $0.symbol).tag($0) }
                    }
                    .pickerStyle(.navigationLink)
                    TextField("Concepto, p. ej. «Fontanero»", text: $concept)
                } footer: {
                    if let hint = category.hint { Text(hint) }
                }
                Section {
                    Picker("Tipo", selection: natureBinding) {
                        ForEach(ExpenseNature.allCases) { Text($0.name).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    if let recurring = expense?.recurring {
                        LabeledContent("Se repite", value: recurring.frequency.name)
                    } else {
                        Picker("Se repite", selection: $frequency) {
                            Text("No").tag(ExpenseFrequency?.none)
                            ForEach(ExpenseFrequency.allCases) { Text($0.name).tag(ExpenseFrequency?.some($0)) }
                        }
                    }
                } header: {
                    Text("Fijo o variable")
                } footer: {
                    if expense?.recurring != nil {
                        Text("Viene de un gasto periódico. Para cambiar el importe de los próximos, ve a Gastos > Gastos periódicos.")
                    } else if let frequency {
                        Text("Se apuntará solo \(frequency.everyName) a partir de esta fecha, con el mismo importe. Lo puedes cambiar o parar en Gastos > Gastos periódicos.")
                    } else {
                        Text("Para la cuenta de resultados. Fijos: comunidad, IBI, seguros… Variables: reparaciones, imprevistos.")
                    }
                }
                Section("Ticket o factura") {
                    if let receipt, let image = UIImage(data: receipt) {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 220).frame(maxWidth: .infinity)
                        Button("Quitar foto", systemImage: "trash", role: .destructive) { self.receipt = nil }
                    }
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button("Hacer foto", systemImage: "camera") { isTakingPhoto = true }
                    }
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label(receipt == nil ? "Elegir de Fotos" : "Cambiar por otra de Fotos", systemImage: "photo")
                    }
                }
                Section("Notas") {
                    TextField("Opcional", text: $notes, axis: .vertical)
                }
            }
            .navigationTitle(expense == nil ? "Nuevo gasto" : "Editar gasto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { save() }.disabled((amount ?? 0) <= 0 || propertyID == nil)
                }
            }
            .onAppear(perform: load)
            .onChange(of: category) { _, newValue in
                if !natureChosen { nature = newValue.defaultNature }
            }
            .onChange(of: photoItem) { _, item in
                Task {
                    guard let data = try? await item?.loadTransferable(type: Data.self) else { return }
                    receipt = ReceiptImage.compress(data: data)
                }
            }
            .fullScreenCover(isPresented: $isTakingPhoto) {
                CameraPicker { image in receipt = ReceiptImage.compress(image) }.ignoresSafeArea()
            }
        }
    }

    private func load() {
        if propertyID == nil, properties.count == 1 { propertyID = properties[0].id }
        guard let expense else { return }
        amount = expense.amount
        date = expense.date
        category = expense.category
        nature = expense.nature
        natureChosen = !expense.natureRaw.isEmpty
        concept = expense.concept
        notes = expense.notes
        receipt = expense.receipt
        propertyID = expense.property?.id
    }

    private func save() {
        guard let amount, let property = properties.first(where: { $0.id == propertyID }) else { return }
        let target = expense ?? Expense(amount: amount, category: category)
        if expense == nil { context.insert(target) }
        target.amount = amount
        target.date = date
        target.category = category
        target.concept = concept.trimmed
        target.notes = notes.trimmed
        target.receipt = receipt
        target.property = property
        if natureChosen || !target.natureRaw.isEmpty { target.nature = nature }
        if let frequency, target.recurring == nil {
            let recurring = RecurringExpense(amount: amount, category: category, concept: concept.trimmed, frequency: frequency, startDate: date)
            context.insert(recurring)
            recurring.natureRaw = natureChosen ? nature.rawValue : category.defaultNature.rawValue
            recurring.property = property
            recurring.generatedThrough = date
            target.recurring = recurring
            RecurringService.generate(recurring, in: context)
        }
        try? context.save()
        dismiss()
    }

    private var natureBinding: Binding<ExpenseNature> {
        Binding { nature } set: {
            nature = $0
            natureChosen = true
        }
    }
}

/// La cámara del sistema, para fotografiar el ticket.
struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onImage(image) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

/// El ticket a pantalla completa, con zoom.
struct ReceiptViewer: View {
    let image: UIImage
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView([.horizontal, .vertical]) {
                Image(uiImage: image).resizable().scaledToFit().containerRelativeFrame([.horizontal])
            }
            .background(.black)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Cerrar") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    ShareLink(item: Image(uiImage: image), preview: SharePreview("Ticket", image: Image(uiImage: image)))
                }
            }
        }
    }
}

#Preview {
    ExpensesView().modelContainer(AppDatabase.preview)
}
