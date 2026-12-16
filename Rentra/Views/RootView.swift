import SwiftUI

struct RootView: View {
    var body: some View {
        TabView {
            Tab("Cobros", systemImage: "eurosign.circle.fill") { CollectionsView() }
            Tab("Inmuebles", systemImage: "building.2.fill") { PropertiesView() }
            Tab("Gastos", systemImage: "receipt.fill") { ExpensesView() }
            Tab("Resumen", systemImage: "chart.bar.doc.horizontal.fill") { SummaryView() }
            Tab("Ajustes", systemImage: "gearshape.fill") { SettingsView() }
        }
    }
}

#Preview {
    RootView().modelContainer(AppDatabase.preview)
}
