import AppKit
import BlackBambuCore
import SceneKit
import simd

/// Builds the parts of `parts.json`. Each shape has its case: a new shape does not compile without it.
@MainActor
struct PartShapes {
    let paints: PartPaints
    /// By slot. A missing slot is empty: neither filament nor flanges.
    var spools: [Int: DrawnSpool] = [:]

    /// Nil: the spool of this slot is not there.
    func node(_ part: MachinePart) -> SCNNode? {
        if let place = part.place, spools[place] == nil { return nil }
        let node = SCNNode()
        node.position = SCNVector3(part.position)
        node.eulerAngles = SCNVector3(part.rotation)
        if case .group(let parts) = part.shape {
            for inner in parts.compactMap(self.node) { node.addChildNode(inner) }
            return node
        }
        guard let geometry = Self.geometry(part.shape) else { return node }
        let paint = part.paint == .spool ? PartPaints.spool(part.place.flatMap { spools[$0] } ?? .unknown) : paints.material(part.paint)
        // A sleeve is a cylinder whose two ends cannot be seen.
        if case .sleeve = part.shape { geometry.materials = [paint, Materials.invisible, Materials.invisible] } else { geometry.materials = [paint] }

        // These shapes are drawn flat, then laid down or turned to the side.
        let solid: SCNNode
        switch part.shape {
        case .slab, .shell:
            solid = SCNNode(geometry: geometry)
            solid.eulerAngles.x = -.pi / 2
            node.addChildNode(solid)
        case .profile:
            solid = SCNNode(geometry: geometry)
            solid.eulerAngles.y = -.pi / 2
            node.addChildNode(solid)
        case .box, .cylinder, .sleeve, .cone, .ring, .plane, .panel, .tube, .group:
            solid = node
            solid.geometry = geometry
        }
        if part.paint.isClear {
            solid.renderingOrder = 2
            solid.castsShadow = false
        }
        return node
    }

    private static func geometry(_ shape: MachinePart.Shape) -> SCNGeometry? {
        switch shape {
        case .box(let size, let radius):
            let box = SCNBox(width: size.x, height: size.y, length: size.z, chamferRadius: min(radius, size.min() / 2))
            box.chamferSegmentCount = 6
            return box
        case .cylinder(let radius, let height), .sleeve(let radius, let height):
            let cylinder = SCNCylinder(radius: radius, height: height)
            cylinder.radialSegmentCount = 64
            return cylinder
        case .cone(let top, let bottom, let height):
            return SCNCone(topRadius: top, bottomRadius: bottom, height: height)
        case .ring(let radius, let tube):
            let ring = SCNTorus(ringRadius: radius, pipeRadius: tube)
            ring.ringSegmentCount = 96
            return ring
        case .plane(let width, let height):
            return SCNPlane(width: width, height: height)
        case .slab(let size, let radius, let edge, let chamfer):
            return extruded(rectangle(size.x, size.z, radius, edge: edge, smallest: 0.3), size.y, chamfer: chamfer)
        case .panel(let size, let radius, let edge, let chamfer):
            return extruded(rectangle(size.x, size.y, radius, edge: edge, smallest: 0.1), size.z, chamfer: chamfer)
        case .shell(let size, let radius, let wall, let post):
            return extruded(horseshoe(size.x, size.z, radius, wall: wall, post: post), size.y, chamfer: 0.02)
        case .profile(let width, let outline, let hole, let chamfer):
            let path = polygon(outline)
            if let hole { path.append(polygon(hole).reversed) }
            return extruded(path, width, chamfer: chamfer)
        case .tube(let radius, let curve):
            return Meshes.tube(Meshes.bezier(curve.map { SIMD3<Float>($0) }), radius: Float(radius))
        case .group:
            return nil
        }
    }

    // MARK: Outlines

    /// The allowed gap with the real curve, in centimetres. Its default value, 0.6, makes corners with facets.
    private static let flatness: CGFloat = 0.01

    /// A quarter circle, for the edges.
    private static let quarter: NSBezierPath = {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: 0, y: 1))
        path.appendArc(withCenter: .zero, radius: 1, startAngle: 90, endAngle: 0, clockwise: true)
        path.flatness = 0.02
        return path
    }()

    private static func extruded(_ path: NSBezierPath, _ depth: Double, chamfer: Double) -> SCNGeometry {
        path.flatness = flatness
        let shape = SCNShape(path: path, extrusionDepth: depth)
        shape.chamferRadius = max(0, min(chamfer, depth / 2 - 0.001))
        shape.chamferMode = .both
        shape.chamferProfile = quarter
        return shape
    }

    private static func rectangle(_ width: Double, _ height: Double, _ radius: Double, edge: Double?, smallest: Double) -> NSBezierPath {
        func rounded(_ w: Double, _ h: Double, _ r: Double) -> NSBezierPath {
            let r = max(0, min(r, w / 2 - 0.001, h / 2 - 0.001))
            let path = NSBezierPath(roundedRect: NSRect(x: -w / 2, y: -h / 2, width: w, height: h), xRadius: r, yRadius: r)
            path.flatness = flatness
            return path
        }
        let path = rounded(width, height, radius)
        if let edge { path.append(rounded(width - 2 * edge, height - 2 * edge, max(radius - edge, smallest)).reversed) }
        return path
    }

    /// An outline seen from the side, with round corners.
    private static func polygon(_ corners: [MachinePart.Corner]) -> NSBezierPath {
        let path = NSBezierPath()
        guard let first = corners.first, let last = corners.last, corners.count > 2 else { return path }
        func point(_ c: MachinePart.Corner) -> NSPoint { NSPoint(x: c.z, y: c.y) }
        // We start from the tangent point of the first corner: each arc then begins exactly on its edge.
        let corner = SIMD2(first.z, first.y)
        let back = simd_normalize(SIMD2(last.z, last.y) - corner), ahead = simd_normalize(SIMD2(corners[1].z, corners[1].y) - corner)
        let angle: Double = acos(max(-1, min(1, simd_dot(back, ahead))))
        let start = corner + back * (first.radius / tan(angle / 2))
        path.move(to: NSPoint(x: start.x, y: start.y))
        for i in corners.indices { path.appendArc(from: point(corners[i]), to: point(corners[(i + 1) % corners.count]), radius: corners[i].radius) }
        path.close()
        path.flatness = flatness
        return path
    }

    /// The wall seen from above: a horseshoe open at the front. The top of the outline is the back of the machine.
    private static func horseshoe(_ width: Double, _ depth: Double, _ radius: Double, wall: Double, post: Double) -> NSBezierPath {
        let x = width / 2, y = depth / 2, inner = max(0.01, radius - wall), path = NSBezierPath()
        let left = -x + radius, right = x - radius, front = -y + radius, back = y - radius
        func arc(_ cx: Double, _ cy: Double, _ r: Double, _ from: Double, _ to: Double, clockwise: Bool) {
            path.appendArc(withCenter: NSPoint(x: cx, y: cy), radius: r, startAngle: from, endAngle: to, clockwise: clockwise)
        }
        path.move(to: NSPoint(x: -x + post, y: -y))
        arc(left, front, radius, 270, 180, clockwise: true)
        arc(left, back, radius, 180, 90, clockwise: true)
        arc(right, back, radius, 90, 0, clockwise: true)
        arc(right, front, radius, 0, -90, clockwise: true)
        path.line(to: NSPoint(x: x - post, y: -y))
        path.line(to: NSPoint(x: x - post, y: -y + wall))
        arc(right, front, inner, -90, 0, clockwise: false)
        arc(right, back, inner, 0, 90, clockwise: false)
        arc(left, back, inner, 90, 180, clockwise: false)
        arc(left, front, inner, 180, 270, clockwise: false)
        path.line(to: NSPoint(x: -x + post, y: -y + wall))
        path.close()
        return path
    }
}
