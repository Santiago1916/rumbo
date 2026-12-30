import Foundation

/// Mensajes de inicio y fin. Ver docs/PROTOCOL.md.
public enum WatchSignal: Equatable, Sendable {
    case start
    case end(arrived: Bool, frames: Int)

    public func encoded() -> Data {
        switch self {
        case .start:
            return Data(#"{"k":"s"}"#.utf8)
        case let .end(arrived, frames):
            return Data("{\"k\":\"x\",\"a\":\(arrived ? 1 : 0),\"n\":\(frames)}".utf8)
        }
    }
}

/// Mensaje único por cuadro: maniobra y mapa parcial. Ver docs/PROTOCOL.md.
public struct WatchFrame: Codable, Equatable, Sendable {
    public var k = "f"
    public var q: Int
    public var o: Int
    public var l: Int
    public var c: String
    public var i: Int
    public var d: String
    public var m: Int
    public var s: String
    public var x: Int
    public var t: String
    public var e: String
    public var r: Int
    public var p: [[Int]]
    public var w: [[Int]]

    /// Wear Engine admite 1 KB; dejamos margen para la cabecera.
    public static let maxBytes = 960
    static let maxNameBytes = 80
    /// Dos giros más cercanos que esto se anuncian juntos: en auto no hay tiempo de mostrar el segundo.
    public static let chainMeters = 60.0

    public func encoded() -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(self)) ?? Data()
    }

    /// `maneuver` identifica la maniobra durante todo el viaje, también al recalcular la ruta.
    public static func make(
        sequence: Int, maneuver: Int, progress: Progress, route: Route, streets: [[Coordinate]],
        eta: String, metersPerUnit: Double, keepScreenOn: Bool, colors: MapColors
    ) -> WatchFrame {
        let reach = metersPerUnit * 130
        func draw(_ path: [Coordinate]) -> [[Int]] {
            MapSketch.lines(path, center: progress.position, heading: progress.heading, metersPerUnit: metersPerUnit)
        }
        var frame = WatchFrame(
            q: sequence,
            o: keepScreenOn ? 1 : 0,
            l: colors.isLight ? 1 : 0,
            c: colors.route.hex + colors.road.hex + colors.paper.hex,
            i: maneuver,
            d: progress.next.turn.rawValue,
            m: Int(progress.distanceToNext.rounded()),
            s: name(progress.next.street),
            x: progress.next.exit,
            t: following(progress.nextIndex, in: route)?.rawValue ?? "",
            e: eta,
            r: Int(progress.remaining.rounded()),
            p: [], w: []
        )
        var size = frame.encoded().count

        // La ruta va primero; las calles llenan lo que sobre, de la más cercana a la más lejana.
        for line in draw(route.slice(from: progress.along - reach * 0.3, to: progress.along + reach)) {
            let cost = bytes(line)
            guard size + cost <= maxBytes else { break }
            frame.p.append(line)
            size += cost
        }
        let candidates = streets.flatMap(draw).map { ($0, closeness($0)) }.sorted { $0.1 < $1.1 }
        for (line, _) in candidates {
            let cost = bytes(line)
            if size + cost > maxBytes { continue }
            frame.w.append(line)
            size += cost
        }
        return frame
    }

    /// Un cruce cualquiera, para mostrar los colores sin iniciar un viaje.
    public static func sample(_ colors: MapColors) -> WatchFrame {
        WatchFrame(
            q: 0, o: 0, l: colors.isLight ? 1 : 0, c: colors.route.hex + colors.road.hex + colors.paper.hex, i: 0,
            d: Turn.right.rawValue, m: 120, s: "", x: 0, t: "", e: "", r: 0,
            p: [[50, 100, 50, 45, 100, 38]],
            w: [[0, 52, 50, 45, 50, 0], [20, 0, 24, 100], [80, 0, 78, 100], [0, 82, 100, 74], [0, 20, 100, 14]]
        )
    }

    private static func following(_ index: Int, in route: Route) -> Turn? {
        guard index + 1 < route.maneuvers.count else { return nil }
        let next = route.maneuvers[index + 1]
        guard next.turn != .arrive, next.along - route.maneuvers[index].along <= chainMeters else { return nil }
        return next.turn
    }

    /// Hasta 28 caracteres; un emoji puede ocupar decenas de bytes y dejar sin espacio al mapa.
    private static func name(_ street: String) -> String {
        var name = street.prefix(28)
        while name.utf8.count > maxNameBytes { name.removeLast() }
        return String(name)
    }

    /// Bytes de "[1,2,3,4]," en JSON.
    private static func bytes(_ line: [Int]) -> Int {
        line.reduce(2) { $0 + String($1).utf8.count + 1 }
    }

    private static func closeness(_ line: [Int]) -> Double {
        func point(_ i: Int) -> Point { Point(x: Double(line[i]), y: Double(line[i + 1])) }
        return stride(from: 0, to: line.count - 3, by: 2)
            .map { Geo.nearest(to: MapSketch.user, from: point($0), point($0 + 2)).distance }
            .min() ?? .infinity
    }
}
