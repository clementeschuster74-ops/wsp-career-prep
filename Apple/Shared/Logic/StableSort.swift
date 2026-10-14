import Foundation

extension Sequence {
    /// Sorts keeping equal elements in their original order, as JavaScript's `Array.prototype.sort`
    /// does (stable since ES2019). Swift's `sorted(by:)` doesn't promise stability, so every port of a
    /// web sort goes through this. `areInIncreasingOrder` must be a strict weak ordering; a web
    /// three-way comparator `cmp` becomes `{ cmp($0, $1) < 0 }`.
    func stableSorted(by areInIncreasingOrder: (Element, Element) -> Bool) -> [Element] {
        enumerated()
            .sorted { a, b in
                if areInIncreasingOrder(a.element, b.element) { return true }
                if areInIncreasingOrder(b.element, a.element) { return false }
                return a.offset < b.offset
            }
            .map(\.element)
    }
}
