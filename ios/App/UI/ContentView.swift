import RumboCore
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var navigator: Navigator
    @State private var query = ""
    @State private var showsSettings = false
    let allowsSimulation: Bool

    var body: some View {
        NavigationStack {
            Group {
                if navigator.phase == .moving || navigator.phase == .finished {
                    TripView(sender: navigator.sender)
                } else {
                    searchList
                }
            }
            .navigationTitle("Rumbo")
            .toolbar {
                Button { showsSettings = true } label: { Label("Personalizar", systemImage: "paintpalette") }
            }
            .sheet(isPresented: $showsSettings) { SettingsView().environmentObject(navigator) }
        }
        .onAppear { navigator.appear() }
    }

    private var searchList: some View {
        List {
            Section {
                TextField("¿A dónde vas?", text: $query)
                    .submitLabel(.search)
                    .onSubmit { Task { await navigator.search(query) } }
                Picker("Modo", selection: $navigator.mode) {
                    Text("Auto o moto").tag(TravelMode.car)
                    Text("Bici").tag(TravelMode.bike)
                    Text("A pie").tag(TravelMode.foot)
                }
                .pickerStyle(.segmented)
            }
            if navigator.phase == .loading { ProgressView("Calculando ruta") }
            if let message = navigator.message { Text(message).foregroundStyle(.orange) }
            if !navigator.places.isEmpty {
                Section("Destinos") {
                    ForEach(navigator.places) { place in
                        Button {
                            Task { await navigator.start(to: place) }
                        } label: {
                            VStack(alignment: .leading) {
                                Text(place.name)
                                Text(place.detail).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .disabled(navigator.phase == .loading)
                    }
                }
            }
            Section("Reloj") {
                Button(navigator.watchStatus) { navigator.watch.connect() }
                Button("Personalizar el mapa") { showsSettings = true }
                if allowsSimulation {
                    Toggle("Simular el recorrido", isOn: $navigator.simulate)
                }
            }
            Section {
                Group {
                    Link("© Colaboradores de OpenStreetMap", destination: URL(string: "https://www.openstreetmap.org/copyright")!)
                    Link("© OpenMapTiles", destination: URL(string: "https://www.openmaptiles.org")!)
                    Link("OpenFreeMap", destination: URL(string: "https://openfreemap.org")!)
                }
                .font(.caption)
            }
        }
    }
}

private struct TripView: View {
    @EnvironmentObject private var navigator: Navigator
    @ObservedObject var sender: WatchSender

    var body: some View {
        VStack(spacing: 20) {
            if let frame = navigator.frame {
                WatchPreview(frame: frame)
                Text(frame.s.isEmpty ? "\(frame.m) m" : "\(frame.m) m · \(frame.s)").font(.title2.bold()).multilineTextAlignment(.center)
                Text(navigator.trafficDestination == nil ? "Llegada \(frame.e)" : "Llegada sin tráfico \(frame.e)")
                    .foregroundStyle(.secondary)
            }
            if let destination = navigator.trafficDestination {
                Menu {
                    ForEach(TrafficApp.allCases) { app in
                        Link(app.rawValue, destination: app.url(to: destination))
                    }
                } label: {
                    Label("Ver tráfico", systemImage: "car.2")
                }
            }
            if navigator.streetsMissing, navigator.phase == .moving {
                Label("No se pudieron cargar las calles. La ruta sigue funcionando.", systemImage: "map")
                    .font(.footnote).foregroundStyle(.orange)
            }
            VStack {
                Text(navigator.watchStatus)
                Text("Entregados \(sender.stats.delivered) · Fallidos \(sender.stats.failed) · \(sender.stats.averageMs) ms · Último: \(sender.stats.last?.code ?? "–")")
            }
            .font(.footnote.monospacedDigit())
            Spacer()
            if navigator.phase == .moving {
                Button("Terminar", role: .destructive) { navigator.stop() }.buttonStyle(.borderedProminent)
            } else {
                ShareLink("Compartir registro", item: sender.log)
                Button("Nueva ruta") { navigator.close() }.buttonStyle(.borderedProminent)
            }
        }
        .padding()
    }
}

/// Dibuja exactamente las líneas que recibe el reloj.
struct WatchPreview: View {
    let frame: WatchFrame

    /// 0 ruta, 1 calles, 2 fondo.
    private func color(_ index: Int) -> Color {
        let value = Int(frame.c.dropFirst(index * 6).prefix(6), radix: 16) ?? 0
        return Color(RGB(UInt8(value >> 16 & 255), UInt8(value >> 8 & 255), UInt8(value & 255)))
    }

    var body: some View {
        Canvas { context, size in
            let unit = size.width / 100
            func path(_ line: [Int]) -> Path {
                Path { p in
                    for i in stride(from: 0, to: line.count - 1, by: 2) {
                        let point = CGPoint(x: CGFloat(line[i]) * unit, y: CGFloat(line[i + 1]) * unit)
                        if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
                    }
                }
            }
            for line in frame.w { context.stroke(path(line), with: .color(color(1)), lineWidth: 3) }
            for line in frame.p { context.stroke(path(line), with: .color(color(0)), lineWidth: 7) }
            let user = CGRect(x: 47 * unit, y: 67 * unit, width: 6 * unit, height: 6 * unit)
            context.fill(Path(ellipseIn: user), with: .color(frame.l == 1 ? .black : .white))
        }
        .frame(width: 260, height: 260)
        .background(color(2))
        .clipShape(Circle())
        .accessibilityLabel("Vista previa del reloj")
    }
}
