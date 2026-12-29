import Combine
import Foundation
import IOKit

/// What is on USB right now, as far as the badge goes.
enum BadgeConnection: Equatable {
    /// No badge on USB.
    case none
    /// A badge that runs its firmware, ours or FOSSASIA's. The version comes from the USB serial number
    /// string, if the badge has one.
    case running(version: String?)
    /// The bootloader of the chip, which takes a new firmware. It stays for about ten seconds.
    case flashingMode

    /// Our firmware's serial number is "lean " and the 8 characters of its version, such as
    /// "lean 1a2b3c4.": the version is what follows. Any other serial number is shown as it is.
    static func version(fromSerialNumber serial: String?) -> String? {
        guard var text = serial?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        // Trimmed, a serial number of "lean " alone is just "lean".
        if text == "lean" {
            text = ""
        } else if text.hasPrefix("lean ") {
            text = String(text.dropFirst(5)).trimmingCharacters(in: .whitespaces)
        }
        return text.isEmpty ? nil : text
    }
}

/// The two ways the badge shows up on USB.
private enum BadgeKind {
    /// 0416:5020, the badge running its firmware.
    case running
    /// 4348:55e0, the bootloader.
    case bootloader

    var vendor: Int { self == .running ? 0x0416 : 0x4348 }
    var product: Int { self == .running ? 0x5020 : 0x55E0 }
}

/// What one notification is about. The callback gets a pointer to it.
private final class BadgeSubscription {
    weak var watcher: BadgeWatcher?
    let kind: BadgeKind
    let arrival: Bool

    init(watcher: BadgeWatcher, kind: BadgeKind, arrival: Bool) {
        self.watcher = watcher
        self.kind = kind
        self.arrival = arrival
    }
}

/// Watches USB for the badge. It only looks at what the system lists and never opens a device, so it
/// needs no permission and is in nobody's way.
@MainActor
final class BadgeWatcher: ObservableObject {
    @Published private(set) var connection: BadgeConnection = .none

    private var port: IONotificationPortRef?
    private var iterators: [io_iterator_t] = []
    private var subscriptions: [BadgeSubscription] = []
    /// The devices that are present, by the number the system gives each one. For a running badge, its
    /// version, empty if it has none.
    private var runningBadges: [UInt64: String] = [:]
    private var bootloaders: Set<UInt64> = []

    init() {}

    /// Begins watching and publishes the current state at once. Does nothing if already watching.
    func start() {
        guard port == nil else { return }
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        self.port = port
        IONotificationPortSetDispatchQueue(port, DispatchQueue.main)

        for kind in [BadgeKind.bootloader, BadgeKind.running] {
            for arrival in [true, false] {
                watch(kind, arrival: arrival, on: port)
            }
        }
        publish()
    }

    func stop() {
        guard let port else { return }
        for iterator in iterators {
            IOObjectRelease(iterator)
        }
        iterators = []
        // A notification that is already on its way finds no watcher and does nothing.
        for subscription in subscriptions {
            subscription.watcher = nil
        }
        subscriptions = []
        IONotificationPortDestroy(port)
        self.port = nil
        runningBadges = [:]
        bootloaders = []
        publish()
    }

    private func watch(_ kind: BadgeKind, arrival: Bool, on port: IONotificationPortRef) {
        guard let matching = IOServiceMatching("IOUSBHostDevice") else { return }
        let dictionary = matching as NSMutableDictionary
        dictionary["idVendor"] = NSNumber(value: kind.vendor)
        dictionary["idProduct"] = NSNumber(value: kind.product)

        let subscription = BadgeSubscription(watcher: self, kind: kind, arrival: arrival)
        // The system keeps the pointer for as long as the notification lives, and a notification may
        // still arrive after stop(). So the object is never freed: a few bytes for each start().
        let context = Unmanaged.passRetained(subscription).toOpaque()

        var iterator: io_iterator_t = 0
        let result = IOServiceAddMatchingNotification(port,
                                                      arrival ? kIOFirstMatchNotification : kIOTerminatedNotification,
                                                      matching,
                                                      badgeWatcherCallback,
                                                      context,
                                                      &iterator)
        guard result == KERN_SUCCESS else { return }
        subscriptions.append(subscription)
        iterators.append(iterator)
        // The notification is armed only when its iterator has been read to the end. This also finds
        // the badges that are there already.
        read(iterator, kind: kind, arrival: arrival)
    }

    /// Takes the devices that came or went from the iterator.
    fileprivate func read(_ iterator: io_iterator_t, kind: BadgeKind, arrival: Bool) {
        while true {
            let device = IOIteratorNext(iterator)
            if device == 0 { break }
            var entry: UInt64 = 0
            if IORegistryEntryGetRegistryEntryID(device, &entry) == KERN_SUCCESS {
                switch (kind, arrival) {
                case (.bootloader, true): bootloaders.insert(entry)
                case (.bootloader, false): bootloaders.remove(entry)
                case (.running, true): runningBadges[entry] = Self.serialNumber(of: device) ?? ""
                case (.running, false): runningBadges[entry] = nil
                }
            }
            IOObjectRelease(device)
        }
    }

    fileprivate func publish() {
        let now: BadgeConnection
        if !bootloaders.isEmpty {
            // The bootloader is what a flash needs, so it wins over a second badge that is running.
            now = .flashingMode
        } else if let first = runningBadges.keys.min(), let serial = runningBadges[first] {
            now = .running(version: serial.isEmpty ? nil : serial)
        } else {
            now = .none
        }
        if now != connection { connection = now }
    }

    private static func serialNumber(of device: io_service_t) -> String? {
        let key = "USB Serial Number" as CFString
        guard let value = IORegistryEntryCreateCFProperty(device, key, kCFAllocatorDefault, 0) else { return nil }
        return BadgeConnection.version(fromSerialNumber: value.takeRetainedValue() as? String)
    }
}

/// Called by the system on the main queue when a badge comes or goes. A C callback cannot capture
/// anything, so what it is about comes in through the pointer.
private func badgeWatcherCallback(context: UnsafeMutableRawPointer?, iterator: io_iterator_t) {
    guard let context else { return }
    let subscription = Unmanaged<BadgeSubscription>.fromOpaque(context).takeUnretainedValue()
    MainActor.assumeIsolated {
        guard let watcher = subscription.watcher else {
            // Stopped. The iterator has been released with the others.
            return
        }
        watcher.read(iterator, kind: subscription.kind, arrival: subscription.arrival)
        watcher.publish()
    }
}
