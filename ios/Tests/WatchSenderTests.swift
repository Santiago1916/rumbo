import RumboCore
import XCTest
@testable import Rumbo

@MainActor
final class WatchSenderTests: XCTestCase {
    private func frame(_ number: Int) -> WatchFrame {
        let json = #"{"k":"f","q":\#(number),"o":1,"l":1,"c":"","i":0,"d":"L","m":1,"s":"","x":0,"t":"","e":"","r":1,"p":[],"w":[]}"#
        return try! JSONDecoder().decode(WatchFrame.self, from: Data(json.utf8))
    }

    func testOnlyTheNewestFrameWaits() {
        let watch = FakeWatch()
        watch.hold = true
        let sender = WatchSender(link: watch)
        for n in 1...5 { sender.push(frame(n)) }
        XCTAssertEqual(watch.sent.count, 1)
        watch.answer()
        XCTAssertEqual(watch.sent.count, 2)
        XCTAssertTrue(watch.sent[1].contains("\"q\":5"))
    }

    func testEndReplacesTheWaitingFrame() {
        let watch = FakeWatch()
        watch.hold = true
        let sender = WatchSender(link: watch)
        sender.push(frame(1))
        sender.push(frame(2))
        sender.push(.end(arrived: true, frames: 2))
        watch.answer()
        XCTAssertEqual(watch.kinds, ["f", "x"])
    }

    func testSignalsAreRetriedBeforeAnyFrame() async {
        let watch = FakeWatch()
        watch.results = [.failed(206), .failed(206)]
        let sender = WatchSender(link: watch, retryDelay: 0.02)
        sender.push(.start)
        sender.push(frame(1))
        let done = await eventually { watch.sent.count == 4 }
        XCTAssertTrue(done)
        XCTAssertEqual(watch.kinds, ["s", "s", "s", "f"])
        XCTAssertEqual(watch.wakes, 1, "no se insiste en abrir la app a cada fallo")
        XCTAssertEqual(sender.stats.failed, 2)
        XCTAssertEqual(sender.stats.delivered, 2)
    }

    func testFramesAreNotRetried() {
        let watch = FakeWatch()
        watch.results = [.failed(206)]
        let sender = WatchSender(link: watch)
        sender.push(frame(1))
        XCTAssertEqual(watch.sent.count, 1)
        XCTAssertTrue(sender.log.contains(",206,"))
    }

    func testSilentWatchDoesNotBlockTheQueue() async {
        let watch = FakeWatch()
        watch.hold = true
        let sender = WatchSender(link: watch, timeout: 0.05)
        sender.push(frame(1))
        sender.push(frame(2))
        let done = await eventually { watch.sent.count == 2 }
        XCTAssertTrue(done)
        watch.answer()
        XCTAssertEqual(sender.stats.delivered, 0, "una respuesta tardía no cuenta para el envío siguiente")
    }

    func testAnswersFromThePreviousTripAreIgnored() {
        let watch = FakeWatch()
        watch.hold = true
        let sender = WatchSender(link: watch)
        sender.push(frame(1))
        sender.reset()
        watch.answer()
        XCTAssertEqual(sender.stats, WatchSender.Stats())
    }

    func testKeepsLookingForTheWatch() {
        let watch = FakeWatch()
        watch.results = [.noWatch, .noWatch]
        let sender = WatchSender(link: watch)
        sender.push(.start)
        XCTAssertEqual(watch.sent.count, 1, "sin reloj no se insiste con la señal")
        XCTAssertEqual(watch.wakes, 1)
    }

    func testIdleWorkWaitsForTheLastMessage() {
        let watch = FakeWatch()
        watch.hold = true
        let sender = WatchSender(link: watch)
        var idle = 0
        sender.push(frame(1))
        sender.push(.end(arrived: true, frames: 1))
        sender.whenIdle { idle += 1 }
        watch.answer()
        XCTAssertEqual(idle, 0)
        watch.answer()
        XCTAssertEqual(idle, 1)
    }
}
