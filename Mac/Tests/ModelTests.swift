import XCTest
@testable import LEDBadgeFlasher

/// A flasher that does what the test tells it: each call takes the next plan.
private final class FakeFlasher: Flasher, @unchecked Sendable {
    struct Plan {
        var steps: [FlashProgress] = []
        var error: FlashError?
        /// Runs after the steps and before the result.
        var before: (@Sendable () async -> Void)?
    }

    private let lock = NSLock()
    private var plans: [Plan]
    private var count = 0

    init(_ plans: [Plan]) {
        self.plans = plans
    }

    var calls: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }

    func add(_ plan: Plan) {
        lock.lock()
        plans.append(plan)
        lock.unlock()
    }

    private func next() -> Plan {
        lock.lock()
        defer { lock.unlock() }
        count += 1
        return plans.isEmpty ? Plan() : plans.removeFirst()
    }

    func flash(_ file: URL, progress: @escaping @Sendable (FlashProgress) -> Void) async throws {
        let plan = next()
        for step in plan.steps { progress(step) }
        if let before = plan.before { await before() }
        if let error = plan.error { throw error }
    }
}

private struct RefusedFile: LocalizedError {
    var errorDescription: String? { "This file is refused." }
}

@MainActor
final class ModelTests: XCTestCase {
    private let url = URL(fileURLWithPath: "/tmp/led-badge-lean-usb-c.bin")

    /// A model whose files are not read from disk.
    private func makeModel(_ plans: [FakeFlasher.Plan] = []) -> (FlashModel, FakeFlasher) {
        let flasher = FakeFlasher(plans)
        let model = FlashModel(flasher: flasher) { url in
            if url.pathExtension != "bin" { throw RefusedFile() }
            return FirmwareFile(url: url, name: url.lastPathComponent, size: 1000,
                                sha256: String(repeating: "ab", count: 32), board: .usbC)
        }
        return (model, flasher)
    }

    // MARK: Choosing a file

    func testChooseSetsFile() {
        let (model, _) = makeModel()
        model.choose(url)
        XCTAssertEqual(model.file?.name, "led-badge-lean-usb-c.bin")
        XCTAssertNil(model.fileError)
        XCTAssertEqual(model.phase, .idle)
    }

    func testChooseRefusedFileSetsError() {
        let (model, _) = makeModel()
        model.choose(url)
        model.choose(URL(fileURLWithPath: "/tmp/firmware.elf"))
        XCTAssertNil(model.file)
        XCTAssertEqual(model.fileError, "This file is refused.")
        XCTAssertEqual(model.phase, .idle)
    }

    func testFlashNeedsFile() {
        let (model, flasher) = makeModel()
        model.connectionChanged(.flashingMode)
        model.flashTapped()
        XCTAssertEqual(model.phase, .idle)
        XCTAssertEqual(flasher.calls, 0)
    }

    func testChooseIgnoredWhileWaiting() {
        let (model, _) = makeModel()
        model.choose(url)
        model.flashTapped()
        XCTAssertEqual(model.phase, .waiting)
        model.choose(URL(fileURLWithPath: "/tmp/other.bin"))
        XCTAssertEqual(model.file?.name, "led-badge-lean-usb-c.bin")
        XCTAssertEqual(model.phase, .waiting)
        model.showChooser()
        XCTAssertFalse(model.isChoosingFile)
    }

    func testChooseRefusedWhileFlashing() async {
        let (model, _) = makeModel()
        model.choose(url)
        model.connectionChanged(.flashingMode)
        model.flashTapped()
        // The flash has not run yet: its task starts when this function next waits.
        XCTAssertTrue(model.isFlashing)
        XCTAssertTrue(model.blocksQuit)
        model.choose(URL(fileURLWithPath: "/tmp/other.bin"))
        XCTAssertEqual(model.file?.name, "led-badge-lean-usb-c.bin")
        XCTAssertTrue(model.isFlashing)
        model.cancelWaiting()
        XCTAssertTrue(model.isFlashing)
        await model.settle()
        XCTAssertEqual(model.phase, .done)
        XCTAssertFalse(model.blocksQuit)
    }

    // MARK: Flashing

    func testFlashStartsAtOnceInFlashingMode() async {
        let steps = [FlashProgress(step: .erasing, fraction: 0.1), FlashProgress(step: .writing, fraction: 0.5)]
        let (model, flasher) = makeModel([.init(steps: steps)])
        model.choose(url)
        model.connectionChanged(.flashingMode)
        model.flashTapped()
        XCTAssertEqual(model.phase, .flashing(FlashProgress(step: .starting, fraction: nil)))
        await model.settle()
        XCTAssertEqual(model.phase, .done)
        XCTAssertEqual(flasher.calls, 1)
        XCTAssertEqual(model.buttonTitle, "Flash Again")
    }

    func testWaitingStartsWhenBadgeEntersFlashingMode() async {
        let (model, flasher) = makeModel()
        model.choose(url)
        model.connectionChanged(.running(version: "3f9c2ab."))
        model.flashTapped()
        XCTAssertEqual(model.phase, .waiting)
        model.connectionChanged(.none)
        XCTAssertEqual(model.phase, .waiting)
        XCTAssertEqual(flasher.calls, 0)
        model.connectionChanged(.flashingMode)
        XCTAssertTrue(model.isFlashing)
        await model.settle()
        XCTAssertEqual(model.phase, .done)
        XCTAssertEqual(flasher.calls, 1)
    }

    func testCancelWaiting() {
        let (model, flasher) = makeModel()
        model.choose(url)
        model.flashTapped()
        model.cancelWaiting()
        XCTAssertEqual(model.phase, .idle)
        model.connectionChanged(.flashingMode)
        XCTAssertEqual(model.phase, .idle)
        XCTAssertEqual(flasher.calls, 0)
    }

    func testFailureShowsMessage() async {
        let steps = [FlashProgress(step: .writing, fraction: 0.4)]
        let (model, _) = makeModel([.init(steps: steps, error: .verifyFailed)])
        model.choose(url)
        model.connectionChanged(.flashingMode)
        model.flashTapped()
        await model.settle()
        XCTAssertEqual(model.phase, .failed(FlashError.verifyFailed.localizedDescription))
        XCTAssertEqual(model.buttonTitle, "Try Again")
        XCTAssertFalse(model.blocksQuit)
    }

    func testFlashAgainAfterFailure() async {
        let (model, flasher) = makeModel([.init(error: .badgeLost)])
        model.choose(url)
        model.connectionChanged(.flashingMode)
        model.flashTapped()
        await model.settle()
        XCTAssertEqual(model.phaseKind, .failed)
        model.flashTapped()
        await model.settle()
        XCTAssertEqual(model.phase, .done)
        XCTAssertEqual(flasher.calls, 2)
    }

    func testBadgeNotFoundIsTriedOnceMore() async {
        let (model, flasher) = makeModel([.init(error: .badgeNotFound)])
        model.choose(url)
        model.connectionChanged(.flashingMode)
        model.flashTapped()
        await model.settle()
        XCTAssertEqual(model.phase, .done)
        XCTAssertEqual(flasher.calls, 2)
    }

    func testBadgeNotFoundTwiceFails() async {
        let (model, flasher) = makeModel([.init(error: .badgeNotFound), .init(error: .badgeNotFound)])
        model.choose(url)
        model.connectionChanged(.flashingMode)
        model.flashTapped()
        await model.settle()
        XCTAssertEqual(model.phase, .failed(FlashError.badgeNotFound.localizedDescription))
        XCTAssertEqual(flasher.calls, 2)
    }

    func testBadgeNotFoundGoesBackToWaitingWhenBadgeIsGone() async {
        let (model, flasher) = makeModel()
        // The badge leaves flashing mode before the tool finds it.
        flasher.add(.init(steps: [FlashProgress(step: .starting, fraction: 0)], error: .badgeNotFound,
                          before: { await model.connectionChanged(.none) }))
        model.choose(url)
        model.connectionChanged(.flashingMode)
        model.flashTapped()
        await model.settle()
        XCTAssertEqual(model.phase, .waiting)
        XCTAssertEqual(flasher.calls, 1)
        // The user holds the key again.
        model.connectionChanged(.flashingMode)
        await model.settle()
        XCTAssertEqual(model.phase, .done)
        XCTAssertEqual(flasher.calls, 2)
    }

    func testBadgeNotFoundAfterErasingFails() async {
        let steps = [FlashProgress(step: .erasing, fraction: 0.05)]
        let (model, flasher) = makeModel([.init(steps: steps, error: .badgeNotFound)])
        model.choose(url)
        model.connectionChanged(.flashingMode)
        model.flashTapped()
        await model.settle()
        XCTAssertEqual(model.phaseKind, .failed)
        XCTAssertEqual(flasher.calls, 1)
    }

    func testStatusText() {
        let (model, _) = makeModel()
        XCTAssertEqual(model.statusText, "Choose a firmware file first.")
        model.choose(url)
        XCTAssertEqual(model.statusText, "Flashing replaces the firmware on the badge. Stored messages stay.")
        model.flashTapped()
        XCTAssertEqual(model.statusText, "Waiting for the badge. Hold KEY2 for 3 seconds.")
        XCTAssertEqual(FlashModel.text(for: .restarting), "Restarting the badge…")
    }

    func testDemoStates() {
        XCTAssertNil(FlashModel.demo(.idle).file)
        XCTAssertEqual(FlashModel.demo(.file).phase, .idle)
        XCTAssertNotNil(FlashModel.demo(.file).file)
        XCTAssertEqual(FlashModel.demo(.waiting).phase, .waiting)
        XCTAssertTrue(FlashModel.demo(.flashing).isFlashing)
        // A still picture of a flash does not hold the window shut.
        XCTAssertFalse(FlashModel.demo(.flashing).blocksQuit)
        XCTAssertEqual(FlashModel.demo(.done).phase, .done)
        XCTAssertEqual(FlashModel.demo(.failed).phaseKind, .failed)
    }

    // MARK: The sign

    private func litColumns(_ frame: Frame) -> [Int] {
        frame.indices.filter { frame[$0] != 0 }
    }

    private func assertValid(_ frame: Frame, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(frame.count, 44, file: file, line: line)
        XCTAssertTrue(frame.allSatisfy { $0 & ~UInt16(0x7FF) == 0 }, file: file, line: line)
    }

    func testFramesFitTheBadge() {
        assertValid(PixelSign.still("READY"))
        assertValid(PixelSign.still("FAILED"))
        assertValid(PixelSign.still("A TEXT THAT IS MUCH TOO LONG FOR THE BADGE"))
        assertValid(PixelSign.still(""))
        assertValid(PixelSign.done())
        for offset in [-5, 0, 1, 43, 44, 100, 1000] {
            assertValid(PixelSign.scroll("HOLD KEY2 FOR 3 SECONDS", offset: offset))
            assertValid(PixelSign.scroll("DROP FIRMWARE HERE", offset: offset))
            assertValid(PixelSign.bar(fraction: nil, tick: offset))
        }
        for fraction in [-1, 0, 0.01, 0.5, 0.999, 1, 2, Double.nan] {
            assertValid(PixelSign.bar(fraction: fraction, tick: 0))
        }
    }

    func testTextUsesRowsTwoToEight() {
        let rows = PixelSign.columns("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789").reduce(UInt16(0)) { $0 | $1 }
        XCTAssertEqual(rows, 0b001_1111_1100)
    }

    func testLetterColumns() {
        // An I: the bar in the middle, the serifs left and right of it.
        let ends: UInt16 = (1 << 2) | (1 << 8)
        XCTAssertEqual(PixelSign.columns("I"), [0, ends, 0b001_1111_1100, ends, 0])
        // Five columns for each letter and one between them.
        XCTAssertEqual(PixelSign.columns("READY").count, 29)
        XCTAssertEqual(PixelSign.columns("ready"), PixelSign.columns("READY"))
    }

    func testStillIsCentered() {
        let lit = litColumns(PixelSign.still("READY"))
        let left = lit.first ?? -1
        let right = 43 - (lit.last ?? -1)
        XCTAssertEqual(left, 7)
        XCTAssertEqual(right, 8)
        let done = litColumns(PixelSign.done())
        XCTAssertEqual(done.first, 6)
        XCTAssertEqual(done.last, 37)
    }

    func testScrollMovesLeftAndComesRound() {
        let text = "DROP FIRMWARE HERE"
        let first = PixelSign.scroll(text, offset: 0)
        let next = PixelSign.scroll(text, offset: 1)
        XCTAssertEqual(Array(first[1...]), Array(next[..<43]))
        XCTAssertEqual(Array(first[..<5]), Array(PixelSign.columns("D")))
        let period = PixelSign.columns(text).count + 16
        XCTAssertEqual(PixelSign.scroll(text, offset: period), first)
    }

    func testBarAtHalfLightsTwentyTwoColumns() {
        XCTAssertEqual(PixelSign.barColumns(0.5), 22)
        let frame = PixelSign.bar(fraction: 0.5, tick: 0)
        let fill: UInt16 = 0b000_1111_1000
        // The last column is the right side of the outline, so it is left out of the count.
        let filled = (0..<43).filter { frame[$0] & fill == fill }
        XCTAssertEqual(filled, Array(0..<22))
        // The outline is there whatever the fraction.
        XCTAssertEqual(frame[0], 0b001_1111_1100)
        XCTAssertEqual(frame[43], 0b001_1111_1100)
        XCTAssertEqual(frame[30], 0b001_0000_0100)
    }

    func testBarEnds() {
        let fill: UInt16 = 0b000_1111_1000
        XCTAssertEqual(PixelSign.barColumns(0), 0)
        XCTAssertEqual(PixelSign.barColumns(1), 44)
        XCTAssertEqual(PixelSign.barColumns(7), 44)
        XCTAssertTrue(PixelSign.bar(fraction: 1, tick: 0).allSatisfy { $0 & fill == fill })
        XCTAssertEqual(PixelSign.bar(fraction: 0, tick: 0)[1] & fill, 0)
    }

    func testBarWithoutFractionSweeps() {
        let fill: UInt16 = 0b000_1111_1000
        func block(_ tick: Int) -> [Int] {
            let frame = PixelSign.bar(fraction: nil, tick: tick)
            return (1..<43).filter { frame[$0] & fill == fill }
        }
        XCTAssertEqual(block(10), Array(10..<18))
        XCTAssertEqual(block(36), Array(36..<43))   // Columns 36 to 43; the last one is the outline.
        XCTAssertEqual(block(40), Array(32..<40))   // On its way back.
        XCTAssertEqual(block(72), block(0))
    }

    func testSignFollowsThePhase() {
        XCTAssertEqual(PixelSign.content(phase: .idle, hasFile: false, reduceMotion: false), .scroll("DROP FIRMWARE HERE"))
        XCTAssertEqual(PixelSign.content(phase: .idle, hasFile: true, reduceMotion: false), .still("READY"))
        XCTAssertEqual(PixelSign.content(phase: .waiting, hasFile: true, reduceMotion: false), .scroll("HOLD KEY2 FOR 3 SECONDS"))
        let progress = FlashProgress(step: .writing, fraction: 0.25)
        XCTAssertEqual(PixelSign.content(phase: .flashing(progress), hasFile: true, reduceMotion: false), .bar(0.25))
        XCTAssertEqual(PixelSign.content(phase: .done, hasFile: true, reduceMotion: false), .done)
        XCTAssertEqual(PixelSign.content(phase: .failed("No"), hasFile: true, reduceMotion: false), .still("FAILED"))
        // With Reduce Motion nothing scrolls.
        XCTAssertFalse(PixelSign.content(phase: .idle, hasFile: false, reduceMotion: true).moves)
        XCTAssertFalse(PixelSign.content(phase: .waiting, hasFile: true, reduceMotion: true).moves)
        XCTAssertTrue(PixelSign.Content.bar(nil).moves)
        XCTAssertFalse(PixelSign.Content.bar(0.5).moves)
    }
}
