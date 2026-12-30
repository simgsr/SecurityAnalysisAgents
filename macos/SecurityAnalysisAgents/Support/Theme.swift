import SwiftUI

extension Color {
    /// Secondary text that still clears WCAG 4.5:1 on macOS window and card
    /// surfaces in both appearances.
    ///
    /// SwiftUI's `.secondary` resolves to `secondaryLabelColor`. That measured
    /// 3.95:1 on a white card (light) — fine for decoration, not for
    /// instructions, counts or bylines at caption size. Light therefore uses a
    /// firmer label ink (8.52:1 on white) while dark keeps the system secondary
    /// label (5.89:1 on the dark card).
    static let readingSecondary = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor.secondaryLabelColor
            : NSColor.labelColor.withAlphaComponent(0.70)
    })
}
