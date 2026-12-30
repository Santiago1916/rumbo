import RumboCore
import XCTest
@testable import RumboOSM

/// Responde sin red y guarda la última petición.
private final class StubProtocol: URLProtocol {
    static var status = 200
    static var body = ""
    static var lastURL: URL?
    /// Responde 400 si la petición trae rumbo, como OSRM cuando ninguna calle coincide.
    static var rejectsBearings = false

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        Self.lastURL = request.url
        let rejected = Self.rejectsBearings && request.url?.query?.contains("bearings") == true
        let response = HTTPURLResponse(url: request.url!, statusCode: rejected ? 400 : Self.status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(Self.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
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

    func testStreets() async throws {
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
