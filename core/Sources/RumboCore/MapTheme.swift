import Foundation

/// Colores del mapa en el reloj.
public enum MapTheme: String, Codable, CaseIterable, Sendable {
    /// Claro mientras hay sol en la posición actual.
    case automatic, day, night

    public func isLight(at date: Date, _ place: Coordinate) -> Bool {
        switch self {
        case .automatic: return Self.sunIsUp(at: date, place)
        case .day: return true
        case .night: return false
        }
    }

    /// Aproximación de unos minutos, suficiente para elegir colores y sin depender de la zona horaria.
    static func sunIsUp(at date: Date, _ place: Coordinate) -> Bool {
        let radians = Double.pi / 180
        // Días desde el 1 de enero de 2000 a mediodía UTC.
        let days = date.timeIntervalSince1970 / 86_400 - 10_957.5
        let anomaly = (357.529 + 0.98560028 * days) * radians
        let longitude = (280.459 + 0.98564736 * days + 1.915 * sin(anomaly) + 0.020 * sin(2 * anomaly)) * radians
        let tilt = 23.439 * radians
        let declination = asin(sin(tilt) * sin(longitude))
        let ascension = atan2(cos(tilt) * sin(longitude), cos(longitude))
        let sidereal = (280.4606 + 360.9856474 * days + place.lon) * radians
        let latitude = place.lat * radians
        let height = sin(latitude) * sin(declination) + cos(latitude) * cos(declination) * cos(sidereal - ascension)
        return height > sin(-0.83 * radians)
    }
}
