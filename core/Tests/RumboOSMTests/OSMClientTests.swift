import RumboCore
import XCTest
@testable import RumboOSM

/// Responde sin red y guarda la última petición.
private final class StubProtocol: URLProtocol {
    static var status = 200
    static var body = ""
    static var lastURL: URL?
    /// Cuadro vectorial; nil = el servidor de cuadros no responde.
    static var tile: Data?
    /// Responde 400 si la petición trae rumbo, como OSRM cuando ninguna calle coincide.
    static var rejectsBearings = false

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        Self.lastURL = request.url
        let rejected = Self.rejectsBearings && request.url?.query?.contains("bearings") == true
        var body = Data(Self.body.utf8), status = Self.status
        if request.url?.host == "tiles.openfreemap.org" {
            status = Self.tile == nil ? 503 : 200
            body = request.url?.pathExtension == "pbf"
                ? Self.tile ?? Data() : Data(#"{"tiles":["https://tiles.openfreemap.org/p/{z}/{x}/{y}.pbf"]}"#.utf8)
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: rejected ? 400 : status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }
}

/// Escribe un cuadro con una línea horizontal por cada clase de calle.
private enum TileBuilder {
    static func layer(classes: [String]) -> Data {
        var layer = field(1, Data("transportation".utf8)) + field(3, Data("class".utf8))
        for (index, name) in classes.enumerated() {
            // Mover a (0, 2048) y trazar 4096 a la derecha; 2 × valor por el zigzag.
            let geometry = [9, 0, 4096, 10, 8192, 0].map(varint).reduce(Data(), +)
            layer += field(2, field(2, varint(0) + varint(index)) + varint(3 << 3) + varint(2) + field(4, geometry))
            layer += field(4, field(1, Data(name.utf8)))
        }
        return field(3, layer + varint(5 << 3) + varint(4096))
    }

    private static func field(_ number: Int, _ data: Data) -> Data { varint(number << 3 | 2) + varint(data.count) + data }

    private static func varint(_ value: Int) -> Data {
        value < 128 ? Data([UInt8(value)]) : Data([UInt8(value & 127 | 128)]) + varint(value >> 7)
    }
}

final class OSMClientTests: XCTestCase {
    private let origin = Coordinate(lat: 3.43051, lon: -76.54157)

    private func client(status: Int = 200, body: String) -> OSMClient {
        StubProtocol.status = status
        StubProtocol.body = body
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        return OSMClient(endpoints: .community, session: URLSession(configuration: configuration))
    }

    func testRouteKeepsOnlyUsefulManeuvers() async throws {
        let body = """
        {"routes":[{"duration":60,"legs":[{"steps":[
        {"name":"A","maneuver":{"type":"depart"},"geometry":{"coordinates":[[0,0],[0,0.001]]}},
        {"name":"A2","maneuver":{"type":"new name","modifier":"straight"},"geometry":{"coordinates":[[0,0.001],[0,0.002]]}},
        {"name":"","ref":"R25","maneuver":{"type":"roundabout","modifier":"right","exit":2},"geometry":{"coordinates":[[0,0.002],[0,0.003]]}},
        {"name":"B","maneuver":{"type":"exit roundabout","modifier":"right"},"geometry":{"coordinates":[[0,0.003],[0,0.004]]}},
        {"name":"","maneuver":{"type":"arrive"},"geometry":{"coordinates":[[0,0.004],[0,0.004]]}}
        ]}]}]}
        """
        let route = try await client(body: body).route(from: origin, course: nil, to: origin, mode: .bike, destination: "Casa")
        XCTAssertEqual(route.maneuvers.map(\.turn), [.roundabout, .arrive])
        XCTAssertEqual(route.maneuvers.map(\.street), ["R25", "Casa"])
        XCTAssertEqual(route.maneuvers[0].exit, 2)
        XCTAssertEqual(route.maneuvers[0].along, 222.4, accuracy: 0.5)
        XCTAssertEqual(StubProtocol.lastURL?.path.hasPrefix("/routed-bike/route/v1/driving/"), true)
    }

    func testRoundaboutUTurnIsAnnouncedAtTheEntrance() async throws {
        let body = """
        {"routes":[{"duration":60,"legs":[{"steps":[
        {"name":"A","maneuver":{"type":"depart"},"geometry":{"coordinates":[[0,0],[0,0.002]]}},
        {"name":"A","maneuver":{"type":"roundabout","exit":3},"geometry":{"coordinates":[[0,0.002],[0.0003,0.0023],[0,0.0026],[0,0.002]]}},
        {"name":"A","maneuver":{"type":"exit roundabout"},"geometry":{"coordinates":[[0,0.002],[0,0]]}},
        {"name":"","maneuver":{"type":"arrive"},"geometry":{"coordinates":[[0,0],[0,0]]}}
        ]}]}]}
        """
        let route = try await client(body: body).route(from: origin, course: nil, to: origin, mode: .car, destination: "")
        XCTAssertEqual(route.maneuvers[0].along, 222.4, accuracy: 0.5)
        XCTAssertEqual(route.maneuvers[1].along, route.length, accuracy: 0.5)
    }

    func testCourseIsAPreferenceNotARequirement() async throws {
        let body = #"{"routes":[{"duration":9,"legs":[{"steps":[{"name":"","maneuver":{"type":"arrive"},"geometry":{"coordinates":[[0,0],[0,1]]}}]}]}]}"#
        defer { StubProtocol.rejectsBearings = false }
        let client = client(body: body)
        _ = try await client.route(from: origin, course: 359.7, to: origin, mode: .car, destination: "")
        XCTAssertEqual(StubProtocol.lastURL?.query?.contains("bearings=0,45;"), true)
        StubProtocol.rejectsBearings = true
        _ = try await client.route(from: origin, course: 90, to: origin, mode: .car, destination: "")
        XCTAssertEqual(StubProtocol.lastURL?.query?.contains("bearings"), false)
    }

    func testMissingRouteIsAnError() async {
        await assertThrows(RouteError.noRoute) {
            _ = try await self.client(body: #"{"routes":[]}"#).route(from: self.origin, course: nil, to: self.origin, mode: .car, destination: "")
        }
        await assertThrows(ServiceError.http(429)) {
            _ = try await self.client(status: 429, body: "").route(from: self.origin, course: nil, to: self.origin, mode: .car, destination: "")
        }
    }

    func testSearchDoesNotRevealTheExactPosition() async throws {
        let body = """
        {"features":[
        {"geometry":{"coordinates":[-76.55,3.44]},"properties":{"osm_id":1,"osm_type":"N","name":"Zoológico","city":"Cali"}},
        {"geometry":{"coordinates":[-76.55,3.44]},"properties":{"osm_id":2,"osm_type":"N"}}
        ]}
        """
        let places = try await client(body: body).places(matching: "zoo", near: origin)
        XCTAssertEqual(places.map(\.name), ["Zoológico"], "sin nombre ni calle no es un resultado útil")
        XCTAssertEqual(places.first?.detail, "Cali")
        XCTAssertEqual(StubProtocol.lastURL?.query?.contains("lat=3.43&lon=-76.54"), true)
    }

    func testStreetsComeFromTiles() async throws {
        // Dos calles y una acera que cruzan el cuadro de lado a lado, por el centro.
        StubProtocol.tile = TileBuilder.layer(classes: ["minor", "primary", "path"])
        defer { StubProtocol.tile = nil }
        let tile = VectorTile.ID(origin, zoom: 14)
        let center = tile.coordinate(0.5, 0.5)
        let streets = try await client(body: "").streets(along: [center, Geo.move(center, course: 90, meters: 10)])
        XCTAssertEqual(streets.count, 2, "las aceras no se dibujan")
        XCTAssertEqual(streets[0][0].lat, center.lat, accuracy: 1e-6)
        XCTAssertEqual(streets[0][0].lon, tile.coordinate(0, 0).lon, accuracy: 1e-6)
        let far = Geo.move(center, course: 0, meters: 900)
        let none = try await client(body: "").streets(along: [far, Geo.move(far, course: 90, meters: 10)])
        XCTAssertTrue(none.isEmpty)
    }

    func testCorruptTilesDoNotCrash() {
        let good = TileBuilder.layer(classes: ["minor"])
        let id = VectorTile.ID(zoom: 14, x: 0, y: 0)
        for length in 1..<good.count { _ = try? VectorTile.streets(in: good.prefix(length), tile: id) }
        for index in good.indices {
            var bad = good
            bad[index] = 0xFF
            _ = try? VectorTile.streets(in: bad, tile: id)
        }
    }

    func testStreetsFallBackToOverpass() async throws {
        let body = #"{"elements":[{"geometry":[{"lat":1,"lon":2},{"lat":3,"lon":4}]},{}]}"#
        let streets = try await client(body: body).streets(along: [origin, origin])
        XCTAssertEqual(streets, [[Coordinate(lat: 1, lon: 2), Coordinate(lat: 3, lon: 4)]])
    }

    private func assertThrows<E: Error & Equatable>(_ expected: E, _ work: () async throws -> Void) async {
        do {
            try await work()
            XCTFail("Se esperaba \(expected)")
        } catch {
            XCTAssertEqual(error as? E, expected)
        }
    }
}
