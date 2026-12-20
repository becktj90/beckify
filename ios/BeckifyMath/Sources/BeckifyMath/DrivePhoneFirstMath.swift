import Foundation

// MARK: - Drive rebuild: phone-first math
//
// The Dec 20, 2026 rebuild foundation. Everything here is pure Swift so
// `swift test` verifies it on Linux CI, and none of it needs a car, a
// profile, or an OBD adapter: GPS speed, phone motion, and GPS trip data
// are the core signals, and OBD readings only add tiles on top.
//
// Rules carried from the spec:
// - A missing signal removes its tile. Nothing renders as a placeholder.
// - Estimates are always labeled est. by the tile layer; the math here
//   reports when a figure rests on defaults instead of measurements.

// MARK: Diminishing return and pace (Ground Speed math)

/// Time-cost of speed over a fixed 100-unit leg, the math behind Beckify's
/// Ground Speed feature, finished here as Drive's diminishing-return gauge.
public enum DiminishingReturnMath {
    /// Below this speed (display units per hour) the gauge is blank: the
    /// saving is enormous and meaningless in a parking lot.
    public static let minimumSpeed = 5.0

    /// Minutes to cover 100 units at `speed` (units per hour).
    /// 100 km at 50 km/h is 120 minutes; 100 mi at 50 mph is 120 minutes.
    public static func paceMinutesPer100(speed: Double) -> Double? {
        guard speed.isFinite, speed > 0 else { return nil }
        return 100.0 / speed * 60.0
    }

    /// Minutes saved over the next 100 units by going `step` faster.
    /// Falls steeply as speed rises — that fall is the whole point.
    public static func minutesSavedPer100(speed: Double, step: Double = 10) -> Double? {
        guard speed.isFinite, step.isFinite, step > 0, speed >= minimumSpeed else { return nil }
        guard let now = paceMinutesPer100(speed: speed),
              let faster = paceMinutesPer100(speed: speed + step) else { return nil }
        let saved = now - faster
        return saved > 0 ? saved : nil
    }

    /// Fraction of the gauge to light, against a cited scale: the saving at
    /// the minimum display speed (5 → 15) counts as full. At 5 the saving is
    /// 100·60·(1/5 − 1/15) = 800 minutes, far off any road scale, so the
    /// scale is anchored at 25 → 35 instead: 100·60·(1/25 − 1/35) ≈ 68.6 min.
    public static let fullScaleMinutesSaved: Double = 100.0 * 60.0 * (1.0 / 25.0 - 1.0 / 35.0)

    public static func gaugeFraction(speed: Double, step: Double = 10) -> Double? {
        guard let saved = minutesSavedPer100(speed: speed, step: step) else { return nil }
        return min(1, saved / fullScaleMinutesSaved)
    }
}

// MARK: Best range speed (spec item 5)

/// The cruising speed that maximizes range, from an energy-per-distance
/// model. Energy per km at speed v (km/h):
///
///     E(v) = 1000 · P_fixed / v   (accessory/HVAC load, spread over distance)
///          + R                     (rolling resistance, ~constant per km)
///          + A · v²                (aerodynamic drag, per km)
///
/// dE/dv = 0 gives v* = (1000 · P_fixed / (2A))^(1/3). Rolling resistance
/// shifts the level of the curve, not the location of its minimum.
///
/// A is calibrated from a measured efficiency when one exists (OBD trip
/// Wh/mi at a known speed); otherwise the cited defaults are used and the
/// result rests on defaults. The answer is always an estimate.
public enum BestRangeSpeed {
    /// Fixed electrical load with the car awake and HVAC on low, kW.
    public static let defaultAccessoryKW = 0.5
    /// Rolling-resistance energy, Wh/km, typical compact EV / small car.
    public static let defaultRollingWhPerKm = 55.0
    /// Aero coefficient in Wh/km per (km/h)², typical compact car shape.
    public static let defaultAeroWhPerKmPerKph2 = 0.012

    /// Plausible road band for the answer, km/h. Outside it the model is
    /// extrapolating past anything the inputs can support.
    public static let speedBandKph = 15.0...90.0

    public struct Estimate: Equatable, Sendable {
        public var speedKph: Double
        /// True when the aero coefficient came from defaults, not a measurement.
        public var usesDefaults: Bool
        public init(speedKph: Double, usesDefaults: Bool) {
            self.speedKph = speedKph
            self.usesDefaults = usesDefaults
        }
    }

    /// Aero coefficient implied by a measured efficiency at a known speed.
    /// Nil when the measurement cannot support one (too slow, or the fixed
    /// and rolling terms already meet/exceed the measured total).
    public static func calibratedAeroCoefficient(
        measuredWhPerKm: Double,
        measuredSpeedKph: Double,
        accessoryKW: Double = defaultAccessoryKW,
        rollingWhPerKm: Double = defaultRollingWhPerKm
    ) -> Double? {
        guard measuredWhPerKm.isFinite, measuredSpeedKph.isFinite,
              measuredWhPerKm > 0, measuredSpeedKph >= 30 else { return nil }
        let fixed = 1_000 * accessoryKW / measuredSpeedKph
        let aero = measuredWhPerKm - rollingWhPerKm - fixed
        guard aero > 0 else { return nil }
        return aero / (measuredSpeedKph * measuredSpeedKph)
    }

    /// The range-maximizing speed, or nil when there is no efficiency
    /// figure at all to stand on (measured or defaulted) — the tile layer
    /// shows nothing in that case, per the spec's "never fabricate" rule.
    ///
    /// - Parameters:
    ///   - measuredWhPerKm: this trip's measured efficiency, if any.
    ///   - measuredSpeedKph: the speed that efficiency was measured at
    ///     (trip average moving speed), required for calibration.
    ///   - planningWhPerKm: a defaulted planning efficiency, used only to
    ///     decide the figure is supportable; calibration still needs a
    ///     measurement, so a defaults-only answer reports `usesDefaults`.
    public static func estimate(
        measuredWhPerKm: Double? = nil,
        measuredSpeedKph: Double? = nil,
        planningWhPerKm: Double? = nil,
        accessoryKW: Double = defaultAccessoryKW,
        rollingWhPerKm: Double = defaultRollingWhPerKm
    ) -> Estimate? {
        guard measuredWhPerKm != nil || planningWhPerKm != nil else { return nil }
        var aero = defaultAeroWhPerKmPerKph2
        var usesDefaults = true
        if let measuredWhPerKm, let measuredSpeedKph,
           let calibrated = calibratedAeroCoefficient(
               measuredWhPerKm: measuredWhPerKm,
               measuredSpeedKph: measuredSpeedKph,
               accessoryKW: accessoryKW,
               rollingWhPerKm: rollingWhPerKm
           ) {
            aero = calibrated
            usesDefaults = false
        }
        guard accessoryKW > 0, aero > 0 else { return nil }
        let optimum = pow(1_000 * accessoryKW / (2 * aero), 1.0 / 3.0)
        guard optimum.isFinite else { return nil }
        return Estimate(
            speedKph: min(max(optimum, speedBandKph.lowerBound), speedBandKph.upperBound),
            usesDefaults: usesDefaults
        )
    }
}

// MARK: GPS speed smoothing

/// Exponential smoothing for GPS speed with outlier rejection: a fix that
/// would need more than `maxAccelMps2` of acceleration from the last
/// accepted value is treated as GPS noise and dropped, so the hero needle
/// never jumps 0 → 180 on a bad fix.
public struct GPSSpeedSmoother: Equatable, Sendable {
    public let alpha: Double
    public let maxAccelMps2: Double
    public private(set) var smoothedMps: Double?
    private var lastAcceptedAt: TimeInterval?

    public init(alpha: Double = 0.35, maxAccelMps2: Double = 8) {
        self.alpha = min(max(alpha, 0), 1)
        self.maxAccelMps2 = maxAccelMps2
    }

    /// Feed one GPS speed sample (m/s) with its timestamp (seconds).
    /// Returns the smoothed speed, or nil if the sample was rejected.
    @discardableResult
    public mutating func add(speedMps: Double, at time: TimeInterval) -> Double? {
        guard speedMps.isFinite, speedMps >= 0, time.isFinite else { return nil }
        guard let current = smoothedMps, let lastAt = lastAcceptedAt else {
            smoothedMps = speedMps
            lastAcceptedAt = time
            return smoothedMps
        }
        let dt = time - lastAt
        guard dt > 0 else { return nil }
        let accel = abs(speedMps - current) / dt
        guard accel <= maxAccelMps2 else { return nil }
        smoothedMps = current + alpha * (speedMps - current)
        lastAcceptedAt = time
        return smoothedMps
    }

    public mutating func reset() {
        smoothedMps = nil
        lastAcceptedAt = nil
    }
}

// MARK: Grade

/// Road grade from altitude change over horizontal distance. The estimator
/// in DriveInsightMath fits a window for the dashboard; this is the direct
/// two-point form for tests and short segments.
public enum GradeMath {
    /// Grade in percent, or nil without real travel (under 10 m) or with a
    /// result past the plausible road limit (±25 %, as in GradeEstimator).
    public static func gradePercent(riseMeters: Double, runMeters: Double) -> Double? {
        guard riseMeters.isFinite, runMeters.isFinite, runMeters >= 10 else { return nil }
        let percent = riseMeters / runMeters * 100
        return abs(percent) <= 25 ? percent : nil
    }

    /// "Level", "Uphill", or "Downhill" for a grade percent. Near-zero
    /// (under half a percent) reads Level.
    public static func gradeLabel(percent: Double) -> String? {
        guard percent.isFinite else { return nil }
        if abs(percent) < 0.5 { return "Level" }
        return percent > 0 ? "Uphill" : "Downhill"
    }
}

// MARK: GPS trip accumulation

/// Great-circle distance between two coordinates, km.
public enum DriveGeoMath {
    public static func distanceKm(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Double? {
        guard [lat1, lon1, lat2, lon2].allSatisfy(\.isFinite) else { return nil }
        let earthKm = 6_371.0
        let dLat = (lat2 - lat1) * .pi / 180
        let dLon = (lon2 - lon1) * .pi / 180
        let a = sin(dLat / 2) * sin(dLat / 2)
            + cos(lat1 * .pi / 180) * cos(lat2 * .pi / 180) * sin(dLon / 2) * sin(dLon / 2)
        return earthKm * 2 * atan2(sqrt(a), sqrt(1 - a))
    }
}

/// Trip computer fed by GPS fixes: distance by haversine, moving time,
/// average moving speed, and top speed. Fixes closer than the GPS noise
/// floor (5 m) or implying impossible speed (> 400 km/h) are ignored, so
/// a parked car does not accumulate wander distance.
public struct GPSTripAccumulator: Equatable, Sendable {
    public private(set) var distanceKm = 0.0
    public private(set) var movingSeconds = 0.0
    public private(set) var maxSpeedKph: Double?
    private var lastLat: Double?
    private var lastLon: Double?
    private var lastTime: TimeInterval?

    public init() {}

    public var averageMovingSpeedKph: Double? {
        guard movingSeconds >= 30, distanceKm > 0 else { return nil }
        return distanceKm / (movingSeconds / 3_600)
    }

    /// Feed one fix. `speedKph` is the fix's own speed when the receiver
    /// reports one; pass nil to derive it from position and time.
    public mutating func add(latitude: Double, longitude: Double, speedKph: Double?, at time: TimeInterval) {
        defer {
            lastLat = latitude
            lastLon = longitude
            lastTime = time
        }
        guard let lastLat, let lastLon, let lastTime else { return }
        guard let legKm = DriveGeoMath.distanceKm(lat1: lastLat, lon1: lastLon, lat2: latitude, lon2: longitude) else { return }
        let dt = time - lastTime
        guard dt > 0, legKm >= 0.005 else { return }
        let legSpeedKph = legKm / (dt / 3_600)
        guard legSpeedKph <= 400 else { return }
        distanceKm += legKm
        let speed = speedKph.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil } ?? legSpeedKph
        if speed >= 2 {
            movingSeconds += dt
            maxSpeedKph = max(maxSpeedKph ?? 0, speed)
        }
    }

    public mutating func reset() {
        distanceKm = 0
        movingSeconds = 0
        maxSpeedKph = nil
        lastLat = nil
        lastLon = nil
        lastTime = nil
    }
}

// MARK: Availability-driven tile planning

/// The signals Drive actually has right now. Phone signals are the core;
/// OBD signals are one optional input set among several. This replaces
/// layout-enum tile selection: tiles are built from what exists.
public struct DriveSignalSet: Equatable, Sendable {
    // Phone (core)
    public var gpsSpeedKph: Double?
    public var headingDegrees: Double?
    public var altitudeMeters: Double?
    public var gradePercent: Double?
    public var combinedG: Double?
    public var tripKm: Double?
    public var averageMovingSpeedKph: Double?
    // Planning / efficiency (either source)
    public var whPerMile: Double?
    public var planningUsesDefaults: Bool
    // OBD (optional layer)
    public var obdSpeedKph: Double?
    public var socPercent: Double?
    public var powerKW: Double?
    public var regenScore: Double?
    public var rangeMiles: Double?
    public var weatherRangeMiles: Double?
    public var packTempC: Double?
    public var rpm: Double?
    public var coolantC: Double?
    public var fuelPercent: Double?
    public var moduleVolts: Double?
    public var ambientC: Double?
    public var skillScore: Double?

    public init(
        gpsSpeedKph: Double? = nil,
        headingDegrees: Double? = nil,
        altitudeMeters: Double? = nil,
        gradePercent: Double? = nil,
        combinedG: Double? = nil,
        tripKm: Double? = nil,
        averageMovingSpeedKph: Double? = nil,
        whPerMile: Double? = nil,
        planningUsesDefaults: Bool = false,
        obdSpeedKph: Double? = nil,
        socPercent: Double? = nil,
        powerKW: Double? = nil,
        regenScore: Double? = nil,
        rangeMiles: Double? = nil,
        weatherRangeMiles: Double? = nil,
        packTempC: Double? = nil,
        rpm: Double? = nil,
        coolantC: Double? = nil,
        fuelPercent: Double? = nil,
        moduleVolts: Double? = nil,
        ambientC: Double? = nil,
        skillScore: Double? = nil
    ) {
        self.gpsSpeedKph = gpsSpeedKph
        self.headingDegrees = headingDegrees
        self.altitudeMeters = altitudeMeters
        self.gradePercent = gradePercent
        self.combinedG = combinedG
        self.tripKm = tripKm
        self.averageMovingSpeedKph = averageMovingSpeedKph
        self.whPerMile = whPerMile
        self.planningUsesDefaults = planningUsesDefaults
        self.obdSpeedKph = obdSpeedKph
        self.socPercent = socPercent
        self.powerKW = powerKW
        self.regenScore = regenScore
        self.rangeMiles = rangeMiles
        self.weatherRangeMiles = weatherRangeMiles
        self.packTempC = packTempC
        self.rpm = rpm
        self.coolantC = coolantC
        self.fuelPercent = fuelPercent
        self.moduleVolts = moduleVolts
        self.ambientC = ambientC
        self.skillScore = skillScore
    }

    /// Any OBD signal at all — the gate for the optional layer's tiles.
    public var hasOBD: Bool {
        obdSpeedKph != nil || socPercent != nil || powerKW != nil || rpm != nil
            || coolantC != nil || fuelPercent != nil || moduleVolts != nil
    }
}

/// Orders tile kinds phone-first, including a kind only when its signal
/// exists. Phone-only mode is the same list with the OBD kinds absent —
/// there is no separate phone-only layout to drift out of sync.
public enum DriveTilePlanner {
    public static func orderedKinds(for signals: DriveSignalSet) -> [DriveCarPlayTile.Kind] {
        var kinds: [DriveCarPlayTile.Kind] = []
        func add(_ kind: DriveCarPlayTile.Kind, when present: Bool) {
            if present, !kinds.contains(kind) { kinds.append(kind) }
        }
        // Phone core, hero first: GPS speed is the default source; an OBD
        // speed only stands in when GPS has nothing.
        let speed = signals.gpsSpeedKph ?? signals.obdSpeedKph
        add(.speed, when: speed != nil)
        add(.diminishingReturn, when: speed.map { $0 >= DiminishingReturnMath.minimumSpeed * 1.60934 } ?? false)
        add(.pace, when: speed != nil)
        add(.gForce, when: signals.combinedG != nil)
        add(.trip, when: signals.tripKm != nil)
        add(.heading, when: signals.headingDegrees != nil)
        add(.grade, when: signals.gradePercent != nil)
        add(.altitude, when: signals.altitudeMeters != nil)
        // Range family: only when an efficiency figure supports it.
        add(.bestRangeSpeed, when: signals.whPerMile != nil)
        add(.range, when: signals.rangeMiles != nil)
        add(.weatherRange, when: signals.weatherRangeMiles != nil)
        add(.efficiency, when: signals.whPerMile != nil)
        // OBD layer, appended in the established order when present.
        add(.charge, when: signals.socPercent != nil)
        add(.power, when: signals.powerKW != nil)
        add(.flow, when: signals.regenScore != nil)
        add(.packTemp, when: signals.packTempC != nil)
        add(.rpm, when: signals.rpm != nil)
        add(.coolant, when: signals.coolantC != nil)
        add(.fuel, when: signals.fuelPercent != nil)
        add(.moduleVolts, when: signals.moduleVolts != nil)
        add(.ambient, when: signals.ambientC != nil)
        add(.skill, when: signals.skillScore != nil)
        return kinds
    }
}
