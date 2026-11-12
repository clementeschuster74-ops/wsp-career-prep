import CoreGraphics
import Testing
@testable import WSPPrep

/// Home's tile grid counts its columns from the width offered. A stack measuring its children
/// offers an unbounded width, and at accessibility sizes the tile's minimum is unbounded too:
/// neither may reach the integer conversion (it trapped).
struct HomeGridTests {
    @Test func countsColumnsFromTheWidth() {
        let grid = HomeGrid(minWidth: 150, spacing: 12)
        #expect(grid.columns(362) == 2)
        #expect(grid.columns(100) == 1)
        #expect(grid.columns(800) == 5)
    }

    @Test func anUnboundedWidthOrMinimumIsOneColumn() {
        #expect(HomeGrid(minWidth: 150, spacing: 12).columns(.infinity) == 1)
        #expect(HomeGrid(minWidth: .infinity, spacing: 12).columns(362) == 1)
        #expect(HomeGrid(minWidth: .infinity, spacing: 12).columns(.infinity) == 1)
    }
}
