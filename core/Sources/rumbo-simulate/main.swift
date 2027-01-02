import Foundation
import RumboCore
import RumboOSM

// Simula viajes por Cali con rutas reales. Usa servidores comunitarios: no lo ejecutes en CI.
//   rumbo-simulate viaje <salida.jsonl>    un viaje completo
//   rumbo-simulate desvio <salida.jsonl>   omite un giro y recalcula
//   rumbo-simulate demo <salida.js>        el viaje corto que trae la app del reloj
//   rumbo-simulate validar [viaje]         varios viajes, modos y niveles de ruido; o solo los que contengan ese texto

setvbuf(stdout, nil, _IOLBF, 0) // Que el avance se vea aunque la salida vaya a un archivo
let osm = OSMClient(endpoints: .community)
let park = Coordinate(lat: 3.4305, lon: -76.5415) // Cerca del Parque del Perro
let zoo = Coordinate(lat: 3.4483, lon: -76.5577)
let corner = Coordinate(lat: 3.4345, lon: -76.5400) // A 500 m del parque, con dos giros

/// Como la app: solo las calles del primer tramo de la ruta.
func streets(_ route: Route, limit: Double = 4000) async -> [[Coordinate]] {
    let path = route.slice(from: 0, to: min(limit, route.length))
    for pause: UInt64 in [20, 40] {
        do {
            return try await osm.streets(along: path)
        } catch {
            print("  el servidor de calles no respondió: espero \(pause) s")
            try? await Task.sleep(nanoseconds: pause * 1_000_000_000)
        }
    }
    print("  sin calles: el tamaño de los mensajes queda sin comprobar")
    return []
}

/// Primer giro claro con espacio suficiente antes y después.
func missableTurn(_ route: Route) -> Int? {
    route.maneuvers.indices.first {
        [.left, .right].contains(route.maneuvers[$0].turn) && route.maneuvers[$0].along > 300
            && ($0 == 0 || route.maneuvers[$0].along - route.maneuvers[$0 - 1].along > 60)
    }
}

func detour(_ route: Route, streets nearby: [[Coordinate]], to target: Coordinate, name: String) async throws -> Drive {
    var drive = Drive(mode: .car, noise: 5)
    guard let turn = missableTurn(route) else { return drive }
    if let place = drive.miss(turn, of: route, streets: nearby) {
        let next = try await osm.route(from: place.coordinate, course: place.course, to: target, mode: .car, destination: name)
        let start = next.position(at: 0)
        let gap = abs(start.heading - place.course).truncatingRemainder(dividingBy: 360)
        print("  recalculó \(Int(Geo.distance(start.coordinate, place.coordinate))) m aparte, girando \(Int(min(gap, 360 - gap)))°")
        drive.follow(next, streets: nearby + (await streets(next)))
    }
    return drive
}

func finish(_ drive: Drive, saveTo path: String, as format: ([String]) throws -> String = { $0.joined(separator: "\n") }) throws {
    guard drive.problems.isEmpty else {
        drive.problems.forEach { print("✗ \($0)") }
        exit(1)
    }
    try format(drive.lines).write(toFile: path, atomically: true, encoding: .utf8)
    print("\(drive.lines.count) cuadros, el mayor de \(drive.largest) bytes")
}

/// El reloj admite 48 KB de código por pantalla: cada coordenada ocupa un carácter y lo que no cambia se omite.
/// Lo lee `watch/…/common/demo.js`.
func script(_ lines: [String]) throws -> String {
    func pack(_ paths: [[Int]]) -> String {
        paths.map { path in
            path.map { value in
                // Del 35 en adelante se evitan el espacio y las comillas; pasado el 126, los caracteres de control.
                let code = value + 35
                let character = String(UnicodeScalar(UInt32(code > 126 ? code + 35 : code))!)
                return character == "'" || character == "\\" ? "\\" + character : character
            }.joined() + " "
        }.joined()
    }
    let frames = try lines.map { line -> String in
        let frame = try JSONDecoder().decode(WatchFrame.self, from: Data(line.utf8))
        precondition(frame.x == 0 && frame.t.isEmpty && !frame.s.contains("'"), "la demostración no guarda salidas ni giros seguidos")
        return "  ['\(frame.d)', \(frame.i), \(frame.m), \(frame.r), '\(frame.s)', '\(pack(frame.p))', '\(pack(frame.w))']"
    }
    return """
    // Generado con `make demo`: no editar a mano.
    // Maniobra, su número, metros, metros restantes, calle, ruta y calles cercanas.
    export var TRIP = [
    \(frames.joined(separator: ",\n"))
    ]

    """
}

func validate(only filter: String?) async throws {
    let trips: [(name: String, from: Coordinate, to: Coordinate, mode: TravelMode)] = [
        ("Parque del Perro → Zoológico", park, zoo, .car),
        ("Zoológico → Parque del Perro", zoo, park, .car),
        ("Chipichape → Unicentro", Coordinate(lat: 3.4760, lon: -76.5275), Coordinate(lat: 3.3740, lon: -76.5390), .car),
        ("Terminal → Univalle", Coordinate(lat: 3.4650, lon: -76.5220), Coordinate(lat: 3.3755, lon: -76.5320), .car),
        ("Granada → San Antonio en bici", Coordinate(lat: 3.4585, lon: -76.5330), Coordinate(lat: 3.4470, lon: -76.5405), .bike),
        ("Bulevar del Río → San Antonio a pie", Coordinate(lat: 3.4525, lon: -76.5335), Coordinate(lat: 3.4470, lon: -76.5405), .foot),
    ]
    var failed = 0
    func report(_ label: String, _ drive: Drive) {
        let status = drive.problems.isEmpty ? "✓" : "✗"
        print("  \(status) \(label): \(drive.lines.count) cuadros, máx. \(drive.largest) bytes, error máx. \(Int(drive.worstError)) m")
        drive.problems.prefix(5).forEach { print("      \($0)") }
        failed += drive.problems.isEmpty ? 0 : 1
    }
    for trip in trips where filter.map(trip.name.contains) ?? true {
        let route = try await osm.route(from: trip.from, course: nil, to: trip.to, mode: trip.mode, destination: "Destino")
        let nearby = await streets(route)
        print("\(trip.name): \(Int(route.length)) m, \(route.maneuvers.count) maniobras")
        for noise in [3.0, 10, 20] {
            var drive = Drive(mode: trip.mode, noise: noise)
            drive.follow(route, streets: nearby)
            report("ruido de \(Int(noise)) m", drive)
        }
        if trip.mode == .car { report("giro omitido", try await detour(route, streets: nearby, to: trip.to, name: "Destino")) }
    }
    if failed > 0 { exit(1) }
}

let arguments = CommandLine.arguments.dropFirst()
switch (arguments.first, arguments.dropFirst().first) {
case let ("viaje", path?), let ("desvio", path?):
    let route = try await osm.route(from: park, course: nil, to: zoo, mode: .car, destination: "Zoológico de Cali")
    let nearby = await streets(route, limit: route.length)
    if arguments.first == "viaje" {
        var drive = Drive(mode: .car, noise: 5)
        drive.follow(route, streets: nearby)
        try finish(drive, saveTo: path)
    } else {
        try finish(try await detour(route, streets: nearby, to: zoo, name: "Zoológico de Cali"), saveTo: path)
    }
case let ("demo", path?):
    let route = try await osm.route(from: park, course: nil, to: corner, mode: .car, destination: "Tu destino")
    var drive = Drive(mode: .car, noise: 3)
    drive.follow(route, streets: await streets(route))
    try finish(drive, saveTo: path, as: script)
case let ("validar", filter):
    try await validate(only: filter)
default:
    print("Uso: rumbo-simulate viaje|desvio <salida.jsonl> | demo <salida.js> | validar [viaje]")
    exit(2)
}
