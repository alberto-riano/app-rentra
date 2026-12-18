import SwiftData
import SwiftUI

struct TenantRow: View {
    let tenant: Tenant

    var body: some View {
        HStack(spacing: 12) {
            Avatar(name: tenant.name, isActive: tenant.isActive())
            VStack(alignment: .leading, spacing: 3) {
                Text(tenant.name).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            Text(Format.shortMoney(tenant.monthlyRent))
                .font(.system(.body, design: .rounded, weight: .semibold)).monospacedDigit()
        }
    }

    private var detail: String {
        if let end = tenant.endDate, !tenant.isActive() {
            return "\(Format.date(tenant.startDate)) – \(Format.date(end))"
        }
        let debt = tenant.payments.filter { $0.status() == .late }.reduce(Decimal(0)) { $0 + $1.remaining }
        let due = "Cobra el día \(tenant.dueDay)"
        return debt > 0 ? "\(due) · debe \(Format.money(debt))" : due
    }
}

struct TenantDetailView: View {
    @Bindable var tenant: Tenant
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var isEditing = false
    @State private var editingPayment: RentPayment?
    @State private var confirmsDelete = false

    private var payments: [RentPayment] { tenant.payments.sorted { $0.month > $1.month } }

    var body: some View {
        List {
            Section {
                LabeledContent("Inmueble", value: tenant.property?.name ?? "")
                LabeledContent("Renta", value: Format.money(tenant.monthlyRent))
                LabeledContent("Día de cobro", value: "\(tenant.dueDay)")
                LabeledContent("Entrada", value: Format.date(tenant.startDate))
                if let end = tenant.endDate {
                    LabeledContent("Salida", value: Format.date(end))
                }
                if let deposit = tenant.deposit {
                    LabeledContent("Fianza", value: Format.money(deposit))
                }
            }
            if !tenant.phone.isEmpty || !tenant.email.isEmpty {
                Section("Contacto") {
                    if !tenant.phone.isEmpty, let url = URL(string: "tel:\(tenant.phone.filter { !$0.isWhitespace })") {
                        Link(destination: url) { Label(tenant.phone, systemImage: "phone") }
                    }
                    if !tenant.email.isEmpty, let url = URL(string: "mailto:\(tenant.email)") {
                        Link(destination: url) { Label(tenant.email, systemImage: "envelope") }
                    }
                }
            }
            if !tenant.notes.isEmpty {
                Section("Notas") { Text(tenant.notes) }
            }
            Section {
                ForEach(payments) { payment in
                    Button { editingPayment = payment } label: {
                        HStack {
                            Text(Format.month(payment.month))
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(Format.money(payment.amountDue)).monospacedDigit()
                                StatusLabel(status: payment.status())
                            }
                        }
                    }
                    .tint(.primary)
                }
            } header: {
                Text("Mensualidades")
            } footer: {
                let totals = CollectionTotals(tenant.payments)
                if totals.expected > 0 {
                    Text("Cobrado \(Format.money(totals.collected)) de \(Format.money(totals.expected)).")
                }
            }
            Section {
                Button("Eliminar inquilino", role: .destructive) { confirmsDelete = true }
            } footer: {
                Text("Si se ha ido, mejor edítalo y pon la fecha de salida: así conservas su historial de pagos.")
            }
        }
        .navigationTitle(tenant.name)
        .toolbar { Button("Editar") { isEditing = true } }
        .sheet(isPresented: $isEditing) { TenantEditor(tenant: tenant, property: tenant.property) }
        .sheet(item: $editingPayment) { PaymentSheet(payment: $0) }
        .confirmationDialog("¿Eliminar a \(tenant.name)?", isPresented: $confirmsDelete, titleVisibility: .visible) {
            Button("Eliminar", role: .destructive) {
                dismiss()
                context.delete(tenant)
                try? context.save()
                Task { await RentNotifier.reschedule(in: context) }
            }
        } message: {
            Text("Se borrarán también sus mensualidades.")
        }
    }
}

struct TenantEditor: View {
    let tenant: Tenant?
    let property: Property?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var phone = ""
    @State private var email = ""
    @State private var rent: Decimal?
    @State private var dueDay = 1
    @State private var startDate = Date.now
    @State private var endDate: Date?
    @State private var deposit: Decimal?
    @State private var notes = ""
    @State private var pastMonthsPaid = true

    var body: some View {
        NavigationStack {
            Form {
                Section("Inquilino") {
                    TextField("Nombre y apellidos", text: $name).textContentType(.name)
                    TextField("Teléfono", text: $phone).keyboardType(.phonePad).textContentType(.telephoneNumber)
                    TextField("Correo", text: $email)
                        .keyboardType(.emailAddress).textContentType(.emailAddress)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                }
                Section {
                    AmountField("Renta mensual", amount: $rent)
                    Picker("Día de cobro", selection: $dueDay) {
                        ForEach(1...28, id: \.self) { Text("Día \($0)").tag($0) }
                    }
                } header: {
                    Text("Renta")
                } footer: {
                    Text("Hasta el día 28, para que exista en todos los meses. Si cambias la renta, se actualizan las mensualidades sin cobrar desde este mes.")
                }
                Section("Contrato") {
                    DatePicker("Entrada", selection: $startDate, displayedComponents: .date)
                    OptionalDatePicker(title: "Fecha de salida", date: $endDate)
                    AmountField("Fianza", amount: $deposit)
                    if tenant == nil, startsBeforeThisMonth {
                        Toggle("Los meses anteriores ya están cobrados", isOn: $pastMonthsPaid)
                    }
                }
                Section("Notas") {
                    TextField("Avalista, IBAN, condiciones…", text: $notes, axis: .vertical).lineLimit(3...)
                }
            }
            .navigationTitle(tenant == nil ? "Nuevo inquilino" : "Editar inquilino")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { save() }.disabled(name.trimmed.isEmpty || (rent ?? 0) <= 0)
                }
            }
            .onAppear(perform: load)
        }
    }

    private var startsBeforeThisMonth: Bool {
        startDate < Calendar.current.startOfMonth(for: .now)
    }

    private func load() {
        guard let tenant else { return }
        name = tenant.name
        phone = tenant.phone
        email = tenant.email
        rent = tenant.monthlyRent
        dueDay = tenant.dueDay
        startDate = tenant.startDate
        endDate = tenant.endDate
        deposit = tenant.deposit
        notes = tenant.notes
    }

    private func save() {
        let rent = rent ?? 0
        let target = tenant ?? Tenant(name: name.trimmed, monthlyRent: rent)
        if tenant == nil {
            context.insert(target)
            target.property = property
        }
        let rentChanged = target.monthlyRent != rent
        target.name = name.trimmed
        target.phone = phone.trimmed
        target.email = email.trimmed
        target.monthlyRent = rent
        target.dueDay = dueDay
        target.startDate = startDate
        target.endDate = endDate
        target.deposit = deposit
        target.notes = notes.trimmed
        if rentChanged { RentService.applyRentChange(to: target) }
        // Al adelantar la salida, sobran las mensualidades sin cobrar de después.
        for payment in Array(target.payments) where !target.owesRent(forMonth: payment.month) && payment.amountPaid == 0 {
            context.delete(payment)
        }
        try? context.save()
        RentService.generatePayments(in: context)
        if tenant == nil, pastMonthsPaid { RentService.markPastMonthsPaid(for: target) }
        try? context.save()
        Task { await RentNotifier.reschedule(in: context) }
        dismiss()
    }
}

#Preview {
    let container = AppDatabase.preview
    let tenant = try! container.mainContext.fetch(FetchDescriptor<Tenant>()).first!
    return NavigationStack { TenantDetailView(tenant: tenant) }.modelContainer(container)
}
