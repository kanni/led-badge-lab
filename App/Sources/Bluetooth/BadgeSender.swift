import Combine
import CoreBluetooth
import Foundation

/// Finds the badge, connects, and does one job with it: an upload the way the original firmware takes it,
/// an upload the way the lean firmware takes it, or frames sent live to the lean firmware.
/// Which firmware the badge runs is asked after connecting, so a badge with the original one is
/// used exactly as before.
///
/// Everything here runs on the main thread: the central manager is created with the main
/// queue, the timers use the main queue, and the web bridge calls in from the main thread.
final class BadgeSender: NSObject, ObservableObject {

    // MARK: Settings

    /// Pause after each packet in careful mode. Badge Magic leaves about 0.1 s.
    /// Fast mode has no pause, because the badge confirms each packet before the next one goes out.
    static let carefulGap: TimeInterval = 0.12
    /// Smallest pause for badges that take packets without confirming them.
    static let unconfirmedGap: TimeInterval = 0.03
    static let maxRetries = 3
    static let retryDelay: TimeInterval = 0.2
    /// How long to look for more badges before using the only one found.
    static let scanWindow: TimeInterval = 1.5
    static let scanTimeout: TimeInterval = 20
    static let pickerTimeout: TimeInterval = 60
    static let connectTimeout: TimeInterval = 10
    static let discoveryTimeout: TimeInterval = 8
    static let writeTimeout: TimeInterval = 5
    /// Wait after the last packet before hanging up, so that the badge can store the data.
    static let finishDelay: TimeInterval = 0.5

    static let serviceID = CBUUID(string: "FEE0")
    static let characteristicID = CBUUID(string: "FEE1")
    /// The lean firmware: commands go to F057, answers come from F056.
    static let leanServiceID = CBUUID(string: "F055")
    static let leanAnswerID = CBUUID(string: "F056")
    static let leanCommandID = CBUUID(string: "F057")
    /// How long the badge gets to say what it can do. The lean firmware answers at once.
    static let askTimeout: TimeInterval = 1
    /// The badge checks and stores a whole animation before it answers the commit.
    static let commitTimeout: TimeInterval = 10
    /// A stalled run of writes is pushed on after this long.
    static let stallDelay: TimeInterval = 0.4

    // MARK: Types

    enum Job {
        /// `legacy` is the data for the original firmware, `container` the animation for the lean firmware.
        /// The container is used if the badge takes it, the legacy data otherwise. One of them may be missing.
        case upload(legacy: [UInt8]?, container: [UInt8]?)
        /// Stay connected and show the frames that `showLive` hands over.
        case live
    }

    enum Event {
        case status(String)
        /// Sent once for each connection, before any data: what the badge can do. Nil for the original firmware.
        case abilities(BadgeAbilities?)
        /// Live mode is on. Frames are shown from now on.
        case live
        case done(String)
        case failed(code: String, message: String)
    }

    struct Candidate: Identifiable {
        let id: UUID
        let peripheral: CBPeripheral
        var name: String
        var hasBadgeName: Bool
        var rssi: Int

        var distance: String {
            if rssi >= -60 { return "Very close" }
            if rssi >= -80 { return "Nearby" }
            return "Further away"
        }
    }

    private enum Phase {
        case idle, waitingForBluetooth, scanning, choosing, connecting, discovering
        /// Waiting for the badge to say what it can do.
        case asking
        /// The upload for the original firmware.
        case writing
        /// The upload for the lean firmware: begin, data, commit.
        case beginning, uploading, committing
        case enteringLive, live, leavingLive
        case finishing
    }

    // MARK: State

    @Published var isChoosing = false
    @Published private(set) var candidates: [Candidate] = []

    /// Set by the web bridge. `done` or `failed` comes exactly once for each accepted `start`.
    var onEvent: ((Event) -> Void)?

    private var phase = Phase.idle
    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var characteristic: CBCharacteristic?
    private var writeType = CBCharacteristicWriteType.withResponse

    private var job = Job.live
    private var leanCommand: CBCharacteristic?
    private var leanAnswer: CBCharacteristic?
    private var pendingServices = 0
    private var abilities: BadgeAbilities?
    /// The data writes of the upload for the lean firmware, and how many bytes of the container each one carries.
    private var leanWrites: [Data] = []
    private var leanStep = 1
    private var nextLeanWrite = 0
    private var resyncs = 0
    private var resyncOffset = -1
    private var resyncTime = Date.distantPast
    /// The newest live frame that has not gone out yet, and the writes of the one that is going out.
    private var waitingFrame: Shades?
    private var liveWrites: [Data] = []
    private var hasWrittenWithoutResponse = false
    /// Counts the live frames that went out completely.
    private(set) var liveFrameCount = 0

    private var packets: [Data] = []
    private var nextPacket = 0
    /// True from handing a packet to iOS until the badge confirmed it.
    private var awaitingConfirmation = false
    /// True while iOS has no room for another unconfirmed packet.
    private var awaitingRoom = false
    private var lastPercent = -1
    private var packetGap: TimeInterval = 0
    private var retries = 0

    /// The badge that last took a whole pattern. It is used at once when it shows up again.
    private var lastBadge: String? {
        get { UserDefaults.standard.string(forKey: "lastBadge") }
        set { UserDefaults.standard.set(newValue, forKey: "lastBadge") }
    }

    private var stageTimer: DispatchWorkItem?
    private var stepTimer: DispatchWorkItem?

    var isBusy: Bool { phase != .idle }

    /// True once a badge is in use. Before that, there is nothing worth finishing in the background.
    var isUsingBadge: Bool {
        switch phase {
        case .idle, .waitingForBluetooth, .scanning, .choosing: return false
        default: return true
        }
    }

    /// True while frames can be shown live.
    var isLive: Bool { phase == .live }

    // MARK: Called by the app

    /// Returns false, and changes nothing, if a send is already running.
    func start(_ job: Job, careful: Bool = false) -> Bool {
        guard phase == .idle else { return false }
        phase = .waitingForBluetooth
        self.job = job
        packets = []
        if case .upload(let legacy, let container) = job {
            // The size of the container is checked against the room the badge reports, after connecting.
            var problem: String? = legacy == nil && container == nil ? "The badge data is not valid, so nothing was sent." : nil
            if let legacy = legacy { problem = problem ?? BadgePacket.problem(with: legacy) }
            if let container = container { problem = problem ?? LeanBadge.problem(with: container, room: .max) }
            if let problem = problem {
                fail("invalid", problem)
                return true
            }
            if let legacy = legacy { packets = BadgePacket.packets(from: legacy) }
        }
        abilities = nil
        leanWrites = []
        nextLeanWrite = 0
        resyncs = 0
        resyncOffset = -1
        waitingFrame = nil
        liveWrites = []
        liveFrameCount = 0
        hasWrittenWithoutResponse = false
        pendingServices = 0
        nextPacket = 0
        packetGap = careful ? Self.carefulGap : 0
        retries = 0
        awaitingConfirmation = false
        awaitingRoom = false
        lastPercent = -1
        candidates = []

        // The first start shows the iOS permission question, so allow time to answer it.
        let undecided = CBCentralManager.authorization == .notDetermined
        setStageTimer(undecided ? 60 : 10) { sender in
            sender.fail("bluetooth", "Bluetooth did not get ready. Check that it is on and try again.")
        }
        if let central = central {
            useState(of: central)
        } else {
            onEvent?(.status(undecided ? "Allow Bluetooth so the app can find your badge." : "Starting Bluetooth."))
            central = CBCentralManager(
                delegate: self,
                queue: .main,
                options: [CBCentralManagerOptionShowPowerAlertKey: false]
            )
        }
        return true
    }

    func cancel() {
        guard phase != .idle else { return }
        if phase == .finishing {
            succeed("All packets sent.")
            return
        }
        if phase == .live || phase == .enteringLive {
            leaveLive()
            return
        }
        if phase == .leavingLive { return }
        if phase == .beginning || phase == .uploading || phase == .committing {
            // The badge drops an upload that is not committed, and goes on playing what it had.
            fail("cancelled", "Stopped. The badge keeps what it was playing.")
            return
        }
        let started = phase == .writing && (nextPacket > 0 || awaitingConfirmation)
        fail("cancelled", started
            ? "Stopped partway, so the badge may not show the pattern. Send it again when you are ready."
            : "Stopped. Nothing was sent.")
    }

    func stopForBackground() {
        guard phase != .idle else { return }
        if phase == .finishing {
            succeed("All packets sent.")
            return
        }
        if phase == .live || phase == .enteringLive || phase == .leavingLive {
            succeed("Live ended because the app was in the background.")
            return
        }
        fail("background", "Sending stopped because the app was in the background. Keep it open and try again.")
    }

    func choose(_ id: UUID) {
        guard phase == .choosing, let candidate = candidates.first(where: { $0.id == id }) else { return }
        connect(candidate.peripheral)
    }

    /// Also runs after a choice was made, when the phase has already moved on.
    func pickerDismissed() {
        if phase == .choosing { cancel() }
    }

    // MARK: Timers

    private func setStageTimer(_ seconds: TimeInterval, _ action: @escaping (BadgeSender) -> Void) {
        stageTimer?.cancel()
        stageTimer = schedule(seconds, action)
    }

    private func setStepTimer(_ seconds: TimeInterval, _ action: @escaping (BadgeSender) -> Void) {
        stepTimer?.cancel()
        stepTimer = schedule(seconds, action)
    }

    private func schedule(_ seconds: TimeInterval, _ action: @escaping (BadgeSender) -> Void) -> DispatchWorkItem {
        let item = DispatchWorkItem { [weak self] in
            if let self = self { action(self) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: item)
        return item
    }

    // MARK: Bluetooth state and scanning

    private func useState(of central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            if phase == .waitingForBluetooth { scan(with: central) }
        case .poweredOff:
            fail("off", "Bluetooth is off. Turn it on and try again.")
        case .unauthorized:
            fail("denied", "This app is not allowed to use Bluetooth. Tap Open Settings, turn Bluetooth on for LED Lab, then try again.")
        case .unsupported:
            fail("unsupported", "This device does not support the Bluetooth that the badge needs.")
        case .unknown, .resetting:
            if phase != .waitingForBluetooth {
                fail("bluetooth", "Bluetooth restarted. Try again.")
            }
        @unknown default:
            break // The stage timer reports it.
        }
    }

    private func scan(with central: CBCentralManager) {
        phase = .scanning
        onEvent?(.status("Looking for your badge."))
        // No service filter: some badges leave the service out of what they advertise.
        central.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )
        setStageTimer(Self.scanTimeout) { sender in
            guard sender.candidates.isEmpty else {
                sender.endScanWindow() // Found just before time ran out.
                return
            }
            sender.fail("notfound", "No badge found. Press its top button briefly so it shows the Bluetooth symbol, hold it close and try again.")
        }
        setStepTimer(Self.scanWindow) { sender in
            sender.endScanWindow()
        }
    }

    private func endScanWindow() {
        guard phase == .scanning else { return }
        stepTimer = nil // The next badge found starts a short new window.
        guard let first = candidates.first else { return }
        // Fitness bands can use the same service, so only a known badge name is used without asking.
        if candidates.count == 1 && first.hasBadgeName {
            connect(first.peripheral)
            return
        }
        phase = .choosing
        onEvent?(.status("Choose your badge in the list."))
        isChoosing = true
        setStageTimer(Self.pickerTimeout) { sender in
            sender.fail("cancelled", "No badge was chosen. Nothing was sent.")
        }
    }

    // MARK: Connecting

    private func connect(_ target: CBPeripheral) {
        guard let central = central, central.state == .poweredOn else {
            fail("bluetooth", "Bluetooth is not ready. Try again.")
            return
        }
        phase = .connecting
        isChoosing = false
        stepTimer?.cancel()
        stepTimer = nil
        central.stopScan()
        peripheral = target
        target.delegate = self
        onEvent?(.status("Connecting."))
        setStageTimer(Self.connectTimeout) { sender in
            sender.fail("connect", "The badge did not answer. Put it back in Bluetooth mode and try again.")
        }
        central.connect(target, options: nil)
    }

    private func failNotABadge() {
        fail("notabadge", "This device does not accept badge patterns. Nothing was sent.")
    }

    // MARK: What the badge can do

    /// Asks a badge that has the service of the lean firmware what it can do. Any other badge is not asked.
    private func ask() {
        guard let peripheral = peripheral, let answers = leanAnswer, leanCommand != nil else {
            answered(nil)
            return
        }
        phase = .asking
        setStageTimer(Self.discoveryTimeout) { sender in
            sender.answered(nil)
        }
        peripheral.setNotifyValue(true, for: answers)
        // The answer to the question follows in `answer`. Without one the badge counts as original.
        setStepTimer(Self.askTimeout + 1) { sender in
            sender.answered(nil)
        }
    }

    /// Everything the lean firmware says arrives here.
    private func answer(_ bytes: [UInt8]) {
        guard let first = bytes.first else { return }
        switch phase {
        case .asking:
            // A single FF is a firmware with the service but without this upload.
            if first == LeanBadge.Command.abilities || bytes == [0xFF] {
                answered(BadgeAbilities(answer: bytes))
            }
        case .beginning:
            guard first == LeanBadge.Command.begin, bytes.count >= 2 else { return }
            if bytes[1] == 0 {
                startData()
            } else {
                fail("refused", LeanBadge.status(bytes[1]))
            }
        case .uploading, .committing:
            if first == LeanBadge.Command.data, bytes.count >= 2 {
                dataRefused(bytes)
            } else if first == LeanBadge.Command.commit, bytes.count >= 2, phase == .committing {
                if bytes[1] == 0 {
                    finish()
                } else {
                    fail("refused", LeanBadge.status(bytes[1]))
                }
            }
        default:
            break // Live mode answers 00 to its commands. A refused frame is simply not shown.
        }
    }

    private func answered(_ found: BadgeAbilities?) {
        guard phase == .asking || phase == .discovering else { return }
        stepTimer?.cancel()
        stepTimer = nil
        abilities = found
        onEvent?(.abilities(found))
        guard phase != .idle else { return } // The listener may have stopped the job.
        switch job {
        case .live:
            guard found != nil, let peripheral = peripheral, let command = leanCommand else {
                fail("original", "Live needs the custom firmware, and this badge has the original one.")
                return
            }
            phase = .enteringLive
            onEvent?(.status("Starting Live."))
            setStageTimer(Self.writeTimeout) { sender in
                sender.fail("timeout", "The badge stopped answering. Put it back in Bluetooth mode and try again.")
            }
            peripheral.writeValue(Data(LeanBadge.enterLive), for: command, type: .withResponse)
        case .upload(_, let container):
            if let found = found, let container = container {
                if container.count > found.room {
                    fail("invalid", LeanBadge.status(2))
                } else {
                    startUpload(container, largestWrite: found.largestWrite)
                }
            } else if !packets.isEmpty, characteristic != nil {
                phase = .writing
                onEvent?(.status("Sending 0%"))
                writeNext()
            } else if packets.isEmpty {
                fail("original", "This badge has the original firmware, which takes shorter animations without shades. The app now makes them for it. Send again.")
            } else {
                failNotABadge()
            }
        }
    }

    /// A command written with response was confirmed, or refused.
    private func commandWritten(_ error: Error?) {
        if let error = error {
            if phase == .asking {
                answered(nil)
            } else if (error as NSError).domain != CBATTErrorDomain {
                connectionLost()
            } else if phase == .leavingLive {
                succeed("Live ended.")
            } else if phase == .beginning || phase == .committing || phase == .enteringLive {
                fail("refused", "The badge refused the command. Put it back in Bluetooth mode and try again.")
            }
            return
        }
        if phase == .enteringLive {
            phase = .live
            stageTimer?.cancel()
            stageTimer = nil
            lastBadge = peripheral?.identifier.uuidString
            onEvent?(.live)
            pumpLive()
        } else if phase == .leavingLive {
            succeed("Live ended.")
        }
    }

    // MARK: The upload for the lean firmware

    private func startUpload(_ container: [UInt8], largestWrite: Int) {
        guard let peripheral = peripheral, let command = leanCommand else { return }
        let room: Int = min(largestWrite, peripheral.maximumWriteValueLength(for: .withoutResponse))
        leanStep = max(room - 5, 1)
        leanWrites = LeanBadge.dataWrites(container, largestWrite: room).map { Data($0) }
        nextLeanWrite = 0
        lastPercent = -1
        phase = .beginning
        onEvent?(.status("Sending 0%"))
        setStageTimer(Self.writeTimeout) { sender in
            sender.fail("timeout", "The badge stopped answering. Put it back in Bluetooth mode and try again.")
        }
        peripheral.writeValue(Data(LeanBadge.begin(container)), for: command, type: .withResponse)
    }

    private func startData() {
        phase = .uploading
        pumpUpload()
    }

    /// Hands data to iOS for as long as it has room. It goes on in `peripheralIsReady`.
    private func pumpUpload(force: Bool = false) {
        guard phase == .uploading, let peripheral = peripheral, let command = leanCommand else { return }
        let fast: Bool = command.properties.contains(.writeWithoutResponse)
        var forced: Bool = force
        while nextLeanWrite < leanWrites.count {
            // iOS can report "no room" before the very first write, so that one is always tried.
            guard !fast || peripheral.canSendWriteWithoutResponse || !hasWrittenWithoutResponse || forced else { break }
            forced = false
            hasWrittenWithoutResponse = true
            peripheral.writeValue(leanWrites[nextLeanWrite], for: command, type: fast ? .withoutResponse : .withResponse)
            nextLeanWrite += 1
            let percent = nextLeanWrite * 100 / leanWrites.count
            if percent != lastPercent {
                lastPercent = percent
                onEvent?(.status("Sending \(percent)%"))
            }
            setStageTimer(Self.writeTimeout) { sender in
                sender.fail("timeout", "The badge stopped answering. Put it back in Bluetooth mode and try again.")
            }
        }
        if nextLeanWrite == leanWrites.count {
            commit()
        } else {
            // If iOS never says that it is ready again, one write is pushed through. Should it get lost,
            // the badge names the place to go on from.
            setStepTimer(Self.stallDelay) { sender in
                sender.pumpUpload(force: true)
            }
        }
    }

    /// The badge only answers data that it can not use: 12, the reason, and the offset it expects next.
    private func dataRefused(_ bytes: [UInt8]) {
        guard bytes[1] == 3, bytes.count >= 6, resyncs < 20 else {
            fail("refused", LeanBadge.status(bytes[1]))
            return
        }
        let offset: Int = Int(bytes[2]) | Int(bytes[3]) << 8 | Int(bytes[4]) << 16 | Int(bytes[5]) << 24
        let index: Int = offset / leanStep
        guard offset % leanStep == 0, index < leanWrites.count else {
            fail("refused", LeanBadge.status(3))
            return
        }
        // Writes that were already on their way make the badge say the same again. Going back once is enough.
        if index == nextLeanWrite { return }
        if offset == resyncOffset && Date().timeIntervalSince(resyncTime) < 1 { return }
        resyncOffset = offset
        resyncTime = Date()
        resyncs += 1
        nextLeanWrite = index
        phase = .uploading
        pumpUpload(force: true)
    }

    private func commit() {
        guard let peripheral = peripheral, let command = leanCommand else { return }
        phase = .committing
        stepTimer?.cancel()
        stepTimer = nil
        setStageTimer(Self.commitTimeout) { sender in
            sender.fail("timeout", "The badge did not confirm the animation. Check what it shows, and send again if it is the old one.")
        }
        peripheral.writeValue(Data([LeanBadge.Command.commit]), for: command, type: .withResponse)
    }

    private func finish() {
        phase = .finishing
        lastBadge = peripheral?.identifier.uuidString
        stageTimer?.cancel()
        setStepTimer(Self.finishDelay) { sender in
            sender.succeed("All packets sent.")
        }
    }

    // MARK: Live

    /// Shows a frame on the badge as soon as the frames before it are out. Only the newest frame waits:
    /// one that comes while another still waits takes its place.
    func showLive(_ shades: Shades) {
        guard phase == .live, shades.count >= Shade.count else { return }
        waitingFrame = shades
        pumpLive()
    }

    private func pumpLive(force: Bool = false) {
        guard phase == .live, let peripheral = peripheral, let command = leanCommand else { return }
        var forced: Bool = force
        while true {
            if liveWrites.isEmpty {
                guard let next = waitingFrame else { break }
                waitingFrame = nil
                let room: Int = min(abilities?.largestWrite ?? 20, peripheral.maximumWriteValueLength(for: .withoutResponse))
                liveWrites = LeanBadge.liveWrites(next, largestWrite: room).map { Data($0) }
            }
            guard peripheral.canSendWriteWithoutResponse || !hasWrittenWithoutResponse || forced else { break }
            forced = false
            hasWrittenWithoutResponse = true
            peripheral.writeValue(liveWrites.removeFirst(), for: command, type: .withoutResponse)
            if liveWrites.isEmpty { liveFrameCount += 1 }
        }
        if liveWrites.isEmpty && waitingFrame == nil {
            stepTimer?.cancel()
            stepTimer = nil
        } else {
            setStepTimer(Self.stallDelay) { sender in
                sender.pumpLive(force: true)
            }
        }
    }

    private func leaveLive() {
        guard let peripheral = peripheral, let command = leanCommand, phase == .live else {
            succeed("Live ended.")
            return
        }
        phase = .leavingLive
        liveWrites = []
        waitingFrame = nil
        // The badge plays what it stores again. It does so too when the connection just ends.
        peripheral.writeValue(Data(LeanBadge.leaveLive), for: command, type: .withResponse)
        setStepTimer(0.6) { sender in
            sender.succeed("Live ended.")
        }
    }

    // MARK: Writing

    private func writeNext() {
        guard phase == .writing, !awaitingConfirmation,
              nextPacket < packets.count,
              let peripheral = peripheral, let characteristic = characteristic else { return }

        setStageTimer(Self.writeTimeout) { sender in
            sender.fail("timeout", "The badge stopped answering. Put it back in Bluetooth mode and try again.")
        }
        if writeType == .withResponse {
            awaitingConfirmation = true
            peripheral.writeValue(packets[nextPacket], for: characteristic, type: .withResponse)
            return // Continues in didWriteValueFor.
        }
        // iOS can report "no room" before the very first write, so that one is always tried.
        if nextPacket > 0 && !peripheral.canSendWriteWithoutResponse {
            awaitingRoom = true
            return // Continues in peripheralIsReady.
        }
        peripheral.writeValue(packets[nextPacket], for: characteristic, type: .withoutResponse)
        packetAccepted()
    }

    private func packetAccepted() {
        awaitingConfirmation = false
        retries = 0
        nextPacket += 1
        let percent = nextPacket * 100 / packets.count
        if percent != lastPercent {
            lastPercent = percent
            onEvent?(.status("Sending \(percent)%"))
        }
        if nextPacket == packets.count {
            phase = .finishing
            lastBadge = peripheral?.identifier.uuidString
            stageTimer?.cancel()
            setStepTimer(Self.finishDelay) { sender in
                sender.succeed("All packets sent.")
            }
        } else {
            let gap = writeType == .withResponse ? packetGap : max(packetGap, Self.unconfirmedGap)
            if gap > 0 {
                setStepTimer(gap) { sender in
                    sender.writeNext()
                }
            } else {
                writeNext()
            }
        }
    }

    /// The badge may hang up as soon as it has the last packet, before confirming it.
    private var isLastPacketOnItsWay: Bool {
        phase == .writing && awaitingConfirmation && nextPacket == packets.count - 1
    }

    private func connectionLost() {
        switch phase {
        case .finishing:
            succeed("All packets sent.")
        case .writing where isLastPacketOnItsWay:
            succeed("All packets sent. The badge hung up before confirming the last one, so check that it shows the pattern.")
        case .leavingLive:
            succeed("Live ended.")
        case .live, .enteringLive:
            fail("disconnected", "The connection to the badge was lost, so Live ended. Put the badge back in Bluetooth mode and start again.")
        case .writing, .discovering, .asking, .beginning, .uploading, .committing:
            fail("disconnected", "The connection to the badge was lost. Put it back in Bluetooth mode and try again.")
        case .connecting, .idle, .waitingForBluetooth, .scanning, .choosing:
            break // A late message from an earlier connection. Connecting has its own timeout.
        }
    }

    // MARK: Ending

    private func succeed(_ message: String) {
        end(with: .done(message))
    }

    private func fail(_ code: String, _ message: String) {
        end(with: .failed(code: code, message: message))
    }

    private func end(with event: Event) {
        guard phase != .idle else { return }
        phase = .idle
        stageTimer?.cancel()
        stageTimer = nil
        stepTimer?.cancel()
        stepTimer = nil
        if let central = central, central.state == .poweredOn {
            central.stopScan()
            if let peripheral = peripheral {
                central.cancelPeripheralConnection(peripheral)
            }
        }
        peripheral?.delegate = nil
        peripheral = nil
        characteristic = nil
        leanCommand = nil
        leanAnswer = nil
        packets = []
        leanWrites = []
        liveWrites = []
        waitingFrame = nil
        awaitingConfirmation = false
        awaitingRoom = false
        isChoosing = false
        onEvent?(event)
    }
}

// MARK: - CBCentralManagerDelegate

extension BadgeSender: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard phase != .idle else { return }
        useState(of: central)
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard phase == .scanning || phase == .choosing else { return }
        let advertised = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let name = (advertised ?? peripheral.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let services = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        let hasBadgeName = name == "LSLED" || name.hasPrefix("LED Badge")
        guard hasBadgeName || services.contains(Self.serviceID) else { return }
        let rssi = RSSI.intValue == 127 ? -90 : RSSI.intValue // 127 means unknown

        if let index = candidates.firstIndex(where: { $0.id == peripheral.identifier }) {
            var known = candidates[index]
            if !name.isEmpty { known.name = name }
            known.hasBadgeName = known.hasBadgeName || hasBadgeName
            if abs(known.rssi - rssi) >= 8 { known.rssi = rssi }
            if known.name != candidates[index].name || known.rssi != candidates[index].rssi
                || known.hasBadgeName != candidates[index].hasBadgeName {
                candidates[index] = known
            }
            return
        }
        candidates.append(Candidate(id: peripheral.identifier, peripheral: peripheral,
                                    name: name.isEmpty ? "Unnamed device" : name,
                                    hasBadgeName: hasBadgeName, rssi: rssi))
        if phase == .scanning && hasBadgeName && peripheral.identifier.uuidString == lastBadge {
            connect(peripheral)
            return
        }
        if phase == .scanning && stepTimer == nil {
            setStepTimer(1.5) { sender in
                sender.endScanWindow()
            }
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard phase == .connecting, peripheral.identifier == self.peripheral?.identifier else { return }
        phase = .discovering
        setStageTimer(Self.discoveryTimeout) { sender in
            sender.fail("timeout", "The badge connected but did not answer. Put it back in Bluetooth mode and try again.")
        }
        peripheral.discoverServices([Self.serviceID, Self.leanServiceID])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        guard phase == .connecting, peripheral.identifier == self.peripheral?.identifier else { return }
        fail("connect", "Could not connect to the badge. Put it back in Bluetooth mode and try again.")
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        guard peripheral.identifier == self.peripheral?.identifier else { return }
        connectionLost()
    }
}

// MARK: - CBPeripheralDelegate

extension BadgeSender: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard phase == .discovering, peripheral.identifier == self.peripheral?.identifier else { return }
        let services: [CBService] = peripheral.services ?? []
        let legacy: CBService? = services.first { $0.uuid == Self.serviceID }
        let lean: CBService? = services.first { $0.uuid == Self.leanServiceID }
        guard legacy != nil || lean != nil else {
            failNotABadge()
            return
        }
        pendingServices = (legacy == nil ? 0 : 1) + (lean == nil ? 0 : 1)
        if let legacy = legacy {
            peripheral.discoverCharacteristics([Self.characteristicID], for: legacy)
        }
        if let lean = lean {
            peripheral.discoverCharacteristics([Self.leanAnswerID, Self.leanCommandID], for: lean)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard phase == .discovering, pendingServices > 0,
              peripheral.identifier == self.peripheral?.identifier else { return }
        let found: [CBCharacteristic] = service.characteristics ?? []
        if service.uuid == Self.serviceID {
            if let legacy = found.first(where: { $0.uuid == Self.characteristicID }) {
                if legacy.properties.contains(.write) {
                    writeType = .withResponse
                    characteristic = legacy
                } else if legacy.properties.contains(.writeWithoutResponse) {
                    writeType = .withoutResponse
                    characteristic = legacy
                }
            }
        } else if service.uuid == Self.leanServiceID {
            leanAnswer = found.first { $0.uuid == Self.leanAnswerID && $0.properties.contains(.notify) }
            leanCommand = found.first { $0.uuid == Self.leanCommandID && $0.properties.contains(.write) }
        }
        pendingServices -= 1
        if pendingServices == 0 { ask() }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard phase == .asking, characteristic.uuid == Self.leanAnswerID,
              peripheral.identifier == self.peripheral?.identifier else { return }
        guard error == nil, let command = leanCommand else {
            answered(nil)
            return
        }
        // Only now: an answer that comes before notifications are on is lost.
        peripheral.writeValue(Data([LeanBadge.Command.abilities]), for: command, type: .withResponse)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard characteristic.uuid == Self.leanAnswerID, error == nil, let value = characteristic.value,
              peripheral.identifier == self.peripheral?.identifier else { return }
        answer([UInt8](value))
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        if characteristic.uuid == Self.leanCommandID {
            guard peripheral.identifier == self.peripheral?.identifier else { return }
            commandWritten(error)
            return
        }
        guard phase == .writing, awaitingConfirmation,
              peripheral.identifier == self.peripheral?.identifier else { return }
        guard let error = error else {
            packetAccepted()
            return
        }
        if (error as NSError).domain != CBATTErrorDomain {
            connectionLost() // The link broke. The badge did not refuse anything.
        } else if retries < Self.maxRetries {
            // The badge may need a moment. Try the same packet again, and go slower from here on.
            retries += 1
            packetGap = Self.carefulGap
            awaitingConfirmation = false
            setStepTimer(Self.retryDelay) { sender in
                sender.writeNext()
            }
        } else if nextPacket == 0 {
            fail("refused", "The badge refused the pattern. If it shows a PIN, turn off Security in the badge menu and try again.")
        } else {
            fail("refused", "The badge refused part of the pattern. Put it back in Bluetooth mode and try again.")
        }
    }

    func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        guard peripheral.identifier == self.peripheral?.identifier else { return }
        if phase == .uploading {
            pumpUpload()
            return
        }
        if phase == .live {
            pumpLive()
            return
        }
        guard phase == .writing, awaitingRoom else { return }
        awaitingRoom = false
        writeNext()
    }
}
