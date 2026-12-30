import Foundation

public struct Progress: Sendable {
    public let along: Double
    public let next: Maneuver
    /// Posición de `next` en la lista de maniobras de la ruta.
    public let nextIndex: Int
    public let distanceToNext: Double
    public let remaining: Double
    public let secondsLeft: Double
    public let offRoute: Bool
    public let arrived: Bool
    /// Posición ajustada a la ruta; la real si estamos fuera de ella.
    public let position: Coordinate
    public let heading: Double
}

/// Sigue el avance sobre la ruta a partir de posiciones GPS.
public struct RouteTracker: Sendable {
    /// Una lectura peor que esto no dice en qué calle estamos.
    public static let usableAccuracy = 50.0

    public let route: Route
    private var along = 0.0
    private var strayFixes = 0
    /// Última lectura sobre la ruta: limita cuánto pudimos avanzar desde entonces.
    private var lastFix: Coordinate

    static let strayMeters = 45.0
    static let rejoinLimit = 3
    static let strayLimit = 4
    static let arrivalMeters = 20.0
    /// Costo, en metros, de suponer que vamos en contravía.
    static let oppositePenalty = 40.0
    /// Costo por cada metro de ruta que no explica lo que nos movimos.
    static let jumpPenalty = 0.3

    public init(route: Route) {
        self.route = route
        lastFix = route.points[0]
    }

    public mutating func update(_ here: Coordinate, accuracy: Double = 5, course: Double? = nil) -> Progress {
        guard accuracy <= Self.usableAccuracy else { return progress(here, course: course, usable: false) }

        let moved = Geo.distance(lastFix, here)
        let direction = course ?? (moved >= 10 ? Geo.bearing(lastFix, here) : nil)
        // La ruta puede volver por la misma calle o por la calzada contraria. Solo cuenta el tramo que
        // pudimos alcanzar; saltar a otro más lejano exige varias lecturas seguidas.
        var hit = nearest(here, from: along - 60, to: along + moved * 1.5 + 60, moved: moved, direction: direction)
        if hit.distance > Self.strayMeters, strayFixes + 1 >= Self.rejoinLimit {
            let ahead = nearest(here, from: along, to: route.length, moved: nil, direction: direction)
            if ahead.distance < Self.strayMeters { hit = ahead }
        }

        if hit.distance > max(Self.strayMeters, accuracy * 1.5) {
            strayFixes += 1
        } else {
            strayFixes = 0
            along = hit.along
            lastFix = here
        }
        return progress(here, course: course, usable: true)
    }

    private func progress(_ here: Coordinate, course: Double?, usable: Bool) -> Progress {
        let index = route.maneuvers.firstIndex { $0.along > along + 5 } ?? route.maneuvers.count - 1
        let next = route.maneuvers[index]
        let remaining = max(0, route.length - along)
        let stray = usable && strayFixes > 0
        let snapped = route.position(at: along)
        return Progress(
            along: along,
            next: next,
            nextIndex: index,
            distanceToNext: max(0, next.along - along),
            remaining: remaining,
            secondsLeft: route.length > 0 ? route.duration * remaining / route.length : 0,
            offRoute: usable && strayFixes >= Self.strayLimit,
            arrived: usable && !stray && remaining < Self.arrivalMeters,
            position: stray ? here : snapped.coordinate,
            heading: stray ? (course ?? snapped.heading) : snapped.heading
        )
    }

    /// Sin `moved` no penaliza los saltos: sirve para reincorporarse más adelante.
    private func nearest(
        _ here: Coordinate, from: Double, to: Double, moved: Double?, direction: Double?
    ) -> (along: Double, distance: Double) {
        var best = (along: along, distance: Double.infinity)
        var lowest = Double.infinity
        let first = max(0, route.along.partitioningIndex { $0 >= from } - 1)
        for i in first..<(route.points.count - 1) {
            if route.along[i] > to { break }
            let a = Geo.offset(from: here, to: route.points[i])
            let b = Geo.offset(from: here, to: route.points[i + 1])
            let (t, distance) = Geo.nearest(to: Point(x: 0, y: 0), from: a, b)
            let candidate = route.along[i] + (route.along[i + 1] - route.along[i]) * t

            var cost = distance
            if let moved { cost += Self.jumpPenalty * max(0, candidate - along - moved, along - candidate) }
            if let direction, Self.isOpposite(direction, Geo.bearing(route.points[i], route.points[i + 1])) {
                cost += Self.oppositePenalty
            }
            if cost < lowest {
                lowest = cost
                best = (candidate, distance)
            }
        }
        return best
    }

    private static func isOpposite(_ a: Double, _ b: Double) -> Bool {
        let gap = abs(a - b).truncatingRemainder(dividingBy: 360)
        return min(gap, 360 - gap) > 110
    }
}
