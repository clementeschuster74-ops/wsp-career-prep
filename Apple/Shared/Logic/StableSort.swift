import Foundation

extension Sequence {
    /// Sorts keeping equal elements in their original order, as JavaScript's `Array.prototype.sort`
    /// does (stable since ES2019); every port of a web sort goes through this. `areInIncreasingOrder`
    /// must be a strict weak ordering; a web three-way comparator `cmp` becomes `{ cmp($0, $1) < 0 }`.
    ///
    /// A bottom-up merge sort: stable by construction (the right run wins only when strictly
    /// smaller), one comparator call per comparison, no index bookkeeping. Several comparators are
    /// costly (tiers, numeric question numbers), so the call count matters.
    func stableSorted(by areInIncreasingOrder: (Element, Element) -> Bool) -> [Element] {
        var a = Array(self)
        let n = a.count
        guard n > 1 else { return a }
        var b = a
        var width = 1
        while width < n {
            var start = 0
            while start < n {
                let mid = Swift.min(start + width, n), end = Swift.min(start + 2 * width, n)
                var l = start, r = mid, k = start
                while l < mid && r < end {
                    if areInIncreasingOrder(a[r], a[l]) {
                        b[k] = a[r]
                        r += 1
                    } else {
                        b[k] = a[l]
                        l += 1
                    }
                    k += 1
                }
                while l < mid { b[k] = a[l]; l += 1; k += 1 }
                while r < end { b[k] = a[r]; r += 1; k += 1 }
                start = end
            }
            swap(&a, &b)
            width *= 2
        }
        return a
    }
}
