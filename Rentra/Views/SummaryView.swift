import Charts
import SwiftData
import SwiftUI

/// Ingresos y gastos del año por inmueble: la base para la declaración de la renta.
struct SummaryView: View {
    @Query(sort: \Property.createdAt) private var properties: [Property]
    @State private var year = Calendar.current.year(of: .now)

    private var years: [Int] {
        let calendar = Calendar.current
        var result = Set([calendar.year(of: .now)])
        for property in properties {
            property.expenses.forEach { result.insert(calendar.year(of: $0.date)) }
            property.tenants.flatMap(\.payments).forEach { result.insert(calendar.year(of: $0.month)) }
        }
        return result.sorted(by: >)
    }

    var body: some View {
        let summaries = properties.map { ($0, TaxSummary(property: $0, year: year)) }.filter { !$0.1.isEmpty }
        NavigationStack {
            List {
                if summaries.isEmpty {
                    ContentUnavailableView(
                        "Nada en \(String(year))",
                        systemImage: "chart.bar.doc.horizontal",
                        description: Text("Cuando haya rentas o gastos de este año, verás aquí el resumen de cada inmueble.")
                    )
                } else {
                    Section {
                        totals(summaries.map(\.1))
                        chart
                    } footer: {
                        Text("Tu parte, según la titularidad de cada inmueble.")
                    }
                    ForEach(summaries, id: \.0.id) { property, summary in
                        Section {
                            NavigationLink {
                                PropertySummaryView(property: property, summary: summary)
                            } label: {
                                PropertySummaryRow(property: property, summary: summary)
                            }
                        }
                    }
                    Section {
                        Text(TaxSummary.disclaimer).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Resumen \(String(year))")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu(String(year), systemImage: "calendar") {
                        Picker("Año", selection: $year) {
                            ForEach(years, id: \.self) { Text(String($0)).tag($0) }
                        }
                    }
                }
            }
        }
    }

    private func totals(_ summaries: [TaxSummary]) -> some View {
        let income = summaries.reduce(Decimal(0)) { $0 + $1.income }
        let deductible = summaries.reduce(Decimal(0)) { $0 + $1.deductible }
        let net = summaries.reduce(Decimal(0)) { $0 + $1.net }
        return HStack {
            StatTile(value: Format.shortMoney(income), title: "Ingresos", color: Theme.income)
            StatTile(value: Format.shortMoney(deductible), title: "Deducible", color: Theme.expense)
            StatTile(value: Format.shortMoney(net), title: "Rendimiento")
        }
        .padding(.vertical, 4)
    }

    private var chart: some View {
        let flows = MonthlyFlow.year(year, properties: properties)
        return Chart {
            ForEach(flows) { flow in
                BarMark(x: .value("Mes", flow.month, unit: .month), y: .value("Importe", NSDecimalNumber(decimal: flow.income).doubleValue))
                    .foregroundStyle(by: .value("Tipo", "Ingresos"))
                    .position(by: .value("Tipo", "Ingresos"))
                BarMark(x: .value("Mes", flow.month, unit: .month), y: .value("Importe", NSDecimalNumber(decimal: flow.expenses).doubleValue))
                    .foregroundStyle(by: .value("Tipo", "Gastos"))
                    .position(by: .value("Tipo", "Gastos"))
            }
        }
        .chartForegroundStyleScale(["Ingresos": Theme.income, "Gastos": Theme.expense])
        .chartXAxis {
            AxisMarks(values: .stride(by: .month)) { _ in
                AxisValueLabel(format: .dateTime.month(.narrow), centered: true)
            }
        }
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let amount = value.as(Double.self) { Text(Format.shortMoney(Decimal(amount))) }
                }
            }
        }
        .frame(height: 180)
        .padding(.vertical, 8)
    }
}

struct PropertySummaryRow: View {
    let property: Property
    let summary: TaxSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SymbolBadge(symbol: property.kind.symbol, color: .accentColor)
                Text(property.name).font(.headline)
                Spacer()
                Text(Format.money(summary.net)).font(.headline).monospacedDigit()
            }
            HStack {
                Text("Ingresos \(Format.shortMoney(summary.income))").foregroundStyle(Theme.income)
                Text("·").foregroundStyle(.secondary)
                Text("Gastos \(Format.shortMoney(summary.deductible))").foregroundStyle(Theme.expense)
            }
            .font(.subheadline)
            if summary.missingReceipts > 0 {
                Label(
                    summary.missingReceipts == 1 ? "1 gasto sin ticket" : "\(summary.missingReceipts) gastos sin ticket",
                    systemImage: "paperclip.badge.ellipsis"
                )
                .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

/// El detalle de un inmueble en un año, como lo pide la renta.
struct PropertySummaryView: View {
    let property: Property
    let summary: TaxSummary

    var body: some View {
        List {
            Section {
                LabeledContent("Ingresos íntegros", value: Format.money(summary.income))
                if summary.collected < summary.income {
                    LabeledContent("De ellos, cobrado", value: Format.money(summary.collected))
                }
            } header: {
                Text("Ingresos")
            } footer: {
                Text(summary.isOwnedOutright
                     ? "Las rentas de los meses del año, aunque alguna no se haya cobrado todavía."
                     : "Tu \(Format.percent(summary.share * 100)) de las rentas de los meses del año, aunque alguna no se haya cobrado todavía.")
            }

            Section("Gastos") {
                ForEach(summary.lines) { line in
                    LabeledContent {
                        Text(Format.money(line.amount)).monospacedDigit()
                    } label: {
                        Label {
                            Text(line.category.name).foregroundStyle(line.category.isDeductible ? .primary : .secondary)
                        } icon: {
                            Image(systemName: line.category.symbol).foregroundStyle(Theme.color(line.category))
                        }
                    }
                }
                if summary.lines.isEmpty {
                    Text("Sin gastos este año").foregroundStyle(.secondary)
                }
            }

            if summary.cappedSpent > 0 {
                Section {
                    LabeledContent("Intereses y reparaciones", value: Format.money(summary.cappedSpent))
                    LabeledContent("Deducibles este año", value: Format.money(summary.cappedDeductible))
                    if summary.cappedExcess > 0 {
                        LabeledContent("Para los 4 años siguientes", value: Format.money(summary.cappedExcess))
                    }
                } header: {
                    Text("Límite de intereses y reparaciones")
                } footer: {
                    Text("Juntos no pueden superar los ingresos del inmueble en el año. Lo que sobre se puede deducir en los cuatro años siguientes.")
                }
            }

            Section {
                LabeledContent("Gastos deducibles", value: Format.money(summary.deductible))
                if summary.improvements > 0 {
                    LabeledContent("Mejoras (se amortizan)", value: Format.money(summary.improvements))
                }
                LabeledContent {
                    Text(Format.money(summary.net)).bold().monospacedDigit()
                } label: {
                    Text("Rendimiento neto estimado").bold()
                }
            } header: {
                Text("Resultado")
            } footer: {
                Text(TaxSummary.disclaimer)
            }

            if summary.missingReceipts > 0 {
                Section {
                    Label(
                        summary.missingReceipts == 1
                            ? "1 gasto no tiene foto del ticket o la factura. Guárdala por si Hacienda la pide."
                            : "\(summary.missingReceipts) gastos no tienen foto del ticket o la factura. Guárdalas por si Hacienda las pide.",
                        systemImage: "paperclip.badge.ellipsis"
                    )
                    .font(.subheadline)
                }
            }
        }
        .navigationTitle("\(property.name) · \(String(summary.year))")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ShareLink(item: summary.report(for: property)) { Label("Compartir", systemImage: "square.and.arrow.up") }
        }
    }
}

extension TaxSummary {
    static let disclaimer = "Es una estimación para preparar la renta, no la declaración. No incluye la amortización del inmueble ni de los muebles, las reducciones por alquiler de vivienda ni la imputación de rentas de los días que estuvo vacío. Revísalo en Renta WEB o con tu asesor."
}

#Preview {
    SummaryView().modelContainer(AppDatabase.preview)
}
