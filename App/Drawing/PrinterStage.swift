import AppKit
import BlackBambuCore
@preconcurrency import SceneKit

/// Where the drawn machine stands.
struct PrinterPose: Equatable {
    /// 0 to 1, nil when there is no part on the bed.
    var progress: Double?
    /// "RRGGBB" of the filament, nil if unknown.
    var filament: String?
    var modules = DrawnModules()

    init(progress: Double?, filament: String?, modules: DrawnModules = DrawnModules()) {
        self.progress = progress
        self.filament = filament
        self.modules = modules
    }

    init(_ state: PanelState) {
        let report = state.report
        modules = state.drawnModules
        filament = report.filament?.colorHex
        // On the home screen the bed is empty, even just after a print.
        guard state.isPrint else { progress = nil; return }
        switch report.phase {
        // At 0 %, nothing is on the bed yet.
        case .printing, .paused, .failed, .cancelled: progress = report.percent.flatMap { $0 > 0 ? Double($0) / 100 : nil }
        case .finished: progress = 1
        case .idle, .preparing, .unknown: progress = nil
        }
    }
}

/// The 3D scene, built from the parts of `parts.json`. Unit: the centimetre.
@MainActor
final class PrinterStage {
    let scene = SCNScene()
    let camera = SCNNode()

    /// The view in which the scene is framed, in printer widths: `foot` is the empty space under the machine.
    static let frame = (height: CGFloat(1.4), foot: CGFloat(0.08))
    /// Wider when an AMS stands next to it. The drawings are set for a printer of 164 points.
    static func width(_ view: MachineView?) -> CGFloat { (view?.width ?? MachineView.width) / 164 }

    private let machine: Machine
    private let drawing: MachineDrawing?
    private let catalog: MachineCatalog
    private let paints = PartPaints()

    private let body = SCNNode()
    /// Goes up with the part (A1), stays at the top on the enclosures.
    private let gantry = SCNNode()
    private let head = SCNNode()
    private let bed = SCNNode()
    private let part = SCNNode()
    private let partMaterial = Materials.plastic(NSColor(white: 0.8, alpha: 1), roughness: 0.42)
    /// The spools of a built-in AMS, rebuilt when one of them changes.
    private let builtInSpools = SCNNode()
    private let modules = SCNNode()
    private let shadow = SCNNode()
    private var arc: FilamentArc?
    private let drop = SCNNode()
    /// The tool the toolhead carries, and the place it leaves in the rack.
    private var takenTool: [SCNNode] = [], restingTool: [SCNNode] = []
    private var current: PrinterPose?

    /// Without a drawing, the scene stays empty: the app keeps the name of the machine and its lights.
    init(machine: Machine, catalog: MachineCatalog = .shared) {
        self.machine = machine
        self.catalog = catalog
        drawing = catalog.drawing(of: machine)
        scene.background.contents = NSColor.clear
        scene.lightingEnvironment.contents = Materials.studio
        scene.lightingEnvironment.intensity = Self.ambient
        scene.rootNode.addChildNode(body)
        for node in [gantry, bed, builtInSpools, modules, shadow] { body.addChildNode(node) }
        gantry.addChildNode(head)
        bed.addChildNode(part)
        if let drawing { build(drawing) }
        lights()
        apply(PrinterPose(progress: nil, filament: nil), animated: false)
    }

    // MARK: Building

    private func build(_ drawing: MachineDrawing) {
        let shapes = PartShapes(paints: paints), tools = drawing.parts.compactMap(\.tool).max()
        for part in drawing.parts where part.place == nil {
            guard let node = shapes.node(part) else { continue }
            switch part.frame {
            case .machine: body.addChildNode(node)
            case .gantry: gantry.addChildNode(node)
            case .head: head.addChildNode(node)
            case .bed: bed.addChildNode(node)
            }
            if part.isTakenTool { takenTool.append(node) }
            // The number of the taken tool is not read yet: the last place becomes empty.
            if let tool = part.tool, tool == tools { restingTool.append(node) }
        }
        part.position.y = drawing.pose.bedTop
        bed.position = SCNVector3(drawing.pose.bed)
        if let cord = drawing.pose.cord {
            let mesh = Meshes.tube((0...48).map { i -> SIMD3<Float> in
                let a = Float.pi * (1 - Float(i) / 48)
                return [cos(a), sin(a), 0]
            }, radius: 0.034)
            mesh.materials = [Materials.cable]
            let arc = FilamentArc(head: head, cord: cord)
            arc.node.geometry = mesh
            gantry.addChildNode(arc.node)
            self.arc = arc
            body.addChildNode(drop)
        }
        aim(drawing.view, duration: 0)
    }

    /// The AMS units and their spools. The framing only changes with a unit, never with a colour.
    private func place(_ next: DrawnModules, instead previous: DrawnModules?, animated: Bool) {
        guard let drawing else { return }
        if next.builtIn != previous?.builtIn {
            let shapes = PartShapes(paints: paints, spools: next.builtIn)
            builtInSpools.childNodes.forEach { $0.removeFromParentNode() }
            for part in drawing.parts where part.place != nil { shapes.node(part).map(builtInSpools.addChildNode) }
        }
        guard next.modules != previous?.modules else { return }
        modules.childNodes.forEach { $0.removeFromParentNode() }
        for (module, position) in zip(next.modules, next.positions(on: machine, in: catalog)) {
            guard let own = catalog.modules[module.shape] else { continue }
            let shapes = PartShapes(paints: paints, spools: module.spools), node = SCNNode()
            node.position = SCNVector3(position)
            own.parts.compactMap(shapes.node).forEach(node.addChildNode)
            modules.addChildNode(node)
        }
        guard previous == nil || next.modules.map(\.shape) != previous?.modules.map(\.shape) else { return }
        shadow.childNodes.forEach { $0.removeFromParentNode() }
        shadow.addChildNode(GroundShadow.node(next.feet(on: machine, in: catalog).map {
            .init(x: Float($0.x), z: Float($0.z), width: Float($0.width), depth: Float($0.depth), height: Float($0.height))
        }))
        aim(next.view(of: machine, in: catalog) ?? drawing.view, duration: animated && previous != nil ? 0.25 : 0)
    }

    // MARK: Pose and movement

    func apply(_ pose: PrinterPose, animated: Bool) {
        guard pose != current else { return }
        let previous = current
        current = pose
        place(pose.modules, instead: previous?.modules, animated: animated)
        guard let own = drawing?.pose else { return }
        if pose.filament != previous?.filament || previous == nil {
            partMaterial.diffuse.contents = NSColor(filamentHex: pose.filament) ?? NSColor(white: 0.78, alpha: 1)
        }
        let geometry = pose.progress.flatMap { Meshes.vase(progress: $0, height: Float(own.pieceHeight), radius: Float(own.pieceRadius)) }
        geometry?.materials = [partMaterial]
        part.geometry = geometry
        for node in takenTool { node.isHidden = pose.progress == nil }
        for node in restingTool { node.isHidden = pose.progress != nil }

        SCNTransaction.begin()
        SCNTransaction.animationDuration = animated ? 0.8 : 0
        let printed = pose.progress.map { 0.12 + $0 * own.pieceHeight }
        switch own.gantry {
        case .rising(let rest):
            gantry.position.y = (printed.map { own.bed.y + own.bedTop + $0 } ?? rest) - own.nozzle
        case .fixed(let height, let gap):
            gantry.position.y = height
            bed.position.y = height + own.nozzle - (printed ?? gap) - own.bedTop
        }
        SCNTransaction.commit()
        if !isPlaying { park(animated: animated) }
        updateDrop()
    }

    private(set) var isPlaying = false

    func setPlaying(_ playing: Bool) {
        guard playing != isPlaying else { return }
        isPlaying = playing
        body.removeAction(forKey: "impression")
        guard playing, let own = drawing?.pose else { return park(animated: true) }
        // A steady back and forth: the toolhead follows x. In z, it is the bed of the A1 series, or the whole gantry of the enclosures.
        let reach = own.pieceRadius * 0.82, center = own.bed.x, head = head
        let (deep, base) = if case .rising = own.gantry { (bed, own.bed.z) } else { (gantry, 0) }
        let period: CGFloat = 24
        let move = SCNAction.customAction(duration: period) { [arc] _, elapsed in
            let t = elapsed / period * 2 * .pi
            head.position.x = center + reach * sin(t * 11)
            deep.position.z = base + reach * sin(t * 7 + 0.6)
            arc?.update()
        }
        body.runAction(.repeatForever(move), forKey: "impression")
    }

    /// Still image of a running print, for captures. `side`: the place of the toolhead, in part radii from the middle of the bed.
    func freezeMidMove(side: Double = -0.55) {
        guard let own = drawing?.pose else { return }
        head.position.x = own.bed.x + own.pieceRadius * side
        if case .rising = own.gantry { bed.position.z = own.bed.z + own.pieceRadius * 0.3 }
        arc?.update()
    }

    private func park(animated: Bool) {
        guard let own = drawing?.pose else { return }
        SCNTransaction.begin()
        SCNTransaction.animationDuration = animated ? 0.8 : 0
        head.position = SCNVector3(own.head.x, 0, own.head.y)
        bed.position.x = own.bed.x
        bed.position.z = own.bed.z
        gantry.position.z = 0
        arc?.update()
        SCNTransaction.commit()
    }

    /// The cable that goes down from the motor to the base, made again when the gantry changes height.
    private func updateDrop() {
        guard let cord = drawing?.pose.cord else { return }
        let points = cord.drop.enumerated().map { i, p in SIMD3<Float>(p + [0, i < 2 ? Double(gantry.position.y) : 0, 0]) }
        let mesh = Meshes.tube(Meshes.bezier(points), radius: 0.32)
        mesh.materials = [Materials.cable]
        drop.geometry = mesh
    }

    // MARK: Light and camera

    private var isLit = true
    private var fullLight: [(light: SCNLight, intensity: CGFloat)] = []

    /// Out of reach: the machine keeps 27 % of its brightness. The view is also made translucent (`dimOpacity`):
    /// without that, the black parts would go below the background of the panel. Linear light, hence the power.
    static let dimOpacity = 0.6
    private static let dimLight: CGFloat = 0.39

    func setLit(_ lit: Bool, duration: TimeInterval) {
        guard lit != isLit else { return }
        isLit = lit
        let factor: CGFloat = lit ? 1 : pow(Self.dimLight, 2.2)
        SCNTransaction.begin()
        SCNTransaction.animationDuration = duration
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: lit ? .easeOut : .easeInEaseOut)
        for (light, intensity) in fullLight { light.intensity = intensity * factor }
        scene.lightingEnvironment.intensity = Self.ambient * factor
        paints.glow = lit ? 1 : Self.dimLight
        SCNTransaction.commit()
    }

    private static let ambient: CGFloat = 0.62

    private func lights() {
        let key = light(.directional, 1050, at: [-30, 62, 52])
        key.color = NSColor(calibratedRed: 1, green: 0.985, blue: 0.96, alpha: 1)
        key.castsShadow = true
        key.shadowMode = .forward
        key.shadowSampleCount = 16
        key.shadowRadius = 5
        key.shadowMapSize = CGSize(width: 2048, height: 2048)
        key.shadowColor = NSColor(white: 0, alpha: 0.55)
        key.orthographicScale = 34
        key.zNear = 1
        key.zFar = 200
        light(.directional, 120, at: [50, 40, -40])
        for own in drawing?.pose.lights ?? [] { light(own.kind == .point ? .omni : .directional, own.intensity, at: own.position) }
    }

    @discardableResult
    private func light(_ type: SCNLight.LightType, _ intensity: CGFloat, at position: SIMD3<Double>) -> SCNLight {
        let node = SCNNode(), light = SCNLight()
        light.type = type
        light.intensity = intensity
        node.light = light
        node.position = SCNVector3(position)
        if type == .directional { node.look(at: SCNVector3(0, 14, 0)) }
        scene.rootNode.addChildNode(node)
        fullLight.append((light, intensity))
        return light
    }

    func aim(_ view: MachineView, duration: TimeInterval) {
        if camera.camera == nil {
            let lens = SCNCamera()
            lens.projectionDirection = .vertical
            lens.fieldOfView = 16
            lens.zNear = 10
            lens.zFar = 1000
            camera.camera = lens
            scene.rootNode.addChildNode(camera)
        }
        let distance = view.height / 2 / tan(8 * .pi / 180), a = view.azimuth * .pi / 180, e = view.elevation * .pi / 180
        SCNTransaction.begin()
        SCNTransaction.animationDuration = duration
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        camera.position = SCNVector3(view.target + distance * SIMD3(cos(e) * sin(a), sin(e), cos(e) * cos(a)))
        camera.eulerAngles = SCNVector3(-e, a, 0)
        SCNTransaction.commit()
    }
}

/// The filament tube: half an ellipse between the toolhead and the gantry.
/// On its own, because SceneKit updates it from its rendering thread, where it allows changing the nodes.
private final class FilamentArc: @unchecked Sendable {
    let node = SCNNode()
    private let head: SCNNode
    private let cord: FilamentCord

    init(head: SCNNode, cord: FilamentCord) {
        self.head = head
        self.cord = cord
    }

    func update() {
        let x = Double(head.position.x) + cord.start.x, z = Double(head.position.z) + cord.start.z
        let dx = cord.end.x - x, dz = cord.end.y - z, half = hypot(dx, dz) / 2
        node.position = SCNVector3((x + cord.end.x) / 2, cord.start.y, (z + cord.end.y) / 2)
        node.eulerAngles.y = -atan2(dz, dx)
        node.scale = SCNVector3(half, cord.height(half: half), 1)
    }
}

extension NSColor {
    convenience init?(filamentHex: String?) {
        guard let filamentHex, let v = UInt32(filamentHex, radix: 16) else { return nil }
        self.init(srgbRed: CGFloat(v >> 16 & 0xFF) / 255, green: CGFloat(v >> 8 & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }
}
