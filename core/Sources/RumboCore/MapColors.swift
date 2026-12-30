import Foundation

public struct RGB: Codable, Equatable, Sendable {
    public let red, green, blue: UInt8

    public init(_ red: UInt8, _ green: UInt8, _ blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// Seis dígitos, como viaja al reloj.
    public var hex: String { String(format: "%02x%02x%02x", red, green, blue) }

    /// Contraste entre 1 (iguales) y 21 (blanco y negro), según WCAG.
    public func contrast(with other: RGB) -> Double {
        let a = luminance, b = other.luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    private var luminance: Double {
        func linear(_ value: UInt8) -> Double {
            let c = Double(value) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}

public struct MapColors: Codable, Equatable, Sendable {
    public var route: RGB
    public var road: RGB
    public var paper: RGB

    public static let day = MapColors(route: RGB(11, 99, 216), road: RGB(180, 185, 194), paper: RGB(244, 244, 240))
    public static let night = MapColors(route: RGB(47, 140, 255), road: RGB(74, 79, 90), paper: RGB(0, 0, 0))

    /// El fondo decide si el texto va oscuro o claro, para que siempre se lea.
    public var isLight: Bool { paper.contrast(with: RGB(0, 0, 0)) > paper.contrast(with: RGB(255, 255, 255)) }
    public var isRouteVisible: Bool { route.contrast(with: paper) >= 2 && route.contrast(with: road) >= 1.3 }
}

/// Lo que cada persona ajusta. Se guarda en el teléfono.
public struct WatchSettings: Codable, Equatable, Sendable {
    public enum Zoom: String, Codable, CaseIterable, Sendable {
        case close, normal, far

        public var factor: Double {
            switch self {
            case .close: return 0.6
            case .normal: return 1
            case .far: return 1.6
            }
        }
    }

    public var theme = MapTheme.automatic
    public var day = MapColors.day
    public var night = MapColors.night
    public var zoom = Zoom.normal
    public var keepScreenOn = true

    public init() {}

    public func colors(at date: Date, _ place: Coordinate) -> MapColors {
        theme.isLight(at: date, place) ? day : night
    }
}
