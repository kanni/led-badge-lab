import Combine
import CoreBluetooth
import Foundation

/// Finds the badge, connects, and writes one finished data stream to it.
/// In live mode it keeps the connection open instead and sends frame after frame.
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
    /// The second service of the open firmware, which has the live mode.
    static let liveServiceID = CBUUID(string: "F055")
    static let liveCharacteristicID = CBUUID(string: "F057")
    /// Wait after the command that ends live mode before hanging up.
    static let liveStopDelay: TimeInterval = 0.3

    // MARK: Types

    enum Event {
        case status(String)
        case done(String)
        /// The badge now shows the frames it is given.
        case live
        /// Live mode ended because the app asked for it.
        case liveEnded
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
        case idle, waitingForBluetooth, scanning, choosing, connecting, discovering, writing, finishing
        case streaming, leavingLive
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

    private var packets: [Data] = []
    private var nextPacket = 0
    /// True from handing a packet to iOS until the badge confirmed it.
    private var awaitingConfirmation = false
    /// True while iOS has no room for another unconfirmed packet.
    private var awaitingRoom = false
    private var lastPercent = -1
    private var packetGap: TimeInterval = 0
    private var retries = 0

    /// True from `startLive` until the end, also while still looking for the badge.
    private(set) var isLive = false
    /// Commands that must all arrive, in order.
    private var liveCommands: [Data] = []
    /// The newest frame that has not gone out. An older one that is still waiting is dropped.
    private var liveFrame: Data?
    private var lastLiveFrame: Data?
    private var liveWrites = 0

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
        case .connecting, .discovering, .writing, .finishing, .streaming, .leavingLive: return true
        case .idle, .waitingForBluetooth, .scanning, .choosing: return false
        }
    }

    // MARK: Called by the app

    /// Returns false, and changes nothing, if a send is already running.
    func start(_ bytes: [UInt8], careful: Bool) -> Bool {
        guard phase == .idle else { return false }
        phase = .waitingForBluetooth
        if let problem = BadgePacket.problem(with: bytes) {
            fail("invalid", problem)
            return true
        }
        packets = BadgePacket.packets(from: bytes)
        nextPacket = 0
        packetGap = careful ? Self.carefulGap : 0
        lastPercent = -1
        openBluetooth()
        return true
    }

    /// Connects for live mode. `live` comes once the badge is ready for `showLive`.
    /// Returns false, and changes nothing, if the sender is already busy.
    func startLive() -> Bool {
        guard phase == .idle else { return false }
        phase = .waitingForBluetooth
        isLive = true
        packets = []
        liveCommands = [LivePacket.start]
        liveFrame = nil
        lastLiveFrame = nil
        liveWrites = 0
        openBluetooth()
        return true
    }

    private func openBluetooth() {
        retries = 0
        awaitingConfirmation = false
        awaitingRoom = false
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
    }

    /// Shows a frame on the badge. Does nothing unless live mode is running.
    func showLive(_ frame: Frame) {
        guard phase == .streaming else { return }
        let data = LivePacket.frame(frame)
        guard data != lastLiveFrame else { return }
        lastLiveFrame = data
        liveFrame = data
        pumpLive()
    }

    /// Ends live mode, or the search for a badge that was meant for it.
    func stopLive() {
        guard isLive, phase != .idle, phase != .leavingLive else { return }
        guard phase == .streaming else {
            end(with: .liveEnded)
            return
        }
        phase = .leavingLive
        liveFrame = nil
        liveCommands.append(LivePacket.stop)
        // The badge also leaves live mode by itself when the connection ends.
        setStageTimer(2) { sender in
            sender.end(with: .liveEnded)
        }
        pumpLive()
    }

    func cancel() {
        guard phase != .idle else { return }
        if isLive {
            stopLive()
            return
        }
        if phase == .finishing {
            succeed("All packets sent.")
            return
        }
        let started = phase == .writing && (nextPacket > 0 || awaitingConfirmation)
        fail("cancelled", started
            ? "Stopped partway, so the badge may not show the pattern. Send it again when you are ready."
            : "Stopped. Nothing was sent.")
    }

    func stopForBackground() {
        guard phase != .idle else { return }
        if isLive {
            stopLive()
            return
        }
        if phase == .finishing {
            succeed("All packets sent.")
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

    // MARK: Live mode

    private func pumpLive() {
        guard phase == .streaming || phase == .leavingLive, !awaitingConfirmation,
              let peripheral = peripheral, let characteristic = characteristic else { return }
        let isCommand = !liveCommands.isEmpty
        guard let next = liveCommands.first ?? (phase == .streaming ? liveFrame : nil) else {
            if phase == .leavingLive {
                stageTimer?.cancel()
                setStepTimer(Self.liveStopDelay) { sender in
                    sender.end(with: .liveEnded)
                }
            }
            return
        }
        if writeType == .withoutResponse {
            // iOS can report "no room" before the very first write, so that one is always tried.
            if liveWrites > 0 && !peripheral.canSendWriteWithoutResponse {
                awaitingRoom = true
                return // Continues in peripheralIsReady.
            }
        } else {
            awaitingConfirmation = true // Continues in didWriteValueFor.
        }
        if isCommand { liveCommands.removeFirst() } else { liveFrame = nil }
        liveWrites += 1
        peripheral.writeValue(next, for: characteristic, type: writeType)
        if writeType == .withoutResponse { pumpLive() }
    }

    private func liveWriteConfirmed(_ error: Error?) {
        guard awaitingConfirmation else { return }
        awaitingConfirmation = false
        if let error = error {
            if (error as NSError).domain != CBATTErrorDomain {
                connectionLost()
                return
            }
            if liveWrites == 1 {
                fail("refused", "The badge refused live mode. Put it back in Bluetooth mode and try again.")
                return
            }
            // A frame that the badge did not take is not sent again. The next one replaces it.
        }
        pumpLive()
    }

    private func failNotABadge() {
        fail("notabadge", "This device does not accept badge patterns. Nothing was sent.")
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
        case .writing, .discovering:
            fail("disconnected", "The connection to the badge was lost. Put it back in Bluetooth mode and try again.")
        case .streaming:
            fail("disconnected", "The connection to the badge was lost, so live mode ended.")
        case .leavingLive:
            end(with: .liveEnded)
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
        packets = []
        isLive = false
        liveCommands = []
        liveFrame = nil
        lastLiveFrame = nil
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
        peripheral.discoverServices([isLive ? Self.liveServiceID : Self.serviceID])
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
        let wanted = isLive ? Self.liveServiceID : Self.serviceID
        guard let service = peripheral.services?.first(where: { $0.uuid == wanted }) else {
            if isLive {
                fail("nolive", "This badge has no live mode. Live mode needs the open firmware on the badge.")
            } else {
                failNotABadge()
            }
            return
        }
        peripheral.discoverCharacteristics([isLive ? Self.liveCharacteristicID : Self.characteristicID], for: service)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard phase == .discovering, characteristic == nil,
              peripheral.identifier == self.peripheral?.identifier else { return }
        let wanted = isLive ? Self.liveCharacteristicID : Self.characteristicID
        guard let found = service.characteristics?.first(where: { $0.uuid == wanted }) else {
            failNotABadge()
            return
        }
        if isLive {
            // Without confirmation is faster, but only if a whole frame fits in one packet.
            // With confirmation, iOS splits a frame that is too long by itself.
            let fits = peripheral.maximumWriteValueLength(for: .withoutResponse) >= LivePacket.frameSize
            if found.properties.contains(.writeWithoutResponse) && fits {
                writeType = .withoutResponse
            } else if found.properties.contains(.write) {
                writeType = .withResponse
            } else {
                failNotABadge()
                return
            }
            characteristic = found
            phase = .streaming
            stageTimer?.cancel()
            lastBadge = peripheral.identifier.uuidString
            onEvent?(.live)
            pumpLive()
            return
        }
        if found.properties.contains(.write) {
            writeType = .withResponse
        } else if found.properties.contains(.writeWithoutResponse) {
            writeType = .withoutResponse
        } else {
            failNotABadge()
            return
        }
        characteristic = found
        phase = .writing
        onEvent?(.status("Sending 0%"))
        writeNext()
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        if phase == .streaming || phase == .leavingLive {
            if peripheral.identifier == self.peripheral?.identifier { liveWriteConfirmed(error) }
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
        if phase == .streaming || phase == .leavingLive {
            if awaitingRoom, peripheral.identifier == self.peripheral?.identifier {
                awaitingRoom = false
                pumpLive()
            }
            return
        }
        guard phase == .writing, awaitingRoom,
              peripheral.identifier == self.peripheral?.identifier else { return }
        awaitingRoom = false
        writeNext()
    }
}
