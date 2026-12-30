import Accelerate
import SceneKit

/// The shadow on the floor: a black plane under the machine, of which only the opacity varies. It is worked out once, without an image.
/// The plane is kept: going from home to print rebuilds the machine, not its shadow.
/// Three layers: the contact, sharp and almost black; the near shadow, soft; the cast shadow, which runs away from the key light.
/// All of it fades out before the edge of the view. Measures in centimetres, in the frame of PrinterStage.
@MainActor
enum GroundShadow {
    /// A rectangle on the floor. `height`: that high above the floor, so no contact, and a blurrier and paler shadow.
    struct Foot: Hashable { var x, z, width, depth: Float; var height: Float = 0 }

    private static let contact = (alpha: Float(0.95), blur: Float(0.4), grow: Float(0.1))
    private static let near = (alpha: Float(0.82), blur: Float(4.6), grow: Float(1.8))
    /// Length: 0.66 times the longest side of the rectangle. The blur goes from 1 to 6.5 with the distance.
    private static let cast = (alpha: Float(0.88), length: Float(0.66), blur: (Float(1), Float(6.5)), steps: 28)
    /// To the right and the back: the key light is at (-30, 62, 52).
    private static let direction = (x: Float(0.5), z: Float(-0.866))
    /// The shadow ends at 0.35 times the longest side; in front of the machine, 2.1 times sooner.
    private static let reach: Float = 0.35, frontCut: Float = 2.1
    private static let grain: Float = 4   // calculation points per centimetre
    private static var made: [[Foot]: SCNNode] = [:]

    static func node(_ feet: [Foot]) -> SCNNode {
        if let node = made[feet] { return node.clone() }
        guard let node = make(feet) else { return SCNNode() }   // without a shadow rather than without a machine
        made[feet] = node
        return node.clone()
    }

    private static func make(_ feet: [Foot]) -> SCNNode? {
        guard let largest = feet.map({ max($0.width, $0.depth) }).max(), let left = feet.map({ $0.x - $0.width / 2 }).min(), let right = feet.map({ $0.x + $0.width / 2 }).max(),
              let back = feet.map({ $0.z - $0.depth / 2 }).min(), let front = feet.map({ $0.z + $0.depth / 2 }).max() else { return nil }
        let end = reach * largest, margin = end + 0.5
        let x0 = left - margin, x1 = right + margin, z0 = back - margin, z1 = front + margin
        let w = Int(((x1 - x0) * grain).rounded()), h = Int(((z1 - z0) * grain).rounded())
        let xs = (0..<w).map { x0 + (Float($0) + 0.5) * (x1 - x0) / Float(w) }, zs = (0..<h).map { z0 + (Float($0) + 0.5) * (z1 - z0) / Float(h) }
        var light = [Float](repeating: 1, count: w * h), far = [Float](repeating: 0, count: w * h)

        // A blurred rectangle is the product of two blurred bands.
        func layer(_ f: Foot, _ alpha: Float, _ blur: Float, grow: Float = 0, shift: Float = 0, far isFar: Bool = false) {
            let a = xs.map { band($0, f.x + shift * direction.x, f.width + 2 * grow, blur) }
            let b = zs.map { alpha * band($0, f.z + shift * direction.z, f.depth + 2 * grow, blur) }
            var row = [Float](repeating: 0, count: w)
            for j in 0..<h where b[j] > 0.002 {
                if isFar {
                    vDSP_vsmul(a, 1, [b[j]], &row, 1, vDSP_Length(w))
                    far.withUnsafeMutableBufferPointer { guard let p = $0.baseAddress.map({ $0 + j * w }) else { return }; vDSP_vmax(p, 1, row, 1, p, 1, vDSP_Length(w)) }
                } else {
                    vDSP_vsmsa(a, 1, [-b[j]], [1], &row, 1, vDSP_Length(w))
                    light.withUnsafeMutableBufferPointer { guard let p = $0.baseAddress.map({ $0 + j * w }) else { return }; vDSP_vmul(p, 1, row, 1, p, 1, vDSP_Length(w)) }
                }
            }
        }
        for f in feet {
            let pale = 1 / (1 + 0.12 * f.height), soft = f.height * 0.5
            if f.height == 0 { layer(f, contact.alpha, contact.blur, grow: contact.grow) }
            layer(f, near.alpha * pale, near.blur + soft, grow: f.height == 0 ? near.grow : 0)
            for n in 0..<cast.steps {
                let t = (Float(n) + 0.5) / Float(cast.steps)
                layer(f, cast.alpha * pale * (1 - t), cast.blur.0 + soft + t * (cast.blur.1 - cast.blur.0), shift: t * cast.length * max(f.width, f.depth), far: true)
            }
        }
        // The distance to the closest rectangle fades the shadow out.
        let rows = feet.map { f in zs.map { z -> Float in let d = max(0, z - f.z - f.depth / 2) * frontCut + max(0, f.z - z - f.depth / 2); return d * d } }
        let columns = feet.map { f in xs.map { x -> Float in let d = max(0, abs(x - f.x) - f.width / 2); return d * d } }
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        for j in 0..<h { for i in 0..<w {
            var away = Float.infinity
            for f in feet.indices { away = min(away, rows[f][j] + columns[f][i]) }
            guard away < end * end else { continue }
            let k = j * w + i, u = 1 - away / (end * end)
            pixels[k * 4 + 3] = UInt8((255 * u * u * (1 - light[k] * (1 - far[k]))).rounded())
        } }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let data = CGDataProvider(data: Data(pixels) as CFData),
              let image = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: space,
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: data,
                                  decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return nil }

        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = image
        material.diffuse.mipFilter = .linear
        material.diffuse.maxAnisotropy = 16   // the plane is seen from very close to the floor
        material.writesToDepthBuffer = false
        let plane = SCNPlane(width: CGFloat(x1 - x0), height: CGFloat(z1 - z0))
        plane.materials = [material]
        let node = SCNNode(geometry: plane)
        node.eulerAngles.x = -.pi / 2
        node.position = SCNVector3((x0 + x1) / 2, 0.02, (z0 + z1) / 2)
        node.renderingOrder = -10   // drawn before the machine
        node.castsShadow = false
        return node
    }

    private static func band(_ u: Float, _ center: Float, _ width: Float, _ blur: Float) -> Float {
        let s = blur * Float(2).squareRoot()
        return 0.5 * (erff((u - center + width / 2) / s) - erff((u - center - width / 2) / s))
    }
}
