import SwiftUI

enum Theme {
    /// Paleta categórica validada para daltonismo (claro, oscuro), la misma de Gastos y MiMemento.
    private static let palette: [(UInt32, UInt32)] = [
        (0x257DE0, 0x338CED), (0xF47230, 0xE76624), (0x00B894, 0x00A888), (0xF2A600, 0xD28E05),
        (0xEE7FAC, 0xE24D8B), (0x008A17, 0x0AAC23), (0x6A4CE2, 0x9887EF), (0xEC4647, 0xEB6263),
    ]

    static func color(_ index: Int) -> Color {
        let pair = palette[index % palette.count]
        return dynamic(pair.0, pair.1)
    }

    static func color(_ category: ExpenseCategory) -> Color {
        category == .other ? .gray : color(category.colorIndex)
    }

    static func color(_ status: PaymentStatus) -> Color {
        switch status {
        case .late: dynamic(0xD63A3B, 0xEB6263)
        case .partial: dynamic(0xC98400, 0xF2A600)
        case .pending: .secondary
        case .paid: dynamic(0x008A17, 0x0AAC23)
        }
    }

    static let income = dynamic(0x008A6E, 0x3CCFAB)
    static let expense = dynamic(0xF47230, 0xE76624)
    static let fixedExpense = dynamic(0x6A4CE2, 0x9887EF)
    static let variableExpense = dynamic(0xF47230, 0xE76624)

    /// Resultado: verde si gana, rojo si pierde.
    static func result(_ amount: Decimal) -> Color {
        amount < 0 ? color(PaymentStatus.late) : income
    }

    /// Fondo de las tarjetas de cabecera: un verde azulado profundo, igual en claro y oscuro.
    static let heroGradient = LinearGradient(
        colors: [Color(uiColor: UIColor(hex: 0x0B3D3A)), Color(uiColor: UIColor(hex: 0x0E6B5C)), Color(uiColor: UIColor(hex: 0x14937B))],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    static let heroShadow = Color(uiColor: UIColor(hex: 0x0B3D3A)).opacity(0.25)

    private static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat(hex >> 16 & 0xFF) / 255,
            green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

/// Icono redondeado sobre su color, como los de categoría de Gastos.
struct SymbolBadge: View {
    let symbol: String
    let color: Color
    @ScaledMetric private var size = 34

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.15), in: .rect(cornerRadius: size * 0.28))
            .accessibilityHidden(true)
    }
}

/// Iniciales de una persona en un círculo.
struct Avatar: View {
    let name: String
    var isActive = true
    @ScaledMetric private var size = 34

    private var initials: String {
        name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
    }

    var body: some View {
        let color = isActive ? Color.accentColor : Color.secondary
        Text(initials)
            .font(.system(size: size * 0.38, weight: .semibold, design: .rounded))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.15), in: .circle)
            .accessibilityHidden(true)
    }
}

struct StatusLabel: View {
    let status: PaymentStatus

    var body: some View {
        Label(status.title, systemImage: status.symbol)
            .font(.caption.weight(.medium))
            .foregroundStyle(Theme.color(status))
    }
}

/// Cifra grande con su título debajo.
struct StatTile: View {
    let value: String
    let title: String
    var color: Color = .primary

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(.title3, design: .rounded, weight: .bold)).monospacedDigit().foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.7)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Tarjeta de cabecera con el degradado de la marca y texto blanco. Va como fila de una lista, con `heroRow()`.
struct HeroCard<Content: View>: View {
    @ViewBuilder let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) { content }
            .foregroundStyle(.white)
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack(alignment: .topTrailing) {
                    Theme.heroGradient
                    Circle()
                        .fill(.white.opacity(0.07))
                        .frame(width: 220, height: 220)
                        .offset(x: 80, y: -110)
                    Circle()
                        .fill(.white.opacity(0.05))
                        .frame(width: 140, height: 140)
                        .offset(x: 10, y: -60)
                }
                .clipShape(.rect(cornerRadius: 24, style: .continuous))
            }
            .shadow(color: Theme.heroShadow, radius: 14, y: 6)
    }
}

extension View {
    /// Quita el fondo y los márgenes de la fila para que la tarjeta ocupe todo el ancho de la sección.
    func heroRow() -> some View {
        listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 12, trailing: 0))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}

/// La cifra principal de una tarjeta de cabecera, con su título encima.
struct HeroAmount: View {
    let title: String
    let value: String
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .tracking(0.8)
                .opacity(0.75)
            Text(value)
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText())
            if let detail {
                Text(detail).font(.subheadline).opacity(0.85)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Cifra pequeña de una tarjeta de cabecera.
struct HeroMetric: View {
    let value: String
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(.headline, design: .rounded, weight: .bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title).font(.caption).opacity(0.75).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Barra de progreso fina para las tarjetas de cabecera.
struct HeroProgress: View {
    /// De 0 a 1.
    let value: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.22))
                Capsule().fill(.white).frame(width: proxy.size.width * min(max(value, 0), 1))
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}

/// Barra partida en dos colores: qué parte es una cosa y qué parte otra.
struct SplitBar: View {
    /// Parte del primer color, de 0 a 1.
    let share: Double
    let first: Color
    let second: Color

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: 2) {
                if share > 0 { Capsule().fill(first).frame(width: max((proxy.size.width - 2) * share, 4)) }
                if share < 1 { Capsule().fill(second) }
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}

/// Punto de color con texto, para leyendas.
struct LegendDot: View {
    let title: String
    let color: Color

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(title)
        }
        .font(.caption)
    }
}

/// Línea de una cuenta de resultados: concepto a la izquierda e importe a la derecha.
struct StatementRow: View {
    enum Style { case item, subtotal, total }

    let title: String
    let amount: Decimal
    var style: Style = .item
    /// Se muestra con signo menos: es un gasto.
    var isExpense = false
    var color: Color?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(style == .item ? Font.body : style == .subtotal ? Font.body.weight(.semibold) : Font.headline)
                .foregroundStyle(style == .item ? Color.secondary : Color.primary)
            Spacer()
            Text(isExpense && amount != 0 ? "−\(Format.money(amount))" : Format.money(amount))
                .font(style == .total
                      ? Font.system(.title3, design: .rounded, weight: .bold)
                      : Font.system(.body, design: .rounded, weight: style == .item ? .regular : .semibold))
                .monospacedDigit()
                .foregroundStyle(color ?? (style == .item ? Color.secondary : Color.primary))
        }
        .padding(.leading, style == .item ? 12 : 0)
        .accessibilityElement(children: .combine)
    }
}

/// Etiqueta a la izquierda y campo a la derecha, como en Ajustes.
struct LabeledField<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        LabeledContent(title) { content.multilineTextAlignment(.trailing) }
    }
}

/// Campo de importe en euros. Se edita como texto y se guarda como `Decimal` al escribir.
struct AmountField: View {
    let title: String
    @Binding var amount: Decimal?
    @State private var text = ""
    @FocusState private var focused: Bool

    init(_ title: String, amount: Binding<Decimal?>) {
        self.title = title
        _amount = amount
    }

    init(_ title: String, amount: Binding<Decimal>) {
        self.title = title
        _amount = Binding { amount.wrappedValue } set: { amount.wrappedValue = $0 ?? 0 }
    }

    var body: some View {
        LabeledField(title) {
            HStack(spacing: 4) {
                TextField("0", text: $text)
                    .keyboardType(.decimalPad)
                    .focused($focused)
                    .monospacedDigit()
                Text("€").foregroundStyle(.secondary)
            }
        }
        .onAppear { text = amount.map(Format.editable) ?? "" }
        .onChange(of: text) { _, newValue in amount = Format.amount(from: newValue) }
        .onChange(of: amount) { _, newValue in
            if !focused { text = newValue.map(Format.editable) ?? "" }
        }
        .onChange(of: focused) { _, isFocused in
            if !isFocused { text = amount.map(Format.editable) ?? "" }
        }
    }
}

/// Fecha que puede faltar: se activa con un interruptor.
struct OptionalDatePicker: View {
    let title: String
    @Binding var date: Date?

    var body: some View {
        Toggle(title, isOn: Binding { date != nil } set: { date = $0 ? (date ?? .now) : nil })
        if let current = date {
            DatePicker("Fecha", selection: Binding { current } set: { date = $0 }, displayedComponents: .date)
        }
    }
}
