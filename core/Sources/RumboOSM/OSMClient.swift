import Foundation
import RumboCore

public enum ServiceError: Error, Equatable {
    case http(Int)
}

public struct OSMEndpoints: Equatable, Sendable {
    public var routing: URL
    /// TileJSON de cuadros vectoriales con el esquema OpenMapTiles.
    public var tiles: URL
    /// Respaldo de `tiles`.
    public var overpass: URL
    public var search: URL

    public init(routing: URL, tiles: URL, overpass: URL, search: URL) {
        self.routing = routing
        self.tiles = tiles
        self.overpass = overpass
        self.search = search
    }

    /// Servidores públicos y gratuitos. Solo los cuadros (OpenFreeMap) admiten el tráfico de una app publicada.
    public static let community = OSMEndpoints(
        routing: URL(string: "https://routing.openstreetmap.de")!,
        tiles: URL(string: "https://tiles.openfreemap.org/planet")!,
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

    public func streets(along path: [Coordinate]) async throws -> [[Coordinate]] {
        do {
            return try await tileStreets(along: path)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return try await overpassStreets(along: path)
        }
    }

    private func tileStreets(along path: [Coordinate]) async throws -> [[Coordinate]] {
        struct Index: Decodable { let tiles: [String] }
        let index = try JSONDecoder().decode(Index.self, from: try await fetch(URLRequest(url: endpoints.tiles)))
        guard let template = index.tiles.first else { throw RouteError.noRoute }

        let samples = Self.sample(path, every: 100)
        var tiles = Set<VectorTile.ID>()
        for point in samples {
            // También los cuadros vecinos, cuando la ruta pasa cerca de un borde.
            for course in [45.0, 135, 225, 315] {
                tiles.insert(VectorTile.ID(Geo.move(point, course: course, meters: Self.visibleMeters), zoom: 14))
            }
        }
        return try await withThrowingTaskGroup(of: [[Coordinate]].self) { group in
            for tile in tiles {
                let address = template.replacingOccurrences(of: "{z}", with: "\(tile.zoom)")
                    .replacingOccurrences(of: "{x}", with: "\(tile.x)").replacingOccurrences(of: "{y}", with: "\(tile.y)")
                guard let url = URL(string: address) else { throw URLError(.badURL) }
                group.addTask {
                    try VectorTile.streets(in: try await fetch(URLRequest(url: url)), tile: tile)
                        .filter { Self.isNear($0, samples) }
                }
            }
            return try await group.reduce(into: []) { $0 += $1 }
        }
    }

    /// Lo más lejos que alcanza a verse a cada lado de la ruta.
    private static let visibleMeters = 400.0

    private static func sample(_ path: [Coordinate], every meters: Double) -> [Coordinate] {
        zip(path, path.dropFirst()).flatMap { a, b -> [Coordinate] in
            let pieces = max(1, Int(Geo.distance(a, b) / meters))
            return (0..<pieces).map { Geo.interpolate(a, b, Double($0) / Double(pieces)) }
        } + path.suffix(1)
    }

    private static func isNear(_ street: [Coordinate], _ samples: [Coordinate]) -> Bool {
        samples.contains { sample in
            let points = street.map { Geo.offset(from: sample, to: $0) }
            return zip(points, points.dropFirst()).contains {
                Geo.nearest(to: Point(x: 0, y: 0), from: $0, $1).distance <= visibleMeters
            }
        }
    }

    private func overpassStreets(along path: [Coordinate]) async throws -> [[Coordinate]] {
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
