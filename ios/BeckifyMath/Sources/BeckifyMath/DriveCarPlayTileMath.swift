import Foundation

// MARK: - CarPlay gauge tiles
//
// Driving-task apps may not draw their own CarPlay screens; they fill Apple's
// templates. The tiles below are the data behind the image cards on the
// CarPlay list template: the app draws each tile in the phone dashboard's
// style and hands CarPlay the picture plus a short title and note.
// Values never drawn without a reading: a missing value is "—" with no gauge.

/// One gauge tile on the CarPlay screen.
public struct DriveCarPlayTile: Equatable, Sendable, Identifiable {
    public enum Kind: String, Sendable, CaseIterable {
        case charge
        case power
        case flow
        case speed
        case range
        case weatherRange
        case efficiency
        case packTemp
        case rpm
        case coolant
        case fuel
        case moduleVolts
        case ambient
        /// Driving smoothness score, from phone G, speed and pedal.
        case skill
        /// Minutes saved per 100 by going +10 faster. Fill is high when
        /// more time is still on the table. (Named `returns` in the #550
        /// salvage; renamed to the rebuild's `diminishingReturn` in the
        /// #552 rebase so there is one kind for the one gauge.)
        case diminishingReturn
        /// Minutes to cover 100 distance units at the current speed.
        case pace
        /// Road grade from barometer or GPS altitude.
        case grade
        /// Combined phone G, lined up to the car.
        case gForce
        /// Phone-first kinds (rebuild, Dec 20, 2026): GPS/IMU-derived, no OBD.
        /// GPS trip distance with its average and top speed.
        case trip
        /// Compass heading from GPS course.
        case heading
        /// GPS or barometric altitude.
        case altitude
        /// Calculated cruising speed that maximizes range. Always an estimate.
        case bestRangeSpeed
        /// Standstill-to-60 mph timer, fed by the same live speed as the
        /// trip stats (OBD preferred, GPS fallback). Present only once the
        /// timer has seen a speed signal.
        case zeroToSixty
        /// Outdoor air quality and the one thing to do about it, if any.
        case cabinAir
    }

    /// How the tile draws its reading.
    public enum Gauge: Equatable, Sendable {
        /// Full circle from 12 o'clock, 0…1 (displayed charge).
        case ring(fraction: Double)
        /// Semicircle with zero at the top, −1…1 (regen left, drive right).
        case bipolar(fraction: Double)
        /// 270° sweep open at the bottom, 0…1 (speed, RPM).
        case arc(fraction: Double)
        /// Horizontal bar, 0…1 (temperature, fuel, 12 V).
        case bar(fraction: Double)
        /// Icon and number only. Used where no cited scale exists.
        case symbol
    }

    /// Color role; the app maps it to its theme.
    public enum Tone: String, Sendable {
        case accent
        case regen
        case caution
        case critical
        case cold
        case estimated
        case muted
    }

    public var kind: Kind
    /// Card title, e.g. "Charge".
    public var title: String
    /// The big number or word drawn on the tile, e.g. "65", "REGEN", or "—".
    public var value: String
    /// Unit drawn under the number, e.g. "%", "hp", "mph". Empty when none.
    public var unit: String
    /// Card subtitle: source or caveat, e.g. "OBD", "est.", "Not read".
    public var note: String
    /// Nil when the reading is missing.
    public var gauge: Gauge?
    public var tone: Tone
    /// SF Symbol name for the tile's corner icon.
    public var symbol: String
    public var isEstimate: Bool
    /// Extra readings for the large detail card, e.g. PEAK 42 hp, TORQUE 180 lb-ft.
    public var readouts: [Readout]
    /// Words at the two ends of the gauge, e.g. REGEN / DRIVE or E / F.
    public var scaleLabels: ScaleLabels?
    /// A full sentence for VoiceOver, when title and value do not read well.
    public var spokenText: String?

    /// One line of the detail card's readout panel. Value is "—" when not read.
    public struct Readout: Equatable, Sendable {
        public var label: String
        public var value: String

        public init(label: String, value: String) {
            self.label = label
            self.value = value
        }
    }

    public struct ScaleLabels: Equatable, Sendable {
        public var low: String
        public var high: String

        public init(low: String, high: String) {
            self.low = low
            self.high = high
        }
    }

    public var id: String { kind.rawValue }

    /// "65 %" style text for the fallback image titles and VoiceOver.
    public var spoken: String {
        if let spokenText { return spokenText }
        guard gauge != nil || value != DriveCarPlayTiles.missing else { return "\(title), not read" }
        let reading = unit.isEmpty ? value : "\(value) \(unit)"
        return isEstimate ? "\(title) \(reading) est." : "\(title) \(reading)"
    }

    public init(
        kind: Kind,
        title: String,
        value: String,
        unit: String,
        note: String,
        gauge: Gauge?,
        tone: Tone,
        symbol: String,
        isEstimate: Bool,
        readouts: [Readout] = [],
        scaleLabels: ScaleLabels? = nil,
        spokenText: String? = nil
    ) {
        self.kind = kind
        self.title = title
        self.value = value
        self.unit = unit
        self.note = note
        self.gauge = gauge
        self.tone = tone
        self.symbol = symbol
        self.isEstimate = isEstimate
        self.readouts = readouts
        self.scaleLabels = scaleLabels
        self.spokenText = spokenText
    }
}

/// Everything the tiles read. Measured values are nil when not reported.
public struct DriveCarPlayTileInputs: Equatable, Sendable {
    public var layout: DriveLayout
    public var socPercent: Double?
    public var powerKW: Double?
    public var peakPowerKW: Double
    public var flow: HVFlowState?
    public var speedKph: Double?
    /// "OBD" or "GPS".
    public var speedSource: String?
    public var rangeMiles: Double?
    public var weatherRangeMiles: Double?
    public var whPerMile: Double?
    public var packTempC: Double?
    public var rpm: Double?
    public var coolantC: Double?
    public var fuelPercent: Double?
    public var moduleVolts: Double?
    public var ambientC: Double?
    /// Detail-card extras. All optional; a missing one reads "—".
    public var hvCurrentAmps: Double?
    public var torqueNm: Double?
    public var tripKm: Double?
    public var maxSpeedKph: Double?
    public var avgSpeedKph: Double?
    public var regenKWh: Double?
    public var netKWh: Double?
    /// 0…1 share of braking energy recovered.
    public var regenScore: Double?
    public var motorTempC: Double?
    /// True when range uses the profile's published pack size or Wh/mi.
    public var planningUsesDefaults: Bool
    /// True when the Wh/mi itself is the profile's published figure rather
    /// than typed or measured this trip. Tracked separately from
    /// `planningUsesDefaults` (which also fires for a defaulted pack size)
    /// so best-range-speed calibration can use a measured efficiency even
    /// when the pack size is still a default (Codex P2 on #552).
    public var efficiencyUsesDefaults: Bool
    /// Range band ends, miles: planning efficiency vs. this trip's measured one.
    public var rangeLowMiles: Double?
    public var rangeHighMiles: Double?
    /// Driver smoothness: score 0…100 (nil while calibrating), its tier name, and event counts.
    public var driveSkillScore: Double?
    public var driveSkillTier: String?
    public var harshBrakes: Int?
    public var harshAccels: Int?
    public var hardCorners: Int?
    /// Why the weather range can't be shown ("Allow location", "Offline"), for the tile note.
    public var weatherRangeHint: String?
    /// True when the weather range uses only temperature (no wind: no weather lookup yet).
    public var weatherRangeTempOnly: Bool
    /// Extra sources the derived tiles and the readings list use.
    public var gpsSpeedKph: Double?
    public var gradePercent: Double?
    public var altitudeMeters: Double?
    public var headingDegrees: Double?
    /// Combined G while the phone is lined up with the car. (The rebuild
    /// called this `combinedG`; unified on `gForce` in the #552 rebase —
    /// same signal, one field.)
    public var gForce: Double?
    public var peakG: Double?
    public var pressureKPa: Double?
    /// Phone battery, 0…1.
    public var phoneBattery: Double?
    public var weatherTempC: Double?
    public var windSpeedMps: Double?
    /// Positive is a headwind, m/s.
    public var headwindMps: Double?
    public var engineLoadPercent: Double?
    public var throttlePercent: Double?
    public var remainingLifePercent: Double?
    public var capacityAh: Double?
    /// Snapshot of the shared 0–60 timer, taken with `zeroToSixtyNow`.
    /// Nil when the caller has no timer to report.
    public var zeroToSixty: ZeroToSixtyTimer?
    /// The moment the timer snapshot was taken; the running tile reads
    /// its live elapsed against this. Nil falls back to build time.
    public var zeroToSixtyNow: Date?
    public var cabinAir: CabinAirGlance?
    /// The chosen car's published combined mpg; nil when it may not be
    /// burning fuel (electric, plug-in hybrid).
    public var milesPerGallon: Double?
    public var tankGallons: Double?

    public init(
        layout: DriveLayout,
        socPercent: Double? = nil,
        powerKW: Double? = nil,
        peakPowerKW: Double = 0,
        flow: HVFlowState? = nil,
        speedKph: Double? = nil,
        speedSource: String? = nil,
        rangeMiles: Double? = nil,
        weatherRangeMiles: Double? = nil,
        whPerMile: Double? = nil,
        packTempC: Double? = nil,
        rpm: Double? = nil,
        coolantC: Double? = nil,
        fuelPercent: Double? = nil,
        moduleVolts: Double? = nil,
        ambientC: Double? = nil,
        hvCurrentAmps: Double? = nil,
        torqueNm: Double? = nil,
        tripKm: Double? = nil,
        maxSpeedKph: Double? = nil,
        avgSpeedKph: Double? = nil,
        regenKWh: Double? = nil,
        netKWh: Double? = nil,
        regenScore: Double? = nil,
        motorTempC: Double? = nil,
        planningUsesDefaults: Bool = false,
        efficiencyUsesDefaults: Bool = false,
        rangeLowMiles: Double? = nil,
        rangeHighMiles: Double? = nil,
        driveSkillScore: Double? = nil,
        driveSkillTier: String? = nil,
        harshBrakes: Int? = nil,
        harshAccels: Int? = nil,
        hardCorners: Int? = nil,
        weatherRangeHint: String? = nil,
        weatherRangeTempOnly: Bool = false,
        gpsSpeedKph: Double? = nil,
        gradePercent: Double? = nil,
        altitudeMeters: Double? = nil,
        headingDegrees: Double? = nil,
        gForce: Double? = nil,
        peakG: Double? = nil,
        pressureKPa: Double? = nil,
        phoneBattery: Double? = nil,
        weatherTempC: Double? = nil,
        windSpeedMps: Double? = nil,
        headwindMps: Double? = nil,
        engineLoadPercent: Double? = nil,
        throttlePercent: Double? = nil,
        remainingLifePercent: Double? = nil,
        capacityAh: Double? = nil,
        zeroToSixty: ZeroToSixtyTimer? = nil,
        zeroToSixtyNow: Date? = nil,
        cabinAir: CabinAirGlance? = nil,
        milesPerGallon: Double? = nil,
        tankGallons: Double? = nil
    ) {
        self.layout = layout
        self.socPercent = socPercent
        self.powerKW = powerKW
        self.peakPowerKW = peakPowerKW
        self.flow = flow
        self.speedKph = speedKph
        self.speedSource = speedSource
        self.rangeMiles = rangeMiles
        self.weatherRangeMiles = weatherRangeMiles
        self.whPerMile = whPerMile
        self.packTempC = packTempC
        self.rpm = rpm
        self.coolantC = coolantC
        self.fuelPercent = fuelPercent
        self.moduleVolts = moduleVolts
        self.ambientC = ambientC
        self.hvCurrentAmps = hvCurrentAmps
        self.torqueNm = torqueNm
        self.tripKm = tripKm
        self.maxSpeedKph = maxSpeedKph
        self.avgSpeedKph = avgSpeedKph
        self.regenKWh = regenKWh
        self.netKWh = netKWh
        self.regenScore = regenScore
        self.motorTempC = motorTempC
        self.planningUsesDefaults = planningUsesDefaults
        self.efficiencyUsesDefaults = efficiencyUsesDefaults
        self.rangeLowMiles = rangeLowMiles
        self.rangeHighMiles = rangeHighMiles
        self.driveSkillScore = driveSkillScore
        self.driveSkillTier = driveSkillTier
        self.harshBrakes = harshBrakes
        self.harshAccels = harshAccels
        self.hardCorners = hardCorners
        self.weatherRangeHint = weatherRangeHint
        self.weatherRangeTempOnly = weatherRangeTempOnly
        self.gpsSpeedKph = gpsSpeedKph
        self.gradePercent = gradePercent
        self.altitudeMeters = altitudeMeters
        self.headingDegrees = headingDegrees
        self.gForce = gForce
        self.peakG = peakG
        self.pressureKPa = pressureKPa
        self.phoneBattery = phoneBattery
        self.weatherTempC = weatherTempC
        self.windSpeedMps = windSpeedMps
        self.headwindMps = headwindMps
        self.engineLoadPercent = engineLoadPercent
        self.throttlePercent = throttlePercent
        self.remainingLifePercent = remainingLifePercent
        self.capacityAh = capacityAh
        self.zeroToSixty = zeroToSixty
        self.zeroToSixtyNow = zeroToSixtyNow
        self.cabinAir = cabinAir
        self.milesPerGallon = milesPerGallon
        self.tankGallons = tankGallons
    }
}

public enum DriveCarPlayTiles {
    public static let missing = "—"

    /// Display scales, not vehicle limits. They match the phone dashboard.
    public static let speedScaleKph = 160.0
    public static let rpmScale = 8_000.0

    /// Power arc full scale, rounded up from the session peak so the arc does
    /// not rescale on every reply (same rule as the phone hero).
    public static func powerScaleKW(peak: Double) -> Double {
        max(50, (max(0, peak) / 50).rounded(.up) * 50)
    }

    /// Pack bar spans the BU-410 discharge window, −20 °C to 60 °C.
    public static let packBarLowC = -20.0
    public static let packBarHighC = 60.0

    /// 12 V bar spans 11–15 V around the BU-903 resting points.
    public static let voltsBarLow = 11.0
    public static let voltsBarHigh = 15.0

    /// Grade display scale, not a road limit. ±15 % fills the bipolar arc.
    public static let gradeScalePercent = 15.0
    /// Combined-G display scale. 1 g fills the arc.
    public static let gForceScale = 1.0

    /// Tiles in CarPlay order. The first eight fit the pre-iOS 26 grid.
    public static func make(_ input: DriveCarPlayTileInputs, units: DriveUnitPreference) -> [DriveCarPlayTile] {
        tiles(input, units: units).map { detailed($0, input, units: units) }
    }

    // MARK: Phone-first builder (rebuild, Dec 20, 2026)

    /// Availability-driven tiles, phone-first. The phone core (GPS speed,
    /// diminishing return, pace, G, trip, heading, grade, altitude) comes
    /// first; range tiles follow when an efficiency figure supports them;
    /// OBD tiles append only when their reading actually exists. A tile
    /// whose value is missing is dropped, never shown as a dash — this is
    /// the builder CarPlay and the phone dashboard share after the rebuild,
    /// and it replaces layout-enum selection for new call sites. `make`
    /// above stays for the existing layout-driven callers.
    public static func makePhoneFirst(_ input: DriveCarPlayTileInputs, units: DriveUnitPreference) -> [DriveCarPlayTile] {
        let signals = DriveSignalSet(
            gpsSpeedKph: input.speedSource == "GPS" ? input.speedKph : nil,
            headingDegrees: input.headingDegrees,
            altitudeMeters: input.altitudeMeters,
            gradePercent: input.gradePercent,
            combinedG: input.gForce,
            tripKm: input.tripKm,
            averageMovingSpeedKph: input.avgSpeedKph,
            zeroToSixtyActive: input.zeroToSixty.map { $0.phase != .waiting } ?? false,
            airKnown: input.cabinAir?.outdoor != nil || input.cabinAir?.advice != nil,
            whPerMile: input.whPerMile,
            planningUsesDefaults: input.planningUsesDefaults,
            obdSpeedKph: input.speedSource == "GPS" ? nil : input.speedKph,
            socPercent: input.socPercent,
            powerKW: input.powerKW,
            regenScore: input.regenScore,
            rangeMiles: input.rangeMiles,
            weatherRangeMiles: input.weatherRangeMiles,
            weatherRangeExplained: input.weatherRangeHint != nil,
            packTempC: input.packTempC,
            rpm: input.rpm,
            coolantC: input.coolantC,
            fuelPercent: input.fuelPercent,
            moduleVolts: input.moduleVolts,
            ambientC: input.ambientC,
            skillScore: input.driveSkillScore
        )
        var built: [DriveCarPlayTile] = []
        for kind in DriveTilePlanner.orderedKinds(for: signals) {
            let tile = phoneFirstTile(kind, input, units: units)
            // Availability rule: a missing value drops the tile entirely.
            // A weather range with a stated reason stays, so the gauge says what is missing.
            guard tile.value != missing || (kind == .weatherRange && input.weatherRangeHint != nil) else { continue }
            built.append(tile)
        }
        return built.map { detailed($0, input, units: units) }
    }

    /// One reading as its card, "—" when there is no value.
    static func phoneFirstTile(_ kind: DriveCarPlayTile.Kind, _ input: DriveCarPlayTileInputs, units: DriveUnitPreference) -> DriveCarPlayTile {
        switch kind {
        case .speed: return speed(input, units: units)
        case .diminishingReturn: return diminishingReturnPhoneFirst(input, units: units)
        case .pace: return pacePhoneFirst(input, units: units)
        case .zeroToSixty: return zeroToSixty(input)
        case .cabinAir: return cabinAir(input)
        case .gForce: return gForcePhoneFirst(input)
        case .trip: return tripTile(input, units: units)
        case .heading: return heading(input)
        case .grade: return gradePhoneFirst(input)
        case .altitude: return altitude(input, units: units)
        case .bestRangeSpeed: return bestRangeSpeed(input, units: units)
        case .range: return range(input, units: units)
        case .weatherRange: return weatherRange(input, units: units)
        case .efficiency: return efficiency(input, units: units)
        case .charge: return charge(input)
        case .power: return power(input, units: units)
        case .flow: return regenRing(input)
        case .packTemp: return packTemp(input, units: units)
        case .rpm: return rpm(input)
        case .coolant: return coolant(input, units: units)
        case .fuel: return fuel(input, units: units)
        case .moduleVolts: return moduleVolts(input)
        case .ambient: return ambient(input, units: units)
        case .skill: return skill(input)
        }
    }

    /// Minutes saved per 100 units by going +10 faster, in display units.
    /// Phone-first presentation of the diminishing-return tile; the
    /// layout-driven `diminishingReturn` below is the "Next +10" card.
    /// Both compute from GroundSpeedMath (via DiminishingReturnMath).
    static func diminishingReturnPhoneFirst(_ input: DriveCarPlayTileInputs, units: DriveUnitPreference) -> DriveCarPlayTile {
        guard let kph = finite(input.speedKph), kph >= 0 else {
            return notRead(.diminishingReturn, title: "Diminishing return", symbol: "hourglass")
        }
        let displaySpeed = units.speed(fromKph: kph)
        guard let saved = DiminishingReturnMath.minutesSavedPer100(speed: displaySpeed),
              let fraction = DiminishingReturnMath.gaugeFraction(speed: displaySpeed) else {
            return notRead(.diminishingReturn, title: "Diminishing return", symbol: "hourglass", note: "Too slow")
        }
        return DriveCarPlayTile(
            kind: .diminishingReturn, title: "Diminishing return",
            value: String(format: "%.0f", saved), unit: "min",
            note: "Saved per 100 \(units.distanceLabel) at +10 \(units.speed.label)",
            gauge: .arc(fraction: fraction), tone: .accent, symbol: "hourglass", isEstimate: false
        )
    }

    /// Minutes per 100 units at the current speed (phone-first presentation).
    static func pacePhoneFirst(_ input: DriveCarPlayTileInputs, units: DriveUnitPreference) -> DriveCarPlayTile {
        guard let kph = finite(input.speedKph), kph > 0 else {
            return notRead(.pace, title: "Pace", symbol: "timer")
        }
        let displaySpeed = units.speed(fromKph: kph)
        guard let pace = DiminishingReturnMath.paceMinutesPer100(speed: displaySpeed) else {
            return notRead(.pace, title: "Pace", symbol: "timer")
        }
        return DriveCarPlayTile(
            kind: .pace, title: "Pace",
            value: String(format: "%.0f", pace), unit: "min",
            note: "Per 100 \(units.distanceLabel)",
            gauge: .symbol, tone: .accent, symbol: "timer", isEstimate: false
        )
    }

    /// The 0–60 timer as a tile, from the shared timer snapshot — the
    /// timing logic itself lives in `ZeroToSixtyTimer`; this only presents
    /// it. Same honesty rules as the phone card: while the timer waits for
    /// a speed signal the tile is not read (dashes here, dropped entirely
    /// by the phone-first availability rule), and no state ever shows a
    /// placeholder time. Armed reads as a word, running shows the live
    /// clock, finished shows the recorded run. No gauge: there is no cited
    /// scale for a launch time, so the tile is icon and number only.
    static func zeroToSixty(_ input: DriveCarPlayTileInputs) -> DriveCarPlayTile {
        guard let timer = input.zeroToSixty else {
            return notRead(.zeroToSixty, title: "0–60 timer", symbol: "stopwatch", note: "Waiting for speed")
        }
        switch timer.phase {
        case .waiting:
            return notRead(.zeroToSixty, title: "0–60 timer", symbol: "stopwatch", note: "Waiting for speed")
        case .armed:
            return DriveCarPlayTile(
                kind: .zeroToSixty, title: "0–60 timer",
                value: "READY", unit: "",
                note: "At a standstill",
                gauge: .symbol, tone: .muted, symbol: "stopwatch", isEstimate: false
            )
        case .running:
            guard let elapsed = timer.elapsed(now: input.zeroToSixtyNow ?? Date()) else {
                return notRead(.zeroToSixty, title: "0–60 timer", symbol: "stopwatch", note: "Waiting for speed")
            }
            return DriveCarPlayTile(
                kind: .zeroToSixty, title: "0–60 timer",
                value: String(format: "%.1f", elapsed), unit: "s",
                note: "Timing to 60",
                gauge: .symbol, tone: .accent, symbol: "stopwatch", isEstimate: false
            )
        case .finished:
            guard let last = timer.lastRunSeconds else {
                return notRead(.zeroToSixty, title: "0–60 timer", symbol: "stopwatch", note: "Waiting for speed")
            }
            let note: String
            if timer.completedRuns > 1, let best = timer.bestRunSeconds {
                note = "Best \(String(format: "%.1f", best)) s"
            } else {
                note = "Last run"
            }
            return DriveCarPlayTile(
                kind: .zeroToSixty, title: "0–60 timer",
                value: String(format: "%.1f", last), unit: "s",
                note: note,
                gauge: .symbol, tone: .accent, symbol: "stopwatch", isEstimate: false
            )
        }
    }

    /// Outdoor AQI with its band, or the one action when there is one. An area
    /// estimate, never a reading of the air in the car.
    static func cabinAir(_ input: DriveCarPlayTileInputs) -> DriveCarPlayTile {
        let air = input.cabinAir?.outdoor
        let advice = input.cabinAir?.advice
        guard air != nil || advice != nil else {
            return notRead(.cabinAir, title: "Outdoor air", symbol: "aqi.medium")
        }
        let tone: DriveCarPlayTile.Tone
        switch air?.band {
        case .unhealthy?, .veryUnhealthy?, .hazardous?: tone = .critical
        case .sensitive?: tone = .caution
        case .good?, .moderate?, nil: tone = advice == nil || advice?.kind == .freshAir ? .accent : .caution
        }
        if let advice {
            return DriveCarPlayTile(
                // A question, because Beckify can neither set nor see the
                // car's recirculation: "RECIRC" alone would read as a status.
                kind: .cabinAir, title: "Air tip", value: advice.action + "?", unit: "", note: advice.reason,
                gauge: .symbol, tone: tone,
                symbol: tone == .accent ? "wind" : "exclamationmark.triangle.fill", isEstimate: false,
                spokenText: advice.text
            )
        }
        let pollen = input.cabinAir?.highPollen.map { "\($0.title) pollen high" }
        return DriveCarPlayTile(
            kind: .cabinAir, title: "Outdoor air",
            value: air.map { String(format: "%.0f", $0.aqi) } ?? missing, unit: "AQI",
            note: pollen ?? air?.band.title ?? "",
            gauge: .symbol, tone: tone, symbol: "aqi.medium", isEstimate: true
        )
    }

    /// Combined G from the phone motion feed, as a bipolar-style magnitude
    /// (phone-first presentation; same `gForceScale` as the layout-driven tile).
    static func gForcePhoneFirst(_ input: DriveCarPlayTileInputs) -> DriveCarPlayTile {
        guard let g = finite(input.gForce), g >= 0 else {
            return notRead(.gForce, title: "G-force", symbol: "circle.circle")
        }
        return DriveCarPlayTile(
            kind: .gForce, title: "G-force",
            value: String(format: "%.2f", g), unit: "g",
            note: "Phone motion",
            gauge: .arc(fraction: clamp(g / gForceScale)), tone: .accent, symbol: "circle.circle", isEstimate: false
        )
    }

    /// Trip distance as its own tile (the readings list already has it).
    static func tripTile(_ input: DriveCarPlayTileInputs, units: DriveUnitPreference) -> DriveCarPlayTile {
        guard let km = finite(input.tripKm), km > 0 else {
            return notRead(.trip, title: "Trip", symbol: "point.topleft.down.to.point.bottomright.curvepath")
        }
        return DriveCarPlayTile(
            kind: .trip, title: "Trip",
            value: String(format: "%.1f", units.distance(fromKilometers: km)), unit: units.distanceLabel,
            note: "This trip",
            gauge: .symbol, tone: .accent, symbol: "point.topleft.down.to.point.bottomright.curvepath", isEstimate: false
        )
    }

    /// Compass heading from GPS course / phone heading.
    static func heading(_ input: DriveCarPlayTileInputs) -> DriveCarPlayTile {
        guard let degrees = finite(input.headingDegrees), let cardinal = CompassMath.cardinal(degrees: degrees) else {
            return notRead(.heading, title: "Heading", symbol: "location.north.fill")
        }
        let wrapped = degrees.truncatingRemainder(dividingBy: 360)
        let normalized = wrapped < 0 ? wrapped + 360 : wrapped
        return DriveCarPlayTile(
            kind: .heading, title: "Heading",
            value: cardinal, unit: "",
            note: String(format: "%.0f°", normalized),
            gauge: .symbol, tone: .accent, symbol: "location.north.fill", isEstimate: false
        )
    }

    /// Road grade from the estimator (barometer-preferred, GPS fallback).
    /// Phone-first presentation; the layout-driven `grade` below is the
    /// signed bipolar card.
    static func gradePhoneFirst(_ input: DriveCarPlayTileInputs) -> DriveCarPlayTile {
        guard let percent = finite(input.gradePercent), let label = GradeMath.gradeLabel(percent: percent) else {
            return notRead(.grade, title: "Grade", symbol: "arrow.up.forward.and.arrow.down.backward")
        }
        return DriveCarPlayTile(
            kind: .grade, title: "Grade",
            value: String(format: "%.0f", abs(percent)), unit: "%",
            note: label,
            gauge: .bar(fraction: clamp(abs(percent) / 15)), tone: .accent,
            symbol: "arrow.up.forward.and.arrow.down.backward", isEstimate: true
        )
    }

    /// GPS altitude. Unit comes from the altitude preference itself
    /// (`altitude(fromMeters:)` / `altitudeLabel`, as the readings list
    /// already does) — not from the temperature system: UK units pair mph
    /// with Celsius but still read altitude in feet.
    static func altitude(_ input: DriveCarPlayTileInputs, units: DriveUnitPreference) -> DriveCarPlayTile {
        guard let meters = finite(input.altitudeMeters) else {
            return notRead(.altitude, title: "Altitude", symbol: "mountain.2.fill")
        }
        return DriveCarPlayTile(
            kind: .altitude, title: "Altitude",
            value: String(format: "%.0f", units.altitude(fromMeters: meters)), unit: units.altitudeLabel,
            note: "GPS",
            gauge: .symbol, tone: .accent, symbol: "mountain.2.fill", isEstimate: false
        )
    }

    /// Spec item 5: the calculated speed that maximizes range. Estimate
    /// always; absent entirely when no efficiency figure supports it.
    /// Calibration keys on the efficiency's own provenance
    /// (`efficiencyUsesDefaults`), not the aggregate planning flag: a
    /// defaulted pack size must not throw away a measured Wh/mi.
    static func bestRangeSpeed(_ input: DriveCarPlayTileInputs, units: DriveUnitPreference) -> DriveCarPlayTile {
        let whPerKm = finite(input.whPerMile).map { $0 / DriveUnitPreference.kmPerMile }
        guard let estimate = BestRangeSpeed.estimate(
            measuredWhPerKm: input.efficiencyUsesDefaults ? nil : whPerKm,
            measuredSpeedKph: input.avgSpeedKph,
            planningWhPerKm: input.efficiencyUsesDefaults ? whPerKm : nil
        ) else {
            return notRead(.bestRangeSpeed, title: "Best range speed", symbol: "leaf.fill", estimate: true)
        }
        return DriveCarPlayTile(
            kind: .bestRangeSpeed, title: "Best range speed",
            value: String(format: "%.0f", units.speed(fromKph: estimate.speedKph)), unit: units.speed.label,
            note: "est.",
            gauge: .arc(fraction: clamp(estimate.speedKph / speedScaleKph)), tone: .estimated,
            symbol: "leaf.fill", isEstimate: true
        )
    }

    static func tiles(_ input: DriveCarPlayTileInputs, units: DriveUnitPreference) -> [DriveCarPlayTile] {
        switch input.layout {
        case .ev:
            return [
                charge(input),
                speed(input, units: units),
                diminishingReturn(input, units: units),
                power(input, units: units),
                range(input, units: units),
                regenRing(input),
                efficiency(input, units: units),
                packTemp(input, units: units),
                weatherRange(input, units: units),
                skill(input),
                pace(input, units: units),
                grade(input),
                gForce(input),
            ]
        case .evStandard:
            return [
                speed(input, units: units),
                diminishingReturn(input, units: units),
                moduleVolts(input),
                ambient(input, units: units),
                skill(input),
                pace(input, units: units),
                grade(input),
                gForce(input),
            ]
        case .powertrain:
            return [
                speed(input, units: units),
                diminishingReturn(input, units: units),
                rpm(input),
                coolant(input, units: units),
                fuel(input, units: units),
                moduleVolts(input),
                ambient(input, units: units),
                skill(input),
                pace(input, units: units),
                grade(input),
                gForce(input),
            ]
        }
    }

    /// Ground-speed unit system that matches CarPlay's region speed unit.
    public static func groundSystem(_ units: DriveUnitPreference) -> GroundUnitSystem {
        units.speed == .mph ? .us : .metric
    }

    /// Speed in the driver's units, only when minutes-per-100 is defined (about 3 mph).
    public static func paceSpeed(_ input: DriveCarPlayTileInputs, units: DriveUnitPreference) -> Double? {
        guard let kph = finite(input.speedKph), kph >= 0 else { return nil }
        let metersPerSecond = kph / 3.6
        guard GroundSpeedMath.isEstimable(metersPerSecond: metersPerSecond) else { return nil }
        let speed = units.speed(fromKph: kph)
        return speed > 0 ? speed : nil
    }

    /// Minutes added per 100 by going `step` slower. Nil at or below that step.
    public static func minutesLostSlowing(speed: Double, step: Double = GroundSpeedMath.defaultStep) -> Double? {
        guard speed.isFinite, step.isFinite, step > 0, speed > step else { return nil }
        return 6000 / (speed - step) - 6000 / speed
    }

    /// Hours of remaining planning range at the current speed. Needs both readings.
    public static func rangeHours(_ input: DriveCarPlayTileInputs) -> Double? {
        guard let miles = finite(input.rangeMiles), miles >= 0,
              let kph = finite(input.speedKph), kph >= 8 else { return nil }
        return miles / (kph / DriveUnitPreference.kmPerMile)
    }

    /// Row headline above the tiles, e.g. "DRIVE · Live · Bolt EUV".
    /// With no pack flow the pace cluster's dials are phone data, so a
    /// live GPS speed names the headline instead of the adapter's state:
    /// on the Bolt head unit (Dec 24) "NO ADAPTER" printed over working
    /// GPS gauges read as fake data. Anything else keeps the link string,
    /// which is the honest context next to the waiting-for-GPS state.
    public static func headline(flow: HVFlowState?, link: String, speedSource: String? = nil) -> String {
        if let flow {
            return "\(flow.title.uppercased()) · \(link)"
        }
        if speedSource == "GPS" {
            return "LIVE · GPS"
        }
        return link
    }

    // MARK: Tiles

    static func charge(_ input: DriveCarPlayTileInputs) -> DriveCarPlayTile {
        guard let soc = finite(input.socPercent) else {
            return notRead(.charge, title: "Charge", symbol: "battery.75percent")
        }
        let level = DriveThresholds.chargeLevel(percent: soc)
        return DriveCarPlayTile(
            kind: .charge, title: "Charge", value: String(format: "%.0f", soc), unit: "%",
            note: "Displayed", gauge: .ring(fraction: clamp(soc / 100)),
            tone: level == .normal ? .accent : .caution, symbol: "battery.75percent", isEstimate: false
        )
    }

    static func power(_ input: DriveCarPlayTileInputs, units: DriveUnitPreference) -> DriveCarPlayTile {
        guard let kw = finite(input.powerKW) else {
            return notRead(.power, title: "Power", symbol: "bolt.fill", estimate: true)
        }
        let scale = powerScaleKW(peak: max(input.peakPowerKW, abs(kw)))
        let tone: DriveCarPlayTile.Tone
        switch input.flow {
        case .regen: tone = .regen
        case .drive: tone = .estimated
        case .idle, .none: tone = .muted
        }
        return DriveCarPlayTile(
            kind: .power, title: "Power",
            value: String(format: "%.0f", units.power.convert(kilowatts: abs(kw))),
            unit: units.power.label, note: "est.",
            gauge: .bipolar(fraction: max(-1, min(1, kw / scale))),
            tone: tone, symbol: "bolt.fill", isEstimate: true
        )
    }

    static func flow(_ input: DriveCarPlayTileInputs) -> DriveCarPlayTile {
        guard let flow = input.flow else {
            return notRead(.flow, title: "Regen", symbol: "arrow.triangle.2.circlepath")
        }
        let symbol: String
        let tone: DriveCarPlayTile.Tone
        switch flow {
        case .regen: symbol = "arrow.triangle.2.circlepath"; tone = .regen
        case .drive: symbol = "arrow.up.forward.circle.fill"; tone = .accent
        case .idle: symbol = "pause.circle.fill"; tone = .muted
        }
        return DriveCarPlayTile(
            kind: .flow, title: "Regen", value: flow.title.uppercased(), unit: "",
            note: "HV current", gauge: .symbol, tone: tone, symbol: symbol, isEstimate: false
        )
    }

    /// Regen score as a ring: the share of braking energy kept this trip.
    static func regenRing(_ input: DriveCarPlayTileInputs) -> DriveCarPlayTile {
        guard let score = finite(input.regenScore), score >= 0 else {
            return notRead(.flow, title: "Regen", symbol: "leaf.arrow.triangle.circlepath")
        }
        let fraction = clamp(score)
        return DriveCarPlayTile(
            kind: .flow, title: "Regen", value: String(format: "%.0f", fraction * 100), unit: "%",
            note: "Kept", gauge: .ring(fraction: fraction), tone: .regen,
            symbol: "leaf.arrow.triangle.circlepath", isEstimate: true
        )
    }

    /// "180–214 mi" when the range band exists, else nil.
    static func bandText(_ input: DriveCarPlayTileInputs, units: DriveUnitPreference) -> String? {
        guard let low = finite(input.rangeLowMiles), let high = finite(input.rangeHighMiles) else { return nil }
        let lo = units.distance(fromKilometers: low * DriveUnitPreference.kmPerMile)
        let hi = units.distance(fromKilometers: high * DriveUnitPreference.kmPerMile)
        return "\(String(format: "%.0f–%.0f", lo, hi)) \(units.distanceLabel)"
    }

    static func speed(_ input: DriveCarPlayTileInputs, units: DriveUnitPreference) -> DriveCarPlayTile {
        guard let kph = finite(input.speedKph), kph >= 0 else {
            return notRead(.speed, title: "Speed", symbol: "speedometer")
        }
        return DriveCarPlayTile(
            kind: .speed, title: "Speed", value: String(format: "%.0f", units.speed(fromKph: kph)),
            unit: units.speed.label, note: input.speedSource ?? "OBD",
            gauge: .arc(fraction: clamp(kph / speedScaleKph)), tone: .accent, symbol: "speedometer", isEstimate: false
        )
    }

    static func range(_ input: DriveCarPlayTileInputs, units: DriveUnitPreference) -> DriveCarPlayTile {
        guard let miles = finite(input.rangeMiles), miles >= 0 else {
            return notRead(.range, title: "Range", symbol: "road.lanes", note: "Set pack and Wh/mi")
        }
        // A band mixes in this trip's measured Wh/mi, so it is always an estimate.
        let band = bandText(input, units: units)
        let estimate = input.planningUsesDefaults || band != nil
        return DriveCarPlayTile(
            kind: .range, title: "Range",
            value: String(format: "%.0f", units.distance(fromKilometers: miles * DriveUnitPreference.kmPerMile)),
            unit: units.distanceLabel,
            note: band.map { "\($0) est." } ?? (input.planningUsesDefaults ? "EPA default" : "Planning"),
            gauge: .symbol,
            tone: estimate ? .estimated : .accent,
            symbol: "road.lanes", isEstimate: estimate
        )
    }

    static func weatherRange(_ input: DriveCarPlayTileInputs, units: DriveUnitPreference) -> DriveCarPlayTile {
        guard let miles = finite(input.weatherRangeMiles), miles >= 0 else {
            return notRead(
                .weatherRange, title: "Weather range", symbol: "cloud.sun.fill", estimate: true,
                note: input.weatherRangeHint ?? "Not read"
            )
        }
        return DriveCarPlayTile(
            kind: .weatherRange, title: "Weather range",
            value: String(format: "%.0f", units.distance(fromKilometers: miles * DriveUnitPreference.kmPerMile)),
            unit: units.distanceLabel, note: input.weatherRangeTempOnly ? "Temp only" : "est.", gauge: .symbol, tone: .estimated,
            symbol: "cloud.sun.fill", isEstimate: true
        )
    }

    static func efficiency(_ input: DriveCarPlayTileInputs, units: DriveUnitPreference) -> DriveCarPlayTile {
        guard let whPerMile = finite(input.whPerMile), whPerMile > 0 else {
            return notRead(.efficiency, title: "Efficiency", symbol: "leaf.fill", estimate: true)
        }
        let perMile = units.speed == .mph
        return DriveCarPlayTile(
            kind: .efficiency, title: "Efficiency",
            value: String(format: "%.0f", perMile ? whPerMile : whPerMile / DriveUnitPreference.kmPerMile),
            unit: perMile ? "Wh/mi" : "Wh/km", note: "est.", gauge: .symbol, tone: .estimated,
            symbol: "leaf.fill", isEstimate: true
        )
    }

    /// Smoothness score as an arc: Chauffeur at the top, Reckless at the bottom.
    static func skill(_ input: DriveCarPlayTileInputs) -> DriveCarPlayTile {
        guard let score = finite(input.driveSkillScore), score >= 0 else {
            return notRead(.skill, title: "Driver score", symbol: "steeringwheel", note: "Calibrating")
        }
        let tier = DriveSkillTier.tier(for: score)
        let tone: DriveCarPlayTile.Tone
        switch tier {
        case .chauffeur, .smooth, .steady: tone = .accent
        case .spirited, .rough: tone = .caution
        case .reckless: tone = .critical
        }
        return DriveCarPlayTile(
            kind: .skill, title: "Driver score", value: String(format: "%.0f", min(100, score)), unit: "",
            note: tier.title, gauge: .arc(fraction: clamp(score / 100)), tone: tone,
            symbol: "steeringwheel", isEstimate: false
        )
    }

    /// Diminishing-returns gauge: minutes saved per 100 by going +10 faster.
    /// The arc is fullest at the slow end of the road scale, where the next +10 still buys a lot of time.
    static func diminishingReturn(_ input: DriveCarPlayTileInputs, units: DriveUnitPreference) -> DriveCarPlayTile {
        let step = Int(GroundSpeedMath.defaultStep)
        guard let speed = paceSpeed(input, units: units),
              let saved = GroundSpeedMath.marginalMinutesSaved(speed: speed) else {
            return notRead(.diminishingReturn, title: "Next +\(step)", symbol: "hourglass", note: "Need speed")
        }
        let system = groundSystem(units)
        return DriveCarPlayTile(
            kind: .diminishingReturn, title: "Next +\(step)",
            value: String(format: "%.1f", saved), unit: "min",
            note: "per 100 \(units.distanceLabel)",
            gauge: .arc(fraction: GroundSpeedMath.marginalGaugeFill(speed: speed, system: system)),
            tone: .accent, symbol: "hourglass", isEstimate: false
        )
    }

    /// Minutes to cover 100 distance units at the current speed.
    static func pace(_ input: DriveCarPlayTileInputs, units: DriveUnitPreference) -> DriveCarPlayTile {
        guard let speed = paceSpeed(input, units: units),
              let per100 = GroundSpeedMath.minutesPer100(speed: speed) else {
            return notRead(.pace, title: "Pace", symbol: "clock", note: "Need speed")
        }
        let system = groundSystem(units)
        return DriveCarPlayTile(
            kind: .pace, title: "Pace",
            value: String(format: "%.1f", per100), unit: "min",
            note: "per 100 \(units.distanceLabel)",
            gauge: .arc(fraction: GroundSpeedMath.minutesGaugeFill(speed: speed, system: system)),
            tone: .accent, symbol: "clock", isEstimate: false
        )
    }

    static func grade(_ input: DriveCarPlayTileInputs) -> DriveCarPlayTile {
        guard let grade = finite(input.gradePercent) else {
            return notRead(.grade, title: "Grade", symbol: "arrow.up.right", note: "Need altitude")
        }
        let tone: DriveCarPlayTile.Tone = abs(grade) >= 6 ? .caution : .accent
        let note: String
        let symbol: String
        if abs(grade) < 0.05 {
            note = "Level"
            symbol = "arrow.right"
        } else if grade > 0 {
            note = "Uphill"
            symbol = "arrow.up.right"
        } else {
            note = "Downhill"
            symbol = "arrow.down.right"
        }
        return DriveCarPlayTile(
            kind: .grade, title: "Grade",
            value: String(format: "%+.1f", grade), unit: "%",
            note: note,
            gauge: .bipolar(fraction: max(-1, min(1, grade / gradeScalePercent))),
            tone: tone, symbol: symbol, isEstimate: false
        )
    }

    static func gForce(_ input: DriveCarPlayTileInputs) -> DriveCarPlayTile {
        guard let g = finite(input.gForce), g >= 0 else {
            return notRead(.gForce, title: "G-force", symbol: "gyroscope", note: "Need aligned G")
        }
        let tone: DriveCarPlayTile.Tone
        if g >= 0.45 { tone = .critical }
        else if g >= 0.20 { tone = .caution }
        else { tone = .accent }
        return DriveCarPlayTile(
            kind: .gForce, title: "G-force",
            value: String(format: "%.2f", g), unit: "g",
            note: "Phone",
            gauge: .arc(fraction: clamp(g / gForceScale)),
            tone: tone, symbol: "gyroscope", isEstimate: false
        )
    }

    static func packTemp(_ input: DriveCarPlayTileInputs, units: DriveUnitPreference) -> DriveCarPlayTile {
        guard let celsius = finite(input.packTempC) else {
            return notRead(.packTemp, title: "Pack", symbol: "thermometer.medium")
        }
        let band = DriveThresholds.packBand(celsius: celsius) ?? .nominal
        let tone: DriveCarPlayTile.Tone
        switch band {
        case .cold: tone = .cold
        case .nominal: tone = .accent
        case .warm: tone = .caution
        case .hot: tone = .critical
        }
        return DriveCarPlayTile(
            kind: .packTemp, title: "Pack",
            value: String(format: "%.0f", units.temperature(fromCelsius: celsius)),
            unit: units.temperature.label, note: band.rawValue.capitalized,
            gauge: .bar(fraction: clamp((celsius - packBarLowC) / (packBarHighC - packBarLowC))),
            tone: tone, symbol: "thermometer.medium", isEstimate: false
        )
    }

    static func rpm(_ input: DriveCarPlayTileInputs) -> DriveCarPlayTile {
        guard let rpm = finite(input.rpm), rpm >= 0 else {
            return notRead(.rpm, title: "RPM", symbol: "gauge.with.dots.needle.67percent")
        }
        return DriveCarPlayTile(
            kind: .rpm, title: "RPM", value: String(format: "%.0f", rpm), unit: "rpm", note: "OBD",
            gauge: .arc(fraction: clamp(rpm / rpmScale)), tone: .accent,
            symbol: "gauge.with.dots.needle.67percent", isEstimate: false
        )
    }

    static func coolant(_ input: DriveCarPlayTileInputs, units: DriveUnitPreference) -> DriveCarPlayTile {
        guard let celsius = finite(input.coolantC) else {
            return notRead(.coolant, title: "Coolant", symbol: "thermometer.variable")
        }
        // No published limit to cite, so no bar and no warning color.
        return DriveCarPlayTile(
            kind: .coolant, title: "Coolant",
            value: String(format: "%.0f", units.temperature(fromCelsius: celsius)),
            unit: units.temperature.label, note: "OBD", gauge: .symbol, tone: .accent,
            symbol: "thermometer.variable", isEstimate: false
        )
    }

    static func fuel(_ input: DriveCarPlayTileInputs, units: DriveUnitPreference) -> DriveCarPlayTile {
        guard let percent = finite(input.fuelPercent) else {
            return notRead(.fuel, title: "Fuel", symbol: "fuelpump.fill")
        }
        return DriveCarPlayTile(
            kind: .fuel, title: "Fuel", value: String(format: "%.0f", percent), unit: "%",
            note: FuelFigures.left(input, units).map { "\($0) est." } ?? "In the tank",
            gauge: .bar(fraction: clamp(percent / 100)), tone: .accent, symbol: "fuelpump.fill", isEstimate: false
        )
    }

    static func moduleVolts(_ input: DriveCarPlayTileInputs) -> DriveCarPlayTile {
        guard let volts = finite(input.moduleVolts) else {
            return notRead(.moduleVolts, title: "12 V", symbol: "minus.plus.batteryblock")
        }
        let tone: DriveCarPlayTile.Tone
        switch DriveThresholds.moduleVoltsLevel(volts) {
        case .normal: tone = .accent
        case .caution: tone = .caution
        case .critical: tone = .critical
        }
        return DriveCarPlayTile(
            kind: .moduleVolts, title: "12 V", value: String(format: "%.1f", volts), unit: "V", note: "Module",
            gauge: .bar(fraction: clamp((volts - voltsBarLow) / (voltsBarHigh - voltsBarLow))),
            tone: tone, symbol: "minus.plus.batteryblock", isEstimate: false
        )
    }

    static func ambient(_ input: DriveCarPlayTileInputs, units: DriveUnitPreference) -> DriveCarPlayTile {
        guard let celsius = finite(input.ambientC) else {
            return notRead(.ambient, title: "Outside", symbol: "thermometer.sun")
        }
        return DriveCarPlayTile(
            kind: .ambient, title: "Outside",
            value: String(format: "%.0f", units.temperature(fromCelsius: celsius)),
            unit: units.temperature.label, note: "OBD", gauge: .symbol, tone: .accent,
            symbol: "thermometer.sun", isEstimate: false
        )
    }

    // MARK: Detail card

    /// Adds the readout panel and gauge end labels for the large card.
    static func detailed(_ tile: DriveCarPlayTile, _ input: DriveCarPlayTileInputs, units: DriveUnitPreference) -> DriveCarPlayTile {
        var tile = tile
        tile.readouts = readouts(tile.kind, input, units: units)
        tile.scaleLabels = tile.gauge == nil ? nil : scaleLabels(tile.kind, input, units: units)
        return tile
    }

    static func readouts(
        _ kind: DriveCarPlayTile.Kind,
        _ input: DriveCarPlayTileInputs,
        units: DriveUnitPreference
    ) -> [DriveCarPlayTile.Readout] {
        typealias R = DriveCarPlayTile.Readout
        let range = R(label: "RANGE", value: distance(input.rangeMiles.map { $0 * DriveUnitPreference.kmPerMile }, units))
        let weather = R(label: "WEATHER", value: distance(input.weatherRangeMiles.map { $0 * DriveUnitPreference.kmPerMile }, units))
        let pack = R(label: "PACK", value: temperature(input.packTempC, units))
        let outside = R(label: "OUTSIDE", value: temperature(input.ambientC, units))
        let motor = R(label: "MOTOR", value: temperature(input.motorTempC, units))
        let coolant = R(label: "COOLANT", value: temperature(input.coolantC, units))
        let charge = R(label: "CHARGE", value: format(input.socPercent, "%.0f %%"))
        let amps = R(label: "HV AMPS", value: format(input.hvCurrentAmps, "%.0f A"))
        let net = R(label: "NET USED", value: format(input.netKWh, "%.1f kWh"))
        let regen = R(label: "RECOVERED", value: format(input.regenKWh, "%.1f kWh"))
        let trip = R(label: "TRIP", value: distance(input.tripKm, units, decimals: 1))
        let avg = R(label: "AVG", value: speed(input.avgSpeedKph, units))
        let top = R(label: "TOP", value: speed(input.maxSpeedKph, units))
        let speedNow = R(label: "SPEED", value: speed(input.speedKph, units))
        let rpm = R(label: "RPM", value: format(input.rpm, "%.0f"))
        let volts = R(label: "12 V", value: format(input.moduleVolts, "%.1f V"))
        let peak = R(
            label: "PEAK",
            value: input.peakPowerKW > 0
                ? "\(Int(units.power.convert(kilowatts: input.peakPowerKW).rounded())) \(units.power.label)"
                : missing
        )
        let torque = R(
            label: "TORQUE",
            value: finite(input.torqueNm).map {
                "\(Int(units.torque.convert(newtonMeters: abs($0)).rounded())) \(units.torque.label)"
            } ?? missing
        )
        let score = R(label: "REGEN SCORE", value: format(input.regenScore.map { $0 * 100 }, "%.0f %%"))
        let efficiency = R(label: "EFFICIENCY", value: whPer(input.whPerMile, units))
        let livePace = paceSpeed(input, units: units)
        let per100 = livePace.flatMap { GroundSpeedMath.minutesPer100(speed: $0) }
        let saved = livePace.flatMap { GroundSpeedMath.marginalMinutesSaved(speed: $0) }
        let lost = livePace.flatMap { minutesLostSlowing(speed: $0) }
        let hours = rangeHours(input)
        let paceRead = R(label: "PACE", value: format(per100, "%.1f min"))
        let savedRead = R(label: "+\(Int(GroundSpeedMath.defaultStep)) SAVES", value: format(saved, "%.1f min"))
        let lostRead = R(label: "−\(Int(GroundSpeedMath.defaultStep)) COSTS", value: format(lost, "%.1f min"))
        let hoursRead = R(label: "RANGE HRS", value: format(hours, "%.1f h"))
        let lastRun = R(label: "LAST", value: format(input.zeroToSixty?.lastRunSeconds, "%.1f s"))
        let bestRun = R(label: "BEST", value: format(input.zeroToSixty?.bestRunSeconds, "%.1f s"))
        let runCount = R(
            label: "RUNS",
            value: input.zeroToSixty.flatMap { $0.completedRuns > 0 ? String($0.completedRuns) : nil } ?? missing
        )
        let gps = R(label: "GPS", value: speed(input.gpsSpeedKph, units))
        let gradeRead = R(label: "GRADE", value: format(input.gradePercent, "%+.1f %%"))
        let gRead = R(label: "G-FORCE", value: format(input.gForce, "%.2f g"))
        let peakG = R(label: "PEAK G", value: format(input.peakG, "%.2f g"))

        switch kind {
        case .charge: return [range, pack, net]
        case .power: return [peak, torque, amps]
        case .flow: return [score, regen, amps]
        case .speed: return [avg, top, trip]
        case .range:
            // The card draws three readouts; the band takes the efficiency slot when it shows.
            if let band = bandText(input, units: units) {
                return [R(label: "BAND", value: band), charge, weather]
            }
            return [charge, weather, efficiency]
        case .weatherRange: return [range, outside, pack]
        case .efficiency: return [trip, net, regen]
        case .packTemp: return [motor, outside, charge]
        case .rpm: return [speedNow, coolant, volts]
        case .coolant: return [outside, rpm, volts]
        case .fuel:
            let figures = [
                FuelFigures.left(input, units).map { R(label: "LEFT", value: $0) },
                FuelFigures.used(input, units).map { R(label: "USED", value: $0) },
                FuelFigures.economy(input, units).map { R(label: "ECONOMY", value: $0) },
            ].compactMap { $0 }
            return Array((figures + [trip, avg, top]).prefix(3))
        case .moduleVolts: return [speedNow, outside, trip]
        case .ambient: return [speedNow, volts, trip]
        case .skill:
            return [
                R(label: "HARSH BRAKES", value: input.harshBrakes.map(String.init) ?? missing),
                R(label: "HARD LAUNCHES", value: input.harshAccels.map(String.init) ?? missing),
                R(label: "HARD CORNERS", value: input.hardCorners.map(String.init) ?? missing),
            ]
        case .diminishingReturn: return [paceRead, lostRead, input.layout == .ev ? hoursRead : speedNow]
        case .pace: return [savedRead, speedNow, gps]
        case .grade: return [speedNow, gRead, outside]
        case .gForce: return [peakG, gradeRead, speedNow]
        case .trip: return [avg, top]
        case .zeroToSixty: return [lastRun, bestRun, runCount]
        case .cabinAir:
            let air = input.cabinAir?.outdoor
            return [
                R(label: "AQI EST", value: air.map { "\(Int($0.aqi.rounded())) \($0.dominant?.title ?? "")" } ?? missing),
                R(label: "PM2.5", value: format(air?.pm25, "%.0f µg")),
                R(label: "OZONE", value: format(air?.ozone, "%.0f µg")),
            ]
        case .heading: return [speedNow, trip]
        case .altitude: return [outside, trip]
        case .bestRangeSpeed: return [efficiency, range, weather]
        }
    }

    static func scaleLabels(
        _ kind: DriveCarPlayTile.Kind,
        _ input: DriveCarPlayTileInputs,
        units: DriveUnitPreference
    ) -> DriveCarPlayTile.ScaleLabels? {
        typealias S = DriveCarPlayTile.ScaleLabels
        switch kind {
        case .charge, .fuel: return S(low: "E", high: "F")
        case .power: return S(low: "REGEN", high: "DRIVE")
        case .speed: return S(low: "0", high: String(format: "%.0f", units.speed(fromKph: speedScaleKph)))
        case .rpm: return S(low: "0", high: "8k")
        case .packTemp: return S(low: "COLD", high: "HOT")
        case .moduleVolts: return S(low: "11", high: "15")
        // Numeric ends, like every other gauge: the tier names are the
        // driver's rating, already shown in the tile's header badge. Naming
        // them here too printed CHAUFFEUR twice on a high score (badge +
        // scale end) and RECKLESS once, crowded over the readout panel.
        case .skill: return S(low: "0", high: "100")
        case .diminishingReturn:
            let system = groundSystem(units)
            let top = GroundSpeedMath.marginalMinutesSaved(speed: system.gaugeLowSpeed) ?? 0
            return S(low: "0", high: String(format: "%.0f min", top))
        case .pace:
            let system = groundSystem(units)
            return S(low: "SLOW", high: String(format: "%.0f", system.gaugeMaxSpeed))
        case .grade: return S(low: "DOWN", high: "UP")
        case .gForce: return S(low: "0", high: "1 g")
        case .bestRangeSpeed: return S(low: "0", high: String(format: "%.0f", units.speed(fromKph: speedScaleKph)))
        case .flow, .range, .weatherRange, .efficiency, .coolant, .ambient, .trip, .heading, .altitude, .zeroToSixty, .cabinAir: return nil
        }
    }

    static func format(_ value: Double?, _ pattern: String) -> String {
        finite(value).map { String(format: pattern, $0) } ?? missing
    }

    static func temperature(_ celsius: Double?, _ units: DriveUnitPreference) -> String {
        finite(celsius).map { String(format: "%.0f", units.temperature(fromCelsius: $0)) + " " + units.temperature.label } ?? missing
    }

    static func speed(_ kph: Double?, _ units: DriveUnitPreference) -> String {
        guard let kph = finite(kph), kph >= 0 else { return missing }
        return String(format: "%.0f", units.speed(fromKph: kph)) + " " + units.speed.label
    }

    static func distance(_ km: Double?, _ units: DriveUnitPreference, decimals: Int = 0) -> String {
        guard let km = finite(km), km >= 0 else { return missing }
        return String(format: "%.\(decimals)f", units.distance(fromKilometers: km)) + " " + units.distanceLabel
    }

    /// Compass heading in 0..<360. Negative or non-finite readings stay missing.
    static func heading(_ degrees: Double?) -> String {
        guard let degrees = finite(degrees), degrees >= 0 else { return missing }
        let wrapped = degrees.truncatingRemainder(dividingBy: 360)
        let rounded = Int(wrapped.rounded()) % 360
        return "\(rounded)°"
    }

    static func whPer(_ whPerMile: Double?, _ units: DriveUnitPreference) -> String {
        guard let whPerMile = finite(whPerMile), whPerMile > 0 else { return missing }
        return units.speed == .mph
            ? String(format: "%.0f Wh/mi", whPerMile)
            : String(format: "%.0f Wh/km", whPerMile / DriveUnitPreference.kmPerMile)
    }

    // MARK: Helpers

    static func notRead(
        _ kind: DriveCarPlayTile.Kind,
        title: String,
        symbol: String,
        estimate: Bool = false,
        note: String = "Not read"
    ) -> DriveCarPlayTile {
        DriveCarPlayTile(
            kind: kind, title: title, value: missing, unit: "", note: note,
            gauge: nil, tone: .muted, symbol: symbol, isEstimate: estimate
        )
    }

    static func finite(_ value: Double?) -> Double? {
        guard let value, value.isFinite else { return nil }
        return value
    }

    static func clamp(_ value: Double) -> Double {
        min(1, max(0, value))
    }
}

// MARK: - Readings list

/// One row of CarPlay's readings list, e.g. "Charge" "88 %" "Displayed".
public struct DriveCarPlayReading: Equatable, Sendable {
    public var title: String
    public var value: String
    public var detail: String
    public var symbol: String

    public init(title: String, value: String, detail: String, symbol: String) {
        self.title = title
        self.value = value
        self.detail = detail
        self.symbol = symbol
    }
}

public struct DriveCarPlayReadingSection: Equatable, Sendable {
    public var header: String
    public var rows: [DriveCarPlayReading]

    public init(header: String, rows: [DriveCarPlayReading]) {
        self.header = header
        self.rows = rows
    }
}

/// Every value the app has, grouped for CarPlay's list. Missing values read "—".
public enum DriveCarPlayReadings {
    public static func make(
        _ input: DriveCarPlayTileInputs,
        units: DriveUnitPreference,
        link: String
    ) -> [DriveCarPlayReadingSection] {
        typealias T = DriveCarPlayTiles
        typealias Row = DriveCarPlayReading
        func row(_ tile: DriveCarPlayTile) -> Row {
            let reading = tile.value == T.missing || tile.unit.isEmpty ? tile.value : "\(tile.value) \(tile.unit)"
            return Row(title: tile.title, value: reading, detail: tile.note, symbol: tile.symbol)
        }
        func extra(_ title: String, _ value: String, _ detail: String, _ symbol: String) -> Row {
            Row(title: title, value: value, detail: value == T.missing ? "Not read" : detail, symbol: symbol)
        }
        let amps = extra("HV current", T.format(input.hvCurrentAmps, "%.0f A"), "OBD", "bolt.horizontal.fill")
        let motor = extra("Motor temp", T.temperature(input.motorTempC, units), "OBD", "engine.combustion.fill")
        let outside = extra("Outside", T.temperature(input.ambientC, units), "OBD", "thermometer.sun")
        let volts = extra("12 V", T.format(input.moduleVolts, "%.1f V"), "Module", "minus.plus.batteryblock")
        let torque = extra(
            "Torque",
            T.finite(input.torqueNm).map { "\(Int(units.torque.convert(newtonMeters: abs($0)).rounded())) \(units.torque.label)" } ?? T.missing,
            "est.", "gearshape.2.fill"
        )
        let peak = extra(
            "Peak power",
            input.peakPowerKW > 0 ? "\(Int(units.power.convert(kilowatts: input.peakPowerKW).rounded())) \(units.power.label)" : T.missing,
            "This trip, est.", "bolt.fill"
        )
        let top = extra("Top speed", T.speed(input.maxSpeedKph, units), "This trip", "gauge.high")
        let avg = extra("Avg speed", T.speed(input.avgSpeedKph, units), "Moving, this trip", "gauge.medium")
        let trip = extra("Trip", T.distance(input.tripKm, units, decimals: 1), "Since connect", "point.topleft.down.to.point.bottomright.curvepath")
        let net = extra("Energy used", T.format(input.netKWh, "%.1f kWh"), "Net, est.", "bolt.batteryblock")
        let recovered = extra("Recovered", T.format(input.regenKWh, "%.1f kWh"), "Regen, est.", "arrow.triangle.2.circlepath")
        let score = extra("Regen score", T.format(input.regenScore.map { $0 * 100 }, "%.0f %%"), "Braking energy kept", "leaf.arrow.triangle.circlepath")
        let linkRow = Row(title: "Link", value: link, detail: "", symbol: "antenna.radiowaves.left.and.right")
        let gps = extra("GPS speed", T.speed(input.gpsSpeedKph, units), "Phone", "location.fill")
        let hours = extra(
            "Range hours",
            T.format(T.rangeHours(input), "%.1f h"),
            "Planning range at this speed, est.",
            "clock.arrow.circlepath"
        )
        let load = extra("Engine load", T.format(input.engineLoadPercent, "%.0f %%"), "OBD", "gauge.medium")
        let throttle = extra("Throttle", T.format(input.throttlePercent, "%.0f %%"), "OBD", "pedal.accelerator")
        let life = extra(
            "Remaining life",
            T.format(input.remainingLifePercent, input.layout == .ev ? "%.1f %%" : "%.0f %%"),
            input.layout == .ev ? "HD, not SoH" : "Not SoH",
            "battery.100percent"
        )
        let capacity = extra("Capacity", T.format(input.capacityAh, "%.1f Ah"), "OBD", "minus.plus.batteryblock")
        let altitude = extra(
            "Altitude",
            T.finite(input.altitudeMeters).map {
                String(format: "%.0f", units.altitude(fromMeters: $0)) + " " + units.altitudeLabel
            } ?? T.missing,
            "GPS",
            "mountain.2.fill"
        )
        let heading = extra(
            "Heading",
            T.heading(input.headingDegrees),
            "Phone",
            "location.north.line.fill"
        )
        let pressure = extra(
            "Barometer",
            T.finite(input.pressureKPa).map {
                String(format: "%.\(units.pressureDigits)f", units.pressure(fromKilopascals: $0)) + " " + units.pressureLabel
            } ?? T.missing,
            "Phone cabin",
            "barometer"
        )
        let phoneBattery = extra(
            "Phone battery",
            T.finite(input.phoneBattery).map { String(format: "%.0f %%", $0 * 100) } ?? T.missing,
            "Phone",
            "iphone"
        )
        let weatherTemp = extra("Weather", T.temperature(input.weatherTempC, units), "Open-Meteo", "cloud.sun.fill")
        let wind = extra(
            "Wind",
            T.finite(input.windSpeedMps).map {
                String(format: "%.0f", units.speed(fromKph: $0 * 3.6)) + " " + units.speed.label
            } ?? T.missing,
            "Open-Meteo",
            "wind"
        )
        let headwind = extra(
            "Headwind",
            T.finite(input.headwindMps).map {
                String(format: "%+.0f", units.speed(fromKph: $0 * 3.6)) + " " + units.speed.label
            } ?? T.missing,
            "Wind along course",
            "wind"
        )
        let paceRows = [
            row(T.diminishingReturn(input, units: units)),
            row(T.pace(input, units: units)),
            hours,
        ]
        let phoneRows = [
            gps, row(T.grade(input)), altitude, heading, row(T.gForce(input)),
            pressure, phoneBattery,
        ]
        let weatherRows = [weatherTemp, wind, headwind, outside, linkRow]

        switch input.layout {
        case .ev:
            return [
                DriveCarPlayReadingSection(header: "Battery", rows: [
                    row(T.charge(input)), row(T.power(input, units: units)), row(T.flow(input)),
                    amps, row(T.packTemp(input, units: units)), motor, volts, capacity, life,
                ]),
                DriveCarPlayReadingSection(header: "Range and energy", rows: [
                    row(T.range(input, units: units)), row(T.weatherRange(input, units: units)),
                    row(T.efficiency(input, units: units)), net, recovered, score,
                ]),
                DriveCarPlayReadingSection(header: "Pace", rows: paceRows),
                DriveCarPlayReadingSection(header: "Drive", rows: [
                    row(T.speed(input, units: units)), torque, peak, top, avg, trip, row(T.skill(input)),
                ]),
                DriveCarPlayReadingSection(header: "Phone", rows: phoneRows),
                DriveCarPlayReadingSection(header: "Outside and link", rows: weatherRows),
            ]
        case .evStandard, .powertrain:
            var car = [row(T.speed(input, units: units))]
            if input.layout == .powertrain {
                car += [
                    row(T.rpm(input)), row(T.coolant(input, units: units)), row(T.fuel(input, units: units)),
                    load, throttle,
                ]
            }
            // From the fuel level and the chosen car's tank and mpg.
            if input.rangeMiles != nil { car.append(row(T.range(input, units: units))) }
            if let used = FuelFigures.used(input, units) {
                car.append(extra("Fuel used", used, "This trip, est.", "fuelpump"))
            }
            if let economy = FuelFigures.economy(input, units) {
                car.append(extra("Economy", economy, "Published combined", "leaf.fill"))
            }
            car += [volts, outside]
            return [
                DriveCarPlayReadingSection(header: "Car", rows: car),
                DriveCarPlayReadingSection(header: "Pace", rows: paceRows),
                DriveCarPlayReadingSection(header: "Trip", rows: [top, avg, trip, row(T.skill(input))]),
                DriveCarPlayReadingSection(header: "Phone", rows: phoneRows),
                DriveCarPlayReadingSection(header: "Outside and link", rows: weatherRows),
            ]
        }
    }

    /// Phone-first readings (rebuild): a "Phone" section built from the
    /// phone tiles that actually have data, ahead of the layout sections.
    /// Only measured values appear — the phone section never shows a dash.
    public static func makePhoneFirst(
        _ input: DriveCarPlayTileInputs,
        units: DriveUnitPreference,
        link: String
    ) -> [DriveCarPlayReadingSection] {
        let phoneKinds: [DriveCarPlayTile.Kind] = [
            .speed, .diminishingReturn, .pace, .zeroToSixty, .cabinAir, .gForce, .trip, .heading, .grade, .altitude, .bestRangeSpeed,
        ]
        let rows = DriveCarPlayTiles.makePhoneFirst(input, units: units)
            .filter { phoneKinds.contains($0.kind) }
            .map { tile in
                DriveCarPlayReading(
                    title: tile.title,
                    value: tile.unit.isEmpty ? tile.value : "\(tile.value) \(tile.unit)",
                    // The readings list has room for the reason, not just the action.
                    detail: tile.kind == .cabinAir ? input.cabinAir?.advice?.text ?? tile.note : tile.note,
                    symbol: tile.symbol
                )
            }
        guard !rows.isEmpty else { return make(input, units: units, link: link) }
        let sections = make(input, units: units, link: link)
        // Same gate as DriveSignalSet.hasOBD: any car signal at all.
        let obdLive = (input.speedSource == "GPS" ? nil : input.speedKph) != nil
            || input.socPercent != nil || input.powerKW != nil || input.rpm != nil
            || input.coolantC != nil || input.fuelPercent != nil || input.moduleVolts != nil
        guard !obdLive else {
            return [DriveCarPlayReadingSection(header: "Phone", rows: rows)] + sections
        }
        // No adapter live: the layout sections are pages of dashes. Drop
        // the rows that read nothing and any section left empty; rows with
        // real values (link state, weather, planning estimates) stay.
        let trimmed = sections.compactMap { section -> DriveCarPlayReadingSection? in
            let kept = section.rows.filter { $0.value != DriveCarPlayTiles.missing }
            return kept.isEmpty ? nil : DriveCarPlayReadingSection(header: section.header, rows: kept)
        }
        return [DriveCarPlayReadingSection(header: "Phone", rows: rows)] + trimmed
    }
}
