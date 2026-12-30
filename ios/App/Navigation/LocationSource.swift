import CoreLocation
import Foundation
import RumboCore

struct Fix {
    let coordinate: Coordinate
    let accuracy: Double
    let course: Double?
    var time = Date()
}

@MainActor
protocol LocationSource: AnyObject {
    var onFix: ((Fix) -> Void)? { get set }
    var onDenied: (() -> Void)? { get set }
    func start()
    /// Precisión de navegación y seguimiento con la pantalla bloqueada, solo durante un viaje.
    func setTracking(_ on: Bool)
}

@MainActor
final class DeviceLocation: NSObject, LocationSource {
    var onFix: ((Fix) -> Void)?
    var onDenied: (() -> Void)?

    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.activityType = .otherNavigation
        manager.pausesLocationUpdatesAutomatically = false
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func start() {
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingLocation()
    }

    func setTracking(_ on: Bool) {
        manager.desiredAccuracy = on ? kCLLocationAccuracyBestForNavigation : kCLLocationAccuracyHundredMeters
        #if os(iOS)
        manager.allowsBackgroundLocationUpdates = on
        manager.showsBackgroundLocationIndicator = on
        #endif
    }
}

extension DeviceLocation: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        // Al arrancar, iOS entrega primero la última posición guardada, que puede ser de otro lugar.
        guard let last = locations.last, last.horizontalAccuracy >= 0, -last.timestamp.timeIntervalSinceNow < 15 else { return }
        let fix = Fix(
            coordinate: Coordinate(lat: last.coordinate.latitude, lon: last.coordinate.longitude),
            accuracy: last.horizontalAccuracy,
            course: last.course >= 0 ? last.course : nil,
            time: last.timestamp
        )
        Task { @MainActor in onFix?(fix) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            switch status {
            case .denied, .restricted: onDenied?()
            case .notDetermined: break
            default: self.manager.startUpdatingLocation()
            }
        }
    }
}
