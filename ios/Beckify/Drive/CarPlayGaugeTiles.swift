import BeckifyMath
import CarPlay
import SwiftUI
import UIKit

/// CarPlay templates can't host SwiftUI, so each gauge is drawn to an image
/// and handed to a grid button or detail card. The look is a 90s vacuum-fluorescent
/// cluster: segmented gauges, glowing seven-segment digits over unlit "8"s,
/// scanlines, and a bezel. Always the dark palette: the images carry their own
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

    /// Full-bleed card for the Gauges screen: big gauge plus a readout panel.
    static func clusterImage(_ tile: DriveCarPlayTile, size: CGSize, scale: CGFloat) -> UIImage {
        let size = CGSize(width: max(1, size.width), height: max(1, size.height))
        if let drawn = drawnCards[tile.kind], drawn.tile == tile, drawn.size == size, drawn.scale == scale {
            return drawn.image
        }
        let image = render(CarPlayGaugeClusterView(tile: tile, size: size).frame(width: size.width, height: size.height), scale: scale)
        drawnCards[tile.kind] = DrawnCard(tile: tile, size: size, scale: scale, image: image)
        return image
    }

    /// The last card drawn for each gauge. Cards are drawn on the main thread
    /// and most readings do not change between updates, and the home and
    /// gauge screens show the same cards, so unchanged ones are reused.
    private struct DrawnCard {
        let tile: DriveCarPlayTile
        let size: CGSize
        let scale: CGFloat
        let image: UIImage
    }

    private static var drawnCards: [DriveCarPlayTile.Kind: DrawnCard] = [:]

    static func clearCache() {
        drawnCards = [:]
    }

    /// Home glance: speed and the diminishing-return gauge at the largest size the card allows.
    static func paceClusterImage(_ tiles: [DriveCarPlayTile], headline: String, size: CGSize, scale: CGFloat, reserveCaption: Bool = false) -> UIImage {
        let size = CGSize(width: max(1, size.width), height: max(1, size.height))
        return render(CarPlayPaceClusterView(tiles: tiles, headline: headline, size: size, reserveCaption: reserveCaption).frame(width: size.width, height: size.height), scale: scale)
    }

    /// One card holding every key reading, for the single-tile home screen
    /// (rebuild: hero is GPS speed, diminishing return in the readout slot).
    static func summaryImage(_ tiles: [DriveCarPlayTile], headline: String, size: CGSize, scale: CGFloat, reserveCaption: Bool = false) -> UIImage {
        let size = CGSize(width: max(1, size.width), height: max(1, size.height))
        return render(CarPlaySummaryCardView(tiles: tiles, headline: headline, size: size, reserveCaption: reserveCaption).frame(width: size.width, height: size.height), scale: scale)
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

// MARK: - Detail card (Gauges screen)

/// The large card: header with icon, name and source badge; a big segmented
/// gauge with end labels; and a three-line readout panel underneath. All text
/// is drawn in the image, so the card needs no CarPlay caption over it.
struct CarPlayGaugeClusterView: View {
    let tile: DriveCarPlayTile
    let size: CGSize

    private var w: CGFloat { size.width }
    private var h: CGFloat { size.height }
    private var unit: CGFloat { min(w, h) }
    private var pad: CGFloat { unit * 0.035 }
    private var tint: Color { VFDStyle.tint(tile.tone) }
    private var thickness: CGFloat { max(4, unit * 0.095) }

    var body: some View {
        ZStack {
            VFDPanel(tint: tint, cornerRadius: unit * 0.1, side: unit)
            // Zone budget, rebalanced Dec 24 (UI revamp): the gauge zone
            // took 64% of the card and left the three readout lines ~9 pt
            // each, so their 10 pt values were crushed by minimumScaleFactor
            // into the illegible microtext in the head-unit photos. The
            // dial gives up 6 points of height (digits 0.40 of the dial
            // instead of 0.38 of a taller one, ~5% smaller) and the readout
            // panel gains ~50% more room, so every line now renders at its
            // full designed size.
            VStack(spacing: h * 0.014) {
                header
                    .frame(height: h * 0.07)
                gaugeZone
                    .frame(height: h * 0.58)
                scaleRow
                    .frame(height: h * 0.045)
                readoutPanel
                    .frame(maxHeight: .infinity)
            }
            .padding(pad)
        }
        .frame(width: w, height: h)
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: unit * 0.03) {
            Image(systemName: tile.symbol)
                .font(.system(size: h * 0.058, weight: .bold))
            Text(tile.title.uppercased())
                .font(VFDStyle.mono(h * 0.058, .heavy))
                .tracking(unit * 0.008)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Spacer(minLength: 0)
            if !tile.note.isEmpty {
                Text(tile.note.uppercased())
                    .font(VFDStyle.mono(h * 0.04, .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, unit * 0.02)
                    .padding(.vertical, unit * 0.006)
                    .foregroundStyle(badgeColor)
                    .overlay(RoundedRectangle(cornerRadius: unit * 0.015).stroke(badgeColor, lineWidth: max(1, unit * 0.006)))
            }
        }
        .foregroundStyle(tint)
        .shadow(color: tint.opacity(0.7), radius: unit * 0.015)
    }

    /// Amber "lamp" for estimates and missing readings, like a 90s warning indicator.
    private var badgeColor: Color {
        if tile.gauge == nil { return DriveTheme.warning }
        return tile.isEstimate ? DriveTheme.estimated : tint
    }

    // MARK: Gauge

    @ViewBuilder private var gaugeZone: some View {
        let zone = CGSize(width: w - pad * 2, height: h * 0.58)
        let dial = min(zone.width, zone.height)
        switch tile.gauge {
        case .ring(let fraction)?:
            ZStack {
                SegmentedArc(style: .ring, fraction: fraction, tint: tint, thickness: thickness, segments: 40)
                    .frame(width: dial, height: dial)
                readout(height: dial * 0.40, maxWidth: dial * 0.74)
            }
        case .arc(let fraction)?:
            ZStack {
                SegmentedArc(style: .arc, fraction: fraction, tint: tint, thickness: thickness, segments: 36)
                    .frame(width: dial, height: dial)
                readout(height: dial * 0.40, maxWidth: dial * 0.74)
            }
        case .bipolar(let fraction)?:
            VStack(spacing: zone.height * 0.03) {
                SegmentedArc(style: .bipolar, fraction: fraction, tint: tint, thickness: thickness, segments: 30)
                    .frame(width: min(zone.width, zone.height * 1.15), height: zone.height * 0.5)
                readout(height: zone.height * 0.36, maxWidth: zone.width * 0.9)
            }
        case .bar(let fraction)?:
            VStack(spacing: zone.height * 0.08) {
                readout(height: zone.height * 0.5, maxWidth: zone.width * 0.92)
                SegmentedBar(fraction: fraction, tint: tint, blocks: 16)
                    .frame(width: zone.width, height: zone.height * 0.12)
            }
        case .symbol?:
            ZStack {
                Image(systemName: tile.symbol)
                    .font(.system(size: dial * 0.6, weight: .bold))
                    .foregroundStyle(tint.opacity(0.12))
                readout(height: zone.height * 0.5, maxWidth: zone.width * 0.92)
            }
        case nil:
            ZStack {
                Image(systemName: tile.symbol)
                    .font(.system(size: dial * 0.5, weight: .semibold))
                    .foregroundStyle(DriveTheme.track)
                VStack(spacing: zone.height * 0.04) {
                    VFDNumber(text: "", height: zone.height * 0.34, maxWidth: zone.width * 0.8, color: DriveTheme.muted)
                    Text("NOT READ")
                        .font(VFDStyle.mono(zone.height * 0.09, .heavy))
                        .foregroundStyle(DriveTheme.warning)
                        .shadow(color: DriveTheme.warning.opacity(0.7), radius: unit * 0.015)
                }
            }
        }
    }

    private func readout(height: CGFloat, maxWidth: CGFloat) -> some View {
        VFDReadout(tile: tile, digitHeight: height, maxWidth: maxWidth, showUnit: true)
    }

    // MARK: Scale and readouts

    @ViewBuilder private var scaleRow: some View {
        if let labels = tile.scaleLabels {
            HStack {
                Text(labels.low)
                Spacer(minLength: 0)
                Text(labels.high)
            }
            .font(VFDStyle.mono(h * 0.042, .bold))
            .foregroundStyle(tint.opacity(0.75))
            .lineLimit(1)
        } else {
            Color.clear
        }
    }

    private var readoutPanel: some View {
        VStack(spacing: 0) {
            ForEach(Array(tile.readouts.prefix(3).enumerated()), id: \.offset) { index, line in
                if index > 0 {
                    Rectangle()
                        .fill(tint.opacity(0.18))
                        .frame(height: max(0.5, unit * 0.003))
                }
                HStack(spacing: unit * 0.02) {
                    Text(line.label)
                        .font(VFDStyle.mono(h * 0.042, .semibold))
                        .foregroundStyle(DriveTheme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Spacer(minLength: 0)
                    Text(line.value)
                        .font(VFDStyle.mono(h * 0.058, .heavy))
                        .foregroundStyle(line.value == DriveCarPlayTiles.missing ? DriveTheme.muted : tint)
                        .shadow(color: tint.opacity(line.value == DriveCarPlayTiles.missing ? 0 : 0.7), radius: unit * 0.012)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                .frame(maxHeight: .infinity)
            }
        }
        .padding(.horizontal, unit * 0.035)
        .background(
            RoundedRectangle(cornerRadius: unit * 0.035, style: .continuous)
                .fill(Color.black.opacity(0.45))
        )
        .overlay(
            RoundedRectangle(cornerRadius: unit * 0.035, style: .continuous)
                .strokeBorder(tint.opacity(0.3), lineWidth: max(0.5, unit * 0.004))
        )
    }
}

// MARK: - Pace cluster (home glance)

/// Speed and the diminishing-return gauge, each as large as half the card,
/// with pace, charge or fuel, and range as large digits underneath.
struct CarPlayPaceClusterView: View {
    let tiles: [DriveCarPlayTile]
    let headline: String
    let size: CGSize
    var reserveCaption = false

    private var w: CGFloat { size.width }
    private var h: CGFloat { size.height }
    private var unit: CGFloat { min(w, h) }
    private var pad: CGFloat { unit * 0.035 }
    private var speed: DriveCarPlayTile? { tiles.first { $0.kind == .speed } }
    private var returns: DriveCarPlayTile? { tiles.first { $0.kind == .diminishingReturn } }
    private var extras: [DriveCarPlayTile] {
        let kinds: [DriveCarPlayTile.Kind] = [.pace, .charge, .fuel, .range, .power]
        return kinds.compactMap { kind in tiles.first { $0.kind == kind } }.prefix(3).map { $0 }
    }
    private var tint: Color { DriveTheme.accent }

    var body: some View {
        ZStack {
            VFDPanel(tint: tint, cornerRadius: unit * 0.08, side: unit)
            VStack(spacing: h * 0.012) {
                Text(headline.uppercased())
                    .font(VFDStyle.mono(h * 0.04, .bold))
                    .foregroundStyle(tint.opacity(0.85))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(height: h * 0.055)
                HStack(spacing: w * 0.03) {
                    if let speed { dial(speed) }
                    if let returns { dial(returns) }
                    if speed == nil, returns == nil { waitingForGPS }
                }
                .frame(maxHeight: .infinity)
                // Extras row, UI revamp Dec 24: the labels were 0.028 of
                // the card (~5.6 pt) — the illegible microtext under the
                // dials in the head-unit photos. The row is taller and the
                // type bigger; the dials give up a few points of height
                // and keep their dominance through digit size, not area.
                HStack(spacing: w * 0.025) {
                    ForEach(extras) { extra($0) }
                }
                .frame(height: h * 0.22)
            }
            .padding(.horizontal, pad)
            .padding(.top, pad)
            .padding(.bottom, reserveCaption ? h * 0.14 : pad)
        }
        .frame(width: w, height: h)
    }

    /// Both dials are phone-derived, so when neither exists there is no
    /// GPS fix yet. Say so on the card instead of leaving the dial area
    /// blank; the estimate extras underneath still show what they can.
    private var waitingForGPS: some View {
        VStack(spacing: h * 0.025) {
            Image(systemName: "location.slash")
                .font(.system(size: h * 0.11, weight: .semibold))
                .foregroundStyle(DriveTheme.warning)
                .shadow(color: DriveTheme.warning.opacity(0.7), radius: unit * 0.012)
            Text("WAITING FOR GPS FIX")
                .font(VFDStyle.mono(h * 0.048, .heavy))
                .foregroundStyle(DriveTheme.warning)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text("ALLOW LOCATION ON YOUR IPHONE")
                .font(VFDStyle.mono(h * 0.03, .semibold))
                .foregroundStyle(DriveTheme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func dial(_ tile: DriveCarPlayTile) -> some View {
        let color = VFDStyle.tint(tile.tone)
        return GeometryReader { geo in
            let dial = min(geo.size.width, geo.size.height * 0.92)
            VStack(spacing: geo.size.height * 0.02) {
                Text(tile.title.uppercased())
                    .font(VFDStyle.mono(h * 0.037, .semibold))
                    .foregroundStyle(DriveTheme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                ZStack {
                    switch tile.gauge {
                    case .arc(let fraction)?:
                        SegmentedArc(style: .arc, fraction: fraction, tint: color, thickness: max(3, dial * 0.08), segments: 32)
                            .frame(width: dial, height: dial)
                    case .ring(let fraction)?:
                        SegmentedArc(style: .ring, fraction: fraction, tint: color, thickness: max(3, dial * 0.08), segments: 32)
                            .frame(width: dial, height: dial)
                    default:
                        EmptyView()
                    }
                    VFDReadout(tile: tile, digitHeight: dial * 0.31, maxWidth: dial * 0.62, showUnit: true)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func extra(_ tile: DriveCarPlayTile) -> some View {
        let color = VFDStyle.valueColor(tile)
        let missing = tile.value == DriveCarPlayTiles.missing
        let reading = missing ? DriveCarPlayTiles.missing : (tile.unit.isEmpty ? tile.value : "\(tile.value) \(tile.unit)")
        return VStack(spacing: 0) {
            Text(tile.title.uppercased())
                .font(VFDStyle.mono(h * 0.034, .semibold))
                .foregroundStyle(DriveTheme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(tile.isEstimate && !missing ? "~\(reading)" : reading)
                .font(VFDStyle.mono(h * 0.062, .heavy))
                .foregroundStyle(color)
                .shadow(color: color.opacity(missing ? 0 : 0.7), radius: unit * 0.01)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: unit * 0.03, style: .continuous).fill(Color.black.opacity(0.45)))
        .overlay(RoundedRectangle(cornerRadius: unit * 0.03, style: .continuous).strokeBorder(color.opacity(0.3), lineWidth: max(0.5, unit * 0.004)))
    }
}

// MARK: - One-tile summary card

/// Every key reading on one card: the charge ring on top, speed under it, then
/// the rest as a grid of readouts. Drawn at the biggest image CarPlay allows, so
/// the home screen is one large tile instead of eight small ones.
struct CarPlaySummaryCardView: View {
    let tiles: [DriveCarPlayTile]
    let headline: String
    let size: CGSize
    /// Leave the bottom strip empty where CarPlay draws its own caption over a
    /// full-height card (iOS 26.0–26.3 have no accessibility-label property).
    var reserveCaption = false

    private var w: CGFloat { size.width }
    private var h: CGFloat { size.height }
    private var unit: CGFloat { min(w, h) }
    private var pad: CGFloat { unit * 0.05 }

    /// Phone-first (rebuild): GPS speed is the hero when present, then the
    /// diminishing-return gauge sits in the readout slot under it. Charge
    /// is the fallback hero on an EV with no speed yet.
    private var hero: DriveCarPlayTile? {
        tiles.first { $0.kind == .speed } ?? tiles.first { $0.kind == .charge } ?? tiles.first
    }
    private var speed: DriveCarPlayTile? {
        if hero?.kind == .speed { return tiles.first { $0.kind == .diminishingReturn } }
        if hero?.kind == .diminishingReturn { return nil }
        return tiles.first { $0.kind == .speed }
    }
    private var cells: [DriveCarPlayTile] { tiles.filter { $0.kind != hero?.kind && $0.kind != speed?.kind } }
    private var tint: Color { hero.map { VFDStyle.tint($0.tone) } ?? DriveTheme.accent }
    private var heroHeight: CGFloat { h * (speed == nil ? 0.5 : 0.36) }

    var body: some View {
        ZStack {
            VFDPanel(tint: tint, cornerRadius: unit * 0.1, side: unit)
            VStack(spacing: h * 0.015) {
                Text(headline.uppercased())
                    .font(VFDStyle.mono(h * 0.035, .bold))
                    .foregroundStyle(tint.opacity(0.8))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                if let hero {
                    heroView(hero)
                        .frame(height: heroHeight)
                }
                if let speed {
                    VFDReadout(tile: speed, digitHeight: h * 0.1, maxWidth: w - pad * 2, showUnit: true)
                        .frame(height: h * 0.17)
                }
                cellGrid
                    .frame(maxHeight: .infinity)
            }
            .padding(.horizontal, pad)
            .padding(.top, pad)
            .padding(.bottom, reserveCaption ? h * 0.16 : pad)
        }
        .frame(width: w, height: h)
    }

    @ViewBuilder private func heroView(_ tile: DriveCarPlayTile) -> some View {
        let dial = min(w - pad * 2, heroHeight)
        let color = VFDStyle.tint(tile.tone)
        switch tile.gauge {
        case .ring(let fraction)?:
            ZStack {
                SegmentedArc(style: .ring, fraction: fraction, tint: color, thickness: max(3, dial * 0.07), segments: 36)
                    .frame(width: dial, height: dial)
                VFDReadout(tile: tile, digitHeight: dial * 0.26, maxWidth: dial * 0.6, showUnit: true)
            }
        case .arc(let fraction)?:
            ZStack {
                SegmentedArc(style: .arc, fraction: fraction, tint: color, thickness: max(3, dial * 0.07), segments: 32)
                    .frame(width: dial, height: dial)
                VFDReadout(tile: tile, digitHeight: dial * 0.26, maxWidth: dial * 0.6, showUnit: true)
            }
        default:
            VFDReadout(tile: tile, digitHeight: dial * 0.4, maxWidth: w - pad * 2, showUnit: true)
        }
    }

    private var cellGrid: some View {
        let rows = stride(from: 0, to: cells.count, by: 2).map { Array(cells[$0..<min($0 + 2, cells.count)]) }
        return VStack(spacing: h * 0.012) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: w * 0.03) {
                    ForEach(row) { cell($0) }
                    if row.count == 1 { Color.clear }
                }
            }
        }
    }

    private func cell(_ tile: DriveCarPlayTile) -> some View {
        let color = VFDStyle.valueColor(tile)
        let missing = tile.value == DriveCarPlayTiles.missing
        let reading = missing ? DriveCarPlayTiles.missing : (tile.unit.isEmpty ? tile.value : "\(tile.value) \(tile.unit)")
        return VStack(spacing: 0) {
            Text(tile.title.uppercased())
                .font(VFDStyle.mono(h * 0.032, .semibold))
                .foregroundStyle(DriveTheme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            // "~" marks estimates, like the "est." on the small tiles.
            Text(tile.isEstimate && !missing ? "~\(reading)" : reading)
                .font(VFDStyle.mono(h * 0.06, .heavy))
                .foregroundStyle(color)
                .shadow(color: color.opacity(missing ? 0 : 0.7), radius: unit * 0.01)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: unit * 0.03, style: .continuous).fill(Color.black.opacity(0.45)))
        .overlay(RoundedRectangle(cornerRadius: unit * 0.03, style: .continuous).strokeBorder(color.opacity(0.3), lineWidth: max(0.5, unit * 0.004)))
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
            driveSkillScore: 93, driveSkillTier: "Chauffeur", harshBrakes: 1, harshAccels: 0, hardCorners: 0,
            gpsSpeedKph: 95.2, gradePercent: 2.4, altitudeMeters: 241, headingDegrees: 312,
            gForce: 0.08, peakG: 0.31, pressureKPa: 99.4, phoneBattery: 0.82,
            weatherTempC: 8, windSpeedMps: 4.2, headwindMps: 2.1,
            remainingLifePercent: 92.4, capacityAh: 165.4
        )),
        ("REGEN · Live · Bolt EUV", DriveCarPlayTileInputs(
            layout: .ev, socPercent: 12, powerKW: -24, peakPowerKW: 42, flow: .regen,
            speedKph: 52, speedSource: "OBD", whPerMile: 260, packTempC: 48,
            driveSkillScore: 31, driveSkillTier: "Rough", harshBrakes: 6, harshAccels: 3, hardCorners: 4,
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
                            Image(uiImage: CarPlayTileRenderer.clusterImage(tile, size: Self.cardSize, scale: 3))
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
    private static let cardSize = CGSize(width: 168, height: 200)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("CarPlay preview")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(DriveTheme.text)
                cabinAir
                Text("Gauges screen at the Bolt's window (1,113 pt wide)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DriveTheme.text)
                CarPlayGaugesScreenPreview(
                    tiles: DriveCarPlayTiles.makePhoneFirst(Self.samples[0].input, units: Self.us),
                    headline: Self.samples[0].headline
                )
                Text("Composition, not a CarPlay render: the cards are the app's own full-size renders, laid out by the production packing math at the Bolt's measured window, pace cluster first. CarPlay owns final placement and scrolling; lower rows continue below the fold, as on the car.")
                    .font(.caption)
                    .foregroundStyle(DriveTheme.muted)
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
                Text("Home: speed and diminishing returns")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DriveTheme.text)
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(Array(Self.samples.enumerated()), id: \.offset) { _, sample in
                            Image(uiImage: CarPlayTileRenderer.summaryImage(
                                DriveCarPlayTiles.makePhoneFirst(sample.input, units: Self.us),
                                headline: sample.headline,
                                size: Self.cardSize,
                                scale: 3
                            ))
                            .resizable()
                            .frame(width: Self.cardSize.width, height: Self.cardSize.height)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                }
                Text("Gauges screen (tap the tile)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DriveTheme.text)
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(DriveCarPlayTiles.makePhoneFirst(Self.samples[0].input, units: Self.us)) { tile in
                            Image(uiImage: CarPlayTileRenderer.clusterImage(tile, size: Self.cardSize, scale: 3))
                                .resizable()
                                .frame(width: Self.cardSize.width, height: Self.cardSize.height)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(DriveTheme.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }
}

/// The Gauges screen composed at the Bolt's measured window size: the real
/// card renders (CarPlayTileRenderer at full card size) laid out by the
/// production packing math (CarPlayCardPacking), pace cluster first, over a
/// dark backdrop with the app rail and tab pill sketched in. It is a
/// composition, not a CarPlay render — CarPlay owns final placement, insets
/// and scrolling — but the cards, their sizes and the row breaks are the
/// app's own, so the width fill and the fold can be judged off-device.
private struct CarPlayGaugesScreenPreview: View {
    let tiles: [DriveCarPlayTile]
    let headline: String

    private static let window = CGSize(width: 1113, height: 600)
    private static let cardSize = CGSize(width: 168, height: 200)
    /// App rail plus list insets, measured from the Dec 24 head-unit photos.
    private static let contentLeading: CGFloat = 145
    private static let firstRowTop: CGFloat = 84
    private static let rowSpacing: CGFloat = 12

    private var chunks: [Int] {
        let perRow = CarPlayCardPacking.cardsPerRow(
            windowWidth: Double(Self.window.width),
            cardWidth: Double(Self.cardSize.width),
            systemCap: 6
        )
        return CarPlayCardPacking.chunks(
            count: tiles.count + 1, maxRows: 12, maxPerRow: perRow, systemCap: 6
        )
    }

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
        let images = [CarPlayTileRenderer.paceClusterImage(tiles, headline: headline, size: Self.cardSize, scale: 3)]
            + tiles.map { CarPlayTileRenderer.clusterImage($0, size: Self.cardSize, scale: 3) }
        var rows: [[UIImage]] = []
        var start = 0
        for count in chunks {
            rows.append(Array(images[start..<(start + count)]))
            start += count
        }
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
