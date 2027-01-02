#if canImport(WearEngineSDK) && !targetEnvironment(simulator)
import Foundation
import WearEngineSDK

struct HuaweiCredentials: Decodable {
    let clientId: String
    let clientSecret: String
    let schemeSecret: String
    let watchFingerprint: String

    static func load() -> HuaweiCredentials? {
        guard let url = Bundle.main.url(forResource: "Huawei", withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let credentials = try? PropertyListDecoder().decode(HuaweiCredentials.self, from: data),
              !credentials.clientId.isEmpty, !credentials.watchFingerprint.isEmpty
        else { return nil }
        return credentials
    }
}

@MainActor
final class HuaweiWatchLink: WatchLink {
    var onStatus: ((String) -> Void)?

    private let credentials: HuaweiCredentials
    private var device: WESDevice?
    private var askedPermission = false

    // Deben coincidir con watch/environments. iOS no tiene huella: es un texto acordado.
    private let phoneFingerprint = "RUMBO"
    private let phonePackage: String
    private let watchPackage: String
    private let authCallback: URL

    init(credentials: HuaweiCredentials, environment: AppEnvironment) {
        self.credentials = credentials
        phonePackage = environment.phonePackage
        watchPackage = environment.watchPackage
        authCallback = environment.authCallback
    }

    /// Lo pide la persona: puede volver a mostrar la autorización.
    func connect() {
        askedPermission = false
        search()
    }

    private func search() {
        onStatus?("Buscando reloj…")
        WESDeviceClient.sharedInstance()?.getCommonDevices { [weak self] status, devices in
            Task { @MainActor in self?.found(status, devices ?? []) }
        }
    }

    private func found(_ status: WearEngineServerErrorCode, _ devices: [WESDevice]) {
        guard status == .WESErrorCodeSuccess else {
            // Sin autorización, Wear Engine responde 7, 8 o 9: se pide una sola vez.
            if [7, 8, 9].contains(status.rawValue), !askedPermission {
                askedPermission = true
                authorize()
            } else if [7, 8, 9].contains(status.rawValue) {
                onStatus?("Falta autorizar Rumbo en Huawei Health")
            } else {
                onStatus?("Error \(status.rawValue) al buscar el reloj")
            }
            return
        }
        guard let watch = devices.first(where: { $0.isConnected() }) ?? devices.first else {
            onStatus?("No hay reloj en Huawei Health")
            return
        }
        let name = watch.deviceName ?? "Reloj"
        WESDeviceClient.sharedInstance()?.connect(watch) { [weak self] status, state in
            Task { @MainActor in
                guard let self else { return }
                if status == .WESErrorCodeSuccess, state.rawValue == 2 {
                    self.device = watch
                    self.onStatus?("\(name) conectado")
                    self.wake()
                } else {
                    self.onStatus?("No se pudo conectar con \(name) (\(status.rawValue))")
                }
            }
        }
    }

    private func authorize() {
        onStatus?("Autoriza en Huawei Health")
        WESAuthClient.sharedInstance()?.auth(
            withClientId: credentials.clientId,
            scheme: authCallback.absoluteString,
            schemeSecret: credentials.schemeSecret,
            clientSecret: credentials.clientSecret,
            srcPkgName: phonePackage,
            destPkgName: watchPackage
        ) { [weak self] ok, code in
            Task { @MainActor in
                if ok { self?.search() } else { self?.onStatus?("Autorización rechazada (\(code))") }
            }
        }
    }

    func handle(_ url: URL) {
        guard url.scheme?.lowercased() == authCallback.scheme else { return }
        WESAuthClient.sharedInstance()?.processAuthResult(with: url)
    }

    func wake() {
        guard let device, device.isConnected() else {
            // Sin esto, un viaje iniciado o interrumpido sin reloj nunca volvería a encontrarlo.
            device = nil
            search()
            return
        }
        WESP2PClient.sharedInstance()?.ping(device, srcPkgName: phonePackage, destPkgName: watchPackage) { [weak self] status in
            guard status == .WESErrorCodeP2PWatchAPPNotExit else { return }
            Task { @MainActor in self?.onStatus?("Instala Rumbo en el reloj") }
        }
    }

    func send(_ data: Data, completion: @escaping @MainActor (WatchDelivery) -> Void) {
        guard let device, let client = WESP2PClient.sharedInstance() else {
            completion(.noWatch)
            return
        }
        // Empaquetado TLV de la guía oficial de Wear Engine para iOS.
        let payload = NSMutableData(data: TLVDataCmm(type: 0x07, withLen: Int32(data.count))?.tlvToData() ?? Data())
        payload.append(data)
        let content = WESP2PData()
        content.isTLVFormat = false
        content.payloadData = payload as Data
        let message = WESP2PMessage()
        message.type = .data
        message.p2pData = content

        client.send(
            device, message: message,
            srcInfo: identity(phonePackage, phoneFingerprint),
            destInfo: identity(watchPackage, credentials.watchFingerprint)
        ) { status, _ in
            let ok = status == .WESErrorCodeCommSuccess || status == .WESErrorCodeSuccess
            Task { @MainActor in completion(ok ? .delivered : .failed(status.rawValue)) }
        }
    }

    private func identity(_ package: String, _ fingerprint: String) -> WESIdentityInfo {
        let info = WESIdentityInfo()
        info.mPackageName = package
        info.mFingerPrint = fingerprint
        return info
    }
}
#endif
