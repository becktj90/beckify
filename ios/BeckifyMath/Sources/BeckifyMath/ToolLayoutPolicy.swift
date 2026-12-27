import Foundation

/// Shared layout rules for tool chrome at large Dynamic Type sizes (#491). The SwiftUI components
/// (`ResultRow`, `CalculatorActionBar`, `StickyAnswerBar`) read these so the fix lives in one place
/// instead of per-tool hacks. Pure and Linux-testable; it is not a device or Simulator pass.
public enum ToolLayoutPolicy {
    /// Result rows put the label above the value at accessibility sizes so a long number is never
    /// squeezed beside its label and truncated mid-value.
    /// A sentence goes there at every size: beside its label it wraps into a ragged narrow column.
    public static func stacksLabelAndValue(accessibilitySize: Bool, value: String = "") -> Bool {
        accessibilitySize || value.count > 64
    }

    /// The tool's icon sits above its name at accessibility sizes. Beside it, the name has room for
    /// about six letters a line on a compact phone and breaks inside words.
    public static func stacksHeaderIcon(accessibilitySize: Bool) -> Bool {
        accessibilitySize
    }

    /// Reset and Example stack full-width at accessibility sizes so neither label is clipped.
    public static func stacksSecondaryActions(accessibilitySize: Bool) -> Bool {
        accessibilitySize
    }

    /// Example button label lines. `nil` (unlimited) at accessibility sizes, where the button is
    /// full-width and stacked, so a long example label wraps instead of truncating on a compact phone.
    public static func exampleLabelLineLimit(accessibilitySize: Bool) -> Int? {
        accessibilitySize ? nil : 2
    }

    /// The sticky answer bar caps its height (scrolling inside) at accessibility sizes so it cannot
    /// cover the form and the sticky Calculate bar on a compact phone.
    public static func capsStickyAnswerHeight(accessibilitySize: Bool) -> Bool {
        accessibilitySize
    }

    /// “optional” and “check” go under a field’s title at accessibility sizes. Beside it, all three
    /// break into single letters on a compact phone.
    public static func stacksFieldTitle(accessibilitySize: Bool) -> Bool {
        accessibilitySize
    }

    /// Bordered buttons use the field corner radius at accessibility sizes. A pill around several
    /// lines of text turns into an egg.
    public static func usesSquareButtons(accessibilitySize: Bool) -> Bool {
        accessibilitySize
    }

    /// Share on a diagram is its icon alone at accessibility sizes, so the diagram’s title keeps its room.
    public static func showsIconOnlyShare(accessibilitySize: Bool) -> Bool {
        accessibilitySize
    }
}
