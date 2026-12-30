import Foundation
import RumboCore

/// Coordina un viaje: ruta, avance, calles cercanas y envío al reloj.
@MainActor
final class Navigator: ObservableObject {
    enum Phase { case idle, loading, moving, finished }

    @Published private(set) var phase = Phase.idle
    @Published private(set) var frame: WatchFrame?
    @Published private(set) var places: [Place] = []
    @Published private(set) var watchStatus = "Reloj sin conectar"
    @Published private(set) var message: String?
    @Published private(set) var streetsMissing = false
    @Published var mode = TravelMode.car
    @Published var simulate = false
    @Published var settings: WatchSettings {
        didSet { defaults.set(try? JSONEncoder().encode(settings), forKey: Self.settingsKey) }
    }

    let watch: WatchLink
    let sender: WatchSender

    private let maps: MapProvider
    private let location: LocationSource
    private let minimumInterval: TimeInterval
    private let gpsTimeout: TimeInterval
    private let defaults: UserDefaults

    private var here: Fix?
    private var denied = false
    private var destination: Place?
    private var tracker: RouteTracker?
    private var tripMode = TravelMode.car
    private var simulating = false
    private var sequence = 0
    /// Maniobras de las rutas anteriores de este viaje: cada una conserva un número único.
    private var maneuverBase = 0
    private var lastFrame = Date.distantPast
    private var searchID = 0

    private var streets: [[Coordinate]] = []
    private var streetsUntil = 0.0
    /// Cuántas de `streets` son del último tramo.
    private var lastChunk = 0
    private var streetsTask: Task<Void, Never>?
    private var rerouteTask: Task<Void, Never>?
    private var lastReroute = Date.distantPast
    private var simulation: Task<Void, Never>?

    private static let streetChunk = 4000.0
    private static let streetMargin = 1500.0
    private static let rerouteInterval: TimeInterval = 10

    private static let settingsKey = "watchSettings"
    private static let deniedMessage = "Activa la ubicación en Ajustes para usar Rumbo"

    init(
        maps: MapProvider, location: LocationSource, watch: WatchLink,
        minimumInterval: TimeInterval = 1.5, gpsTimeout: TimeInterval = 10,
        defaults: UserDefaults = .standard
    ) {
        self.maps = maps
        self.location = location
        self.watch = watch
        self.minimumInterval = minimumInterval
        self.gpsTimeout = gpsTimeout
        self.defaults = defaults
        settings = defaults.data(forKey: Self.settingsKey)
            .flatMap { try? JSONDecoder().decode(WatchSettings.self, from: $0) } ?? WatchSettings()
        sender = WatchSender(link: watch)
        watch.onStatus = { [weak self] in self?.watchStatus = $0 }
        location.onFix = { [weak self] in self?.received($0) }
        location.onDenied = { [weak self] in
            self?.denied = true
            self?.message = Self.deniedMessage
        }
    }

    /// Destino del viaje cuando el tráfico puede cambiar la hora de llegada: en auto y en marcha.
    var trafficDestination: Coordinate? {
        phase == .moving && tripMode == .car ? destination?.coordinate : nil
    }

    func appear() {
        location.start()
        watch.connect()
    }

    // MARK: - Búsqueda

    func search(_ text: String) async {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        // Una respuesta lenta no debe pisar a una búsqueda más reciente.
        searchID += 1
        let id = searchID
        message = denied ? Self.deniedMessage : nil
        do {
            let found = try await maps.places(matching: text, near: here?.coordinate)
            guard id == searchID else { return }
            places = found
            if found.isEmpty { message = "Sin resultados" }
        } catch {
            guard id == searchID else { return }
            message = "No se pudo buscar. Revisa la conexión."
        }
    }

    // MARK: - Viaje

    func start(to place: Place) async {
        guard phase == .idle else { return }
        guard !denied else {
            message = Self.deniedMessage
            return
        }
        phase = .loading
        message = nil
        tripMode = mode
        simulating = simulate
        location.setTracking(true)
        guard let here = await reliableFix() else {
            abandon("No hay señal GPS precisa. Sal a cielo abierto y revisa que Ubicación exacta esté activa.")
            return
        }
        do {
            let route = try await maps.route(
                from: here.coordinate, course: here.course, to: place.coordinate, mode: tripMode, destination: place.name
            )
            destination = place
            sequence = 0
            maneuverBase = 0
            tracker = nil
            lastFrame = .distantPast
            sender.reset()
            phase = .moving
            follow(route)
            sender.push(.start)
            if simulating {
                runSimulation(route)
            } else {
                advance(self.here ?? here)
            }
        } catch {
            abandon("No se encontró una ruta. Revisa la conexión o prueba otro destino.")
        }
    }

    private func abandon(_ reason: String) {
        phase = .idle
        message = reason
        location.setTracking(false)
    }

    /// Una posición reciente y precisa. En reposo el GPS trabaja a 100 m, y la ruta empezaría en otra calle.
    private func reliableFix() async -> Fix? {
        let deadline = Date().addingTimeInterval(gpsTimeout)
        while true {
            if let here, simulating || (here.accuracy <= RouteTracker.usableAccuracy && -here.time.timeIntervalSinceNow < 15) {
                return here
            }
            guard Date() < deadline else { return nil }
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
    }

    func stop(arrived: Bool = false) {
        guard phase == .moving else { return }
        phase = .finished
        tracker = nil
        simulation?.cancel()
        streetsTask?.cancel()
        streetsTask = nil
        rerouteTask?.cancel()
        rerouteTask = nil
        sender.push(.end(arrived: arrived, frames: sequence))
        // Con el teléfono bloqueado, iOS suspende la app al soltar el GPS: antes debe salir el mensaje final.
        sender.whenIdle { [weak self] in
            guard let self, self.phase == .finished || self.phase == .idle else { return }
            self.location.setTracking(false)
        }
    }

    func close() {
        guard phase == .finished else { return }
        phase = .idle
        frame = nil
        places = []
    }

    private func received(_ fix: Fix) {
        here = fix
        if denied {
            denied = false
            message = nil
        }
        if !simulating { advance(fix) }
    }

    private func follow(_ route: Route) {
        maneuverBase += tracker?.route.maneuvers.count ?? 0
        tracker = RouteTracker(route: route)
        streets = []
        lastChunk = 0
        streetsUntil = 0
        streetsTask?.cancel()
        streetsTask = nil
        loadStreets()
    }

    private func advance(_ fix: Fix) {
        guard phase == .moving, var current = tracker, Date().timeIntervalSince(lastFrame) >= minimumInterval else { return }
        let progress = current.update(fix.coordinate, accuracy: fix.accuracy, course: fix.course)
        tracker = current
        lastFrame = Date()

        let next = WatchFrame.make(
            sequence: sequence, maneuver: maneuverBase + progress.nextIndex, progress: progress,
            route: current.route, streets: streets, eta: Self.clock(Date().addingTimeInterval(progress.secondsLeft)),
            metersPerUnit: tripMode.metersPerUnit * settings.zoom.factor,
            keepScreenOn: settings.keepScreenOn, colors: settings.colors(at: Date(), fix.coordinate)
        )
        sequence += 1
        frame = next
        sender.push(next)

        if progress.arrived {
            stop(arrived: true)
        } else if progress.offRoute {
            reroute(from: fix)
        } else if progress.along > streetsUntil - Self.streetMargin {
            loadStreets()
        }
    }

    /// Siempre de 24 horas: "12:03 a. m." no cabe en el reloj y trae espacios que su fuente puede no tener.
    private static func clock(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    private func reroute(from fix: Fix) {
        guard rerouteTask == nil, let destination,
              Date().timeIntervalSince(lastReroute) >= Self.rerouteInterval else { return }
        lastReroute = Date()
        let mode = tripMode
        rerouteTask = Task { [weak self, maps] in
            let route = try? await maps.route(
                from: fix.coordinate, course: fix.course, to: destination.coordinate, mode: mode, destination: destination.name
            )
            // Cancelada: el viaje terminó o ya es otro.
            guard let self, !Task.isCancelled else { return }
            self.rerouteTask = nil
            if let route { self.follow(route) }
        }
    }

    /// Por tramos, para no pedir toda la ciudad de una vez. Sin calles la guía sigue funcionando.
    private func loadStreets() {
        guard streetsTask == nil, let route = tracker?.route, streetsUntil < route.length else { return }
        let start = streetsUntil
        let end = min(start + Self.streetChunk, route.length)
        streetsTask = Task { [weak self, maps] in
            let found = try? await maps.streets(along: route.slice(from: start, to: end))
            if !Task.isCancelled { self?.streetsMissing = found == nil }
            // Tras un fallo, espera antes de volver a pedir.
            if found == nil { try? await Task.sleep(nanoseconds: 15_000_000_000) }
            guard let self, !Task.isCancelled else { return }
            self.streetsTask = nil
            guard let found else {
                self.loadStreets()
                return
            }
            // Solo el tramo anterior y el nuevo: el resto quedó atrás.
            self.streets = self.streets.suffix(self.lastChunk) + found
            self.lastChunk = found.count
            self.streetsUntil = end
        }
    }

    /// Recorre la ruta a velocidad constante para probar el reloj sin salir a la calle.
    private func runSimulation(_ route: Route) {
        let speed: Double = tripMode == .car ? 9 : tripMode == .bike ? 5 : 1.4
        simulation = Task { [weak self] in
            var distance = 0.0
            while !Task.isCancelled {
                let point = route.position(at: distance)
                self?.advance(Fix(coordinate: point.coordinate, accuracy: 5, course: point.heading))
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                distance += speed * 2
            }
        }
    }
}
