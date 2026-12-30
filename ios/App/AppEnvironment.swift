import Foundation
import RumboOSM

/// Lo que cambia entre development y production. Los valores vienen de Config/*.xcconfig.
struct AppEnvironment {
    enum Name: String { case development, production }

    let name: Name
    let phonePackage: String
    let watchPackage: String
    let urlScheme: String
    let endpoints: OSMEndpoints

    static func current(_ bundle: Bundle = .main) -> AppEnvironment {
        // Una configuración incompleta es un error de compilación del proyecto, no algo que el usuario pueda resolver.
        func value(_ key: String) -> String {
            guard let text = bundle.object(forInfoDictionaryKey: key) as? String, !text.isEmpty else {
                fatalError("Falta \(key) en Info.plist")
            }
            return text
        }
        func url(_ key: String) -> URL {
            guard let url = URL(string: value(key)), url.host != nil else { fatalError("URL inválida en \(key)") }
            return url
        }
        guard let name = Name(rawValue: value("RumboEnvironment")) else { fatalError("Ambiente desconocido") }
        return AppEnvironment(
            name: name,
            phonePackage: value("CFBundleIdentifier"),
            watchPackage: value("RumboWatchPackage"),
            urlScheme: value("RumboURLScheme"),
            endpoints: OSMEndpoints(
                routing: url("RumboRoutingURL"), tiles: url("RumboTilesURL"),
                overpass: url("RumboOverpassURL"), search: url("RumboSearchURL")
            )
        )
    }
}
