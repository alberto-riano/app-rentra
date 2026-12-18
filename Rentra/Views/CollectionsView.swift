import SwiftData
import SwiftUI

/// Pantalla principal: quién ha pagado este mes y quién no.
struct CollectionsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \RentPayment.month) private var payments: [RentPayment]
    @Query private var tenants: [Tenant]
    @State private var month = Calendar.current.startOfMonth(for: .now)
    @State private var editing: RentPayment?

    private var monthPayments: [RentPayment] { RentService.payments(payments, inMonth: month) }
    private var arrears: [RentPayment] { RentService.arrears(payments, before: month) }

    private var sections: [(status: PaymentStatus, payments: [RentPayment])] {
        let groups = Dictionary(grouping: monthPayments) { $0.status() }
        return PaymentStatus.allCases.compactMap { status in
            guard let items = groups[status], !items.isEmpty else { return nil }
            return (status, items.sorted { ($0.dueDate, $0.tenant?.name ?? "") < ($1.dueDate, $1.tenant?.name ?? "") })
        }
    }

    private var isCurrentMonth: Bool { Calendar.current.isDate(month, equalTo: .now, toGranularity: .month) }

    var body: some View {
        NavigationStack {
            List {
                if !monthPayments.isEmpty {
                    Section { hero.heroRow() }
                }
                if !arrears.isEmpty {
                    Section {
                        ForEach(arrears) { payment in row(payment, showsMonth: true) }
                    } header: {
                        HStack {
                            Text("Atrasos de meses anteriores")
                            Spacer()
                            Text(Format.money(arrears.reduce(0) { $0 + $1.remaining })).monospacedDigit()
                        }
                    }
                }
                ForEach(sections, id: \.status) { section in
                    Section {
                        ForEach(section.payments) { payment in row(payment, showsMonth: false) }
                    } header: {
                        HStack {
                            Text(section.status.sectionTitle)
                            Spacer()
                            Text("\(section.payments.count)").monospacedDigit()
                        }
                    }
                }
            }
            .overlay {
                if tenants.isEmpty {
                    ContentUnavailableView(
                        "Sin inquilinos todavía",
                        systemImage: "person.2",
                        description: Text("Añade un inmueble y su inquilino en la pestaña Inmuebles. Las mensualidades aparecerán aquí cada mes.")
                    )
                } else if monthPayments.isEmpty && arrears.isEmpty {
                    ContentUnavailableView("Nada que cobrar en \(Format.monthName(month))", systemImage: "calendar")
                }
            }
            .navigationTitle(Format.month(month))
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Mes anterior", systemImage: "chevron.left") { move(-1) }
                    if !isCurrentMonth {
                        Button("Hoy") { month = Calendar.current.startOfMonth(for: .now) }
                    }
                    Button("Mes siguiente", systemImage: "chevron.right") { move(1) }
                }
            }
            .sheet(item: $editing) { PaymentSheet(payment: $0) }
            .onAppear { RentService.generatePayments(in: context, through: max(month, .now)) }
            .refreshable { RentService.generatePayments(in: context, through: max(month, .now)) }
        }
    }

    private var hero: some View {
        let totals = CollectionTotals(monthPayments)
        let progress = totals.expected > 0 ? NSDecimalNumber(decimal: totals.collected / totals.expected).doubleValue : 0
        let late = monthPayments.filter { $0.status() == .late }.count + arrears.count
        return HeroCard {
            HeroAmount(
                title: "Cobrado en \(Format.monthName(month))",
                value: Format.money(totals.collected),
                detail: "de \(Format.money(totals.expected)) esperados"
            )
            VStack(alignment: .leading, spacing: 10) {
                HeroProgress(value: progress)
                HStack {
                    HeroMetric(value: Format.percent(Decimal(progress * 100).rounded(scale: 0)), title: "Cobrado")
                    HeroMetric(value: Format.shortMoney(totals.outstanding), title: "Falta")
                    HeroMetric(value: "\(late)", title: "Con retraso")
                }
            }
        }
    }

    private func row(_ payment: RentPayment, showsMonth: Bool) -> some View {
        Button { editing = payment } label: {
            PaymentRow(payment: payment, showsMonth: showsMonth)
        }
        .tint(.primary)
        .swipeActions(edge: .leading) {
            if !payment.isPaid {
                Button("Cobrado", systemImage: "checkmark") { setPaid(payment, true) }.tint(.green)
            }
        }
        .swipeActions {
            if payment.amountPaid > 0 {
                Button("Sin cobrar", systemImage: "arrow.uturn.backward") { setPaid(payment, false) }
            }
        }
    }

    private func setPaid(_ payment: RentPayment, _ paid: Bool) {
        withAnimation { paid ? payment.markPaid() : payment.markUnpaid() }
        try? context.save()
        Task { await RentNotifier.reschedule(in: context) }
    }

    private func move(_ months: Int) {
        guard let next = Calendar.current.date(byAdding: .month, value: months, to: month) else { return }
        month = next
        RentService.generatePayments(in: context, through: max(next, .now))
    }
}

struct PaymentRow: View {
    let payment: RentPayment
    var showsMonth = false

    var body: some View {
        let status = payment.status()
        HStack(spacing: 12) {
            SymbolBadge(symbol: payment.tenant?.property?.kind.symbol ?? "house", color: Theme.color(status))
            VStack(alignment: .leading, spacing: 3) {
                Text(payment.tenant?.name ?? "Inquilino").font(.headline)
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 3) {
                Text(Format.money(status == .paid ? payment.amountPaid : payment.remaining))
                    .font(.headline).monospacedDigit()
                StatusLabel(status: status)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        let place = payment.tenant?.property?.name
        let when: String = if showsMonth {
            Format.shortMonth(payment.month)
        } else if payment.isPaid, let paidAt = payment.paidAt {
            Format.shortDate(paidAt)
        } else {
            "Día \(payment.tenant?.dueDay ?? 1)"
        }
        return [place, when].compactMap(\.self).joined(separator: " · ")
    }
}

/// Apuntar un cobro entero o en parte.
struct PaymentSheet: View {
    @Bindable var payment: RentPayment
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Inquilino", value: payment.tenant?.name ?? "")
                    LabeledContent("Inmueble", value: payment.tenant?.property?.name ?? "")
                    LabeledContent("Mes", value: Format.month(payment.month))
                    LabeledContent("Día de cobro", value: Format.date(payment.dueDate))
                    LabeledContent("Estado") { StatusLabel(status: payment.status()) }
                }
                Section {
                    AmountField("A pagar", amount: $payment.amountDue)
                    AmountField("Pagado", amount: $payment.amountPaid)
                    if payment.amountPaid > 0 {
                        DatePicker("Fecha de cobro", selection: paidAt, displayedComponents: .date)
                    }
                    if payment.isPaid {
                        Button("Marcar sin cobrar", systemImage: "arrow.uturn.backward") { payment.markUnpaid() }
                    } else {
                        Button("Cobrado entero", systemImage: "checkmark.circle") { payment.markPaid() }
                    }
                } footer: {
                    Text("Si te ha pagado una parte, escribe cuánto. Lo que falte sigue apareciendo como pendiente.")
                }
                Section("Notas") {
                    TextField("Transferencia, Bizum, efectivo…", text: $payment.notes, axis: .vertical)
                }
            }
            .navigationTitle("Cobro")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }
                }
            }
            .onChange(of: payment.amountPaid) { _, newValue in
                if newValue > 0, payment.paidAt == nil { payment.paidAt = .now }
                if newValue == 0 { payment.paidAt = nil }
            }
            .onDisappear {
                try? context.save()
                Task { await RentNotifier.reschedule(in: context) }
            }
        }
        .presentationDetents([.large])
    }

    private var paidAt: Binding<Date> {
        Binding { payment.paidAt ?? .now } set: { payment.paidAt = $0 }
    }
}

#Preview {
    CollectionsView().modelContainer(AppDatabase.preview)
}
