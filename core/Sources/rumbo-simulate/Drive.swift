import Foundation
import RumboCore

/// Conduce una ruta con GPS imperfecto y guarda lo que recibiría el reloj.
struct Drive {
    private(set) var lines: [String] = []
    private(set) var problems: [String] = []
    private(set) var worstError = 0.0
    private(set) var largest = 0

    private let mode: TravelMode
    private let noise: Double
    private var random = SeededGenerator(seed: 7)
    private var drift = Point(x: 0, y: 0)
    private var maneuverBase = 0

    init(mode: TravelMode, noise: Double) {
        self.mode = mode
        self.noise = noise
    }

    /// Metros que se avanzan en los 2 s que separan dos cuadros.
    private var step: Double {
        switch mode {
        case .car: return 17
        case .bike: return 10
        case .foot: return 2.8
        }
    }

    /// Recorre la ruta completa y comprueba cada aviso y la llegada.
    mutating func follow(_ route: Route, streets: [[Coordinate]]) {
        var tracker = RouteTracker(route: route)
        var closest = [Double](repeating: .infinity, count: route.maneuvers.count)
        var distance = 0.0
        while distance <= route.length + step {
            let real = route.position(at: distance)
            let progress = tracker.update(gps(real.coordinate), accuracy: max(5, noise * 1.5), course: real.heading)
            record(progress, route, streets)
            closest[progress.nextIndex] = min(closest[progress.nextIndex], progress.distanceToNext)
            worstError = max(worstError, abs(progress.along - min(distance, route.length)))

            if progress.offRoute { problems.append("falso desvío a \(Int(distance)) m") }
            if progress.arrived {
                if route.length - distance > 60 { problems.append("llegada falsa a \(Int(route.length - distance)) m del destino") }
                break
            }
            distance += step
        }
        if distance > route.length + step { problems.append("nunca llegó") }
        for (index, maneuver) in route.maneuvers.enumerated() where closest[index] > 50 {
            // Las que siguen de cerca a otra ya se anunciaron con ella.
            let gap = maneuver.along - (index > 0 ? route.maneuvers[index - 1].along : 0)
            if gap > WatchFrame.chainMeters || (index == 0 && gap > step + 5) { problems.append("sin aviso en la maniobra \(index) (\(maneuver.turn), \(Int(maneuver.along)) m)") }
        }
    }

    /// Omite una maniobra, sigue derecho y devuelve dónde y con qué rumbo se detectó el desvío.
    mutating func miss(_ index: Int, of route: Route, streets: [[Coordinate]]) -> (coordinate: Coordinate, course: Double)? {
        var tracker = RouteTracker(route: route)
        let turn = route.maneuvers[index].along
        let course = route.position(at: turn - 5).heading
        let corner = route.position(at: turn).coordinate
        for distance in stride(from: max(0, turn - 300), to: turn + 600, by: step) {
            let beyond = distance - turn
            let real = beyond <= 0 ? route.position(at: distance).coordinate : Geo.move(corner, course: course, meters: beyond)
            let progress = tracker.update(gps(real), accuracy: 5, course: course)
            record(progress, route, streets)
            if progress.offRoute {
                maneuverBase += route.maneuvers.count
                return (real, course)
            }
        }
        problems.append("no detectó el desvío")
        return nil
    }

    private mutating func record(_ progress: RumboCore.Progress, _ route: Route, _ streets: [[Coordinate]]) {
        let frame = WatchFrame.make(
            sequence: lines.count, maneuver: maneuverBase + progress.nextIndex, progress: progress, route: route,
            streets: streets, eta: "10:50", metersPerUnit: mode.metersPerUnit, keepScreenOn: true, colors: .night
        ).encoded()
        largest = max(largest, frame.count)
        if frame.count > WatchFrame.maxBytes { problems.append("mensaje de \(frame.count) bytes") }
        lines.append(String(decoding: frame, as: UTF8.self))
    }

    /// El error real del GPS se desplaza poco a poco; no salta al azar en cada lectura.
    private mutating func gps(_ c: Coordinate) -> Coordinate {
        drift.x = drift.x * 0.8 + Double.random(in: -1...1, using: &random) * noise * 0.8
        drift.y = drift.y * 0.8 + Double.random(in: -1...1, using: &random) * noise * 0.8
        return Geo.move(Geo.move(c, course: 90, meters: drift.x), course: 0, meters: drift.y)
    }
}

/// Siempre la misma secuencia, para que un fallo se pueda repetir.
private struct SeededGenerator: RandomNumberGenerator {
    var seed: UInt64
    mutating func next() -> UInt64 {
        seed &+= 0x9E37_79B9_7F4A_7C15
        var z = seed
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
