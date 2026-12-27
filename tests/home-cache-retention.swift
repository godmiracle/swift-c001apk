import Foundation

@main
enum HomeCacheRetentionTests {
    static func main() {
        var cache = HomeCacheRetention<String>()
        var counts = Dictionary(uniqueKeysWithValues: (0..<10).map { ("section\($0)", 240) })
        for i in 0..<10 { cache.touch("section\(i)") }
        let protected: Set<String> = ["section7", "section8", "section9"]
        let before = counts.values.reduce(0, +)
        let evicted = cache.evictions(rowCounts: counts, protected: protected)
        precondition(evicted == (0...5).map { "section\($0)" }, "按 LRU 淘汰而非随机删除")
        for key in evicted { counts.removeValue(forKey: key) }
        let after = counts.values.reduce(0, +)
        precondition(before == 2400 && after == 960)
        precondition(protected.allSatisfy { counts[$0] == 240 }, "当前及相邻页不能被截断")
        print("模拟综合缓存：\(before) -> \(after) 行（降低60%），非真实内存字节")

        var largeActive = HomeCacheRetention<String>()
        largeActive.touch("left")
        largeActive.touch("active")
        largeActive.touch("right")
        largeActive.touch("distant")
        let removed = largeActive.evictions(
            rowCounts: ["left": 500, "active": 10000, "right": 500, "distant": 500],
            protected: ["left", "active", "right"]
        )
        precondition(removed == ["distant"])
        precondition(largeActive.recentKeys == ["left", "active", "right"])

        var empty = HomeCacheRetention<String>(maxInactiveTabs: 2, maxInactiveRows: 300)
        for key in ["a", "b", "c", "d"] { empty.touch(key) }
        precondition(empty.evictions(rowCounts: [:], protected: ["d"]) == ["a"])

        var generations = HomeCacheRetention<String>(maxInactiveTabs: 0, maxInactiveRows: 0)
        let first = generations.begin("first")
        let second = generations.begin("second")
        precondition(generations.accepts("first", generation: first))
        precondition(generations.evictions(rowCounts: ["first": 1], protected: ["second"]) == ["first"])
        precondition(!generations.accepts("first", generation: first))
        let replacement = generations.begin("first")
        precondition(replacement != first && generations.accepts("first", generation: replacement))
        generations.invalidate("second")
        precondition(!generations.accepts("second", generation: second))
        generations.reset()
        let postReset = generations.begin("first")
        precondition(postReset != replacement && !generations.accepts("first", generation: replacement))

        var random = HomeCacheRetention<Int>()
        var rowCounts: [Int: Int] = [:]
        for i in 0..<1000 {
            let key = (i * 13) % 37
            rowCounts[key, default: 0] += (i % 23) + 1
            random.touch(key)
            let protected = Set([key, (key + 1) % 37, (key + 36) % 37])
            let saved = protected.compactMap { id in rowCounts[id].map { (id, $0) } }
            for id in random.evictions(rowCounts: rowCounts, protected: protected) {
                precondition(!protected.contains(id))
                rowCounts.removeValue(forKey: id)
            }
            let inactive = rowCounts.filter { !protected.contains($0.key) }
            precondition(inactive.count <= 4)
            precondition(inactive.values.reduce(0, +) <= 300)
            for (id, count) in saved { precondition(rowCounts[id] == count) }
        }
        print("缓存策略回归全通过：LRU、行预算、保护页、空列表、旧代数/重置、1000次切换")
    }
}
