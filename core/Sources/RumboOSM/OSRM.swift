import Foundation
import RumboCore

/// Respuesta de OSRM con `steps=true&geometries=geojson`.
enum OSRM {
    struct Response: Decodable {
        struct Leg: Decodable { let steps: [Step] }
        struct Item: Decodable { let legs: [Leg]; let duration: Double }
        struct Step: Decodable {
            struct Geometry: Decodable { let coordinates: [[Double]] }
            struct Info: Decodable { let type: String; let modifier: String?; let exit: Int? }
            let geometry: Geometry
            let maneuver: Info
            let name: String
            let ref: String?
        }
        let routes: [Item]?
    }

    static func parse(_ data: Data, destination: String) throws -> Route {
        guard let item = try JSONDecoder().decode(Response.self, from: data).routes?.first else {
            throw RouteError.noRoute
        }
        var points: [Coordinate] = []
        var along: [Double] = []
        var maneuvers: [Maneuver] = []

        for step in item.legs.flatMap(\.steps) {
            // La maniobra ocurre al empezar el paso. Un retorno en rotonda vuelve a pasar por ese mismo punto.
            let before = points.count
            for pair in step.geometry.coordinates where pair.count >= 2 {
                let c = Coordinate(lat: pair[1], lon: pair[0])
                if let last = points.last {
                    if last == c { continue }
                    along.append(along[along.count - 1] + Geo.distance(last, c))
                } else {
                    along.append(0)
                }
                points.append(c)
            }
            guard let turn = turn(for: step.maneuver), !points.isEmpty else { continue }
            let index = max(0, before - 1)
            let name = step.name.isEmpty ? (step.ref ?? "") : step.name
            maneuvers.append(Maneuver(
                turn: turn,
                street: turn == .arrive ? destination : name,
                exit: turn == .roundabout ? step.maneuver.exit ?? 0 : 0,
                along: along[index]
            ))
        }
        return try Route(points: points, along: along, maneuvers: maneuvers, duration: item.duration)
    }

    /// nil = no hay nada que avisar (seguir recto, cambio de nombre, salir de la rotonda).
    static func turn(for info: Response.Step.Info) -> Turn? {
        switch info.type {
        case "arrive": return .arrive
        case "depart", "exit roundabout", "exit rotary", "notification": return nil
        case "roundabout", "rotary": return .roundabout
        default: break
        }
        switch info.modifier {
        case "left": return .left
        case "right": return .right
        case "slight left": return info.type == "new name" ? nil : .slightLeft
        case "slight right": return info.type == "new name" ? nil : .slightRight
        case "sharp left": return .sharpLeft
        case "sharp right": return .sharpRight
        case "uturn": return .uTurn
        default: return nil
        }
    }
}
