import Foundation

public enum TravelMode: String, CaseIterable, Sendable {
    case car, bike, foot

    /// Metros por unidad de cuadrícula: a más velocidad, más terreno visible.
    public var metersPerUnit: Double {
        switch self {
        case .car: return 5
        case .bike: return 3.5
        case .foot: return 2.5
        }
    }
}

public struct Place: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let detail: String
    public let coordinate: Coordinate

    public init(id: String, name: String, detail: String, coordinate: Coordinate) {
        self.id = id
        self.name = name
        self.detail = detail
        self.coordinate = coordinate
    }
}

/// Lo que la navegación necesita de un proveedor de mapas.
public protocol MapProvider: Sendable {
    func places(matching text: String, near: Coordinate?) async throws -> [Place]
    /// `course` es el rumbo actual, para no proponer una ruta que empiece dando la vuelta.
    func route(from: Coordinate, course: Double?, to: Coordinate, mode: TravelMode, destination: String) async throws -> Route
    /// Calles alrededor de un tramo de la ruta.
    func streets(along path: [Coordinate]) async throws -> [[Coordinate]]
}
