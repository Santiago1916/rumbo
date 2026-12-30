import RumboOSM
import SwiftUI

@main
struct RumboApp: App {
    @StateObject private var navigator: Navigator
    private let environment: AppEnvironment

    init() {
        let environment = AppEnvironment.current()
        self.environment = environment
        _navigator = StateObject(wrappedValue: Navigator(
            maps: OSMClient(endpoints: environment.endpoints),
            location: DeviceLocation(),
            watch: makeWatchLink(environment)
        ))
    }

    var body: some Scene {
        WindowGroup {
            ContentView(allowsSimulation: environment.name == .development)
                .environmentObject(navigator)
                .onOpenURL { navigator.watch.handle($0) }
        }
    }
}
