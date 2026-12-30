import AppKit
import BlackBambuCore
import SceneKit

/// BlackBambuCaptures <folder> machines: builds the 16 machines with the code of the app, alone then with each AMS, and counts their parts.
/// One image per drawing, at the size of the home screen. False if something is missing.
@MainActor
enum MachineCheck {
    private struct Case { var name: String; var machine: Machine; var modules = DrawnModules(); var progress: Double? }

    /// An empty place in the middle, an unknown colour, a white and a black side by side.
    private static let mixed: [Int: DrawnSpool] = [0: .color("FFFFFF"), 1: .color("000000"), 3: .unknown]
    private static let full: [Int: DrawnSpool] = [0: .color("F2F2F0"), 1: .color("1F8A4C"), 2: .color("2B62C9"), 3: .color("E2572B"),
                                                  4: .color("E0A13A"), 5: .color("7FBF3F"), 6: .color("2B2B2B"), 8: .color("C7C7C7")]

    private static func cases(_ catalog: MachineCatalog) -> [Case] {
        Machine.allCases.flatMap { machine -> [Case] in
            var alone = DrawnModules()
            if catalog.drawing(of: machine)?.parts.contains(where: { $0.place != nil }) == true { alone.builtIn = full }
            var all = [Case(name: machine.rawValue, machine: machine, modules: alone), Case(name: machine.rawValue + " 42", machine: machine, modules: alone, progress: 0.42),
                       Case(name: machine.rawValue + " 100", machine: machine, modules: alone, progress: 1)]
            for shape in ModuleShape.allCases where catalog.places[machine]?[shape] != nil {
                var with = alone
                with.modules = [.init(shape: shape, spools: shape == .ht ? [0: .color("E2572B")] : full.filter { $0.key < 4 })]
                all.append(Case(name: "\(machine.rawValue) + \(shape.rawValue)", machine: machine, modules: with))
                if shape == .ams, catalog.places[machine]?[.ht]?.sharedX != nil {
                    with.modules.append(.init(shape: .ht, spools: [0: .color("E0A13A")]))
                    all.append(Case(name: "\(machine.rawValue) + both", machine: machine, modules: with))
                }
            }
            return all
        } + [Case(name: "mixed spools", machine: .p1s, modules: { var m = DrawnModules(); m.modules = [.init(shape: .ams, spools: mixed)]; return m }())]
    }

    static func run(to folder: URL) -> Bool {
        let started = ContinuousClock.now, catalog = MachineCatalog.shared, read = ContinuousClock.now - started
        var isGood = catalog.skipped == 0 && catalog.machines.count == Machine.allCases.count && catalog.modules.count == ModuleShape.allCases.count
        print("file read in \(read), \(catalog.machines.count) machines, \(catalog.modules.count) modules, \(catalog.skipped) skipped part")
        for one in cases(catalog) {
            guard let drawing = catalog.drawing(of: one.machine) else { print("MISSING:", one.name); isGood = false; continue }
            let start = ContinuousClock.now
            let stage = PrinterStage(machine: one.machine)
            stage.apply(PrinterPose(progress: one.progress, filament: "E9763F", modules: one.modules), animated: false)
            if one.progress != nil { stage.freezeMidMove() }
            let built = ContinuousClock.now - start

            let expected = expected(one, drawing, catalog), (found, empty) = shapes(stage)
            let isRight = found == expected && empty == 0
            isGood = isGood && isRight
            // Toolhead all the way to the right, the filament tube is at its highest: it must stay inside the preview, with and without the banner.
            if one.progress == 1 {
                stage.freezeMidMove(side: 0.82)
                let top = outline(stage, MachineView.width).top
                // Two nozzles: the preview has 16 points less, and the drawing is smaller.
                for layout in [false, true].map({ PrintLayout(hasBanner: $0, hasVideo: false, hasTwoNozzles: one.machine.hasTwoNozzles) }) {
                    let width = layout.printer(one.machine), edge = layout.preview - layout.foot + width * (PrinterStage.frame.foot - PrinterStage.frame.height * (1 - top / 230))
                    if edge < 1 { print("NO", one.name, ": cut at the top of the preview, at", edge); isGood = false }
                }
                stage.freezeMidMove()
            }
            print(isRight ? "ok " : "NO", one.name, ": \(found) shapes on \(expected), \(empty) empty, built in \(built)")
            let top = picture(stage, width: one.modules.view(of: one.machine, in: catalog)?.width ?? MachineView.width, name: one.name, to: folder)
            // On the home screen, the pill of two nozzles is too wide for the machine to go up next to it: its drawing starts below.
            if one.machine.hasTwoNozzles, one.progress == nil, top < 72 { print("NO", one.name, ": under the pills of the home screen, at", top); isGood = false }
        }
        // The same scene goes from one state to another, as in the panel: nothing piles up in it, nothing gets lost.
        for machine in Machine.allCases {
            guard let drawing = catalog.drawing(of: machine) else { continue }
            let stage = PrinterStage(machine: machine), all = cases(catalog).filter { $0.machine == machine }
            let isRight = (all + all.reversed()).allSatisfy { one in
                stage.apply(PrinterPose(progress: one.progress, filament: "E9763F", modules: one.modules), animated: true)
                stage.setLit(one.progress == nil, duration: 0.1)
                stage.setPlaying(one.progress != nil)
                return shapes(stage) == (expected(one, drawing, catalog), 0)
            }
            isGood = isGood && isRight
            print(isRight ? "ok " : "NO", machine.rawValue, ": \(all.count * 2) changes in the same scene")
        }
        return isGood
    }

    /// BlackBambuCaptures <folder> printers: one image per model. Transparent background, empty bed, without an AMS except the one of the H3C and the P3C.
    /// The angle and the light of the app, but the same distance for all and the floor at the same height: an H3C stays larger than an A1 mini.
    /// The frame is set on the H3C and its shadow.
    static func portraits(to folder: URL) -> Bool {
        let catalog = MachineCatalog.shared, size = CGSize(width: 900, height: 1060), height = 120.0, middle = 45.0
        return Machine.allCases.allSatisfy { machine in
            guard let drawing = catalog.drawing(of: machine) else { print("MISSING:", machine.rawValue); return false }
            var modules = DrawnModules(), view = drawing.view
            if drawing.parts.contains(where: { $0.place != nil }) { modules.builtIn = full.merging([7: .color("8E3A86")]) { own, _ in own } }
            (view.height, view.target.y) = (height, middle)
            let stage = PrinterStage(machine: machine)
            stage.apply(PrinterPose(progress: nil, filament: nil, modules: modules), animated: false)
            stage.aim(view, duration: 0)
            // Rendered twice as large then reduced: sharp edges.
            guard let rep = bitmap(size, { shot(stage, CGSize(width: size.width * 2, height: size.height * 2)).draw(in: $0) }) else { return false }
            let name = machine.rawValue.lowercased().replacingOccurrences(of: " ", with: "-")
            guard let png = rep.representation(using: .png, properties: [:]), (try? png.write(to: folder.appendingPathComponent(name + ".png"))) != nil else { return false }
            print(name)
            return true
        }
    }

    private static func expected(_ one: Case, _ drawing: MachineDrawing, _ catalog: MachineCatalog) -> Int {
        let machine = count(drawing.parts, one.modules.builtIn) + 1 + (drawing.pose.cord == nil ? 0 : 2) + (one.progress == nil ? 0 : 1)   // its shadow, its tube, the part
        return one.modules.modules.reduce(machine) { $0 + count(catalog.modules[$1.shape]?.parts ?? [], $1.spools) }
    }

    /// How many shapes in the scene, and how many without any surface.
    private static func shapes(_ stage: PrinterStage) -> (Int, Int) {
        var found = 0, empty = 0
        stage.scene.rootNode.enumerateHierarchy { node, _ in
            guard let geometry = node.geometry else { return }
            found += 1
            let (low, high) = geometry.boundingBox
            if geometry.elements.allSatisfy({ $0.primitiveCount == 0 }) || (high.x - low.x) + (high.y - low.y) + (high.z - low.z) < 0.01 { empty += 1 }
        }
        return (found, empty)
    }

    /// The shapes of a list, without the missing spools.
    private static func count(_ parts: [MachinePart], _ spools: [Int: DrawnSpool]) -> Int {
        parts.reduce(0) { sum, part in
            if let place = part.place, spools[place] == nil { return sum }
            if case .group(let inner) = part.shape { return sum + count(inner, spools) }
            return sum + 1
        }
    }

    private static func shot(_ stage: PrinterStage, _ size: CGSize) -> NSImage {
        let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice())
        renderer.scene = stage.scene
        renderer.pointOfView = stage.camera
        return renderer.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X)
    }

    private static func bitmap(_ size: CGSize, _ draw: (NSRect) -> Void) -> NSBitmapImageRep? {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                         isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        draw(NSRect(origin: .zero, size: size))
        NSGraphicsContext.current?.flushGraphics()
        return rep
    }

    /// On the background of the home screen, framed like the reference images: 246 x 230 points, three pixels per point.
    /// Gives the top of the drawing on the home screen.
    private static func picture(_ stage: PrinterStage, width: CGFloat, name: String, to folder: URL) -> Int {
        let size = CGSize(width: width * 3, height: 230 * 3)
        let rep = bitmap(size) {
            NSGradient(starting: NSColor(deviceWhite: 0.224, alpha: 1), ending: NSColor(deviceWhite: 0.205, alpha: 1))?.draw(in: $0, angle: -90)
            shot(stage, size).draw(in: $0)
        }
        try? rep?.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent(name.replacingOccurrences(of: " ", with: "-") + ".png"))
        let place = outline(stage, width), side = (Theme.width - width) / 2
        print("    home: top \(Int(place.top) + 31), left \(Int(place.left + side)), right \(Int(place.right + side)) | print: the name stops before",
              place.name.map { Int((Theme.cardWidth - width * 104 / 164) / 2 + $0 * 104 / 164) } ?? "nothing")
        return Int(place.top) + 31
    }

    /// The outline of the machine without its shadow, in points: what decides the place of the pills and of the name.
    private static func outline(_ stage: PrinterStage, _ width: CGFloat) -> (top: CGFloat, left: CGFloat, right: CGFloat, name: CGFloat?) {
        let size = CGSize(width: width, height: 230)
        var shadow: SCNNode?
        stage.scene.rootNode.enumerateHierarchy { node, _ in if node.renderingOrder == -10 { shadow = node } }
        shadow?.isHidden = true
        defer { shadow?.isHidden = false }
        guard let rep = bitmap(size, { shot(stage, size).draw(in: $0) }) else { return (0, 0, 0, nil) }
        let xs = 0..<rep.pixelsWide, ys = 0..<rep.pixelsHigh
        func seen(_ x: Int, _ y: Int) -> Bool { (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.3 }
        let rows = ys.filter { y in xs.contains { seen($0, y) } }, columns = xs.filter { x in rows.contains { seen(x, $0) } }
        // The name pill takes the first 38 points of a preview of 140, where the printer is 104 wide.
        let scale = 104.0 / 164, start = 130 - 104 * (PrinterStage.frame.height - PrinterStage.frame.foot), band = rows.filter { Double($0) * scale + start < 38 }
        return (CGFloat(rows.first ?? 0), CGFloat(columns.first ?? 0), CGFloat(columns.last ?? 0), xs.first { x in band.contains { seen(x, $0) } }.map { CGFloat($0) })
    }
}
