import Foundation
import RumboCore

public enum ServiceError: Error, Equatable {
    case http(Int)
}

public struct OSMEndpoints: Equatable, Sendable {
    public var routing: URL
    public var overpass: URL
    public var search: URL

    public init(routing: URL, overpass: URL, search: URL) {
        self.routing = routing
        self.overpass = overpass
        self.search = search
    }

    /// Servidores públicos y gratuitos: sirven para desarrollar, no para publicar la app.
    public static let community = OSMEndpoints(
        routing: URL(string: "https://routing.openstreetmap.de")!,
        overpass: URL(string: "https://overpass-api.de/api/interpreter")!,
        search: URL(string: "https://photon.komoot.io/api/")!
    )
}

public struct OSMClient: MapProvider {
    private let endpoints: OSMEndpoints
    private let session: URLSession

    public init(endpoints: OSMEndpoints, session: URLSession = .shared) {
        self.endpoints = endpoints
        self.session = session
    }

    public func route(
        from: Coordinate, course: Double?, to: Coordinate, mode: TravelMode, destination: String
    ) async throws -> Route {
        guard let course else { return try await route(from: from, bearings: nil, to: to, mode: mode, destination: destination) }
        do {
            let bearings = "\(Int(course.rounded()) % 360),45;"
            return try await route(from: from, bearings: bearings, to: to, mode: mode, destination: destination)
        } catch ServiceError.http(400), RouteError.noRoute {
            // Ninguna calle cercana va en ese rumbo: es mejor una ruta que empiece dando la vuelta.
            return try await route(from: from, bearings: nil, to: to, mode: mode, destination: destination)
        }
    }

    private func route(
        from: Coordinate, bearings: String?, to: Coordinate, mode: TravelMode, destination: String
    ) async throws -> Route {
        let path = "routed-\(mode.rawValue)/route/v1/driving/\(from.lon),\(from.lat);\(to.lon),\(to.lat)"
        var url = URLComponents(url: endpoints.routing.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        url.queryItems = [
            .init(name: "steps", value: "true"),
            .init(name: "geometries", value: "geojson"),
            .init(name: "overview", value: "false"),
        ]
        if let bearings { url.queryItems!.append(.init(name: "bearings", value: bearings)) }
        return try OSRM.parse(try await fetch(URLRequest(url: url.url!)), destination: destination)
    }

    public func places(matching text: String, near: Coordinate?) async throws -> [Place] {
        struct Response: Decodable {
            struct Feature: Decodable {
                struct Geometry: Decodable { let coordinates: [Double] }
                struct Properties: Decodable {
                    let osm_id: Int?, osm_type: String?, name: String?, street: String?, housenumber: String?, city: String?
                }
                let geometry: Geometry
                let properties: Properties
            }
            let features: [Feature]
        }
        var url = URLComponents(url: endpoints.search, resolvingAgainstBaseURL: false)!
        url.queryItems = [.init(name: "q", value: text), .init(name: "limit", value: "8")]
        if let near {
            // Dos decimales (≈1 km) bastan para ordenar por cercanía sin revelar la posición exacta.
            url.queryItems! += [
                .init(name: "lat", value: String(format: "%.2f", near.lat)),
                .init(name: "lon", value: String(format: "%.2f", near.lon)),
            ]
        }
        let data = try await fetch(URLRequest(url: url.url!))
        return try JSONDecoder().decode(Response.self, from: data).features.enumerated().compactMap { index, f in
            guard f.geometry.coordinates.count >= 2 else { return nil }
            let p = f.properties
            let street = [p.street, p.housenumber].compactMap { $0 }.joined(separator: " ")
            let name = p.name ?? street
            guard !name.isEmpty else { return nil }
            return Place(
                id: "\(p.osm_type ?? "")\(p.osm_id ?? 0)-\(index)",
                name: name,
                detail: [p.name == nil ? "" : street, p.city ?? ""].filter { !$0.isEmpty }.joined(separator: ", "),
                coordinate: Coordinate(lat: f.geometry.coordinates[1], lon: f.geometry.coordinates[0])
            )
        }
    }

    /// Calles a menos de 200 m de un tramo de la ruta.
    public func streets(along path: [Coordinate]) async throws -> [[Coordinate]] {
        struct Response: Decodable {
            struct Node: Decodable { let lat: Double, lon: Double }
            struct Way: Decodable { let geometry: [Node]? }
            let elements: [Way]
        }
        let step = max(1, path.count / 60)
        var sample = stride(from: 0, to: path.count, by: step).map { path[$0] }
        if let last = path.last, sample.last != last { sample.append(last) }
        let line = sample.map { String(format: "%.5f,%.5f", $0.lat, $0.lon) }.joined(separator: ",")
        let kinds = "motorway|trunk|primary|secondary|tertiary|unclassified|residential|living_street"
        let query = "[out:json][timeout:25];way(around:200,\(line))[highway~\"^(\(kinds))(_link)?$\"];out geom qt;"

        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        var request = URLRequest(url: endpoints.overpass)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data("data=\(query.addingPercentEncoding(withAllowedCharacters: allowed)!)".utf8)
        return try JSONDecoder().decode(Response.self, from: try await fetch(request)).elements.compactMap { way in
            way.geometry.map { $0.map { Coordinate(lat: $0.lat, lon: $0.lon) } }
        }
    }

    private func fetch(_ request: URLRequest) async throws -> Data {
        var request = request
        request.timeoutInterval = 30
        request.setValue("Rumbo/0.1 (open source prototype)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw ServiceError.http(status) }
        return data
    }
}
