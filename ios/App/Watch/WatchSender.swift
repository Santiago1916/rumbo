import Foundation
import RumboCore

/// Un mensaje en vuelo a la vez. Un cuadro nuevo reemplaza al que espera, porque al reloj solo le sirve
/// el más reciente; las señales de inicio y fin no se descartan y se reintentan.
@MainActor
final class WatchSender: ObservableObject {
    struct Stats: Equatable {
        var delivered = 0
        var failed = 0
        var averageMs = 0
        var last: WatchDelivery?
    }

    @Published private(set) var stats = Stats()
    private(set) var log = WatchSender.header

    private struct Message {
        let data: Data
        let isSignal: Bool
        var attempts = 0
    }

    private static let header = "hora,milisegundos,resultado,bytes\n"
    private static let signalAttempts = 4
    private static let wakeInterval: TimeInterval = 10

    private let link: WatchLink
    private let timeout: TimeInterval
    private let retryDelay: TimeInterval
    private var signals: [Message] = []
    private var frame: Message?
    private var inFlight = false
    private var flight = 0
    private var totalMs = 0.0
    private var lastWake = Date.distantPast
    private var idleWork: (() -> Void)?

    init(link: WatchLink, timeout: TimeInterval = 6, retryDelay: TimeInterval = 2) {
        self.link = link
        self.timeout = timeout
        self.retryDelay = retryDelay
    }

    func reset() {
        // Invalida cualquier respuesta pendiente del viaje anterior.
        flight += 1
        inFlight = false
        signals = []
        frame = nil
        idleWork = nil
        totalMs = 0
        stats = Stats()
        log = Self.header
    }

    func push(_ next: WatchFrame) {
        frame = Message(data: next.encoded(), isSignal: false)
        sendNext()
    }

    func push(_ signal: WatchSignal) {
        // Después de una señal, el cuadro que esperaba ya no describe el viaje.
        frame = nil
        signals.append(Message(data: signal.encoded(), isSignal: true))
        sendNext()
    }

    /// Ejecuta `work` una vez, cuando no quede nada por enviar ni por reintentar.
    func whenIdle(_ work: @escaping () -> Void) {
        idleWork = work
        sendNext()
    }

    private func sendNext() {
        guard !inFlight else { return }
        let message: Message
        if !signals.isEmpty {
            message = signals.removeFirst()
        } else if let waiting = frame {
            frame = nil
            message = waiting
        } else {
            let work = idleWork
            idleWork = nil
            work?()
            return
        }
        inFlight = true
        flight += 1
        let id = flight
        let start = Date()
        link.send(message.data) { [weak self] result in self?.finish(id, message, result, start) }
        after(timeout) { $0.finish(id, message, .timeout, start) }
    }

    private func finish(_ id: Int, _ message: Message, _ result: WatchDelivery, _ start: Date) {
        // El SDK puede responder varias veces por envío, o después del tiempo límite.
        guard inFlight, id == flight else { return }
        let ms = Date().timeIntervalSince(start) * 1000
        log += "\(start.formatted(.iso8601)),\(Int(ms)),\(result.code),\(message.data.count)\n"
        stats.last = result

        if result == .delivered {
            stats.delivered += 1
            totalMs += ms
            stats.averageMs = Int(totalMs / Double(stats.delivered))
        } else {
            stats.failed += 1
            wakeWatch()
            var retry = message
            retry.attempts += 1
            if message.isSignal, result != .noWatch, retry.attempts < Self.signalAttempts {
                signals.insert(retry, at: 0)
                // `inFlight` sigue activo durante la espera: la señal conserva su turno.
                after(retryDelay) {
                    guard id == $0.flight else { return }
                    $0.inFlight = false
                    $0.sendNext()
                }
                return
            }
        }
        inFlight = false
        sendNext()
    }

    private func wakeWatch() {
        guard Date().timeIntervalSince(lastWake) > Self.wakeInterval else { return }
        lastWake = Date()
        link.wake()
    }

    private func after(_ seconds: TimeInterval, _ work: @escaping @MainActor (WatchSender) -> Void) {
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            if let self { work(self) }
        }
    }
}
