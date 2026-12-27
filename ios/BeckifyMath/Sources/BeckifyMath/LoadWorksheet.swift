import Foundation

public enum LoadWorksheetOccupancy: String, Codable, CaseIterable, Sendable {
    case dwelling
    case hospital
    case hotel
    case warehouse
    case other

    public var label: String {
        switch self {
        case .dwelling: return "Dwelling: 100 / 35 / 25%"
        case .hospital: return "Hospital: 100%"
        case .hotel: return "Hotel / motel: 60 / 50 / 35%"
        case .warehouse: return "Warehouse storage: 100 / 50%"
        case .other: return "All others: 100%"
        }
    }

    /// NEC 2023 Table 220.45 lighting demand steps (upTo VA ceiling, factor). This was Table 220.42 before 2023.
    /// The 2020 edition removed the hospital row and raised the hotel steps from 50/40/30.
    public var lightingSteps: [(upTo: Double, factor: Double)] {
        switch self {
        case .dwelling: return [(3000, 1.0), (120_000, 0.35), (.infinity, 0.25)]
        case .hotel: return [(20_000, 0.60), (100_000, 0.50), (.infinity, 0.35)]
        case .warehouse: return [(12_500, 1.0), (.infinity, 0.50)]
        case .hospital, .other: return [(.infinity, 1.0)]
        }
    }
}

public enum LoadRowType: String, Codable, CaseIterable, Sendable, Hashable {
    case lighting
    case receptacle
    case continuous
    case motor
    case other

    public var label: String {
        switch self {
        case .lighting: return "Lighting"
        case .receptacle: return "Receptacle"
        case .continuous: return "Continuous"
        case .motor: return "Motor"
        case .other: return "Other"
        }
    }
}

public struct LoadWorksheetRow: Equatable, Sendable, Identifiable {
    public var id: String
    public var description: String
    public var type: LoadRowType
    public var quantity: Double
    public var vaEach: Double

    public init(
        id: String = UUID().uuidString,
        description: String,
        type: LoadRowType,
        quantity: Double = 1,
        vaEach: Double
    ) {
        self.id = id
        self.description = description
        self.type = type
        self.quantity = quantity
        self.vaEach = vaEach
    }

    public var connectedVA: Double { quantity * vaEach }
}

public struct LoadWorksheetResult: Equatable, Sendable {
    public var connectedVA: Double
    public var lightingConnectedVA: Double
    public var lightingDemandVA: Double
    /// After the 220.47 steps. Zero for a dwelling, where receptacle VA joins the lighting (220.52).
    public var receptacleDemandVA: Double
    /// Motors at 100 %, plus 25 % of the largest one (430.24).
    public var motorDemandVA: Double
    /// Everything that is not lighting, after demand: receptacles, motors, continuous and other loads.
    public var otherDemandVA: Double
    public var continuousAddVA: Double
    public var totalDemandVA: Double
    public var spareVA: Double
    public var grandTotalVA: Double
    public var amps: Double
    public var voltage: Double
    public var phases: Int
    public var formula: String
}

/// NEC 220 feeder/service worksheet (simplified commercial path). Design aid.
public enum LoadWorksheet {
    /// NEC 220.47: non-dwelling receptacle load, first 10 kVA at 100 % and the rest at 50 %.
    public static let receptacleSteps: [(upTo: Double, factor: Double)] = [(10_000, 1.0), (.infinity, 0.50)]

    public static func lightingDemand(connectedVA: Double, occupancy: LoadWorksheetOccupancy) -> Double {
        stepped(connectedVA, occupancy.lightingSteps)
    }

    private static func stepped(_ connectedVA: Double, _ steps: [(upTo: Double, factor: Double)]) -> Double {
        var remaining = max(0, connectedVA)
        var previous = 0.0
        var demand = 0.0
        for step in steps {
            let band = min(remaining, step.upTo - previous)
            if band <= 0 { break }
            demand += band * step.factor
            remaining -= band
            previous = step.upTo
            if remaining <= 1e-9 { break }
        }
        return demand
    }

    /// `largestMotorVA` is for a motor row that lumps several motors together. Without it, the largest
    /// single motor is the largest `vaEach` in the motor rows.
    public static func calculate(
        rows: [LoadWorksheetRow],
        occupancy: LoadWorksheetOccupancy,
        voltage: Double,
        phases: Int,
        sparePercent: Double = 0,
        largestMotorVA: Double? = nil
    ) throws -> LoadWorksheetResult {
        let v = try Positive.require(voltage, name: "Voltage")
        guard phases == 1 || phases == 3 else {
            throw CalcError.outOfRange("Phases must be 1 or 3.")
        }
        let spare = max(0, sparePercent)
        guard spare.isFinite else { throw CalcError.outOfRange("Spare percent must be finite.") }

        var lighting = 0.0
        var receptacle = 0.0
        var motor = 0.0
        var largestMotor = 0.0
        var other = 0.0
        var continuousExtra = 0.0
        var connected = 0.0

        for row in rows {
            let va = row.connectedVA
            guard va.isFinite, va >= 0, row.quantity.isFinite, row.quantity >= 0 else {
                throw CalcError.outOfRange("Load row values must be finite and not negative.")
            }
            connected += va
            switch row.type {
            case .lighting:
                lighting += va
            case .continuous:
                // NEC 210.19(A)(1) / 215.2(A)(1) / 230.42(A): continuous loads count at 125%.
                // `continuousExtra` is the 25% that was added, reported separately for display.
                other += va * 1.25
                continuousExtra += va * 0.25
            case .motor:
                motor += va
                if row.quantity > 0 { largestMotor = max(largestMotor, min(va, row.vaEach)) }
            case .receptacle:
                receptacle += va
            case .other:
                other += va
            }
        }

        if let entered = largestMotorVA {
            guard entered.isFinite, entered >= 0 else {
                throw CalcError.outOfRange("Largest motor VA must not be negative.")
            }
            guard entered <= motor + 1e-6 else {
                throw CalcError.outOfRange("The largest motor cannot be more than the total motor VA.")
            }
            largestMotor = entered
        }
        // 220.52: a dwelling's small-appliance and laundry circuits join the general lighting before demand.
        if occupancy == .dwelling {
            lighting += receptacle
            receptacle = 0
        }
        let receptacleDemand = stepped(receptacle, receptacleSteps)
        let motorDemand = motor + largestMotor * 0.25
        other += receptacleDemand + motorDemand

        let lightingDemand = lightingDemand(connectedVA: lighting, occupancy: occupancy)
        let demand = lightingDemand + other
        let spareVA = demand * spare / 100
        let grand = demand + spareVA
        let amps = phases == 3 ? grand / (sqrt(3) * v) : grand / v

        return LoadWorksheetResult(
            connectedVA: connected,
            lightingConnectedVA: lighting,
            lightingDemandVA: lightingDemand,
            receptacleDemandVA: receptacleDemand,
            motorDemandVA: motorDemand,
            otherDemandVA: other,
            continuousAddVA: continuousExtra,
            totalDemandVA: demand,
            spareVA: spareVA,
            grandTotalVA: grand,
            amps: amps,
            voltage: v,
            phases: phases,
            formula: "Lighting × Table 220.45; receptacles × 220.47; motors + 25% of the largest (430.24); continuous × 125%; I = VA / (√3·V) or VA / V"
        )
    }
}
