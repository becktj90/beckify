import Foundation

/// Shared layout rules for tool chrome at large Dynamic Type sizes (#491). The SwiftUI components
/// (`ResultRow`, `CalculatorActionBar`, `StickyAnswerBar`) read these so the fix lives in one place
/// instead of per-tool hacks. Pure and Linux-testable; it is not a device or Simulator pass.
public enum ToolLayoutPolicy {
    /// Result rows put the label above the value at accessibility sizes so a long number is never
    /// squeezed beside its label and truncated mid-value.
    public static func stacksLabelAndValue(accessibilitySize: Bool) -> Bool {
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
}
