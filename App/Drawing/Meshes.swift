import SceneKit
import simd

/// Shapes SceneKit does not have: the printed part and the tubes.
enum Meshes {
    /// A twisted vase, built up to the height already printed.
    static func vase(progress: Double, height: Float, radius: Float) -> SCNGeometry? {
        let progress = Float(min(1, max(0, progress)))
        guard progress > 0.004 else { return nil }
        let segments = 96
        let rings = max(2, Int((progress * 72).rounded()))

        func point(_ t: Float, _ a: Float) -> SIMD3<Float> {
            let profile = 0.70 + 0.30 * sin(.pi * (0.12 + t * 0.80))
            let flutes = 1 + 0.075 * cos(7 * a + t * 3.4)
            let r = radius * profile * flutes
            return SIMD3(r * cos(a), t * height, r * sin(a))
        }

        var positions: [SCNVector3] = [], normals: [SCNVector3] = [], indices: [Int32] = []
        for i in 0...rings {
            let t = progress * Float(i) / Float(rings)
            for j in 0...segments {
                let a = Float(j) / Float(segments) * 2 * .pi
                let p = point(t, a)
                let da = point(t, a + 0.01) - point(t, a - 0.01)
                let dt = point(t + 0.01, a) - point(t - 0.01, a)
                positions.append(SCNVector3(p))
                normals.append(SCNVector3(simd_normalize(simd_cross(dt, da))))
            }
        }
        let row = Int32(segments + 1)
        for i in 0..<Int32(rings) {
            for j in 0..<Int32(segments) {
                let a = i * row + j, b = a + row
                indices += [a, b, a + 1, a + 1, b, b + 1]
            }
        }
        // The top: the current layer.
        let center = Int32(positions.count)
        positions.append(SCNVector3(0, progress * height, 0))
        normals.append(SCNVector3(0, 1, 0))
        let first = Int32(positions.count)
        for j in 0...segments {
            positions.append(SCNVector3(point(progress, Float(j) / Float(segments) * 2 * .pi)))
            normals.append(SCNVector3(0, 1, 0))
        }
        for j in 0..<Int32(segments) { indices += [center, first + j + 1, first + j] }
        return geometry(positions, normals, indices)
    }

    static func tube(_ points: [SIMD3<Float>], radius: Float, sides: Int = 10) -> SCNGeometry {
        var positions: [SCNVector3] = [], normals: [SCNVector3] = [], indices: [Int32] = []
        for (i, p) in points.enumerated() {
            let d = simd_normalize(points[min(i + 1, points.count - 1)] - points[max(i - 1, 0)])
            let helper: SIMD3<Float> = abs(d.z) < 0.9 ? [0, 0, 1] : [1, 0, 0]
            let u = simd_normalize(simd_cross(d, helper)), v = simd_cross(d, u)
            for j in 0...sides {
                let a = Float(j) / Float(sides) * 2 * .pi
                let n = u * cos(a) + v * sin(a)
                positions.append(SCNVector3(p + n * radius))
                normals.append(SCNVector3(n))
            }
        }
        let row = Int32(sides + 1)
        for i in 0..<Int32(points.count - 1) {
            for j in 0..<Int32(sides) {
                let a = i * row + j, b = a + row
                indices += [a, a + 1, b, a + 1, b + 1, b]
            }
        }
        return geometry(positions, normals, indices)
    }

    /// A Bézier curve, from its four points.
    static func bezier(_ p: [SIMD3<Float>], steps: Int = 36) -> [SIMD3<Float>] {
        guard p.count == 4 else { return p }
        return (0...steps).map { i in
            let t = Float(i) / Float(steps), s = 1 - t
            return p[0] * (s * s * s) + p[1] * (3 * s * s * t) + p[2] * (3 * s * t * t) + p[3] * (t * t * t)
        }
    }

    private static func geometry(_ positions: [SCNVector3], _ normals: [SCNVector3], _ indices: [Int32]) -> SCNGeometry {
        SCNGeometry(
            sources: [SCNGeometrySource(vertices: positions), SCNGeometrySource(normals: normals)],
            elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)]
        )
    }
}
