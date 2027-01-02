import Foundation

public struct Coordinate: Equatable, Sendable {
    public var lat: Double
    public var lon: Double
    public init(lat: Double, lon: Double) {
        self.lat = lat
        self.lon = lon
    }
}

/// Punto en metros (x = este, y = norte) o en la cuadrícula del reloj, según el contexto.
public struct Point: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public enum Geo {
    static let metersPerDegree = 111_195.0

    /// Proyección plana local: precisa a escala de calle, que es la única que usamos.
    public static func offset(from origin: Coordinate, to c: Coordinate) -> Point {
        Point(
            x: (c.lon - origin.lon) * metersPerDegree * cos(origin.lat * .pi / 180),
            y: (c.lat - origin.lat) * metersPerDegree
        )
    }

    public static func distance(_ a: Coordinate, _ b: Coordinate) -> Double {
        let p = offset(from: a, to: b)
        return hypot(p.x, p.y)
    }

    /// Rumbo en grados, 0 = norte, en sentido horario.
    public static func bearing(_ a: Coordinate, _ b: Coordinate) -> Double {
        let p = offset(from: a, to: b)
        let degrees = atan2(p.x, p.y) * 180 / .pi
        return degrees < 0 ? degrees + 360 : degrees
    }

    public static func move(_ c: Coordinate, course: Double, meters: Double) -> Coordinate {
        let angle = course * .pi / 180
        return Coordinate(
            lat: c.lat + cos(angle) * meters / metersPerDegree,
            lon: c.lon + sin(angle) * meters / (metersPerDegree * cos(c.lat * .pi / 180))
        )
    }

    /// Punto del segmento a–b más cercano a `p`: fracción recorrida (0–1) y distancia.
    public static func nearest(to p: Point, from a: Point, _ b: Point) -> (t: Double, distance: Double) {
        let dx = b.x - a.x, dy = b.y - a.y
        let square = dx * dx + dy * dy
        let t = square > 0 ? min(1, max(0, ((p.x - a.x) * dx + (p.y - a.y) * dy) / square)) : 0
        return (t, hypot(a.x + dx * t - p.x, a.y + dy * t - p.y))
    }

    public static func interpolate(_ a: Coordinate, _ b: Coordinate, _ t: Double) -> Coordinate {
        Coordinate(lat: a.lat + (b.lat - a.lat) * t, lon: a.lon + (b.lon - a.lon) * t)
    }
}
