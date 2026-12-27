import BeckifyMath
import Foundation

/// Trip-scoped estimators, fed once a second from measured values.
struct DriveInsights {
    var efficiency = EfficiencyTracker()
    /// GPS-only distance: the "true efficiency" denominator and the grade baseline.
    var gpsTrip = DriveTripStats()
    var regen = RegenScoreTracker()
    var energy = TripEnergyLedger()
    /// Driving smoothness from phone G, speed and pedal. Runs on every layout.
    var skill = DriveSkillTracker()
    /// Standstill-to-60 mph timer, fed by the best speed (OBD or GPS).
    var zeroToSixty = ZeroToSixtyTimer()

    init(spec: VehicleSpec? = .bolt) {
        let spec = spec ?? .bolt
        regen = RegenScoreTracker(massKg: spec.massKg, packVolts: spec.nominalPackVolts)
        energy = TripEnergyLedger(massKg: spec.massKg, packVolts: spec.nominalPackVolts)
    }
    var grade = GradeEstimator()
    var gradeSource: AltitudeSource?
    /// Session peaks, for steady gauge scales.
    var peakPowerKW = 0.0
    var peakTorqueNm = 0.0
}

enum AltitudeSource: String {
    case barometer = "barometer"
    case gps = "GPS altitude"
}

/// View state for the dashboard and the CarPlay screen. Reads
/// `OBDBluetoothSession` through its observer protocol and never changes how
/// the session polls.
///
/// One shared instance runs while the phone screen or CarPlay is showing, so
/// the trip and every estimator keep going with the phone locked in a mount.
final class DashboardModel: ObservableObject, OBDSessionObserving {
    static let shared = DashboardModel()

    /// Who is showing the dashboard's data right now.
    enum Client: Hashable {
        case phone
        /// The Map tab. A distinct identity from the dashboard's `.phone`:
        /// attach/detach are identity-keyed, and a tab switch can run the
        /// incoming surface's onAppear before the outgoing one's
        /// onDisappear, so sharing one identity would let the outgoing
        /// surface detach the session out from under the visible one.
        case phoneMap
        /// An active route. Held for the length of the guidance, so changing
        /// tabs or locking the phone does not stop the fixes it runs on.
        case guidance
        case carPlay
        /// The CarPlay Dashboard card is its own scene. Sharing `.carPlay`
        /// let whichever scene closed first stop the sensors under the other.
        case carPlayDashboard
    }

    @Published private(set) var profile: VehicleProfile
    /// False on a new install, until the driver says which car this is.
    @Published private(set) var carIsChosen = true
    @Published private(set) var book: OBDReadingBook
    @Published private(set) var linkTitle: String
    @Published private(set) var linkDetail: String
    @Published private(set) var carPlayLink: String
    @Published private(set) var isScanning: Bool
    @Published private(set) var planning: PlanningInputs
    /// Planning defaults from the driver's selected vehicle (catalog or
    /// custom), gated on the active profile in `pull()` — see
    /// `VehicleSelectionStore.planningDefaults(matching:)`.
    @Published private(set) var vehicleDefaults: DrivePlanning.Defaults?
    /// The chosen vehicle's range on a full tank, miles; nil without a tank.
    @Published private(set) var fullTankMiles: Double?
    @Published private(set) var now: Date
    @Published private(set) var trip = DriveTripStats()
    @Published private(set) var journal = DriveTripJournal()
    @Published private(set) var tripSource: SpeedSource?
    @Published private(set) var histories: [OBDReading: SparklineBuffer] = [:]
    @Published private(set) var insights = DriveInsights()
    @Published private(set) var capacityLog: CapacityLog
    #if DEBUG
    @Published private(set) var rawReplies: [String: OBDBluetoothSession.RawReply] = [:]
    #endif

    enum SpeedSource: String {
        case obd = "OBD"
        case gps = "GPS"
    }

    /// Nil in previews: nothing is scanned or polled.
    let session: OBDBluetoothSession?
    let sensors: PhoneSensorStore
    let weather: WeatherService
    let cabinAir: CabinAirService
    private let defaults: UserDefaults?
    private var timer: Timer?
    private var lastStamp: [OBDReading: Date] = [:]
    private var observing = false
    private var clients = Set<Client>()

    private static let journalKey = "beckify.drive.tripJournal.v1"
    private static let capacityKey = "beckify.drive.capacityLog"
    private static let learnedKey = "beckify.drive.learnedEconomy.v1"

    /// How much each car really uses, by car.
    @Published private(set) var learned: [String: LearnedEconomy] = [:]
    private var meter: (car: String, consumption: ConsumptionMeter)?

    init(
        session: OBDBluetoothSession = .shared,
        sensors: PhoneSensorStore = PhoneSensorStore(),
        weather: WeatherService = WeatherService(),
        cabinAir: CabinAirService = CabinAirService(),
        defaults: UserDefaults = .standard
    ) {
        self.session = session
        self.sensors = sensors
        self.weather = weather
        self.cabinAir = cabinAir
        self.defaults = defaults
        // Samples are stamped when they arrive; keep `now` current so a fresh
        // reply never reads as a future timestamp (which freshness rejects).
        now = Date()
        profile = session.profile
        carIsChosen = session.carIsChosen
        book = session.book
        linkTitle = session.linkTitle
        linkDetail = session.linkDetail
        carPlayLink = session.carPlayLink
        isScanning = session.isScanning
        planning = session.planning
        vehicleDefaults = VehicleSelectionStore.shared.planningDefaults(matching: session.profile)
        fullTankMiles = VehicleSelectionStore.shared.fuelRangeMiles(matching: session.profile)
        journal = DriveTripJournal(data: defaults.data(forKey: Self.journalKey))
        capacityLog = CapacityLog.decoded(from: defaults.data(forKey: Self.capacityKey))
        learned = defaults.data(forKey: Self.learnedKey)
            .flatMap { try? JSONDecoder().decode([String: LearnedEconomy].self, from: $0) } ?? [:]
        now = Date()
    }

    /// Preview / fixture model. `now` is frozen so freshness ages stay put.
    init(
        preview profile: VehicleProfile,
        book: OBDReadingBook,
        histories: [OBDReading: SparklineBuffer],
        linkTitle: String,
        linkDetail: String,
        carPlayLink: String,
        planning: PlanningInputs,
        trip: DriveTripStats,
        tripSource: SpeedSource?,
        insights: DriveInsights = DriveInsights(),
        capacityLog: CapacityLog = CapacityLog(),
        sensors: PhoneSensorStore,
        weather: WeatherService = WeatherService(preview: nil),
        cabinAir: CabinAirService = CabinAirService(preview: nil),
        now: Date
    ) {
        session = nil
        defaults = nil
        self.sensors = sensors
        self.weather = weather
        self.cabinAir = cabinAir
        self.profile = profile
        self.book = book
        self.histories = histories
        self.linkTitle = linkTitle
        self.linkDetail = linkDetail
        self.carPlayLink = carPlayLink
        isScanning = false
        self.planning = planning
        self.trip = trip
        self.tripSource = tripSource
        self.insights = insights
        self.capacityLog = capacityLog
        self.now = now
    }

    // MARK: Lifecycle

    /// Starts sensors and the 1 s tick on the first client; stops on the last.
    func attach(_ client: Client) {
        clients.insert(client)
        start()
    }

    func detach(_ client: Client) {
        clients.remove(client)
        if clients.isEmpty {
            stop()
        }
    }

    private func start() {
        guard let session else { return }
        if !observing {
            session.addObserver(self)
            observing = true
        }
        session.activate()
        now = Date()
        pull()
        sensors.start()
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            self?.tick()
        }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func stop() {
        // Even a short pause must not be integrated as a valid speed interval.
        if timer != nil {
            let pause = Date()
            trip.add(speedKph: nil, at: pause)
            tripSource = nil
            insights.gpsTrip.add(speedKph: nil, at: pause)
        }
        timer?.invalidate()
        timer = nil
        sensors.stop()
    }

    /// Catalog / custom selection can change while the OBD profile stays
    /// the same (Mach-E → Leaf). Refresh planning defaults immediately.
    func refreshVehicleSelection() {
        if let session {
            planning = session.planning
            profile = session.profile
            carIsChosen = session.carIsChosen
        }
        vehicleDefaults = VehicleSelectionStore.shared.planningDefaults(matching: profile)
        fullTankMiles = VehicleSelectionStore.shared.fuelRangeMiles(matching: profile)
    }

    /// Makes `selection` the car being driven, from the phone or CarPlay: the
    /// saved choice, the OBD profile and the figures behind range and economy
    /// change together.
    func choose(_ selection: VehicleSelection) {
        VehicleSelectionStore.shared.select(selection)
        session?.select(profile: selection.obdProfile)
        refreshVehicleSelection()
    }

    /// The chosen car's tank and mpg, for gallons left and used. Nil in
    /// previews, and for a car that isn't always driving on fuel.
    var tankGallons: Double? { chosenCar?.tankGallons }
    var drivingMPG: Double? { chosenCar?.drivingMPG }

    private var chosenCar: VehicleSelection? {
        session == nil ? nil : VehicleSelectionStore.shared.selection(matching: profile)
    }

    /// The car as the phone names it: the chosen model, unless the adapter
    /// sheet has since switched to a different kind of car. Nil before a choice.
    var carName: String? {
        guard carIsChosen else { return nil }
        return chosenCar?.displayName ?? profile.title
    }

    func obdSessionDidUpdate() {
        pull()
    }

    func tripSummary(name: String = "") -> DriveTripSummary? {
        var summary = trip.review.summary(name: name)
        summary?.driverScore = insights.skill.rideScore
        return summary
    }

    func saveTrip(name: String) -> DriveTripSummary? {
        guard let summary = tripSummary(name: name) else { return nil }
        var updated = journal
        guard updated.save(summary), storeJournal(updated) else { return nil }
        resetTrip()
        return summary
    }

    func deleteTrip(_ id: DriveTripSummary.ID) -> Bool {
        var updated = journal
        updated.remove(id)
        return storeJournal(updated)
    }

    private func storeJournal(_ updated: DriveTripJournal) -> Bool {
        guard let data = try? updated.encoded() else { return false }
        defaults?.set(data, forKey: Self.journalKey)
        journal = updated
        return true
    }

    func resetTrip() {
        trip.reset()
        tripSource = nil
        insights = DriveInsights(spec: profile.spec)
        sensors.gForce.clear()
    }

    // MARK: Measured reads

    var layout: DriveLayout {
        profile.dashboardLayout
    }

    /// Constants behind the estimates. Nil for profiles without a published PID set.
    var spec: VehicleSpec? {
        profile.spec
    }

    var isLive: Bool {
        carPlayLink.hasPrefix("Live")
    }

    var isConnecting: Bool {
        isScanning || ["Connecting", "Connected", "Starting adapter", "Polling", "Reconnecting", "Scanning"].contains(linkTitle)
    }

    func value(_ reading: OBDReading) -> DriveValue {
        DriveValue.read(reading, from: book, now: now)
    }

    func history(_ reading: OBDReading) -> [SparklineBuffer.Point] {
        histories[reading]?.points(now: now) ?? []
    }

    /// Prefer a fresh speed. Only the hero can label a stale fallback.
    var liveSpeed: (kph: Double, source: SpeedSource)? {
        if let kph = liveValue(.speedKph) { return (kph, .obd) }
        if let gps = gpsSpeed, gps.freshness == .live, let kph = gps.value { return (kph, .gps) }
        return nil
    }

    // Location publishes between ticks. A fix newer than the last tick is
    // already usable. Keep preview dates frozen.
    private var fixClock: Date { session == nil ? now : Date() }

    var hasLiveFix: Bool {
        guard sensors.locationAccess == .allowed, let at = sensors.lastLocationAt else { return false }
        return (0...DriveFreshness.staleAfter).contains(fixClock.timeIntervalSince(at))
    }

    var heroSpeed: (kph: Double, source: SpeedSource, freshness: DriveFreshness)? {
        if let liveSpeed { return (liveSpeed.kph, liveSpeed.source, .live) }
        let obd = value(.speedKph)
        if let kph = obd.value {
            return (kph, .obd, obd.freshness)
        }
        if let gps = gpsSpeed, let kph = gps.value {
            return (kph, .gps, gps.freshness)
        }
        return nil
    }

    var gpsSpeed: DriveValue? {
        guard sensors.locationAccess == .allowed, let kph = sensors.gpsSpeedKph, let at = sensors.lastLocationAt else { return nil }
        let freshness = DriveFreshness.evaluate(sample: OBDSample(value: kph, at: at), now: fixClock, validRange: 0...400)
        return DriveValue(value: kph, freshness: freshness)
    }

    // MARK: CarPlay

    /// Regen, efficiency, and weather range rows for CarPlay.
    func carPlayExtras(units: DriveUnitPreference) -> DriveCarPlayExtras {
        guard layout == .ev else { return .unknown }
        return DriveCarPlayExtras.make(
            flow: flow,
            powerKW: powerKW,
            whPerMile: tripWhPerMile,
            weatherRangeMiles: weatherAdjustment?.adjustedMiles,
            units: units
        )
    }

    // MARK: Estimates (Bolt profiles only: they need HV current and the 350 V assumption)

    /// Pack power, kW. + drive, − regen. Nil on generic profiles.
    var powerKW: Double? {
        guard layout == .ev else { return nil }
        guard let spec else { return nil }
        return DriveEstimates.packPowerKW(amps: value(.hvCurrentAmps).value, volts: spec.nominalPackVolts)
    }

    var flow: HVFlowState? {
        guard layout == .ev else { return nil }
        return HVFlowState.from(amps: value(.hvCurrentAmps).value)
    }

    /// Wheel torque, N·m, from pack power and OBD speed.
    var torqueNm: Double? {
        DriveEstimates.wheelTorqueNm(
            powerKW: powerKW,
            speedKph: value(.speedKph).value,
            radiusMeters: spec?.wheelRadiusMeters ?? DriveEstimates.boltWheelRadiusMeters
        )
    }

    /// Pack size: typed, else the selected vehicle's figure, else the
    /// profile's published figure (Bolt: 65 kWh).
    /// Nil until the car has reported its capacity at least once.
    var batteryReport: BatteryReport? {
        BatteryReport(
            log: capacityLog,
            // The car being driven: the list can still hold another one.
            vehicle: carName ?? profile.title,
            // Published, not typed: a typed size may already allow for wear.
            publishedKWh: vehicleDefaults?.usableKWh ?? DrivePlanning.defaults(for: profile)?.usableKWh,
            nominalVolts: (spec ?? .bolt).nominalPackVolts
        )
    }

    var effectivePackKWh: Double? {
        planning.usableKWh ?? vehicleDefaults?.usableKWh ?? DrivePlanning.defaults(for: profile)?.usableKWh
    }

    /// This trip's Wh/mi, an estimate: displayed-charge burn over distance once
    /// there is enough of both, else nominal-volt pack energy over at least a mile.
    var tripWhPerMile: Double? {
        if let wh = insights.efficiency.whPerMile(packKWh: effectivePackKWh) { return wh }
        let miles = trip.distanceKilometers / DriveUnitPreference.kmPerMile
        let energy = insights.energy
        guard miles >= 1, !energy.isEmpty, energy.netKWh > 0 else { return nil }
        return energy.netKWh * 1_000 / miles
    }

    /// Typed pack and Wh/mi, else this trip's Wh/mi, else the selected
    /// vehicle's published defaults, else the profile defaults.
    var effectivePlanning: DrivePlanning.Effective {
        DrivePlanning.effective(
            typed: planning,
            profile: profile,
            vehicleDefaults: vehicleDefaults,
            measuredWhPerMile: tripWhPerMile
        )
    }

    // MARK: Route economy

    /// The figures a route estimate uses: typed ones, else what this car has
    /// shown it really uses, else this trip's or the published ones.
    var routeEconomy: RouteEfficiency.Economy? {
        guard carIsChosen else { return nil }
        let weather = RangeWeatherModel.temperatureFraction(celsius: weatherCelsius)
        if let published = learnablePublishedEconomy, let factor = learnedForCar?.factor(for: published) {
            return published.scaled(by: factor).adjusted(rangeChange: weather)
        }
        let planning = effectivePlanning
        return RouteEfficiency.economy(for: chosenCar, wattHoursPerMile: planning.inputs.whPerMile, layout: layout)
            // A typed or measured figure already includes the weather.
            .adjusted(rangeChange: planning.whPerMileUsesDefaults ? weather : nil)
    }

    /// "Tuned to your driving: 8% more than published", once it is.
    var learnedSummary: String? {
        learnablePublishedEconomy.flatMap { learnedForCar?.summary(for: $0) }
    }

    func forgetLearnedEconomy() {
        learned = [:]
        meter = nil
        defaults?.removeObject(forKey: Self.learnedKey)
    }

    private var learnedForCar: LearnedEconomy? { carKey.flatMap { learned[$0] } }

    private var carKey: String? {
        guard session != nil, carIsChosen else { return nil }
        if case .catalog(let id)? = chosenCar { return id }
        return chosenCar == nil ? "profile.\(profile.rawValue)" : nil
    }

    /// The car's published figure. Nil when the driver typed their own, which
    /// is never second-guessed.
    private var learnablePublishedEconomy: RouteEfficiency.Economy? {
        if case .custom? = chosenCar { return nil }
        guard carIsChosen, !(planning.whPerMile.map { $0 >= 50 && $0 <= 2000 } ?? false) else { return nil }
        return RouteEfficiency.economy(
            for: chosenCar,
            wattHoursPerMile: vehicleDefaults?.whPerMile ?? DrivePlanning.defaults(for: profile)?.whPerMile,
            layout: layout
        )
    }

    private func learn(speedKph: Double?) {
        guard let carKey, let published = learnablePublishedEconomy else { return }
        let isElectric = published.wattHoursPerMile != nil
        guard let full = isElectric ? effectivePlanning.inputs.usableKWh : tankGallons else { return }
        if meter?.car != carKey { meter = (carKey, ConsumptionMeter(minimumDrop: isElectric ? 5 : 10)) }
        let level = liveValue(isElectric ? .displayedSocPercent : .fuelLevelPercent)
        guard let sample = meter?.consumption.add(percent: level, speedKph: speedKph, at: now) else { return }
        var updated = learned[carKey] ?? LearnedEconomy()
        updated.add(sample, fullAmount: full, published: published,
                    rangeChange: RangeWeatherModel.temperatureFraction(celsius: weatherCelsius))
        learned[carKey] = updated
        defaults?.set(try? JSONEncoder().encode(learned), forKey: Self.learnedKey)
    }

    /// Planning range in miles. Needs displayed charge actually read; pack size and
    /// Wh/mi are typed, measured this trip, or the profile's published defaults.
    var planningRangeMiles: Double? {
        let inputs = effectivePlanning.inputs
        return DrivePlanning.rangeMiles(
            socPercent: value(.displayedSocPercent).value,
            usableKWh: inputs.usableKWh,
            whPerMile: inputs.whPerMile
        )
    }

    /// Miles left on fuel, from the car's fuel level and the chosen vehicle's
    /// published tank size and mpg.
    var fuelRangeMiles: Double? {
        DrivePlanning.fuelRangeMiles(fuelPercent: value(.fuelLevelPercent).value, fullTankMiles: fullTankMiles)
    }

    /// Range if this trip's measured efficiency holds, against the planning figure.
    /// The baseline is the typed figure (if valid), the chosen vehicle's or the profile default, never the
    /// measured one, so the band still shows before anything is typed.
    var rangeBandMiles: (low: Double, high: Double)? {
        let typedWh = planning.whPerMile.flatMap { $0 >= 50 && $0 <= 2000 ? $0 : nil }
        let baselineWh = typedWh ?? vehicleDefaults?.whPerMile ?? DrivePlanning.defaults(for: profile)?.whPerMile
        return DrivePlanning.rangeBandMiles(
            socPercent: value(.displayedSocPercent).value,
            usableKWh: effectivePackKWh,
            planningWh: baselineWh,
            measuredWh: tripWhPerMile
        )
    }

    /// Weather used for range, only while fresh enough.
    var usableWeather: OpenMeteoCurrent? {
        guard let current = weather.current, current.isUsable(now: now) else { return nil }
        return current
    }

    /// Outside temperature for the range adjustment: fresh weather, else the
    /// car's own outside-air sensor, so it works with no GPS fix or network.
    var weatherCelsius: Double? {
        usableWeather?.temperatureC ?? liveValue(.ambientC)
    }

    /// True when the adjustment has a temperature term but no wind term,
    /// because there is no fresh weather.
    var weatherAdjustmentIsTempOnly: Bool {
        usableWeather == nil && weatherAdjustment != nil
    }

    /// Why the weather range can't be computed, for the CarPlay tile. Nil when it can.
    var weatherRangeHint: String? {
        guard layout == .ev, weatherAdjustment == nil else { return nil }
        if planningRangeMiles == nil { return "Needs charge" }
        switch sensors.locationAccess {
        case .notAsked: return "Allow location"
        case .denied: return "Location off"
        case .unavailable: return "No location"
        case .allowed: break
        }
        if weather.status == .failed { return "Offline" }
        return sensors.weatherPoint(now: now) == nil ? "Waiting for GPS" : "Loading"
    }

    var weatherAdjustment: RangeWeatherModel.Adjustment? {
        let weather = usableWeather
        let headwind = weather.flatMap {
            RangeWeatherModel.headwindMps(
                windSpeedMps: $0.windSpeedMps,
                windFromDegrees: $0.windFromDegrees,
                courseDegrees: sensors.courseDegrees
            )
        }
        return RangeWeatherModel.adjust(
            baseMiles: planningRangeMiles,
            celsius: weatherCelsius,
            speedKph: liveSpeed?.kph,
            headwindMps: headwind,
            spec: spec ?? .bolt
        )
    }

    var preconditionAdvice: PreconditionCoach.Advice {
        PreconditionCoach.advice(
            packC: value(.packTempC).value,
            trendPerMinute: TrendMath.slopePerMinute(history(.packTempC))
        )
    }

    // MARK: Private

    private func update<Value: Equatable>(_ path: ReferenceWritableKeyPath<DashboardModel, Value>, _ value: Value) {
        if self[keyPath: path] != value { self[keyPath: path] = value }
    }

    private func pull() {
        guard let session else { return }
        if session.profile != profile {
            histories = [:]
            lastStamp = [:]
            trip.reset()
            tripSource = nil
            insights = DriveInsights(spec: session.profile.spec)
        }
        // This runs for every adapter reply, several times a second. Assign only
        // what changed so an unchanged reply does not redraw every card.
        update(\.profile, session.profile)
        update(\.carIsChosen, session.carIsChosen)
        if session.book != book {
            // Samples are stamped when they arrive; keep `now` current so a fresh
            // reply never reads as a future timestamp (which freshness rejects).
            now = Date()
            book = session.book
        }
        update(\.linkTitle, session.linkTitle)
        update(\.linkDetail, session.linkDetail)
        update(\.carPlayLink, session.carPlayLink)
        update(\.isScanning, session.isScanning)
        update(\.planning, session.planning)
        update(\.vehicleDefaults, VehicleSelectionStore.shared.planningDefaults(matching: session.profile))
        update(\.fullTankMiles, VehicleSelectionStore.shared.fuelRangeMiles(matching: session.profile))
        #if DEBUG
        update(\.rawReplies, session.rawReplies)
        #endif
        var next = histories
        for reading in OBDReading.allCases {
            guard let sample = book.sample(reading), sample.at != lastStamp[reading] else { continue }
            lastStamp[reading] = sample.at
            var buffer = next[reading] ?? SparklineBuffer()
            buffer.append(sample.value, at: sample.at)
            next[reading] = buffer
        }
        update(\.histories, next)
        // Peaks follow PID replies so the hero gauges rescale as soon as a value lands.
        var updated = insights
        if let powerKW { updated.peakPowerKW = max(updated.peakPowerKW, abs(powerKW)) }
        if let torqueNm { updated.peakTorqueNm = max(updated.peakTorqueNm, abs(torqueNm)) }
        if updated.peakPowerKW != insights.peakPowerKW || updated.peakTorqueNm != insights.peakTorqueNm {
            insights = updated
        }
    }

    private func tick() {
        now = Date()
        let obd = value(.speedKph)
        let gps = gpsSpeed
        let speed = self.liveSpeed
        trip.add(speedKph: speed?.kph, at: now)
        tripSource = speed?.source

        var next = insights
        next.zeroToSixty.add(speedKph: speed?.kph, at: now)
        next.gpsTrip.add(speedKph: gps?.freshness == .live ? gps?.value : nil, at: now)
        let gpsMiles = next.gpsTrip.distanceKilometers / DriveUnitPreference.kmPerMile

        let liveSoc = liveValue(.displayedSocPercent)
        let liveAmps = liveValue(.hvCurrentAmps)
        let obdSpeed = obd.freshness == .live ? obd.value : nil
        if layout == .ev {
            next.efficiency.update(socPercent: liveSoc, gpsMiles: gpsMiles)
            next.regen.add(speedKph: obdSpeed, amps: liveAmps, at: now)
        }

        // Barometric relative altitude is steadier than GPS; never mix the two in one window.
        let source: AltitudeSource?
        let altitude: Double?
        if let relative = sensors.relativeAltitudeMeters {
            source = .barometer
            altitude = relative
        } else if hasLiveFix, let gpsAltitude = sensors.altitudeMeters {
            source = .gps
            altitude = gpsAltitude
        } else {
            source = nil
            altitude = nil
        }
        if source != next.gradeSource {
            next.grade.reset()
            next.gradeSource = source
        }
        next.grade.add(distanceMeters: next.gpsTrip.distanceKilometers * 1_000, altitudeMeters: altitude)
        if layout == .ev {
            next.energy.add(amps: liveAmps, speedKph: speed?.kph, altitudeMeters: altitude, at: now)
        }
        // Phone G peaks since the last tick plus speed and pedal from the car.
        // With no aligned G the tracker falls back to the change in speed.
        next.skill.add(
            window: sensors.gForce.takeWindow(),
            speedKph: speed?.kph,
            throttlePercent: liveValue(.acceleratorPercent) ?? liveValue(.throttlePercent),
            at: now
        )
        insights = next
        learn(speedKph: speed?.kph)

        if layout == .ev, let ah = liveValue(.capacityAh) {
            var log = capacityLog
            log.record(ampHours: ah, at: now)
            if log != capacityLog {
                capacityLog = log
                defaults?.set(log.encoded(), forKey: Self.capacityKey)
            }
        }

        if layout == .ev, let point = sensors.weatherPoint(now: now) {
            weather.refreshIfNeeded(at: point, now: now)
        }
        cabinAir.tick(
            now: now, speedKph: speed?.kph, point: sensors.weatherPoint(now: now),
            outsideC: liveValue(.ambientC) ?? usableWeather?.temperatureC,
            unit: DashboardPreferences.shared.units.temperature
        )
    }

    /// A reading from the car now, or nil once it is stale.
    func liveReading(_ reading: OBDReading) -> Double? { liveValue(reading) }

    /// Power out of the pack now, kW. Below zero is charging it.
    var livePackKW: Double? {
        guard layout == .ev, let spec = profile.spec, let amps = liveValue(.hvCurrentAmps) else { return nil }
        return DriveEstimates.packPowerKW(amps: amps, volts: spec.nominalPackVolts)
    }

    private func liveValue(_ reading: OBDReading) -> Double? {
        let current = value(reading)
        return current.freshness == .live ? current.value : nil
    }
}
