import Foundation

/// Canal hacia un reloj. Cada marca nueva es otra implementación de este protocolo.
@MainActor
protocol WatchLink: AnyObject {
    var onStatus: ((String) -> Void)? { get set }
    func connect()
    func handle(_ url: URL)
    /// Tras un fallo: reconecta con el reloj si hace falta y abre su app si está cerrada.
    func wake()
    func send(_ data: Data, completion: @escaping @MainActor (WatchDelivery) -> Void)
}

enum WatchDelivery: Equatable {
    case delivered
    /// Código del SDK de la marca.
    case failed(Int)
    case timeout
    case noWatch

    var code: String {
        switch self {
        case .delivered: return "ok"
        case let .failed(code): return String(code)
        case .timeout: return "sin respuesta"
        case .noWatch: return "sin reloj"
        }
    }
}

@MainActor
func makeWatchLink(_ environment: AppEnvironment) -> WatchLink {
    #if canImport(WearEngineSDK) && !targetEnvironment(simulator)
    if let credentials = HuaweiCredentials.load() {
        return HuaweiWatchLink(credentials: credentials, environment: environment)
    }
    return PreviewLink(reason: "Falta Config/Huawei.plist")
    #else
    return PreviewLink(reason: "Sin SDK de Huawei")
    #endif
}

/// Sin reloj: permite usar rutas y mapa en el simulador.
@MainActor
final class PreviewLink: WatchLink {
    var onStatus: ((String) -> Void)?
    private let reason: String

    init(reason: String) { self.reason = reason }

    func connect() { onStatus?("\(reason): solo vista previa") }
    func handle(_ url: URL) {}
    func wake() {}
    func send(_ data: Data, completion: @escaping @MainActor (WatchDelivery) -> Void) { completion(.noWatch) }
}
