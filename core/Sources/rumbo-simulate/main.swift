import Foundation
import RumboCore
import RumboOSM

// Recorre una ruta real de Cali y guarda los mensajes que recibiría el reloj.
//   swift run rumbo-simulate viaje.jsonl

guard CommandLine.arguments.count == 2 else {
    print("Uso: rumbo-simulate <salida.jsonl>")
    exit(2)
}

let osm = OSMClient(endpoints: .community)
let start = Coordinate(lat: 3.4305, lon: -76.5415) // Cerca del Parque del Perro
guard let target = try await osm.places(matching: "Zoológico de Cali", near: start).first else {
    print("No se encontró el destino")
    exit(1)
}
let route = try await osm.route(from: start, course: nil, to: target.coordinate, mode: .car, destination: target.name)
let streets = try await osm.streets(along: route.slice(from: 0, to: route.length))
print("\(target.name): \(Int(route.length)) m, \(route.maneuvers.count) maniobras, \(streets.count) calles")

var tracker = RouteTracker(route: route)
var lines: [String] = []
var largest = 0
// 30 km/h, un cuadro cada 2 s, con ruido de GPS de hasta 8 m.
for (n, distance) in stride(from: 0, through: route.length, by: 30 / 3.6 * 2).enumerated() {
    let exact = route.position(at: distance).coordinate
    let noise = 8 / 111_195.0
    let noisy = Coordinate(lat: exact.lat + sin(Double(n)) * noise, lon: exact.lon + cos(Double(n) * 1.7) * noise)
    let progress = tracker.update(noisy)
    if progress.offRoute {
        print("Falso desvío en el cuadro \(n)")
        exit(1)
    }
    let frame = WatchFrame.make(
        sequence: n, maneuver: progress.nextIndex, progress: progress, route: route, streets: streets,
        eta: "10:50", metersPerUnit: TravelMode.car.metersPerUnit, keepScreenOn: true
    ).encoded()
    largest = max(largest, frame.count)
    lines.append(String(decoding: frame, as: UTF8.self))
}
guard largest <= WatchFrame.maxBytes else {
    print("Mensaje de \(largest) bytes: supera el límite")
    exit(1)
}
try lines.joined(separator: "\n").write(toFile: CommandLine.arguments[1], atomically: true, encoding: .utf8)
print("\(lines.count) cuadros, el mayor de \(largest) bytes")
