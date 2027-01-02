import RumboCore
import XCTest
@testable import Rumbo

@MainActor
final class NavigatorTests: XCTestCase {
    private var maps: FakeMaps!
    private var location: FakeLocation!
    private var watch: FakeWatch!
    private var navigator: Navigator!
    private var defaults: UserDefaults!
    private let home = Place(id: "1", name: "Casa", detail: "", coordinate: point(500, 500))

    override func setUp() async throws {
        maps = FakeMaps()
        location = FakeLocation()
        watch = FakeWatch()
        defaults = UserDefaults(suiteName: "RumboTests")
        defaults.removePersistentDomain(forName: "RumboTests")
        navigator = makeNavigator()
    }

    private func makeNavigator() -> Navigator {
        Navigator(maps: maps, location: location, watch: watch, minimumInterval: 0, gpsTimeout: 0.3, defaults: defaults)
    }

    func testWholeTrip() async {
        location.move(0, 0)
        await navigator.start(to: home)
        XCTAssertEqual(navigator.phase, .moving)
        XCTAssertTrue(location.tracking)

        location.move(0, 300)
        XCTAssertEqual(navigator.frame?.s, "Calle B")
        XCTAssertEqual(navigator.frame?.m, 200)

        location.move(200, 500)
        XCTAssertEqual(navigator.frame?.s, "Casa")

        location.move(495, 500)
        XCTAssertEqual(navigator.phase, .finished)
        XCTAssertFalse(location.tracking, "al llegar deja de gastar batería")
        XCTAssertEqual(watch.kinds, ["s", "f", "f", "f", "f", "x"])
        XCTAssertEqual(watch.sent.last, #"{"k":"x","a":1,"n":4}"#)

        location.move(495, 500)
        XCTAssertEqual(watch.sent.count, 6, "después de llegar no envía nada más")
    }

    func testCanStartAgainAfterClosing() async {
        location.move(0, 0)
        await navigator.start(to: home)
        navigator.stop()
        XCTAssertEqual(watch.sent.last?.contains("\"a\":0"), true)
        navigator.close()
        await navigator.start(to: home)
        XCTAssertEqual(navigator.phase, .moving)
    }

    func testOffersTrafficOnlyWhileDriving() async {
        location.move(0, 0)
        XCTAssertNil(navigator.trafficDestination)
        await navigator.start(to: home)
        // El modo de la búsqueda puede cambiar sin afectar al viaje en curso.
        navigator.mode = .foot
        XCTAssertEqual(navigator.trafficDestination, home.coordinate)
        navigator.stop()
        XCTAssertNil(navigator.trafficDestination)

        navigator.close()
        await navigator.start(to: home)
        XCTAssertEqual(navigator.phase, .moving)
        XCTAssertNil(navigator.trafficDestination, "a pie no hay tráfico que consultar")
    }

    func testTrafficLinksPointToTheDestination() {
        let cali = Coordinate(lat: 3.4516, lon: -76.532)
        XCTAssertEqual(
            TrafficApp.waze.url(to: cali).absoluteString,
            "https://waze.com/ul?ll=3.451600,-76.532000&navigate=yes"
        )
        XCTAssertEqual(
            TrafficApp.appleMaps.url(to: cali).absoluteString,
            "https://maps.apple.com/?daddr=3.451600,-76.532000&dirflg=d"
        )
    }

    func testMapThemeCanChangeDuringTheTrip() async {
        location.move(0, 0)
        navigator.settings.theme = .day
        await navigator.start(to: home)
        XCTAssertEqual(navigator.frame?.l, 1)
        navigator.settings.theme = .night
        location.move(0, 50)
        XCTAssertEqual(navigator.frame?.l, 0)
    }

    func testRemembersTheSettings() {
        navigator.settings.day.route = RGB(255, 0, 0)
        navigator.settings.zoom = .far
        XCTAssertEqual(makeNavigator().settings, navigator.settings)
        defaults.set(Data("dañado".utf8), forKey: "watchSettings")
        XCTAssertEqual(makeNavigator().settings, WatchSettings())
    }

    func testShowsNearbyStreets() async {
        location.move(0, 0)
        await navigator.start(to: home)
        let drawn = await eventually {
            self.location.move(0, 10)
            return self.navigator.frame?.w.isEmpty == false
        }
        XCTAssertTrue(drawn)
        XCTAssertFalse(navigator.streetsMissing)
    }

    func testSaysWhenStreetsAreMissing() async {
        maps.streetsFail = true
        location.move(0, 0)
        await navigator.start(to: home)
        let warned = await eventually { self.navigator.streetsMissing }
        XCTAssertTrue(warned)
        XCTAssertEqual(navigator.phase, .moving, "la guía continúa sin calles")
    }

    func testNeedsAPosition() async {
        await navigator.start(to: home)
        XCTAssertEqual(navigator.phase, .idle)
        XCTAssertNotNil(navigator.message)
        XCTAssertFalse(location.tracking)
    }

    func testWaitsForAPrecisePosition() async {
        location.move(0, 0, accuracy: 100)
        async let trip: Void = navigator.start(to: home)
        try? await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(navigator.phase, .loading)
        location.move(0, 0)
        await trip
        XCTAssertEqual(navigator.phase, .moving)
    }

    func testDeniedLocationKeepsBeingExplained() async {
        location.onDenied?()
        let explanation = navigator.message
        await navigator.search("Casa")
        XCTAssertEqual(navigator.message, explanation)
        await navigator.start(to: home)
        XCTAssertEqual(navigator.message, explanation)
        location.move(0, 0)
        XCTAssertNil(navigator.message)
    }

    func testKeepsRunningUntilTheWatchKnowsTheTripEnded() async {
        location.move(0, 0)
        await navigator.start(to: home)
        watch.hold = true
        navigator.stop()
        XCTAssertTrue(location.tracking)
        watch.answer()
        XCTAssertFalse(location.tracking)
    }

    func testFailedRouteReturnsToSearch() async {
        maps.fails = true
        location.move(0, 0)
        await navigator.start(to: home)
        XCTAssertEqual(navigator.phase, .idle)
        XCTAssertNotNil(navigator.message)
        XCTAssertTrue(watch.sent.isEmpty)
    }

    func testRecalculatesOnceWhenLeavingTheRoute() async {
        location.move(0, 0)
        await navigator.start(to: home)
        for _ in 0..<8 { location.move(200, 900) }
        let recalculated = await eventually { self.maps.routeRequests == 2 }
        XCTAssertTrue(recalculated)
        let renumbered = await eventually {
            self.location.move(0, 0)
            return self.navigator.frame?.i == 2
        }
        XCTAssertTrue(renumbered, "la ruta nueva no repite números de maniobra")
        for _ in 0..<8 { location.move(200, 900) }
        try? await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(maps.routeRequests, 2, "respeta la espera entre recálculos")
    }

    func testLateSearchDoesNotReplaceANewerOne() async {
        async let slow: Void = navigator.search("lenta")
        try? await Task.sleep(nanoseconds: 50_000_000)
        await navigator.search("nueva")
        await slow
        XCTAssertEqual(navigator.places.map(\.name), ["nueva"])
    }

    func testBlankSearchIsIgnored() async {
        await navigator.search("   ")
        XCTAssertTrue(navigator.places.isEmpty)
    }

    func testEnvironmentIsComplete() {
        let environment = AppEnvironment.current()
        XCTAssertEqual(environment.name, .development)
        XCTAssertEqual(environment.phonePackage, "org.rumbo.ios.dev")
        XCTAssertEqual(environment.watchPackage, "org.rumbo.watch.dev")
        XCTAssertEqual(environment.endpoints, .community)
    }

    func testHuaweiHealthCanReturnToTheApp() throws {
        let callback = AppEnvironment.current().authCallback
        XCTAssertEqual(callback.absoluteString, "rumbowearenginedev://wearengine/callback", "la registrada en Huawei Developers")

        let types = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]])
        let schemes = types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        XCTAssertTrue(schemes.contains(try XCTUnwrap(callback.scheme)), "iOS solo abre los esquemas que declara la app")
    }
}
