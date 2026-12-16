import SwiftData
import SwiftUI
import UserNotifications

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query private var properties: [Property]
    @Query private var tenants: [Tenant]
    @AppStorage(AppSettings.remindersKey) private var remindersEnabled = false
    @AppStorage(AppSettings.graceDaysKey) private var graceDays = 3
    @AppStorage(AppSettings.reminderHourKey) private var reminderHour = 10
    @State private var authorization = UNAuthorizationStatus.notDetermined
    @State private var confirmsRemovingSamples = false

    private var hasSamples: Bool { properties.contains(where: \.isSample) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Avisos de cobro", isOn: remindersBinding)
                    if remindersEnabled {
                        Stepper(value: $graceDays, in: 1...15) {
                            LabeledContent("Avisar del retraso", value: graceDays == 1 ? "1 día después" : "\(graceDays) días después")
                        }
                        Picker("Hora del aviso", selection: $reminderHour) {
                            ForEach(7...22, id: \.self) { Text("\($0):00").tag($0) }
                        }
                    }
                    if authorization == .denied {
                        Button("Permitir avisos en Ajustes de iOS", systemImage: "gear") {
                            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
                        }
                    }
                } header: {
                    Text("Avisos")
                } footer: {
                    Text("El día de cobro de cada inquilino te avisa de que toca cobrar y, si sigue sin marcarse como cobrado, vuelve a avisarte unos días después.")
                }

                Section {
                    if hasSamples {
                        Button("Borrar datos de ejemplo", systemImage: "trash", role: .destructive) { confirmsRemovingSamples = true }
                    } else {
                        Button("Cargar datos de ejemplo", systemImage: "wand.and.stars") { loadSamples() }
                    }
                } header: {
                    Text("Datos de ejemplo")
                } footer: {
                    Text(hasSamples
                         ? "Hay tres inmuebles de ejemplo. Al borrarlos se van con sus inquilinos, cobros y gastos; lo que hayas añadido tú se queda."
                         : "Añade tres inmuebles con inquilinos, cobros (alguno con retraso o pagado en parte) y gastos de este año y el anterior, para ver cómo queda la app. No envían avisos y se borran desde aquí sin tocar tus datos.")
                }

                Section {
                    Text("Todo se guarda solo en este iPhone. Las fotos de los tickets también.")
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Tus datos")
                }

                Section("Acerca de") {
                    LabeledContent("Versión", value: version)
                    LabeledContent("Inmuebles", value: "\(properties.count)")
                    LabeledContent("Inquilinos", value: "\(tenants.count)")
                    Text("Los resúmenes de la renta son una estimación orientativa y no sustituyen al asesoramiento fiscal.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Ajustes")
            .task(id: scenePhase) { await refreshAuthorization() }
            .confirmationDialog("¿Borrar los datos de ejemplo?", isPresented: $confirmsRemovingSamples, titleVisibility: .visible) {
                Button("Borrar", role: .destructive) { removeSamples() }
            } message: {
                Text("Se borran los tres inmuebles de ejemplo con sus inquilinos, cobros y gastos. Tus datos no se tocan.")
            }
            .onChange(of: graceDays) { reschedule() }
            .onChange(of: reminderHour) { reschedule() }
        }
    }

    private var remindersBinding: Binding<Bool> {
        Binding { remindersEnabled } set: { enabled in
            Task {
                remindersEnabled = enabled ? await RentNotifier.requestPermission() : false
                await refreshAuthorization()
                await RentNotifier.reschedule(in: context)
            }
        }
    }

    private func refreshAuthorization() async {
        authorization = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    private func loadSamples() {
        withAnimation { SampleData.insert(into: context) }
    }

    private func removeSamples() {
        withAnimation { SampleData.remove(from: context) }
        reschedule()
    }

    private func reschedule() {
        Task { await RentNotifier.reschedule(in: context) }
    }

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }
}

#Preview {
    SettingsView().modelContainer(AppDatabase.preview)
}
