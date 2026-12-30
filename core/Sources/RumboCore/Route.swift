import Foundation

/// Los códigos son los que viajan al reloj (ver docs/PROTOCOL.md).
public enum Turn: String, Sendable {
    case left = "L", right = "R"
    case slightLeft = "l", slightRight = "r"
    case sharpLeft = "h", sharpRight = "j"
    case uTurn = "U", roundabout = "O", arrive = "D"
}

public struct Maneuver: Sendable {
    public let turn: Turn
    public let street: String
    /// Salida de la rotonda; 0 si no aplica.
    public let exit: Int
    /// Metros desde el inicio de la ruta.
    public let along: Double

    public init(turn: Turn, street: String, exit: Int, along: Double) {
        self.turn = turn
        self.street = street
        self.exit = exit
        self.along = along
    }
}

public struct Route: Sendable {
    public let points: [Coordinate]
    /// Distancia acumulada en cada punto.
    public let along: [Double]
    public let maneuvers: [Maneuver]
    public let duration: Double
    public var length: Double { along.last ?? 0 }

    /// Exige al menos dos puntos: todo lo demás asume que hay un tramo que recorrer.
    public init(points: [Coordinate], along: [Double], maneuvers: [Maneuver], duration: Double) throws {
        guard points.count >= 2, points.count == along.count, !maneuvers.isEmpty else { throw RouteError.noRoute }
        self.points = points
        self.along = along
        self.maneuvers = maneuvers
        self.duration = duration
    }

    /// Posición y rumbo a cierta distancia del inicio.
    public func position(at distance: Double) -> (coordinate: Coordinate, heading: Double) {
        let d = min(max(distance, 0), length)
        var i = along.partitioningIndex { $0 > d } - 1
        i = min(max(i, 0), points.count - 2)
        let span = along[i + 1] - along[i]
        let t = span > 0 ? (d - along[i]) / span : 0
        return (Geo.interpolate(points[i], points[i + 1], t), Geo.bearing(points[i], points[i + 1]))
    }

    /// Tramo de la ruta entre dos distancias.
    public func slice(from: Double, to: Double) -> [Coordinate] {
        guard to > from else { return [] }
        let inner = zip(points, along).filter { $0.1 > from && $0.1 < to }.map(\.0)
        return [position(at: from).coordinate] + inner + [position(at: to).coordinate]
    }
}

extension Array {
    /// Primer índice que cumple la condición, en un arreglo ya ordenado por ella.
    func partitioningIndex(where matches: (Element) -> Bool) -> Int {
        var low = 0, high = count
        while low < high {
            let mid = (low + high) / 2
            if matches(self[mid]) { high = mid } else { low = mid + 1 }
        }
        return low
    }
}

public enum RouteError: Error, Equatable {
    case noRoute
}
