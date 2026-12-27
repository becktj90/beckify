import BeckifyMath
import CoreBluetooth
import Foundation

protocol OBDSessionObserving: AnyObject {
    func obdSessionDidUpdate()
}

struct DriveAdapter: Identifiable, Equatable {
    let id: UUID
    var name: String
    var rssi: Int
    var likely: Bool
}

/// BLE central for ELM327-class adapters. Bytes stay in this process.
final class OBDBluetoothSession: NSObject, ObservableObject {
    static let shared = OBDBluetoothSession()

    @Published private(set) var adapters: [DriveAdapter] = []
    @Published private(set) var linkTitle = "No adapter"
    @Published private(set) var linkDetail = "Scan for an ELM327-class Bluetooth LE adapter. Nothing is uploaded."
    @Published private(set) var carPlayLink = "No adapter"
    @Published private(set) var isScanning = false
    @Published private(set) var bluetoothDenied = false
    @Published private(set) var book = OBDReadingBook()
    @Published private(set) var trip = OBDTripTrack()
    #if DEBUG
    struct RawReply: Equatable {
        let reply: String
        let at: Date
    }

    /// Last raw reply per command, for the debug PID inspector. Not in release builds.
    @Published private(set) var rawReplies: [String: RawReply] = [:]
    #endif
    enum TroubleCheck: Equatable {
        case notAsked
        case asking
        /// Nil for a question the car didn't clearly answer.
        case answered(stored: [String]?, pending: [String]?)
    }

    @Published private(set) var troubleCheck = TroubleCheck.notAsked
    private var storedCodes: [String]?
    private var troubleBus = TroubleCodes.Bus.unknown

    /// Set up and polling, so a question would reach the car.
    var canCheckTroubleCodes: Bool { writeCharacteristic != nil && !live.isEmpty && troubleCheck != .asking }

    /// Asks between two readings. Starting the cycle over afterwards puts back
    /// any header it had set.
    func checkTroubleCodes() {
        guard canCheckTroubleCodes else { return }
        troubleCheck = .asking
        storedCodes = nil
        troubleBus = .unknown
        queue += OBDCommandPlan.troubleCodeQueries(profile: profile)
        live = []
        pump()
    }

    private func noteTroubleCodes(command: String, reply: String?) {
        guard troubleCheck == .asking else { return }
        if command == "ATDPN" {
            troubleBus = reply.map(TroubleCodes.Bus.init(adapterReply:)) ?? .unknown
            return
        }
        let codes = reply.flatMap { TroubleCodes.decode(reply: $0, request: command, bus: troubleBus) }
        if command == "03" { storedCodes = codes }
        if command == "07" { troubleCheck = .answered(stored: storedCodes, pending: codes) }
    }

    /// False on a new install, while `profile` is only a stand-in.
    @Published private(set) var carIsChosen: Bool
    @Published var profile: VehicleProfile {
        didSet {
            guard profile != oldValue else { return }
            book = OBDReadingBook()
            trip = OBDTripTrack()
            live = []
            persist()
            notify()
        }
    }
    @Published var packKWhText: String {
        didSet {
            guard packKWhText != oldValue else { return }
            persist()
            notify()
        }
    }
    @Published var whPerMileText: String {
        didSet {
            guard whPerMileText != oldValue else { return }
            persist()
            notify()
        }
    }

    private let defaults = UserDefaults.standard
    private var central: CBCentralManager?
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var connected: CBPeripheral?
    private var writeCharacteristic: CBCharacteristic?
    private var notifyCharacteristic: CBCharacteristic?
    private var writeType: CBCharacteristicWriteType = .withResponse
    private var pendingServices = 0
    private var buffer = ""
    private var inflight: String?
    private var queue: [String] = []
    private var live: [String] = []
    private var liveIndex = 0
    private var support = OBDSupportMap()
    private var timeout: DispatchWorkItem?
    private var missedReplies = 0
    private var reconnect = OBDReconnectPolicy()
    private var pendingReconnect: DispatchWorkItem?
    /// When the car last answered with a reading, or when polling began.
    private var lastReadingAt: Date?
    private let observers = NSHashTable<AnyObject>.weakObjects()

    private enum Key {
        static let profile = "beckify.drive.profile"
        /// Legacy shared keys from before planning inputs were scoped per vehicle.
        static let pack = "beckify.drive.packKWh"
        static let wh = "beckify.drive.whPerMile"
        static let adapter = "beckify.drive.adapter"

        static func pack(for profile: VehicleProfile) -> String {
            pack(scope: profile.rawValue)
        }

        static func wh(for profile: VehicleProfile) -> String {
            wh(scope: profile.rawValue)
        }

        static func pack(scope: String) -> String {
            "beckify.drive.packKWh.\(scope)"
        }

        static func wh(scope: String) -> String {
            "beckify.drive.whPerMile.\(scope)"
        }
    }

    /// Skip persist while swapping vehicles so one car's typed figures cannot
    /// land on the other car's keys.
    private var isSwitchingProfile = false

    var planning: PlanningInputs {
        PlanningInputs(usableKWh: parse(packKWhText), whPerMile: parse(whPerMileText))
    }

    var presentation: DrivePresentation {
        DrivePresentationBuilder.make(
            profile: profile,
            book: book,
            now: Date(),
            planning: planning,
            trip: trip,
            link: carPlayLink
        )
    }

    override init() {
        let chosen = VehicleSetup.profile(
            stored: defaults.string(forKey: Key.profile),
            selection: VehicleSelectionStore.shared.selection
        )
        let resolved = chosen ?? VehicleSetup.unknownCar
        carIsChosen = chosen != nil
        profile = resolved
        // Leave the fields empty when the driver has not typed a figure for
        // this vehicle. DrivePlanning.effective then applies that vehicle's
        // defaults instead of treating a seeded Bolt 65 kWh as a typed override.
        let storedPlanning = Self.storedPlanning(defaults: defaults, scope: Self.planningScope(profile: resolved), fallbackProfile: resolved, migrateLegacy: true)
        packKWhText = storedPlanning.pack
        whPerMileText = storedPlanning.wh
        super.init()
    }

    /// Starts Bluetooth, or reopens the remembered adapter if the link was lost.
    func activate() {
        if central == nil {
            startCentral()
        } else {
            restoreAdapterIfNeeded()
        }
    }

    private func startCentral() {
        guard central == nil else { return }
        central = CBCentralManager(delegate: self, queue: .main)
    }

    func addObserver(_ observer: OBDSessionObserving) {
        observers.add(observer)
    }

    func removeObserver(_ observer: OBDSessionObserving) {
        observers.remove(observer)
    }

    func startScan() {
        startCentral()
        bluetoothDenied = false
        guard let central else { return }
        guard central.state == .poweredOn else {
            describe(central.state)
            return
        }
        isScanning = true
        if connected == nil {
            linkTitle = "Scanning"
            linkDetail = "Looking for a nearby ELM327-class adapter. Pairing happens here, not in Settings → Bluetooth."
            carPlayLink = "No adapter"
        }
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        notify()
    }

    func stopScan() {
        central?.stopScan()
        isScanning = false
        notify()
    }

    func connect(id: UUID) {
        guard peripherals[id] != nil else { return }
        reconnect.driverConnected()
        open(id: id)
    }

    private func open(id: UUID) {
        guard let central, let peripheral = peripherals[id] else { return }
        stopScan()
        let previous = connected
        resetIO()
        // Leave the old adapter, or its replies would mix with the new one's.
        if let previous, previous.identifier != id {
            central.cancelPeripheralConnection(previous)
        }
        connected = peripheral
        peripheral.delegate = self
        linkTitle = "Connecting"
        linkDetail = peripheral.name ?? "Adapter"
        carPlayLink = "Connecting"
        central.connect(peripheral, options: nil)
        notify()
    }

    func disconnect() {
        reconnect.driverDisconnected()
        let previous = connected
        connected = nil
        if let previous, let central {
            central.cancelPeripheralConnection(previous)
        }
        tearDownIO(message: "Disconnected.", carPlay: "No adapter")
    }

    func select(profile next: VehicleProfile) {
        isSwitchingProfile = true
        carIsChosen = true
        if next != profile {
            profile = next
        }
        let stored = Self.storedPlanning(
            defaults: defaults,
            scope: Self.planningScope(profile: next),
            fallbackProfile: next,
            migrateLegacy: false
        )
        packKWhText = stored.pack
        whPerMileText = stored.wh
        isSwitchingProfile = false
        persist()
        notify()
    }

    private func parse(_ text: String) -> Double? {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        guard !cleaned.isEmpty, let value = Double(cleaned), value.isFinite else { return nil }
        return value
    }

    private func persist() {
        guard !isSwitchingProfile else { return }
        // The stand-in must not be remembered as a choice.
        if carIsChosen { defaults.set(profile.rawValue, forKey: Key.profile) }
        persistPlanning(scope: Self.planningScope(profile: profile))
    }

    private func persistPlanning(scope: String) {
        defaults.set(packKWhText, forKey: Key.pack(scope: scope))
        defaults.set(whPerMileText, forKey: Key.wh(scope: scope))
    }

    /// Catalog / custom selection wins over the OBD profile so two cars that
    /// share `.genericEV` keep separate typed pack and Wh/mi figures.
    private static func planningScope(profile: VehicleProfile) -> String {
        switch VehicleSelectionStore.shared.selection {
        case .catalog(let id):
            return "catalog.\(id)"
        case .custom:
            return "custom"
        case nil:
            return "profile.\(profile.rawValue)"
        }
    }

    /// Per-vehicle typed pack / Wh/mi. Legacy shared keys migrate onto the
    /// vehicle that was selected when they were written, never onto a later car.
    private static func storedPlanning(
        defaults: UserDefaults,
        scope: String,
        fallbackProfile: VehicleProfile,
        migrateLegacy: Bool
    ) -> (pack: String, wh: String) {
        let packKey = Key.pack(scope: scope)
        let whKey = Key.wh(scope: scope)
        if defaults.object(forKey: packKey) != nil || defaults.object(forKey: whKey) != nil {
            return (
                defaults.string(forKey: packKey) ?? "",
                defaults.string(forKey: whKey) ?? ""
            )
        }
        let profilePack = defaults.string(forKey: Key.pack(for: fallbackProfile))
        let profileWh = defaults.string(forKey: Key.wh(for: fallbackProfile))
        if profilePack != nil || profileWh != nil {
            return (profilePack ?? "", profileWh ?? "")
        }
        guard migrateLegacy else { return ("", "") }
        let pack = defaults.string(forKey: Key.pack) ?? ""
        let wh = defaults.string(forKey: Key.wh) ?? ""
        if !pack.isEmpty || !wh.isEmpty {
            defaults.set(pack, forKey: packKey)
            defaults.set(wh, forKey: whKey)
        }
        return (pack, wh)
    }

    private func notify() {
        for case let observer as OBDSessionObserving in observers.allObjects {
            observer.obdSessionDidUpdate()
        }
    }

    private func describe(_ state: CBManagerState) {
        switch state {
        case .unauthorized:
            bluetoothDenied = true
            linkTitle = "Bluetooth not allowed"
            linkDetail = "Beckify Drive needs Bluetooth to talk to the adapter you choose. Readings stay on this phone."
            carPlayLink = "Not allowed"
        case .poweredOff:
            bluetoothDenied = false
            linkTitle = "Bluetooth is off"
            linkDetail = "Turn Bluetooth on to scan for an adapter."
            carPlayLink = "Bluetooth off"
        case .unsupported:
            linkTitle = "Adapters not supported"
            linkDetail = "This device can’t connect to a Bluetooth adapter. Speed and distance still come from GPS."
            carPlayLink = "No adapter"
        default:
            linkTitle = "Waiting for Bluetooth"
            linkDetail = "Bluetooth is starting."
            carPlayLink = "No adapter"
        }
        notify()
    }

    private func beginCommands() {
        support = OBDSupportMap()
        buffer = ""
        inflight = nil
        missedReplies = 0
        lastReadingAt = Date()
        queue = OBDCommandPlan.initialization + OBDCommandPlan.supportQueries
        live = []
        liveIndex = 0
        linkTitle = "Starting adapter"
        linkDetail = "ELM327 setup, then Mode 01. Bolt profiles add the published enhanced requests after that."
        carPlayLink = "Connecting"
        pump()
    }

    private func pump() {
        guard inflight == nil, writeCharacteristic != nil else { return }
        let command: String
        if !queue.isEmpty {
            command = queue.removeFirst()
        } else {
            if live.isEmpty {
                live = OBDCommandPlan.liveCycle(profile: profile, support: support)
                liveIndex = 0
            }
            guard !live.isEmpty else { return }
            command = live[liveIndex % live.count]
            liveIndex += 1
            if linkTitle == "Starting adapter" {
                linkTitle = "Polling"
                linkDetail = "Waiting for the first PID reply. Blank gauges stay blank."
                carPlayLink = "Connecting"
            }
        }
        inflight = command
        write(command + "\r")
        let work = DispatchWorkItem { [weak self] in
            self?.timedOut()
        }
        timeout?.cancel()
        timeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (command == "ATZ" ? 6 : 2.5), execute: work)
    }

    private func write(_ line: String) {
        guard let connected, let writeCharacteristic else { return }
        let payload = Data(line.utf8)
        let limit = max(connected.maximumWriteValueLength(for: writeType), 20)
        var offset = 0
        while offset < payload.count {
            let end = min(offset + limit, payload.count)
            connected.writeValue(payload.subdata(in: offset..<end), for: writeCharacteristic, type: writeType)
            offset = end
        }
    }

    private func timedOut() {
        guard let missed = inflight else { return }
        inflight = nil
        noteTroubleCodes(command: missed, reply: nil)
        missedReplies += 1
        if missedReplies >= 4 {
            linkTitle = "No data"
            linkDetail = "The adapter answered too slowly or the ignition is off. Readings already shown stay until they expire."
            carPlayLink = "No data"
        }
        noteIfCarWentQuiet()
        pump()
        notify()
    }

    /// The adapter can keep answering NO DATA from a powered port long after
    /// the car is off, so "Live" also needs a recent reading.
    private func noteIfCarWentQuiet() {
        guard OBDLinkHealth.isQuiet(lastReadingAt: lastReadingAt, now: Date()), carPlayLink != "No data" else { return }
        linkTitle = "No data"
        linkDetail = "The adapter is connected but the car is not answering. Check that the ignition is on."
        carPlayLink = "No data"
    }

    private func handle(command: String, reply: String) {
        #if DEBUG
        let key = command.uppercased().replacingOccurrences(of: " ", with: "")
        if !key.isEmpty, !key.hasPrefix("AT") {
            rawReplies[key] = RawReply(reply: reply.trimmingCharacters(in: .whitespacesAndNewlines), at: Date())
        }
        #endif
        noteTroubleCodes(command: command, reply: reply)
        switch OBDDecode.interpret(command: command, reply: reply) {
        case .adapter:
            missedReplies = 0
        case .fault:
            noteIfCarWentQuiet()
        case .support(let block, let data):
            missedReplies = 0
            support.record(block: block, data: data)
        case .readings(let values):
            missedReplies = 0
            if !carPlayLink.hasPrefix("Live") {
                linkTitle = "Live"
                linkDetail = "On-device. A blank gauge was not read from the car."
                carPlayLink = "Live · \(profile.title)"
                reconnect.wentLive()
            }
            let stamp = Date()
            lastReadingAt = stamp
            for (key, value) in values {
                book.write(key, value: value, at: stamp)
                if key == .speedKph {
                    trip.add(speedKph: value, at: stamp)
                }
            }
        case .ignored:
            noteIfCarWentQuiet()
        }
        notify()
    }

    private func finishDiscovery() {
        guard let connected else { return }
        let all = connected.services?.flatMap { $0.characteristics ?? [] } ?? []
        let chosen = Self.chooseChannels(all)
        writeCharacteristic = chosen.write
        notifyCharacteristic = chosen.notify
        writeType = chosen.writeType
        guard let notifyCharacteristic, writeCharacteristic != nil else {
            linkTitle = "Not a serial adapter"
            linkDetail = "Connected, but no write and notify characteristic was found. Try another ELM327 BLE dongle."
            carPlayLink = "No adapter"
            notify()
            return
        }
        connected.setNotifyValue(true, for: notifyCharacteristic)
    }

    static func chooseChannels(_ characteristics: [CBCharacteristic]) -> (write: CBCharacteristic?, notify: CBCharacteristic?, writeType: CBCharacteristicWriteType) {
        let ranked = characteristics.sorted { lhs, rhs in
            score(lhs) > score(rhs)
        }
        let both = ranked.first { channel in
            let props = channel.properties
            let canWrite = props.contains(.write) || props.contains(.writeWithoutResponse)
            let canNotify = props.contains(.notify) || props.contains(.indicate)
            return canWrite && canNotify
        }
        if let both {
            let writeType: CBCharacteristicWriteType = both.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
            return (both, both, writeType)
        }
        let write = ranked.first { $0.properties.contains(.write) || $0.properties.contains(.writeWithoutResponse) }
        let notify = ranked.first { $0.properties.contains(.notify) || $0.properties.contains(.indicate) }
        let writeType: CBCharacteristicWriteType = write?.properties.contains(.writeWithoutResponse) == true ? .withoutResponse : .withResponse
        return (write, notify, writeType)
    }

    private static func score(_ characteristic: CBCharacteristic) -> Int {
        let uuid = characteristic.uuid.uuidString.uppercased()
        var score = 0
        if uuid.contains("FFE1") || uuid.contains("FFF1") || uuid.hasSuffix("6E400003") || uuid.hasSuffix("6E400002") {
            score += 5
        }
        if characteristic.properties.contains(.notify) { score += 2 }
        if characteristic.properties.contains(.writeWithoutResponse) { score += 2 }
        if characteristic.properties.contains(.write) { score += 1 }
        return score
    }

    private func tearDownIO(message: String, carPlay: String) {
        releaseInvalidatedAdapter()
        linkTitle = "No adapter"
        linkDetail = message
        carPlayLink = carPlay
        notify()
    }

    /// Core Bluetooth invalidates every peripheral when the radio goes off.
    /// Holding on to the old one kept `restoreAdapterIfNeeded` from
    /// reconnecting when Bluetooth came back.
    private func releaseInvalidatedAdapter() {
        resetIO()
        connected = nil
    }

    private func resetIO() {
        pendingReconnect?.cancel()
        pendingReconnect = nil
        timeout?.cancel()
        inflight = nil
        queue = []
        live = []
        buffer = ""
        troubleCheck = .notAsked
        pendingServices = 0
        writeCharacteristic = nil
        notifyCharacteristic = nil
    }

    private func isCurrent(_ peripheral: CBPeripheral) -> Bool {
        connected?.identifier == peripheral.identifier
    }

    /// Reopens the link after a drop the driver did not ask for.
    private func reconnectAfterDrop(_ peripheral: CBPeripheral, message: String) {
        resetIO()
        guard let delay = reconnect.delayAfterDrop() else {
            tearDownIO(message: message, carPlay: "No adapter")
            return
        }
        linkTitle = "Reconnecting"
        linkDetail = message + " Trying again."
        carPlayLink = "Connecting"
        let work = DispatchWorkItem { [weak self] in
            guard let self, let central = self.central, central.state == .poweredOn, self.isCurrent(peripheral) else { return }
            central.connect(peripheral, options: nil)
        }
        pendingReconnect = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
        notify()
    }

    private func rememberAdapter(_ id: UUID) {
        defaults.set(id.uuidString, forKey: Key.adapter)
    }

    private func restoreAdapterIfNeeded() {
        guard connected == nil, reconnect.allowsRestore, let central, central.state == .poweredOn else { return }
        guard let raw = defaults.string(forKey: Key.adapter), let id = UUID(uuidString: raw) else { return }
        let found = central.retrievePeripherals(withIdentifiers: [id])
        guard let peripheral = found.first else { return }
        peripherals[peripheral.identifier] = peripheral
        open(id: peripheral.identifier)
    }
}

extension OBDBluetoothSession: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            bluetoothDenied = false
            if connected == nil && !isScanning {
                linkTitle = "No adapter"
                linkDetail = "Scan for an ELM327-class Bluetooth LE adapter. Nothing is uploaded."
                carPlayLink = "No adapter"
            }
            restoreAdapterIfNeeded()
        default:
            stopScan()
            releaseInvalidatedAdapter()
            describe(central.state)
        }
        notify()
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        peripherals[peripheral.identifier] = peripheral
        let services = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID])?.map(\.uuidString) ?? []
        let name = peripheral.name ?? advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let displayName = (name?.isEmpty == false) ? (name ?? "Unnamed") : "Unnamed"
        let row = DriveAdapter(
            id: peripheral.identifier,
            name: displayName,
            rssi: RSSI.intValue,
            likely: OBDAdapterHint.looksLikeOBD(name: name, serviceUUIDs: services)
        )
        var next = adapters.filter { $0.id != row.id }
        next.append(row)
        next.sort { lhs, rhs in
            if lhs.likely != rhs.likely { return lhs.likely && !rhs.likely }
            return lhs.rssi > rhs.rssi
        }
        adapters = next
        notify()
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard isCurrent(peripheral) else {
            central.cancelPeripheralConnection(peripheral)
            return
        }
        rememberAdapter(peripheral.identifier)
        peripheral.delegate = self
        linkTitle = "Connected"
        linkDetail = "Discovering the serial characteristic."
        carPlayLink = "Connecting"
        peripheral.discoverServices(nil)
        notify()
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        guard isCurrent(peripheral) else { return }
        reconnectAfterDrop(peripheral, message: "Could not connect\(error.map { ": \($0.localizedDescription)" } ?? ".").")
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        // With the radio off there is nothing to retry; the reconnect happens
        // in `centralManagerDidUpdateState` when it comes back on.
        guard central.state == .poweredOn else {
            releaseInvalidatedAdapter()
            return
        }
        // An adapter we already left, or the driver's own disconnect.
        guard isCurrent(peripheral) else { return }
        reconnectAfterDrop(peripheral, message: "The adapter dropped the connection.")
    }
}

extension OBDBluetoothSession: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard isCurrent(peripheral) else { return }
        let services = peripheral.services ?? []
        guard error == nil, !services.isEmpty else {
            linkTitle = "No services"
            linkDetail = "The peripheral did not publish a GATT service."
            carPlayLink = "No adapter"
            notify()
            return
        }
        pendingServices = services.count
        for service in services {
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard isCurrent(peripheral) else { return }
        pendingServices = max(0, pendingServices - 1)
        if pendingServices == 0 {
            finishDiscovery()
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard isCurrent(peripheral), characteristic.uuid == notifyCharacteristic?.uuid else { return }
        if error != nil || !characteristic.isNotifying {
            linkTitle = "Notify failed"
            linkDetail = "The adapter refused notifications, so replies cannot be read."
            carPlayLink = "No data"
            notify()
            return
        }
        beginCommands()
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard isCurrent(peripheral), error == nil, let data = characteristic.value else { return }
        let chunk = String(decoding: data, as: UTF8.self)
        let command = inflight ?? ""
        // An answer that arrives after its own timeout belongs to the request
        // before this one. Drop it and keep waiting for ours.
        let replies = ELMReassembler.replies(in: &buffer, appending: chunk)
            .filter { !OBDDecode.isLateReply($0, for: command) }
        guard !replies.isEmpty else { return }
        timeout?.cancel()
        inflight = nil
        for reply in replies {
            handle(command: command, reply: reply)
        }
        pump()
    }
}
