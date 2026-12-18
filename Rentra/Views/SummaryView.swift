import Charts
import SwiftData
import SwiftUI

/// Qué se ve en Resumen: la cuenta de resultados o la base para la renta.
enum SummaryMode: String, CaseIterable, Identifiable {
    case profitAndLoss, tax

    var id: String { rawValue }

    var title: String {
        switch self {
        case .profitAndLoss: "Resultados"
        case .tax: "Renta"
        }
    }
}

/// Lo que deja el alquiler en el año (PyG) y la base para la declaración de la renta.
struct SummaryView: View {
    @Query(sort: \Property.createdAt) private var properties: [Property]
    @State private var year = Calendar.current.year(of: .now)
    @State private var mode = SummaryMode.profitAndLoss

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
        NavigationStack {
            List {
                Section {
                    Picker("Vista", selection: $mode) {
                        ForEach(SummaryMode.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)

                switch mode {
                case .profitAndLoss: profitAndLoss
                case .tax: tax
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
                if mode == .profitAndLoss {
                    ToolbarItem(placement: .topBarLeading) {
                        ShareLink(item: ProfitAndLoss(properties: properties, year: year).report(title: "Todos los inmuebles")) {
                            Label("Compartir", systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }
        }
    }

    // MARK: Cuenta de resultados

    @ViewBuilder private var profitAndLoss: some View {
        let pnl = ProfitAndLoss(properties: properties, year: year)
        if pnl.isEmpty {
            empty
        } else {
            Section { ProfitAndLossHero(pnl: pnl).heroRow() }
            Section {
                FlowChart(flows: MonthlyFlow.year(year, properties: properties, includesInvestment: false))
            } header: {
                Text("Mes a mes")
            }
            ProfitAndLossSections(pnl: pnl)
            let rows = properties.map { ($0, ProfitAndLoss(property: $0, year: year)) }.filter { !$0.1.isEmpty }
            if rows.count > 1 {
                Section {
                    ForEach(rows, id: \.0.id) { property, propertyPnL in
                        NavigationLink {
                            PropertyProfitAndLossView(property: property, year: year)
                        } label: {
                            PropertyProfitAndLossRow(property: property, pnl: propertyPnL)
                        }
                    }
                } header: {
                    Text("Por inmueble")
                } footer: {
                    Text("Tu parte, según la titularidad de cada inmueble.")
                }
            }
        }
    }

    // MARK: Renta

    @ViewBuilder private var tax: some View {
        let summaries = properties.map { ($0, TaxSummary(property: $0, year: year)) }.filter { !$0.1.isEmpty }
        if summaries.isEmpty {
            empty
        } else {
            Section { taxHero(summaries.map(\.1)).heroRow() }
            Section {
                FlowChart(flows: MonthlyFlow.year(year, properties: properties))
            } header: {
                Text("Mes a mes")
            } footer: {
                Text("Tu parte, según la titularidad de cada inmueble.")
            }
            Section("Por inmueble") {
                ForEach(summaries, id: \.0.id) { property, summary in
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

    private func taxHero(_ summaries: [TaxSummary]) -> some View {
        let income = summaries.reduce(Decimal(0)) { $0 + $1.income }
        let deductible = summaries.reduce(Decimal(0)) { $0 + $1.deductible + $1.amortization }
        let net = summaries.reduce(Decimal(0)) { $0 + $1.net }
        let missing = summaries.reduce(0) { $0 + $1.missingReceipts }
        return HeroCard {
            HeroAmount(title: "Rendimiento neto estimado", value: Format.money(net), detail: "Base para la declaración de \(String(year))")
            HStack {
                HeroMetric(value: Format.shortMoney(income), title: "Ingresos íntegros")
                HeroMetric(value: Format.shortMoney(deductible), title: "Deducible")
                HeroMetric(value: "\(missing)", title: "Gastos sin ticket")
            }
        }
    }

    private var empty: some View {
        ContentUnavailableView(
            "Nada en \(String(year))",
            systemImage: "chart.bar.doc.horizontal",
            description: Text("Cuando haya rentas o gastos de este año, verás aquí lo que deja cada inmueble.")
        )
    }
}

/// Cabecera de la cuenta de resultados: el resultado grande, el margen y las cifras principales.
struct ProfitAndLossHero: View {
    let pnl: ProfitAndLoss

    /// Meses transcurridos del año, para la media mensual.
    private var months: Int {
        let calendar = Calendar.current
        return calendar.year(of: .now) == pnl.year ? calendar.component(.month, from: .now) : 12
    }

    var body: some View {
        HeroCard {
            HeroAmount(
                title: "Resultado \(String(pnl.year))",
                value: Format.money(pnl.netResult),
                detail: pnl.margin.map { "Margen del \(Format.percent(($0 * 100).rounded(scale: 0))) sobre ingresos" }
            )
            HStack {
                HeroMetric(value: Format.shortMoney(pnl.income), title: "Ingresos")
                HeroMetric(value: Format.shortMoney(pnl.operatingExpenses + pnl.financial), title: "Gastos")
                HeroMetric(value: Format.shortMoney((pnl.netResult / Decimal(months)).rounded(scale: 0)), title: "Media al mes")
            }
        }
    }
}

/// La cuenta de resultados, en secciones de una lista.
struct ProfitAndLossSections: View {
    let pnl: ProfitAndLoss

    var body: some View {
        Section {
            StatementRow(title: "Rentas del año", amount: pnl.income, style: .subtotal, color: Theme.income)
            if pnl.pending > 0 {
                StatementRow(title: "De ellas, sin cobrar", amount: pnl.pending)
            }
        } header: {
            Text("Ingresos")
        }

        Section {
            if pnl.operatingExpenses > 0 {
                VStack(alignment: .leading, spacing: 8) {
                    SplitBar(share: pnl.fixedShare, first: Theme.fixedExpense, second: Theme.variableExpense)
                    HStack(spacing: 16) {
                        LegendDot(title: "Fijos \(Format.percent(Decimal(pnl.fixedShare * 100).rounded(scale: 0)))", color: Theme.fixedExpense)
                        LegendDot(title: "Variables \(Format.percent(Decimal((1 - pnl.fixedShare) * 100).rounded(scale: 0)))", color: Theme.variableExpense)
                    }
                    .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
            StatementRow(title: "Gastos fijos", amount: pnl.fixedTotal, style: .subtotal, isExpense: true)
            ForEach(pnl.fixed) { line in
                StatementRow(title: line.category.name, amount: line.amount, isExpense: true)
            }
            StatementRow(title: "Gastos variables", amount: pnl.variableTotal, style: .subtotal, isExpense: true)
            ForEach(pnl.variable) { line in
                StatementRow(title: line.category.name, amount: line.amount, isExpense: true)
            }
        } header: {
            Text("Gastos de explotación")
        } footer: {
            Text("Fijos: los que se repiten y ya sabes cuánto son (comunidad, IBI, seguros…). Variables: reparaciones, agencia y demás imprevistos. Cada gasto se puede cambiar de uno a otro.")
        }

        Section {
            StatementRow(title: "Resultado de explotación", amount: pnl.operatingResult, style: .subtotal)
            if pnl.financial > 0 {
                StatementRow(title: "Intereses de hipoteca", amount: pnl.financial, isExpense: true)
            }
            StatementRow(title: "Resultado antes de impuestos", amount: pnl.netResult, style: .total, color: Theme.result(pnl.netResult))
        } header: {
            Text("Resultado")
        } footer: {
            Text("Lo que deja el alquiler antes del IRPF. La hipoteca cuenta solo por los intereses.")
        }

        if pnl.investment > 0 {
            Section {
                StatementRow(title: "Mejoras y reformas", amount: pnl.investment, isExpense: true)
                StatementRow(title: "Después de mejoras", amount: pnl.afterInvestment, style: .subtotal, color: Theme.result(pnl.afterInvestment))
            } header: {
                Text("Inversión")
            } footer: {
                Text("Las mejoras no son gasto del año: aumentan el valor del inmueble. Se muestran aparte para ver la caja que queda.")
            }
        }
    }
}

struct PropertyProfitAndLossRow: View {
    let property: Property
    let pnl: ProfitAndLoss

    var body: some View {
        HStack(spacing: 12) {
            SymbolBadge(symbol: property.kind.symbol, color: .accentColor)
            VStack(alignment: .leading, spacing: 3) {
                Text(property.name).font(.headline)
                Text("Ingresos \(Format.shortMoney(pnl.income)) · Gastos \(Format.shortMoney(pnl.operatingExpenses + pnl.financial))")
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 3) {
                Text(Format.shortMoney(pnl.netResult))
                    .font(.system(.headline, design: .rounded, weight: .bold)).monospacedDigit()
                    .foregroundStyle(Theme.result(pnl.netResult))
                if let margin = pnl.margin {
                    Text(Format.percent((margin * 100).rounded(scale: 0))).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

/// La cuenta de resultados de un inmueble.
struct PropertyProfitAndLossView: View {
    let property: Property
    let year: Int

    var body: some View {
        let pnl = ProfitAndLoss(property: property, year: year)
        List {
            Section { ProfitAndLossHero(pnl: pnl).heroRow() }
            Section {
                FlowChart(flows: MonthlyFlow.year(year, properties: [property], includesInvestment: false))
            } header: {
                Text("Mes a mes")
            }
            ProfitAndLossSections(pnl: pnl)
            Section {
                NavigationLink {
                    PropertySummaryView(property: property, summary: TaxSummary(property: property, year: year))
                } label: {
                    Label("Ver la base para la renta", systemImage: "building.columns")
                }
            }
        }
        .navigationTitle("\(property.name) · \(String(year))")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ShareLink(item: pnl.report(title: property.name)) { Label("Compartir", systemImage: "square.and.arrow.up") }
        }
    }
}

/// Barras de ingresos y gastos de cada mes.
struct FlowChart: View {
    let flows: [MonthlyFlow]

    var body: some View {
        Chart {
            ForEach(flows) { flow in
                BarMark(x: .value("Mes", flow.month, unit: .month), y: .value("Importe", NSDecimalNumber(decimal: flow.income).doubleValue))
                    .foregroundStyle(by: .value("Tipo", "Ingresos"))
                    .position(by: .value("Tipo", "Ingresos"))
                    .cornerRadius(3)
                BarMark(x: .value("Mes", flow.month, unit: .month), y: .value("Importe", NSDecimalNumber(decimal: flow.expenses).doubleValue))
                    .foregroundStyle(by: .value("Tipo", "Gastos"))
                    .position(by: .value("Tipo", "Gastos"))
                    .cornerRadius(3)
            }
        }
        .chartForegroundStyleScale(["Ingresos": Theme.income, "Gastos": Theme.expense])
        .chartLegend(position: .top, alignment: .leading)
        .chartXAxis {
            AxisMarks(values: .stride(by: .month)) { _ in
                AxisValueLabel(format: .dateTime.month(.narrow), centered: true)
            }
        }
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                AxisValueLabel {
                    if let amount = value.as(Double.self) { Text(Format.shortMoney(Decimal(amount))) }
                }
            }
        }
        .frame(height: 190)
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
                Text(Format.money(summary.net)).font(.system(.headline, design: .rounded, weight: .bold)).monospacedDigit()
            }
            HStack {
                Text("Ingresos \(Format.shortMoney(summary.income))").foregroundStyle(Theme.income)
                Text("·").foregroundStyle(.secondary)
                Text("Deducible \(Format.shortMoney(summary.deductible + summary.amortization))").foregroundStyle(Theme.expense)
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
                if summary.buildingAmortization > 0 {
                    LabeledContent("Amortización del inmueble (3 %)", value: Format.money(summary.buildingAmortization))
                } else if !summary.hasAcquisitionData {
                    LabeledContent("Amortización del inmueble") {
                        Text("Faltan datos").foregroundStyle(.secondary)
                    }
                }
                if summary.improvementAmortization > 0 {
                    LabeledContent("Amortización de mejoras", value: Format.money(summary.improvementAmortization))
                }
                if summary.improvements > 0 {
                    LabeledContent("Mejoras de este año (se amortizan desde el próximo)", value: Format.money(summary.improvements))
                }
                StatementRow(title: "Rendimiento neto estimado", amount: summary.net, style: .total)
            } header: {
                Text("Resultado")
            } footer: {
                VStack(alignment: .leading, spacing: 8) {
                    if !summary.hasAcquisitionData {
                        Text("Para calcular la amortización del inmueble, rellena el coste de compra y el valor catastral en la ficha del inmueble (Editar > Compra y catastro).")
                    }
                    Text(TaxSummary.disclaimer)
                }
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
    static let disclaimer = "Es una estimación para preparar la renta, no la declaración. Incluye la amortización del inmueble (3 %) y de las mejoras de años anteriores, pero no la del mobiliario, las reducciones por alquiler de vivienda ni la imputación de rentas de los días que estuvo vacío. Revísalo en Renta WEB o con tu asesor."
}

#Preview {
    SummaryView().modelContainer(AppDatabase.preview)
}
