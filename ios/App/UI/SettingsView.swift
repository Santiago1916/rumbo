import RumboCore
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var navigator: Navigator
    @Environment(\.dismiss) private var dismiss
    @State private var editingDay = true

    private var colors: Binding<MapColors> { editingDay ? $navigator.settings.day : $navigator.settings.night }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    WatchPreview(frame: .sample(colors.wrappedValue)).frame(maxWidth: .infinity)
                    Picker("Colores", selection: $editingDay) {
                        Text("Día").tag(true)
                        Text("Noche").tag(false)
                    }
                    .pickerStyle(.segmented)
                    ColorPicker("Ruta", selection: color(\.route), supportsOpacity: false)
                    ColorPicker("Calles", selection: color(\.road), supportsOpacity: false)
                    ColorPicker("Fondo", selection: color(\.paper), supportsOpacity: false)
                    if !colors.wrappedValue.isRouteVisible {
                        Label("La ruta casi no se distingue. Elige un color con más contraste.", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                    }
                    Button("Restablecer estos colores") { colors.wrappedValue = editingDay ? .day : .night }
                } header: {
                    Text("Colores del mapa")
                } footer: {
                    Text("El texto se aclara u oscurece solo, según el fondo.")
                }
                Section {
                    Picker("Mapa", selection: $navigator.settings.theme) {
                        Text("Automático").tag(MapTheme.automatic)
                        Text("Día").tag(MapTheme.day)
                        Text("Noche").tag(MapTheme.night)
                    }
                    Picker("Zoom", selection: $navigator.settings.zoom) {
                        Text("Cerca").tag(WatchSettings.Zoom.close)
                        Text("Normal").tag(WatchSettings.Zoom.normal)
                        Text("Lejos").tag(WatchSettings.Zoom.far)
                    }
                    Toggle("Mantener la pantalla encendida", isOn: $navigator.settings.keepScreenOn)
                } footer: {
                    Text("Automático usa los colores de día mientras hay sol. Un fondo oscuro gasta menos batería del reloj.")
                }
            }
            .navigationTitle("Personalizar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Listo") { dismiss() } }
        }
    }

    private func color(_ part: WritableKeyPath<MapColors, RGB>) -> Binding<Color> {
        Binding(
            get: { Color(colors.wrappedValue[keyPath: part]) },
            set: { colors.wrappedValue[keyPath: part] = RGB($0) }
        )
    }
}

extension Color {
    init(_ rgb: RGB) {
        self.init(red: Double(rgb.red) / 255, green: Double(rgb.green) / 255, blue: Double(rgb.blue) / 255)
    }
}

extension RGB {
    init(_ color: Color) {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: nil)
        // Los colores de gama amplia se salen de 0–1.
        func byte(_ value: CGFloat) -> UInt8 { UInt8((min(max(value, 0), 1) * 255).rounded()) }
        self.init(byte(red), byte(green), byte(blue))
    }
}
