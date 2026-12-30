import XCTest
@testable import RumboCore

private let degree = 111_195.0

private func at(_ x: Double, _ y: Double) -> Coordinate {
    Coordinate(lat: y / degree, lon: x / degree)
}

/// Ruta en L: 500 m al norte, derecha, 500 m al este.
private func makeRoute() throws -> Route {
    try Route(
        points: [at(0, 0), at(0, 500), at(500, 500)],
        along: [0, 500, 1000],
        maneuvers: [
            Maneuver(turn: .right, street: "Calle B", exit: 0, along: 500),
            Maneuver(turn: .arrive, street: "Casa", exit: 0, along: 1000),
        ],
        duration: 100
    )
}

final class RouteTests: XCTestCase {
    func testRejectsRoutesThatCannotBeFollowed() {
        XCTAssertThrowsError(try Route(points: [at(0, 0)], along: [0], maneuvers: [], duration: 0))
        XCTAssertThrowsError(try Route(points: [at(0, 0), at(0, 9)], along: [0, 9], maneuvers: [], duration: 0))
    }

    func testPositionClampsToTheEnds() throws {
        let route = try makeRoute()
        XCTAssertEqual(route.position(at: -10).coordinate, at(0, 0))
        XCTAssertEqual(route.position(at: 5000).coordinate.lon, at(500, 500).lon, accuracy: 1e-9)
        XCTAssertEqual(route.position(at: 750).heading, 90, accuracy: 0.5)
    }

    func testSliceKeepsTheCorner() throws {
        XCTAssertEqual(try makeRoute().slice(from: 400, to: 600).count, 3)
        XCTAssertTrue(try makeRoute().slice(from: 600, to: 400).isEmpty)
    }
}

final class RouteTrackerTests: XCTestCase {
    func testAnnouncesTheNextManeuver() throws {
        var tracker = RouteTracker(route: try makeRoute())
        let before = tracker.update(at(5, 300))
        XCTAssertEqual(before.next.street, "Calle B")
        XCTAssertEqual(before.distanceToNext, 200, accuracy: 2)

        let after = tracker.update(at(200, 497))
        XCTAssertEqual(after.next.turn, .arrive)
        XCTAssertEqual(after.remaining, 300, accuracy: 2)
        XCTAssertEqual(after.secondsLeft, 30, accuracy: 1)
    }

    func testNeedsSeveralFixesToDeclareADetour() throws {
        var tracker = RouteTracker(route: try makeRoute())
        for _ in 0..<3 { XCTAssertFalse(tracker.update(at(200, 800)).offRoute) }
        XCTAssertTrue(tracker.update(at(200, 800)).offRoute)
        XCTAssertFalse(tracker.update(at(200, 500)).offRoute, "volver a la ruta cancela el desvío")
    }

    func testInaccurateFixesAreNotADetour() throws {
        var tracker = RouteTracker(route: try makeRoute())
        for _ in 0..<10 { XCTAssertFalse(tracker.update(at(100, 100), accuracy: 200).offRoute) }
    }

    func testArrives() throws {
        var tracker = RouteTracker(route: try makeRoute())
        XCTAssertFalse(tracker.update(at(300, 500)).arrived)
        XCTAssertTrue(tracker.update(at(495, 500)).arrived)
    }
}

/// Calles que la ruta recorre de ida y vuelta: el caso habitual de los retornos.
final class DoubledRouteTests: XCTestCase {
    /// Ida al norte, retorno y vuelta por la calzada contraria, a 12 m.
    private func uTurn(at y: Double) throws -> RouteTracker {
        RouteTracker(route: try Route(
            points: [at(0, 0), at(0, y), at(-12, y), at(-12, 0)], along: [0, y, y + 12, 2 * y + 12],
            maneuvers: [
                Maneuver(turn: .uTurn, street: "", exit: 0, along: y),
                Maneuver(turn: .arrive, street: "Casa", exit: 0, along: 2 * y + 12),
            ],
            duration: 100
        ))
    }

    func testDoesNotArriveWhileTheDestinationIsAcrossTheAvenue() throws {
        for y in [30.0, 150.0] {
            var tracker = try uTurn(at: y)
            XCTAssertFalse(tracker.update(at(-7, 0)).arrived)
        }
    }

    func testUTurnIsAnnouncedAndThenFollowed() throws {
        for course in [true, false] {
            var tracker = try uTurn(at: 200)
            for y in stride(from: 10.0, through: 190, by: 15) {
                let progress = tracker.update(at(-8, y), course: course ? 0 : nil)
                XCTAssertEqual(progress.next.turn, .uTurn, "a \(y) m, con rumbo: \(course)")
            }
            var last: RumboCore.Progress?
            for y in stride(from: 185.0, through: 5, by: -15) { last = tracker.update(at(-10, y), course: course ? 180 : nil) }
            XCTAssertEqual(last?.arrived, true, "con rumbo: \(course)")
        }
    }

    func testOneBadFixDoesNotSkipTurns() throws {
        // Vuelve por una calle a 80 m.
        var tracker = RouteTracker(route: try Route(
            points: [at(0, 0), at(0, 1000), at(80, 1000), at(80, 0)], along: [0, 1000, 1080, 2080],
            maneuvers: [
                Maneuver(turn: .right, street: "", exit: 0, along: 1000), Maneuver(turn: .right, street: "", exit: 0, along: 1080),
                Maneuver(turn: .arrive, street: "", exit: 0, along: 2080),
            ],
            duration: 200
        ))
        for y in stride(from: 20.0, through: 400, by: 20) { _ = tracker.update(at(0, y)) }
        XCTAssertEqual(tracker.update(at(46, 410)).nextIndex, 0)
        XCTAssertEqual(tracker.update(at(0, 420)).distanceToNext, 580, accuracy: 2)
        for _ in 0..<3 { _ = tracker.update(at(78, 420)) }
        XCTAssertEqual(tracker.update(at(78, 400)).nextIndex, 2, "un atajo real sí se reconoce")
    }

    func testInaccurateFixCannotEndTheTrip() throws {
        var tracker = RouteTracker(route: try makeRoute())
        _ = tracker.update(at(120, 500))
        let progress = tracker.update(at(800, 500), accuracy: 250)
        XCTAssertFalse(progress.arrived)
        XCTAssertEqual(progress.remaining, 380, accuracy: 2)
    }
}

final class WatchFrameTests: XCTestCase {
    private func frame(at position: Coordinate, streets: [[Coordinate]]) throws -> WatchFrame {
        let route = try makeRoute()
        var tracker = RouteTracker(route: route)
        return WatchFrame.make(
            sequence: 99_999, maneuver: 0, progress: tracker.update(position), route: route,
            streets: streets, eta: "10:50", metersPerUnit: 5, keepScreenOn: true
        )
    }

    func testMapPointsUpAlongTheHeading() throws {
        // Yendo al este, la ruta sigue hacia arriba y una calle norte-sur se ve horizontal.
        let frame = try frame(at: at(200, 500), streets: [[at(200, 300), at(200, 700)]])
        XCTAssertEqual(frame.p.first?.suffix(2), [50, 10])
        XCTAssertEqual(frame.w, [[90, 70, 10, 70]])
    }

    func testDenseCityFitsInOneMessage() throws {
        var streets: [[Coordinate]] = []
        for column in 0..<20 {
            for row in 0..<20 {
                let x = Double(column) * 20, y = Double(row) * 40
                streets.append([at(x, y), at(x + 15, y + 30)])
            }
        }
        let frame = try frame(at: at(0, 200), streets: streets)
        XCTAssertLessThanOrEqual(frame.encoded().count, WatchFrame.maxBytes)
        XCTAssertGreaterThan(frame.w.count, 20)
        XCTAssertFalse(frame.p.isEmpty, "la ruta tiene prioridad sobre las calles")
        XCTAssertTrue((frame.p + frame.w).joined().allSatisfy { (0...100).contains($0) })
    }

    func testNearbyAvenueWinsOverFartherStreets() throws {
        // La avenida cruza 10 m adelante, pero sus extremos quedan lejos.
        var streets = [[at(-900, 210), at(900, 210)]]
        for n in 0..<150 { streets.append([at(Double(n % 15) * 10 - 70, 240 + Double(n)), at(Double(n % 15) * 10 - 60, 250 + Double(n))]) }
        let frame = try frame(at: at(0, 200), streets: streets)
        XCTAssertEqual(frame.w.first, [0, 68, 100, 68])
    }

    func testHugeNamesLeaveRoomForTheMap() throws {
        let route = try Route(
            points: [at(0, 0), at(0, 500)], along: [0, 500],
            maneuvers: [Maneuver(turn: .arrive, street: String(repeating: "👨‍👩‍👧‍👦", count: 28), exit: 0, along: 500)], duration: 50
        )
        var tracker = RouteTracker(route: route)
        let frame = WatchFrame.make(
            sequence: 0, maneuver: 0, progress: tracker.update(at(0, 100)), route: route, streets: [],
            eta: "10:50", metersPerUnit: 5, keepScreenOn: false
        )
        XCTAssertLessThanOrEqual(frame.s.utf8.count, 80)
        XCTAssertFalse(frame.p.isEmpty)
    }

    func testLineLeavingTheMapIsSplit() {
        let path = [Point(x: 10, y: 10), Point(x: 10, y: 200), Point(x: 90, y: 200), Point(x: 90, y: 10)]
        XCTAssertEqual(MapSketch.clip(path).count, 2)
    }

    func testSignals() {
        XCTAssertEqual(String(decoding: WatchSignal.start.encoded(), as: UTF8.self), #"{"k":"s"}"#)
        XCTAssertEqual(
            String(decoding: WatchSignal.end(arrived: false, frames: 7).encoded(), as: UTF8.self), #"{"k":"x","a":0,"n":7}"#
        )
    }
}
