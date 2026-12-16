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

    private static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

private extension UIColor {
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
            Text(value).font(.title3.bold()).monospacedDigit().foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.7)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
