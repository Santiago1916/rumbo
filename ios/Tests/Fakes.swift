import Foundation
import RumboCore
@testable import Rumbo

@MainActor
final class FakeWatch: WatchLink {
    var onStatus: ((String) -> Void)?
    var results: [WatchDelivery] = []
    /// Con `hold`, los envíos quedan sin responder hasta llamar a `answer`.
    var hold = false
    private(set) var sent: [String] = []
    private(set) var wakes = 0
    private var waiting: [@MainActor (WatchDelivery) -> Void] = []

    func connect() {}
    func handle(_ url: URL) {}
    func wake() { wakes += 1 }

    func send(_ data: Data, completion: @escaping @MainActor (WatchDelivery) -> Void) {
        sent.append(String(decoding: data, as: UTF8.self))
        if hold {
            waiting.append(completion)
        } else {
            completion(results.isEmpty ? .delivered : results.removeFirst())
        }
    }

    func answer(_ result: WatchDelivery = .delivered) { waiting.removeFirst()(result) }

    /// Tipo de cada mensaje: s = inicio, f = cuadro, x = fin.
    var kinds: [String] {
        sent.map { text in
            let object = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any]
            return object?["k"] as? String ?? "?"
        }
    }
}

@MainActor
final class FakeLocation: LocationSource {
    var onFix: ((Fix) -> Void)?
    var onDenied: (() -> Void)?
    private(set) var tracking = false

    func start() {}
    func setTracking(_ on: Bool) { tracking = on }

    func move(_ x: Double, _ y: Double, accuracy: Double = 5) {
        onFix?(Fix(coordinate: point(x, y), accuracy: accuracy, course: nil))
    }
}

final class FakeMaps: MapProvider, @unchecked Sendable {
    var fails = false
    var streetsFail = false
    private let lock = NSLock()
    private var requests = 0
    var routeRequests: Int { lock.withLock { requests } }

    func places(matching text: String, near: Coordinate?) async throws -> [Place] {
        // La primera búsqueda responde más tarde que la segunda.
        if text == "lenta" { try await Task.sleep(nanoseconds: 200_000_000) }
        return [Place(id: text, name: text, detail: "", coordinate: point(500, 500))]
    }

    /// 500 m al norte y 500 m al este.
    func route(from: Coordinate, course: Double?, to: Coordinate, mode: TravelMode, destination: String) async throws -> Route {
        lock.withLock { requests += 1 }
        if fails { throw URLError(.notConnectedToInternet) }
        return try Route(
            points: [point(0, 0), point(0, 500), point(500, 500)], along: [0, 500, 1000],
            maneuvers: [
                Maneuver(turn: .right, street: "Calle B", exit: 0, along: 500),
                Maneuver(turn: .arrive, street: destination, exit: 0, along: 1000),
            ],
            duration: 100
        )
    }

    func streets(along path: [Coordinate]) async throws -> [[Coordinate]] {
        if streetsFail { throw URLError(.cannotConnectToHost) }
        return [[point(-100, 100), point(100, 100)]]
    }
}

func point(_ x: Double, _ y: Double) -> Coordinate {
    Coordinate(lat: y / 111_195, lon: x / 111_195)
}

@MainActor
func eventually(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<100 {
        if condition() { return true }
        try? await Task.sleep(nanoseconds: 20_000_000)
    }
    return condition()
}
