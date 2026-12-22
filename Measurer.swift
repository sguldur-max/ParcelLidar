import ARKit
import simd

struct MeasureResult {
    let length: Float   // metre, uzun kenar
    let width: Float    // metre, kisa kenar
    let height: Float   // metre
}

enum Measurer {
    private static let cell: Float = 0.02      // 2 cm izgara
    private static let searchRadius: Float = 1.0

    /// Zemin yuksekligi: ARKit'in buldugu yatay duzlemlerden.
    static func floorY(anchors: [ARAnchor]) -> Float? {
        let planes = anchors.compactMap { $0 as? ARPlaneAnchor }.filter { $0.alignment == .horizontal }
        let floors = planes.filter { $0.classification == .floor }
        let pool = floors.isEmpty ? planes : floors
        return pool.map { $0.transform.columns.3.y }.min()
    }

    static func measure(meshAnchors: [ARMeshAnchor], seed: SIMD3<Float>, floorY: Float) -> MeasureResult? {
        // 1) Seed etrafindaki, zeminden yuksek noktalari izgaraya yerlestir
        var grid: [SIMD2<Int32>: [SIMD3<Float>]] = [:]
        for anchor in meshAnchors {
            let src = anchor.geometry.vertices
            let base = src.buffer.contents().advanced(by: src.offset)
            for i in 0..<src.count {
                let p = base.advanced(by: src.stride * i).bindMemory(to: Float.self, capacity: 3)
                let w = anchor.transform * SIMD4<Float>(p[0], p[1], p[2], 1)
                let world = SIMD3<Float>(w.x, w.y, w.z)
                if world.y - floorY < 0.02 { continue }
                if simd_distance(SIMD2(world.x, world.z), SIMD2(seed.x, seed.z)) > searchRadius { continue }
                grid[key(world), default: []].append(world)
            }
        }
        if grid.isEmpty { return nil }

        // 2) Seed hucresine en yakin dolu hucreden flood-fill
        let seedKey = key(seed)
        guard let start = grid.keys.min(by: { dist($0, seedKey) < dist($1, seedKey) }),
              dist(start, seedKey) <= 6 else { return nil }
        var visited: Set<SIMD2<Int32>> = [start]
        var queue = [start]
        var points: [SIMD3<Float>] = []
        while let c = queue.popLast() {
            points.append(contentsOf: grid[c] ?? [])
            for dx in -1...1 { for dz in -1...1 where dx != 0 || dz != 0 {
                let n = SIMD2<Int32>(c.x + Int32(dx), c.y + Int32(dz))
                if grid[n] != nil, !visited.contains(n) { visited.insert(n); queue.append(n) }
            } }
        }
        if points.count < 50 { return nil }

        // 3) Yukseklik: %98 yuzdelik (gurultuye dayanikli)
        let heights = points.map { $0.y - floorY }.sorted()
        let height = heights[min(heights.count - 1, Int(Float(heights.count) * 0.98))]

        // 4) XZ duzleminde minimum alanli dikdortgen
        let xz = points.map { SIMD2<Float>($0.x, $0.z) }
        var best: (area: Float, a: Float, b: Float) = (.greatestFiniteMagnitude, 0, 0)
        for deg in 0..<90 {
            let t = Float(deg) * .pi / 180
            let c = cos(t), s = sin(t)
            var minU = Float.greatestFiniteMagnitude, maxU = -Float.greatestFiniteMagnitude
            var minV = Float.greatestFiniteMagnitude, maxV = -Float.greatestFiniteMagnitude
            for p in xz {
                let u = p.x * c + p.y * s
                let v = -p.x * s + p.y * c
                minU = min(minU, u); maxU = max(maxU, u)
                minV = min(minV, v); maxV = max(maxV, v)
            }
            let a = maxU - minU, b = maxV - minV
            if a * b < best.area { best = (a * b, a, b) }
        }
        return MeasureResult(length: max(best.a, best.b), width: min(best.a, best.b), height: height)
    }

    private static func key(_ p: SIMD3<Float>) -> SIMD2<Int32> {
        SIMD2<Int32>(Int32((p.x / cell).rounded(.down)), Int32((p.z / cell).rounded(.down)))
    }
    private static func dist(_ a: SIMD2<Int32>, _ b: SIMD2<Int32>) -> Int32 {
        max(abs(a.x - b.x), abs(a.y - b.y))
    }
}
