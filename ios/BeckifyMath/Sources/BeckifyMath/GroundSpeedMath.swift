import Foundation

// Ground Speed & Time Savings.
// Pure math for the speed tool: unit conversions, minutes per 100 mi / km, the
// diminishing return of "+10 faster", trip time versus a reference speed, the
// plotted curve, and GPS reading classification. No UIKit, no CoreLocation.

/// Speed units the tool shows. Factors are exact definitions.
public enum GroundSpeedUnit: String, CaseIterable, Sendable {
    case metersPerSecond
    case milesPerHour
    case kilometersPerHour
    case knots
    case feetPerSecond

    /// Meters per second in one of this unit.
    public var metersPerSecond: Double {
        switch self {
        case .metersPerSecond: return 1
        case .milesPerHour: return 0.44704
        case .kilometersPerHour: return 1.0 / 3.6
        case .knots: return 1852.0 / 3600.0
        case .feetPerSecond: return 0.3048
        }
    }

    public var label: String {
        switch self {
        case .metersPerSecond: return "m/s"
        case .milesPerHour: return "mph"
        case .kilometersPerHour: return "km/h"
        case .knots: return "kn"
        case .feetPerSecond: return "ft/s"
        }
    }
}

/// US (miles, mph) or metric (km, km/h). Drives presets, ranges, and the "per 100" distance.
public enum GroundUnitSystem: String, CaseIterable, Sendable {
    case us
    case metric

    public var speedUnit: GroundSpeedUnit { self == .us ? .milesPerHour : .kilometersPerHour }
    public var speedLabel: String { speedUnit.label }
    public var distanceLabel: String { self == .us ? "mi" : "km" }
    /// "100 mi" or "100 km".
    public var per100Label: String { "100 \(distanceLabel)" }
    public var displayName: String { self == .us ? "US" : "Metric" }

    /// Manual slider range in `speedLabel` units.
    public var sliderRange: ClosedRange<Double> { self == .us ? 5...120 : 10...200 }
    /// Range plotted on the diminishing-returns curve.
    public var curveRange: ClosedRange<Double> { self == .us ? 10...120 : 15...200 }
    /// Top of the primary speed gauge.
    public var gaugeMaxSpeed: Double { sliderRange.upperBound }
    /// Slow end of the minutes and marginal gauges (the steepest part of the curve that matters on a road).
    public var gaugeLowSpeed: Double { self == .us ? 30 : 50 }

    public var defaultManualSpeed: Double { self == .us ? 65 : 100 }
    public var defaultReference: Double { self == .us ? 65 : 100 }
    public var referencePresets: [Double] { self == .us ? [55, 60, 65, 70] : [90, 100, 110] }
    public var tripDistancePresets: [Double] {
        self == .us ? [10, 25, 50, 100, 250] : [10, 25, 50, 100, 250, 400]
    }
    public var defaultTripDistance: Double { 100 }
    /// Quick comparison chips.
    public var comparisonSpeeds: [Double] { self == .us ? [55, 65, 75, 85] : [90, 100, 110, 130] }

    /// Convert a value in this system's speed unit to meters per second.
    public func metersPerSecond(fromSpeed speed: Double) -> Double { speed * speedUnit.metersPerSecond }
    /// Convert meters per second to this system's speed unit.
    public func speed(fromMetersPerSecond mps: Double) -> Double { mps / speedUnit.metersPerSecond }
}

/// One sample of t(v) = 6000 / v for plotting.
public struct GroundCurvePoint: Equatable, Sendable {
    public var speed: Double
    public var minutesPer100: Double
}

/// Normalized plot position of the current speed. x and y are 0...1 (y = 1 is the slowest sample).
public struct GroundCurveMarker: Equatable, Sendable {
    public var x: Double
    public var y: Double
    /// True when the speed lies outside the plotted range and the marker is pinned to an edge.
    public var isClamped: Bool
}

/// One row of the quick comparison table.
public struct GroundComparisonRow: Equatable, Sendable {
    public var speed: Double
    public var minutesPer100: Double
    public var tripMinutes: Double
    /// Minutes saved against the reference over the trip. Negative means slower than the reference.
    public var savedVsReference: Double
}

/// What a raw GPS speed means.
public enum GroundGPSMotion: Equatable, Sendable {
    /// Negative (CoreLocation's "no value") or non-finite.
    case invalid
    /// Below the stopped threshold.
    case stationary
    case moving
}

/// Horizontal-fix quality from `horizontalAccuracy` meters.
public enum GroundFixQuality: String, Equatable, Sendable {
    case none
    case good
    case fair
    case poor

    public var label: String {
        switch self {
        case .none: return "No fix"
        case .good: return "Good"
        case .fair: return "Fair"
        case .poor: return "Poor"
        }
    }
}

public enum GroundSpeedMath {
    /// Below this the phone is treated as stopped (about 1 mph).
    public static let stationaryThresholdMetersPerSecond: Double = 0.5
    /// Below this, minutes per 100 grows without bound and is not shown (3 mph).
    public static let minimumEstimableMetersPerSecond: Double = 3 * 0.44704
    /// A GPS reading older than this is stale.
    public static let staleAfterSeconds: Double = 5
    /// The "next +N faster" step.
    public static let defaultStep: Double = 10

    // MARK: Units

    public static func convert(_ value: Double, from: GroundSpeedUnit, to: GroundSpeedUnit) -> Double? {
        guard value.isFinite else { return nil }
        return value * from.metersPerSecond / to.metersPerSecond
    }

    // MARK: Minutes per 100 and marginal savings

    /// Minutes to cover 100 distance units at `speed`: 6000 / v. Nil unless speed is finite and > 0.
    public static func minutesPer100(speed: Double) -> Double? {
        guard speed.isFinite, speed > 0 else { return nil }
        return 6000 / speed
    }

    /// Minutes saved per 100 distance units by going `step` faster: 6000/v − 6000/(v+step).
    public static func marginalMinutesSaved(speed: Double, step: Double = defaultStep) -> Double? {
        guard speed.isFinite, speed > 0, step.isFinite, step > 0 else { return nil }
        return 6000 / speed - 6000 / (speed + step)
    }

    /// Fraction (0...1) of the travel time at `speed` that going `step` faster removes.
    public static func fractionTimeSaved(speed: Double, step: Double = defaultStep) -> Double? {
        guard let saved = marginalMinutesSaved(speed: speed, step: step), let base = minutesPer100(speed: speed) else { return nil }
        return saved / base
    }

    /// Same as `fractionTimeSaved`, in percent.
    public static func percentTimeSaved(speed: Double, step: Double = defaultStep) -> Double? {
        fractionTimeSaved(speed: speed, step: step).map { $0 * 100 }
    }

    // MARK: Trips

    /// Minutes for `distance` at `speed`: t = 60·d/v.
    public static func tripMinutes(distance: Double, speed: Double) -> Double? {
        guard distance.isFinite, distance >= 0, speed.isFinite, speed > 0 else { return nil }
        return 60 * distance / speed
    }

    /// Minutes saved over `distance` versus `reference`: 60·D·(1/vref − 1/v). Negative when slower than the reference.
    public static func tripMinutesSaved(distance: Double, speed: Double, reference: Double) -> Double? {
        guard distance.isFinite, distance >= 0,
              speed.isFinite, speed > 0,
              reference.isFinite, reference > 0 else { return nil }
        return 60 * distance * (1 / reference - 1 / speed)
    }

    // MARK: Curve

    /// `count` evenly spaced samples of t(v) across `range`. Always strictly decreasing in minutes.
    public static func curve(range: ClosedRange<Double>, count: Int = 60) -> [GroundCurvePoint] {
        guard range.lowerBound.isFinite, range.upperBound.isFinite,
              range.lowerBound > 0, range.upperBound > range.lowerBound else { return [] }
        let n = max(2, count)
        return (0..<n).map { i in
            let v = range.lowerBound + (range.upperBound - range.lowerBound) * Double(i) / Double(n - 1)
            return GroundCurvePoint(speed: v, minutesPer100: 6000 / v)
        }
    }

    public static func curve(system: GroundUnitSystem, count: Int = 60) -> [GroundCurvePoint] {
        curve(range: system.curveRange, count: count)
    }

    /// Normalized marker for `speed` on the curve over `range`. Nil for a non-positive or non-finite speed.
    public static func markerPosition(speed: Double, range: ClosedRange<Double>) -> GroundCurveMarker? {
        guard speed.isFinite, speed > 0,
              range.lowerBound > 0, range.upperBound > range.lowerBound else { return nil }
        let clamped = min(max(speed, range.lowerBound), range.upperBound)
        let x = (clamped - range.lowerBound) / (range.upperBound - range.lowerBound)
        let tSlow = 6000 / range.lowerBound
        let tFast = 6000 / range.upperBound
        let y = (6000 / clamped - tFast) / (tSlow - tFast)
        return GroundCurveMarker(x: x, y: y, isClamped: clamped != speed)
    }

    // MARK: Comparison table

    public static func comparisonRows(
        system: GroundUnitSystem,
        tripDistance: Double,
        reference: Double
    ) -> [GroundComparisonRow] {
        system.comparisonSpeeds.compactMap { v in
            guard let per100 = minutesPer100(speed: v),
                  let trip = tripMinutes(distance: tripDistance, speed: v),
                  let saved = tripMinutesSaved(distance: tripDistance, speed: v, reference: reference)
            else { return nil }
            return GroundComparisonRow(speed: v, minutesPer100: per100, tripMinutes: trip, savedVsReference: saved)
        }
    }

    // MARK: Gauge fills (0...1)

    /// Primary speed gauge fill.
    public static func speedGaugeFill(speed: Double, system: GroundUnitSystem) -> Double {
        guard speed.isFinite, speed > 0 else { return 0 }
        return min(1, speed / system.gaugeMaxSpeed)
    }

    /// Minutes gauge fill: empty at the slow end, full at the top speed (less time = fuller arc).
    public static func minutesGaugeFill(speed: Double, system: GroundUnitSystem) -> Double {
        guard let t = minutesPer100(speed: speed),
              let slow = minutesPer100(speed: system.gaugeLowSpeed),
              let fast = minutesPer100(speed: system.gaugeMaxSpeed) else { return 0 }
        return min(1, max(0, (slow - t) / (slow - fast)))
    }

    /// Marginal gauge fill: the +10 saving relative to the saving at the slow end of the gauge.
    public static func marginalGaugeFill(speed: Double, system: GroundUnitSystem) -> Double {
        guard let saved = marginalMinutesSaved(speed: speed),
              let top = marginalMinutesSaved(speed: system.gaugeLowSpeed) else { return 0 }
        return min(1, max(0, saved / top))
    }

    // MARK: GPS

    /// Classify a `CLLocation.speed` (m/s). Negative or non-finite means the system has no value.
    public static func classifyGPSSpeed(_ metersPerSecond: Double) -> GroundGPSMotion {
        guard metersPerSecond.isFinite, metersPerSecond >= 0 else { return .invalid }
        return metersPerSecond < stationaryThresholdMetersPerSecond ? .stationary : .moving
    }

    /// Classify `CLLocation.horizontalAccuracy` (m). Negative or non-finite means no fix.
    public static func fixQuality(horizontalAccuracy: Double) -> GroundFixQuality {
        guard horizontalAccuracy.isFinite, horizontalAccuracy >= 0 else { return .none }
        if horizontalAccuracy <= 10 { return .good }
        if horizontalAccuracy <= 30 { return .fair }
        return .poor
    }

    /// `CLLocation.speedAccuracy` (m/s) when valid, else nil.
    public static func validSpeedAccuracy(_ metersPerSecond: Double) -> Double? {
        metersPerSecond.isFinite && metersPerSecond >= 0 ? metersPerSecond : nil
    }

    /// True when a moving speed is fast enough for minutes per 100 to mean something.
    public static func isEstimable(metersPerSecond: Double) -> Bool {
        metersPerSecond.isFinite && metersPerSecond >= minimumEstimableMetersPerSecond
    }

    /// True when the last reading is older than `staleAfterSeconds` (or its age is unusable).
    public static func isStale(ageSeconds: Double) -> Bool {
        !ageSeconds.isFinite || ageSeconds < 0 || ageSeconds > staleAfterSeconds
    }

    // MARK: Formatting

    /// "12.3 min", or "1 h 25.7 min" from 60 minutes up. Negative values keep a leading "−". Nil for non-finite.
    public static func formatMinutes(_ minutes: Double) -> String? {
        guard minutes.isFinite else { return nil }
        let tenths = Int((abs(minutes) * 10).rounded())
        let sign = (minutes < 0 && tenths > 0) ? "−" : ""
        let hours = tenths / 600
        let rest = Double(tenths % 600) / 10
        if hours == 0 { return "\(sign)\(String(format: "%.1f", rest)) min" }
        return "\(sign)\(hours) h \(String(format: "%.1f", rest)) min"
    }

    /// "saves 3.2 min", "loses 3.2 min", or "same time" (within 0.05 min). Nil for non-finite.
    public static func savingsPhrase(_ minutes: Double) -> String? {
        guard minutes.isFinite else { return nil }
        if abs(minutes) < 0.05 { return "same time" }
        guard let text = formatMinutes(abs(minutes)) else { return nil }
        return minutes > 0 ? "saves \(text)" : "loses \(text)"
    }
}
