import Foundation
import RumboCore

/// Apps que muestran el tráfico en vivo, que OpenStreetMap no tiene. Se abren solo cuando la persona lo pide.
enum TrafficApp: String, CaseIterable, Identifiable {
    case waze = "Waze"
    case appleMaps = "Apple Maps"

    var id: String { rawValue }

    /// Si Waze no está instalado, el enlace abre su página web.
    func url(to destination: Coordinate) -> URL {
        let point = String(format: "%.6f,%.6f", destination.lat, destination.lon)
        switch self {
        case .waze: return URL(string: "https://waze.com/ul?ll=\(point)&navigate=yes")!
        case .appleMaps: return URL(string: "https://maps.apple.com/?daddr=\(point)&dirflg=d")!
        }
    }
}
