import BeckifyMath
import CarPlay
import SwiftUI
import UIKit

/// CarPlay templates can't host SwiftUI, so each gauge is drawn to an image
/// and handed to a grid button or card. Grid tiles have a 90s vacuum-fluorescent
/// look; the larger cards are plain, to be read at a glance. Always the dark palette: the images carry their own
/// background and read the same on light and dark CarPlay screens.
@MainActor
enum CarPlayTileRenderer {
    /// iOS 26 reports the connected display's grid image limit at runtime.
    /// Earlier CarPlay grids use the legacy 40-point button artwork size.
    static var gridImageSize: CGSize {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            return CPGridTemplate.maximumGridButtonImageSize
        }
        #endif
        return CGSize(width: 40, height: 40)
    }

    /// Square tile for a home grid button.
    static func image(_ tile: DriveCarPlayTile, size: CGSize, scale: CGFloat) -> UIImage {
        let side = max(1, min(size.width, size.height))
        return render(CarPlayGaugeTileView(tile: tile, side: side).frame(width: side, height: side), scale: scale)
    }

    /// Full-bleed card for the Gauges screen: one reading, as large as it fits.
    /// `reserveCaption` leaves the bottom strip empty where CarPlay draws its
    /// own caption (iOS 26.0–26.3 have no accessibility-label property).
    static func cardImage(_ tile: DriveCarPlayTile, size: CGSize, scale: CGFloat, reserveCaption: Bool = false) -> UIImage {
        let size = CGSize(width: max(1, size.width), height: max(1, size.height))
        if let drawn = drawnCards[tile.kind], drawn.tile == tile, drawn.size == size, drawn.scale == scale {
            return drawn.image
        }
        let image = render(CarPlayCardView(tile: tile, size: size, reserveCaption: reserveCaption).frame(width: size.width, height: size.height), scale: scale)
        drawnCards[tile.kind] = DrawnCard(tile: tile, size: size, scale: scale, image: image)
        return image
    }

    /// The last card drawn for each gauge. Cards are drawn on the main thread
    /// and most readings do not change between updates, so unchanged
    /// ones are reused.
    private struct DrawnCard {
        let tile: DriveCarPlayTile
        let size: CGSize
        let scale: CGFloat
        let image: UIImage
    }

    private static var drawnCards: [DriveCarPlayTile.Kind: DrawnCard] = [:]

    /// A plain symbol, for CarPlay rows that write the reading themselves.
    static func symbolImage(_ name: String, size: CGSize) -> UIImage {
        let side = max(1, min(size.width, size.height))
        let symbol = UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: side * 0.6, weight: .semibold))
        return (symbol ?? UIImage()).withTintColor(UIColor(DriveTheme.accent), renderingMode: .alwaysOriginal)
    }

    static func clearCache() {
        drawnCards = [:]
    }

    private static func render(_ content: some View, scale: CGFloat) -> UIImage {
        let renderer = ImageRenderer(content: content.environment(\.colorScheme, .dark))
        renderer.scale = max(1, scale)
        return renderer.uiImage ?? UIImage()
    }
}

// MARK: - Shared 90s styling

enum VFDStyle {
    /// Dark smoked glass behind the display.
    static let glass = Color(red: 0.016, green: 0.035, blue: 0.045)

    static func tint(_ tone: DriveCarPlayTile.Tone) -> Color {
        switch tone {
        case .accent: return DriveTheme.accent
        case .regen: return DriveTheme.regen
        case .caution: return DriveTheme.warning
        case .critical: return DriveTheme.critical
        case .cold: return DriveTheme.cold
        case .estimated: return DriveTheme.estimated
        case .muted: return DriveTheme.muted
        }
    }

    /// Numbers glow in the tile's color; estimates keep the violet estimate color.
    static func valueColor(_ tile: DriveCarPlayTile) -> Color {
        if tile.gauge == nil { return DriveTheme.muted }
        if tile.isEstimate { return DriveTheme.estimated }
        return tint(tile.tone)
    }

    static func isNumeric(_ text: String) -> Bool {
        !text.isEmpty && text.allSatisfy { $0.isNumber || $0 == "." || $0 == "-" }
    }

    static func mono(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: max(1, size), weight: weight, design: .monospaced)
    }
}

/// Glass, glow, scanlines, and a double bezel line.
private struct VFDPanel: View {
    let tint: Color
    let cornerRadius: CGFloat
    let side: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(VFDStyle.glass)
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(RadialGradient(colors: [tint.opacity(0.28), .clear], center: .center, startRadius: 0, endRadius: side * 0.75))
            Scanlines(spacing: max(2, side * 0.018))
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: max(1, side * 0.008))
            RoundedRectangle(cornerRadius: cornerRadius * 0.8, style: .continuous)
                .strokeBorder(tint.opacity(0.22), lineWidth: max(0.5, side * 0.004))
                .padding(side * 0.022)
        }
    }
}

private struct Scanlines: View {
    let spacing: CGFloat

    var body: some View {
        Canvas { context, size in
            var y: CGFloat = 0
            while y < size.height {
                context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: spacing * 0.4)), with: .color(.black.opacity(0.22)))
                y += spacing
            }
        }
        .allowsHitTesting(false)
    }
}

/// Discrete LED-style segments along a ring, an open arc, or a top semicircle.
struct SegmentedArc: View {
    enum Style {
        /// Full circle from 12 o'clock.
        case ring
        /// 270°, open at the bottom.
        case arc
        /// Top semicircle with zero at 12 o'clock: negative fills left, positive right.
        case bipolar
    }

    let style: Style
    let fraction: Double
    let tint: Color
    let thickness: CGFloat
    var segments = 36

    var body: some View {
        Canvas { context, size in
            let (center, radius) = geometry(size)
            let (start, sweep) = angles
            let step = sweep / Double(segments)
            let gap = step * 0.22
            let lit = litRange
            for index in 0..<segments {
                let a0 = start + Double(index) * step + gap / 2
                let a1 = a0 + step - gap
                var path = Path()
                path.addArc(center: center, radius: radius, startAngle: .degrees(a0), endAngle: .degrees(a1), clockwise: false)
                let on = lit.contains(index)
                if on {
                    var glow = context
                    glow.addFilter(.blur(radius: thickness * 0.55))
                    glow.stroke(path, with: .color(tint.opacity(0.75)), lineWidth: thickness)
                }
                context.stroke(path, with: .color(on ? tint : tint.opacity(0.13)), lineWidth: thickness)
            }
        }
    }

    private var angles: (start: Double, sweep: Double) {
        switch style {
        case .ring: return (-90, 360)
        case .arc: return (135, 270)
        case .bipolar: return (180, 180)
        }
    }

    private func geometry(_ size: CGSize) -> (CGPoint, CGFloat) {
        switch style {
        case .ring, .arc:
            let radius = max(1, min(size.width, size.height) / 2 - thickness)
            return (CGPoint(x: size.width / 2, y: size.height / 2), radius)
        case .bipolar:
            let radius = max(1, min(size.width / 2, size.height) - thickness)
            return (CGPoint(x: size.width / 2, y: size.height - thickness / 2), radius)
        }
    }

    private var litRange: Range<Int> {
        let f = fraction.isFinite ? fraction : 0
        switch style {
        case .ring, .arc:
            let count = Int((min(max(f, 0), 1) * Double(segments)).rounded())
            return 0..<count
        case .bipolar:
            let half = segments / 2
            let count = Int((min(abs(f), 1) * Double(half)).rounded())
            return f >= 0 ? half..<(half + count) : (half - count)..<half
        }
    }
}

/// A row of LED blocks, 0…1.
struct SegmentedBar: View {
    let fraction: Double
    let tint: Color
    var blocks = 16

    var body: some View {
        Canvas { context, size in
            let gap = size.width * 0.012
            let width = (size.width - gap * CGFloat(blocks - 1)) / CGFloat(blocks)
            let f = fraction.isFinite ? min(max(fraction, 0), 1) : 0
            let lit = Int((f * Double(blocks)).rounded())
            for index in 0..<blocks {
                let rect = CGRect(x: CGFloat(index) * (width + gap), y: 0, width: width, height: size.height)
                let path = Path(roundedRect: rect, cornerRadius: min(width, size.height) * 0.18)
                let on = index < lit
                if on {
                    var glow = context
                    glow.addFilter(.blur(radius: size.height * 0.35))
                    glow.fill(path, with: .color(tint.opacity(0.7)))
                }
                context.fill(path, with: .color(on ? tint : tint.opacity(0.13)))
            }
        }
    }
}

/// Glowing seven-segment number padded with unlit "8"s, shrunk to fit.
private struct VFDNumber: View {
    let text: String
    let height: CGFloat
    let maxWidth: CGFloat
    let color: Color
    var ghostDigits = 3

    var body: some View {
        let width = RetroDigits.width(text, height: height, ghostDigits: ghostDigits)
        RetroDigits(text: text, height: height, color: color, ghostDigits: ghostDigits)
            .scaleEffect(width > maxWidth && width > 0 ? maxWidth / width : 1)
            .frame(width: min(width, maxWidth), height: height)
    }
}

/// Big number, or a heavy glowing word for states like REGEN.
private struct VFDReadout: View {
    let tile: DriveCarPlayTile
    let digitHeight: CGFloat
    let maxWidth: CGFloat
    let showUnit: Bool

    var body: some View {
        let color = VFDStyle.valueColor(tile)
        VStack(spacing: digitHeight * 0.1) {
            if VFDStyle.isNumeric(tile.value) {
                VFDNumber(text: tile.value, height: digitHeight, maxWidth: maxWidth, color: color)
            } else {
                Text(tile.value)
                    .font(VFDStyle.mono(digitHeight * 0.62, .heavy))
                    .foregroundStyle(color)
                    .shadow(color: color.opacity(0.8), radius: digitHeight * 0.12)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .frame(maxWidth: maxWidth)
            }
            if showUnit, !tile.unit.isEmpty {
                Text(tile.unit.uppercased())
                    .font(VFDStyle.mono(digitHeight * 0.3, .semibold))
                    .foregroundStyle(color.opacity(0.75))
                    .lineLimit(1)
            }
        }
    }
}

// MARK: - Grid tile (home screen)

/// One square tile: segmented gauge, glowing digits, unit, corner icon.
struct CarPlayGaugeTileView: View {
    let tile: DriveCarPlayTile
    let side: CGFloat

    /// Very small tiles drop the unit and icon; the image title carries them.
    private var compact: Bool { side < 72 }
    private var tint: Color { VFDStyle.tint(tile.tone) }
    private var thickness: CGFloat { max(3, side * 0.095) }

    var body: some View {
        ZStack {
            VFDPanel(tint: tint, cornerRadius: side * 0.18, side: side)
            gauge
            if !compact {
                Image(systemName: tile.symbol)
                    .font(.system(size: side * 0.1, weight: .semibold))
                    .foregroundStyle(tint)
                    .shadow(color: tint.opacity(0.8), radius: side * 0.02)
                    .position(x: side * 0.14, y: side * 0.14)
            }
        }
        .frame(width: side, height: side)
    }

    @ViewBuilder private var gauge: some View {
        switch tile.gauge {
        case .ring(let fraction)?:
            ZStack {
                SegmentedArc(style: .ring, fraction: fraction, tint: tint, thickness: thickness, segments: 30)
                readout(0.34)
            }
            .padding(side * 0.035)
        case .arc(let fraction)?:
            ZStack {
                SegmentedArc(style: .arc, fraction: fraction, tint: tint, thickness: thickness, segments: 27)
                readout(0.34)
            }
            .padding(side * 0.035)
        case .bipolar(let fraction)?:
            VStack(spacing: side * 0.02) {
                SegmentedArc(style: .bipolar, fraction: fraction, tint: tint, thickness: thickness, segments: 20)
                    .frame(width: side * 0.92, height: side * 0.46)
                readout(0.32)
            }
            .padding(.top, side * 0.08)
        case .bar(let fraction)?:
            VStack(spacing: side * 0.07) {
                readout(0.36)
                SegmentedBar(fraction: fraction, tint: tint, blocks: 10)
                    .frame(width: side * 0.88, height: thickness * 1.6)
            }
        case .symbol?:
            ZStack {
                Image(systemName: tile.symbol)
                    .font(.system(size: side * 0.46, weight: .bold))
                    .foregroundStyle(tint.opacity(0.14))
                readout(0.36)
            }
        case nil:
            ZStack {
                Image(systemName: tile.symbol)
                    .font(.system(size: side * 0.38, weight: .semibold))
                    .foregroundStyle(DriveTheme.track)
                Text(DriveCarPlayTiles.missing)
                    .font(VFDStyle.mono(side * 0.24))
                    .foregroundStyle(DriveTheme.muted)
            }
        }
    }

    private func readout(_ digitScale: CGFloat) -> some View {
        VFDReadout(tile: tile, digitHeight: side * digitScale, maxWidth: side * 0.74, showUnit: !compact)
    }
}

// MARK: - Gauge card (Gauges screen)

/// One reading, sized for a glance from the driver's seat: label, big number,
/// unit, then a thick level bar or a few words. `CarPlayCardFace` picks the
/// words; nothing on the card is smaller than its label.
struct CarPlayCardView: View {
    let tile: DriveCarPlayTile
    let size: CGSize
    var reserveCaption = false

    private var face: CarPlayCardFace { CarPlayCardFace(tile) }
    private var w: CGFloat { size.width }
    private var h: CGFloat { size.height }
    private var pad: CGFloat { w * 0.075 }
    private var inner: CGFloat { w - pad * 2 }
    private var color: Color { VFDStyle.valueColor(tile) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: w * 0.035) {
                Image(systemName: tile.symbol)
                    .foregroundStyle(color)
                Text(face.label)
                    .foregroundStyle(.white)
                Spacer(minLength: 0)
            }
            .font(.system(size: h * 0.092, weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(height: h * 0.13)
            Spacer(minLength: 0)
            number
            Text(face.unit.isEmpty ? " " : face.unit)
                .font(.system(size: h * 0.105, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.top, h * 0.025)
            Spacer(minLength: 0)
            footer
                .frame(height: h * 0.13)
        }
        .padding(pad)
        .padding(.bottom, reserveCaption ? h * 0.14 : 0)
        .frame(width: w, height: h)
        .background(
            LinearGradient(
                colors: [Color(red: 0.075, green: 0.115, blue: 0.135), VFDStyle.glass],
                startPoint: .top, endPoint: .bottom
            )
        )
    }

    /// A plain bold typeface, not the seven-segment digits used elsewhere:
    /// segmented 6, 8 and 9 are too alike to tell apart at a glance.
    private var number: some View {
        let isWord = !VFDStyle.isNumeric(face.value)
        return Text(face.value)
            .font(.system(size: h * (isWord ? 0.2 : 0.42), weight: .bold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(color)
            .multilineTextAlignment(.center)
            .lineLimit(isWord ? 2 : 1)
            .minimumScaleFactor(0.4)
            .frame(width: inner, height: h * 0.38)
    }

    @ViewBuilder private var footer: some View {
        switch face.footer {
        case .level(let fraction):
            bar(from: 0, to: fraction)
        case .balance(let fraction):
            bar(from: min(0.5, 0.5 + fraction / 2), to: max(0.5, 0.5 + fraction / 2))
                .overlay { Capsule().fill(.white).frame(width: w * 0.018, height: h * 0.085) }
        case .words(let words):
            Text(words)
                .font(.system(size: h * 0.085, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        case .nothing:
            Color.clear
        }
    }

    private func bar(from start: Double, to end: Double) -> some View {
        ZStack(alignment: .leading) {
            Rectangle().fill(.white.opacity(0.16))
            Rectangle().fill(color)
                .frame(width: inner * CGFloat(end - start))
                .offset(x: inner * CGFloat(start))
        }
        .frame(width: inner, height: h * 0.055)
        .clipShape(Capsule())
    }
}

#if DEBUG
/// Debug-only stand-in for the CarPlay screens so CI can screenshot them:
/// `-BeckifyDriveCarPlayPreview YES`. Same renderer CarPlay gets, fixed inputs.
struct CarPlayTilesPreview: View {
    private static let us = DriveUnitPreference.systemDefault(measurementSystem: "us")

    private static let samples: [(headline: String, input: DriveCarPlayTileInputs)] = [
        ("DRIVE · Live · Bolt EUV", DriveCarPlayTileInputs(
            layout: .ev, socPercent: 89, powerKW: 40.3, peakPowerKW: 61, flow: .drive,
            speedKph: 96.6, speedSource: "OBD", rangeMiles: 214, weatherRangeMiles: 188,
            whPerMile: 290, packTempC: 29, ambientC: 9, hvCurrentAmps: 115, torqueNm: 271,
            tripKm: 23.4, maxSpeedKph: 112, avgSpeedKph: 54, regenKWh: 0.8, netKWh: 3.3,
            regenScore: 0.62, motorTempC: 41,
            driveSkillScore: 93, driveSkillTier: "Smooth operator", harshBrakes: 1, harshAccels: 0, hardCorners: 0,
            gpsSpeedKph: 95.2, gradePercent: 2.4, altitudeMeters: 241, headingDegrees: 312,
            gForce: 0.08, peakG: 0.31, pressureKPa: 99.4, phoneBattery: 0.82,
            weatherTempC: 8, windSpeedMps: 4.2, headwindMps: 2.1,
            remainingLifePercent: 92.4, capacityAh: 165.4
        )),
        ("REGEN · Live · Bolt EUV", DriveCarPlayTileInputs(
            layout: .ev, socPercent: 12, powerKW: -24, peakPowerKW: 42, flow: .regen,
            speedKph: 52, speedSource: "OBD", whPerMile: 260, packTempC: 48,
            driveSkillScore: 31, driveSkillTier: "Getaway driver", harshBrakes: 6, harshAccels: 3, hardCorners: 4,
            gpsSpeedKph: 51, gradePercent: -3.1, gForce: 0.28, peakG: 0.52
        )),
        ("Live · Generic OBD", DriveCarPlayTileInputs(
            layout: .powertrain, speedKph: 88.5, speedSource: "OBD", rpm: 2_430,
            coolantC: 91, fuelPercent: 63, moduleVolts: 14.3, ambientC: 9,
            gpsSpeedKph: 87, gradePercent: 1.2, engineLoadPercent: 41, throttlePercent: 22
        )),
        // Rebuild fixture: phone only, no adapter, no profile — any car.
        // GPS speed/heading/altitude, estimator grade, motion G, GPS trip.
        ("PHONE ONLY · Live · Any car", DriveCarPlayTileInputs(
            layout: .evStandard, speedKph: 96.6, speedSource: "GPS",
            tripKm: 23.4, maxSpeedKph: 112, avgSpeedKph: 54,
            gradePercent: 2.4, altitudeMeters: 312, headingDegrees: 128, gForce: 0.18
        )),
    ]

    /// Cabin air states, each reached by running the real advisor through a
    /// drive rather than by writing the answer in.
    private static let airStates: [(title: String, glance: CabinAirGlance)] = {
        func run(_ title: String, minutes: Int, _ step: (Int) -> (aqi: Double, tunnel: Double?)) -> (title: String, glance: CabinAirGlance) {
            let start = Date(timeIntervalSince1970: 1_800_000_000)
            let settings = CabinAirSettings()
            var advisor = CabinAirAdvisor()
            var input = CabinAirInput(now: start)
            for second in 0...(minutes * 60) {
                let now = start.addingTimeInterval(Double(second))
                let (aqi, tunnel) = step(second / 60)
                input = CabinAirInput(
                    now: now,
                    outdoor: OutdoorAir(aqi: aqi, dominant: .pm25, pm25: aqi * 0.34, pm10: aqi * 0.5, ozone: 48, fetchedAt: now),
                    speedKph: 88, tunnelAheadMeters: tunnel
                )
                _ = advisor.update(input, settings: settings)
            }
            return (title, CabinAirGlance(outdoor: input.outdoor, advice: advisor.advice(for: input, settings: settings)))
        }
        return [
            run("Clean air", minutes: 1) { _ in (38, nil) },
            run("AQI 120", minutes: 1) { _ in (120, nil) },
            run("Tunnel approach", minutes: 1) { _ in (38, 600) },
            run("Fresh-air break", minutes: 25) { ($0 < 10 ? 120 : 45, nil) },
        ]
    }()

    private var cabinAir: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Cabin air")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(DriveTheme.text)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .top), count: 2), spacing: 16) {
                ForEach(Self.airStates, id: \.title) { state in
                    let input = DriveCarPlayTileInputs(layout: .ev, speedKph: 88, speedSource: "GPS", cabinAir: state.glance)
                    VStack(spacing: 6) {
                        Text(state.title).font(.caption.weight(.semibold))
                        if let tile = DriveCarPlayTiles.makePhoneFirst(input, units: Self.us).first(where: { $0.kind == .cabinAir }) {
                            Image(uiImage: CarPlayTileRenderer.cardImage(tile, size: Self.cardSize, scale: 3))
                                .resizable()
                                .frame(width: Self.cardSize.width, height: Self.cardSize.height)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        Text(state.glance.advice?.text ?? "No suggestion").font(.caption).multilineTextAlignment(.center)
                    }
                    .foregroundStyle(DriveTheme.text)
                }
            }
        }
    }

    /// Close to the card size seen on a car's CarPlay screen.
    private static let cardSize = CGSize(width: 165, height: 220)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("CarPlay preview")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(DriveTheme.text)
                Text("Gauges screen at the Bolt's window (1,113 pt wide)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DriveTheme.text)
                ForEach(Array(Self.samples.enumerated()), id: \.offset) { _, sample in
                    CarPlayGaugesScreenPreview(tiles: DriveCarPlayTiles.makePhoneFirst(sample.input, units: Self.us))
                }
                Text("Composition, not a CarPlay render: the cards are the app's own, wrapped at the Bolt's measured window. CarPlay owns final placement and scrolling; lower lines continue below the fold, as on the car.")
                    .font(.caption)
                    .foregroundStyle(DriveTheme.muted)
                cabinAir
                ForEach(Array(Self.samples.enumerated()), id: \.offset) { _, sample in
                    let tiles = DriveCarPlayTiles.makePhoneFirst(sample.input, units: Self.us)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(sample.headline)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(DriveTheme.text)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 16) {
                            ForEach(tiles) { tile in
                                VStack(spacing: 4) {
                                    Image(uiImage: CarPlayTileRenderer.image(tile, size: CarPlayTileRenderer.gridImageSize, scale: 3))
                                        .accessibilityHidden(true)
                                    Text(tile.spoken)
                                        .font(.caption2)
                                        .foregroundStyle(DriveTheme.text)
                                        .multilineTextAlignment(.center)
                                }
                                .frame(maxWidth: .infinity)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(tile.spoken)
                            }
                        }
                    }
                    .padding(12)
                    .background(DriveTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                Text("Gauges and Readings are separate tabs. Layout here is illustrative; CarPlay controls the actual grid.")
                    .font(.caption)
                    .foregroundStyle(DriveTheme.muted)
            }
            .padding(16)
        }
        .background(DriveTheme.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }
}

/// The Gauges screen composed at the Bolt's measured window size: the app's
/// real cards in the driver's order, wrapped the way CarPlay wraps a row, with
/// the app rail and tab pill sketched in. CarPlay owns final placement, insets
/// and scrolling, so this judges the cards and the fold, not the exact layout.
private struct CarPlayGaugesScreenPreview: View {
    let tiles: [DriveCarPlayTile]

    private static let window = CGSize(width: 1113, height: 600)
    private static let cardSize = CGSize(width: 165, height: 220)
    /// App rail plus list insets, measured from the Dec 24 head-unit photos.
    private static let contentLeading: CGFloat = 145
    private static let firstRowTop: CGFloat = 84
    private static let rowSpacing: CGFloat = 12

    private static let perLine = Int((window.width - contentLeading + rowSpacing) / (cardSize.width + rowSpacing))

    var body: some View {
        GeometryReader { geo in
            let scale = geo.size.width / Self.window.width
            canvas
                .frame(width: Self.window.width, height: Self.window.height, alignment: .topLeading)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: geo.size.width, height: Self.window.height * scale, alignment: .topLeading)
                .clipped()
        }
        .aspectRatio(Self.window.width / Self.window.height, contentMode: .fit)
    }

    private var canvas: some View {
        let images = CarPlayCardFace.driverOrder(tiles).map { CarPlayTileRenderer.cardImage($0, size: Self.cardSize, scale: 3) }
        let rows = stride(from: 0, to: images.count, by: Self.perLine).map { Array(images[$0..<min($0 + Self.perLine, images.count)]) }
        // No .position anywhere in here: a positioned child sizes itself to
        // the ZStack's proposal, which under the preview's GeometryReader
        // can exceed the canvas, and the fixed frame then centre-crops the
        // stack — the first CI capture came out shifted up with the tab
        // pill cropped away. Everything is laid out from the top-leading
        // corner with plain frames and offsets instead.
        return ZStack(alignment: .topLeading) {
            LinearGradient(
                colors: [Color(red: 0.04, green: 0.13, blue: 0.16), Color(red: 0.01, green: 0.04, blue: 0.10)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            .frame(width: Self.window.width, height: Self.window.height)
            rail
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                tabPill
                Spacer(minLength: 0)
            }
            .frame(width: Self.window.width)
            .padding(.top, 12)
            .offset(x: 50)
            VStack(alignment: .leading, spacing: Self.rowSpacing) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: Self.rowSpacing) {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, image in
                            Image(uiImage: image)
                                .resizable()
                                .frame(width: Self.cardSize.width, height: Self.cardSize.height)
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                    }
                }
            }
            .offset(x: Self.contentLeading, y: Self.firstRowTop)
        }
    }

    private var rail: some View {
        VStack(spacing: 26) {
            Text("9:41")
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(.white)
            ForEach(["phone.fill", "music.note", "map.fill", "message.fill"], id: \.self) { symbol in
                Image(systemName: symbol)
                    .font(.system(size: 26))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 56, height: 56)
                    .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            Spacer(minLength: 0)
            Image(systemName: "square.grid.2x2.fill")
                .font(.system(size: 26))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 56, height: 56)
                .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .padding(.vertical, 22)
        .frame(width: 100, height: Self.window.height)
        .background(Color.black.opacity(0.35))
    }

    private var tabPill: some View {
        HStack(spacing: 4) {
            Text("Gauges")
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(.black)
                .padding(.horizontal, 26)
                .padding(.vertical, 9)
                .background(Color.white, in: Capsule())
            Text("Readings")
                .font(.system(size: 19, weight: .regular))
                .foregroundStyle(.white)
                .padding(.horizontal, 26)
                .padding(.vertical, 9)
        }
        .padding(4)
        .background(Color.black.opacity(0.45), in: Capsule())
    }
}
#endif
