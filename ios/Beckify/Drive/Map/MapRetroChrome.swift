import SwiftUI

/// The retro Beckify chrome for everything the app draws over the map:
/// near-opaque black glass, a chunky neon border, and a soft phosphor
/// glow — the plaque language of the CarPlay tiles and the seven-segment
/// `RetroDigits`, applied to the map's cards and chips. The map tab is
/// always dark (the base map is pinned dark too), so this chrome reads
/// identically in both system appearances.
extension View {
    func retroMapCard(cornerRadius: CGFloat = 14) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return background {
            ZStack {
                shape.fill(.ultraThinMaterial)
                shape.fill(Color(red: 0.02, green: 0.045, blue: 0.04).opacity(0.88))
            }
        }
        .overlay(shape.strokeBorder(DriveTheme.accent.opacity(0.55), lineWidth: 1.5))
        .shadow(color: DriveTheme.accent.opacity(0.16), radius: 10, x: 0, y: 3)
    }

    /// The smaller chip form for the floating controls (vehicle, search,
    /// re-center).
    func retroMapChip(cornerRadius: CGFloat = 10) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return background {
            ZStack {
                shape.fill(.ultraThinMaterial)
                shape.fill(Color(red: 0.02, green: 0.045, blue: 0.04).opacity(0.88))
            }
        }
        .overlay(shape.strokeBorder(DriveTheme.accent.opacity(0.55), lineWidth: 1.5))
        .shadow(color: .black.opacity(0.35), radius: 8, x: 0, y: 3)
    }
}
