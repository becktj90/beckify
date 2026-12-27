import Foundation

/// The fault codes a car stores, read and explained. Reading only: clearing
/// them erases what a mechanic needs, so nothing here can.
public enum TroubleCodes {
    // MARK: Reading

    /// How the car talks, which decides how it lays out its codes.
    public enum Bus: Equatable, Sendable {
        /// Sends a count, then that many codes.
        case can
        /// Sends three codes at a time, padded with zeros.
        case older
        case unknown

        /// From the adapter's answer to `ATDPN`: a protocol number, after an
        /// "A" when the adapter chose it. Protocols 1 to 5 predate CAN.
        public init(adapterReply: String) {
            var text = adapterReply.uppercased().filter { !$0.isWhitespace }
            if text.count == 2, text.hasPrefix("A") { text.removeFirst() }
            guard text.count == 1, let number = Int(text, radix: 16) else { self = .unknown; return }
            switch number {
            case 1...5: self = .older
            case 6...12: self = .can
            default: self = .unknown
            }
        }
    }

    /// The codes in a reply to `03` (stored) or `07` (pending). Nil when the
    /// car did not answer clearly, which is not the same as having none.
    public static func decode(reply: String, request: String, bus: Bus) -> [String]? {
        guard !OBDDecode.isFault(reply), let service = UInt8(request, radix: 16) else { return nil }
        let lines = reply.uppercased().split(whereSeparator: \.isNewline)
            .map { $0.filter { !$0.isWhitespace } }.filter { !$0.isEmpty }
        guard var messages = pieced(lines) else { return nil }
        for line in lines where !line.contains(":") && line.hasPrefix(String(format: "%02X", service + 0x40)) {
            guard let whole = bytes(line) else { return nil }
            messages.append(whole)
        }
        let answers = messages.filter { $0.first == service + 0x40 }.map { Array($0.dropFirst()) }
        guard !answers.isEmpty else { return nil }

        var codes: [String] = []
        for answer in answers {
            var pairs = answer
            if bus == .older {
                guard answer.count == 6 else { return nil }
            } else {
                // A count makes a whole answer's length odd. An even one is
                // cut short, or from an older car nobody identified: reading
                // it either way could invent codes.
                guard let count = answer.first.map(Int.init), answer.count > count * 2,
                      bus == .can || answer.count % 2 == 1 else { return nil }
                pairs = Array(answer[1..<(1 + count * 2)])
            }
            for index in stride(from: 0, to: pairs.count, by: 2) where pairs[index] != 0 || pairs[index + 1] != 0 {
                let code = name(pairs[index], pairs[index + 1])
                if !codes.contains(code) { codes.append(code) }
            }
        }
        return codes
    }

    /// A long answer comes as its length and then numbered pieces. Two
    /// computers' pieces can't be told apart, so that is nil, as is a gap.
    private static func pieced(_ lines: [String]) -> [[UInt8]]? {
        let pieces = lines.filter { $0.contains(":") }
        guard !pieces.isEmpty else { return [] }
        let lengths = lines.filter { $0.count == 3 && !$0.contains(":") }.compactMap { Int($0, radix: 16) }
        guard lengths.count == 1, let length = lengths.first else { return nil }
        var joined: [UInt8] = []
        for (index, piece) in pieces.enumerated() {
            let parts = piece.split(separator: ":")
            guard parts.count == 2, Int(parts[0], radix: 16) == index % 16, let data = bytes(String(parts[1])) else { return nil }
            joined += data
        }
        return joined.count >= length ? [Array(joined.prefix(length))] : nil
    }

    private static func bytes(_ hex: String) -> [UInt8]? {
        guard hex.count.isMultiple(of: 2), hex.allSatisfy(\.isHexDigit) else { return nil }
        let digits = Array(hex)
        return stride(from: 0, to: digits.count, by: 2).compactMap { UInt8(String(digits[$0...$0 + 1]), radix: 16) }
    }

    private static func name(_ high: UInt8, _ low: UInt8) -> String {
        let system = ["P", "C", "B", "U"][Int(high >> 6)]
        return system + String(format: "%X%X%02X", (high >> 4) & 0x3, high & 0xF, low)
    }

    // MARK: Explaining

    public enum Urgency: Int, Comparable, Sendable {
        case now, soon, later

        public static func < (a: Urgency, b: Urgency) -> Bool { a.rawValue < b.rawValue }

        public var advice: String {
            switch self {
            case .now: return "Drive gently, if at all, and get it checked right away"
            case .soon: return "Get it checked soon"
            case .later: return "Fine to drive. Fix it when convenient"
            }
        }
    }

    public struct Explained: Equatable, Sendable, Identifiable {
        public let code: String
        public let meaning: String
        public let urgency: Urgency
        public var id: String { code }
    }

    public static func sorted(_ codes: [String]) -> [Explained] {
        codes.map(explain).sorted { ($0.urgency, $0.code) < ($1.urgency, $1.code) }
    }

    /// A code nobody listed here gets its system from the standard's layout
    /// and nothing more.
    public static func explain(_ code: String) -> Explained {
        let digits = Array(code)
        guard digits.count == 5 else { return Explained(code: code, meaning: "A code Beckify can't read", urgency: .soon) }
        if let number = Int(code.dropFirst(3)), code.hasPrefix("P03"), (1...12).contains(number) {
            return Explained(code: code, meaning: "Cylinder \(number) is misfiring", urgency: .now)
        }
        if let known = known[code] { return Explained(code: code, meaning: known.0, urgency: known.1) }
        return Explained(code: code, meaning: system(digits), urgency: .soon)
    }

    private static func system(_ code: [Character]) -> String {
        if code[1] == "1" || (code[0] != "P" && code[1] == "2") { return "A code specific to your car's maker" }
        switch code[0] {
        case "C": return "A brake, steering or suspension fault"
        case "B": return "A body or cabin fault, such as airbags, seats or climate"
        case "U": return "The car's computers are having trouble talking to each other"
        default: break
        }
        guard code[1] == "0" else { return "An engine or powertrain fault" }
        switch code[2] {
        case "0", "1", "2": return "A fuel or air supply fault"
        case "3": return "An ignition or misfire fault"
        case "4": return "An emissions system fault"
        case "5": return "A speed, idle or electrical supply fault"
        case "6": return "A fault in a control computer or its outputs"
        case "7", "8", "9": return "A transmission fault"
        case "A", "B", "C": return "A hybrid or electric drive fault"
        default: return "An engine or powertrain fault"
        }
    }

    /// Generic codes from the SAE J2012 list, in plain words.
    private static let known: [String: (String, Urgency)] = [
        "P0011": ("Intake camshaft timing is too far advanced (bank 1). Low or old oil is a common cause", .soon),
        "P0014": ("Exhaust camshaft timing is too far advanced (bank 1). Low or old oil is a common cause", .soon),
        "P0016": ("The crankshaft and camshaft are out of step (bank 1). The timing chain or belt may have slipped", .now),
        "P0087": ("Fuel pressure is too low", .now),
        "P0101": ("The air flow sensor's reading doesn't add up", .soon),
        "P0102": ("The air flow sensor's signal is too low", .soon),
        "P0103": ("The air flow sensor's signal is too high", .soon),
        "P0113": ("The intake air temperature sensor's signal is too high, often a loose plug", .later),
        "P0117": ("The coolant temperature sensor's signal is too low", .soon),
        "P0118": ("The coolant temperature sensor's signal is too high", .soon),
        "P0121": ("The throttle position sensor's reading doesn't add up", .soon),
        "P0125": ("The coolant is taking too long to warm up", .soon),
        "P0128": ("The engine isn't reaching full temperature, often a thermostat stuck open", .soon),
        "P0131": ("Oxygen sensor signal too low (bank 1, before the catalytic converter)", .soon),
        "P0133": ("A slow oxygen sensor (bank 1, before the catalytic converter)", .soon),
        "P0135": ("Oxygen sensor heater fault (bank 1, before the catalytic converter)", .soon),
        "P0141": ("Oxygen sensor heater fault (bank 1, after the catalytic converter)", .later),
        "P0171": ("Too much air or too little fuel (bank 1), often an air leak", .soon),
        "P0172": ("Too much fuel or too little air (bank 1)", .soon),
        "P0174": ("Too much air or too little fuel (bank 2), often an air leak", .soon),
        "P0175": ("Too much fuel or too little air (bank 2)", .soon),
        "P0217": ("The engine is overheating", .now),
        "P0218": ("The transmission is overheating", .now),
        "P0230": ("Fuel pump circuit fault", .now),
        "P0234": ("The turbo or supercharger is making too much boost", .now),
        "P0299": ("The turbo or supercharger isn't making enough boost", .soon),
        "P0300": ("Several cylinders are misfiring", .now),
        "P0325": ("Knock sensor fault (bank 1)", .soon),
        "P0335": ("Crankshaft position sensor fault. The engine may stall or not start", .now),
        "P0340": ("Camshaft position sensor fault. The engine may stall or not start", .now),
        "P0401": ("Too little exhaust gas is being recirculated", .soon),
        "P0420": ("The catalytic converter isn't cleaning well enough (bank 1)", .soon),
        "P0430": ("The catalytic converter isn't cleaning well enough (bank 2)", .soon),
        "P0440": ("The system that traps fuel vapor has a fault", .later),
        "P0442": ("A small fuel vapor leak. Check the fuel cap first", .later),
        "P0446": ("The fuel vapor system's vent has a fault", .later),
        "P0455": ("A large fuel vapor leak. Check the fuel cap first", .later),
        "P0456": ("A very small fuel vapor leak. Check the fuel cap first", .later),
        "P0457": ("A fuel vapor leak, probably a loose or missing fuel cap", .later),
        "P0500": ("Vehicle speed sensor fault", .soon),
        "P0506": ("The engine idles too slowly", .soon),
        "P0507": ("The engine idles too fast", .soon),
        "P0524": ("Oil pressure is too low. Stop the engine and check the oil", .now),
        "P0562": ("The 12 V system's voltage is too low", .soon),
        "P0563": ("The 12 V system's voltage is too high", .soon),
        "P0606": ("The engine computer found a fault in itself", .soon),
        "P0700": ("The transmission has stored a fault of its own", .soon),
        "P0A7F": ("The hybrid battery is wearing out", .soon),
        "P0A80": ("The hybrid battery needs replacing", .soon),
        "P0A94": ("Fault in the converter that charges the 12 V battery", .now),
        "P0AA6": ("The high-voltage system isn't properly insulated. Don't touch orange cables", .now),
        "U0100": ("Lost contact with the engine computer", .now),
        "U0101": ("Lost contact with the transmission computer", .soon),
        "U0121": ("Lost contact with the anti-lock brake computer", .now),
    ]
}
