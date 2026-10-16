import SwiftUI
import Testing
@testable import WSPPrep

/// CoachMark (src/components/shared/CoachMark.tsx) has no web test. These pin the hand-converted
/// artwork: the bubble's arcs bend the way the SVG's do (sweep flag 0), the sparkles are filled,
/// and the mark stays square and centered in any frame, as the web's `aspect-square`.
@MainActor
struct CoachMarkTests {
    /// Points on the SVG's stroke centerline and inside its sparkles, in viewBox units. The arc
    /// points are on the circles the SVG arcs lie on: centers (15.535, 16.966) and (14.601,
    /// 16.517), radius 11.5.
    let inked: [CGPoint] = [
        CGPoint(x: 15.535, y: 5.466),  // top of the first arc
        CGPoint(x: 5.576, y: 11.216),  // first arc, 150° round
        CGPoint(x: 14.601, y: 28.017), // bottom of the second arc
        CGPoint(x: 4.45, y: 25.7),     // the tail's first line
        CGPoint(x: 23.3, y: 8.9),      // large sparkle
        CGPoint(x: 28.7, y: 3.2),      // small sparkle
    ]

    /// Inside the bubble, past its open corner, and outside it where a wrongly bent arc would sit.
    let blank: [CGPoint] = [
        CGPoint(x: 15.5, y: 17),
        CGPoint(x: 24, y: 14),
        CGPoint(x: 9, y: 9.5),
        CGPoint(x: 20, y: 24),
        CGPoint(x: 1, y: 1),
    ]

    @Test func artworkFollowsTheSVG() {
        let unit = CoachMarkShape().path(in: CGRect(x: 0, y: 0, width: 32, height: 32))
        for point in inked { #expect(unit.contains(point), "\(point) should be inked") }
        for point in blank { #expect(!unit.contains(point), "\(point) should be blank") }
    }

    @Test func boundsMatchTheViewBox() {
        // The tail's round join at (3.5, 29) reaches 2.5 and 30; the small sparkle reaches 0.5 and 31.4.
        let box = CoachMarkShape.unit.boundingRect
        #expect(abs(box.minX - 2.5) < 0.2)
        #expect(abs(box.minY - 0.5) < 0.2)
        #expect(abs(box.maxX - 31.4) < 0.2)
        #expect(abs(box.maxY - 30) < 0.2)
    }

    @Test func scalesSquareAndCenters() {
        // A 64 × 32 frame: scale 1, shifted right by 16. A 48 × 48 frame: scale 1.5.
        let wide = CoachMarkShape().path(in: CGRect(x: 0, y: 0, width: 64, height: 32))
        let large = CoachMarkShape().path(in: CGRect(x: 0, y: 0, width: 48, height: 48))
        for point in inked {
            #expect(wide.contains(CGPoint(x: point.x + 16, y: point.y)))
            #expect(large.contains(CGPoint(x: point.x * 1.5, y: point.y * 1.5)))
        }
        #expect(!wide.contains(CGPoint(x: 15.5, y: 17)))
    }

    /// The tab and sidebar use the mark's symbol (make-symbols.py), which the catalog must carry.
    @Test func theSymbolExists() {
        #if canImport(UIKit)
        #expect(UIImage(named: "web.coach-mark") != nil)
        #else
        #expect(NSImage(named: "web.coach-mark") != nil)
        #endif
    }
}
