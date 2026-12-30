#if DEBUG
import AppKit
import BambuLAN
import BlackBambuCore
import CryptoKit
import SceneKit
import SwiftUI
import UserNotifications

/// End to end trials against tools/fake_printer.py, in the real app and its sandbox.
/// They write what happens on the standard output. They do not exist in the normal app.
@MainActor
enum Trials {
    private static var link: PrinterLink?
    private static let discovery = PrinterDiscovery()

    /// Every trial uses the fake printer or example data. None can reach the installed app: a debug build has its own identifier, so its own
    /// sandbox folder, settings and keychain entries.
    private static let trials: [String: ([String]) -> Void] = [
        "--connect": { tryConnection(code: $0.first ?? "12345678") },
        "--files": { tryFakeFiles(code: $0.first ?? "", print: $0.dropFirst().first ?? "") },
        "--pauses": { tryPauses(seconds: $0.first.flatMap(Double.init) ?? 30) },
        "--ending": { _ in tryEnding() }, "--spool": { _ in trySpool() }, "--library": { _ in tryLibrary() }, "--slots": { _ in trySlots() },
        "--camera": { _ in tryCameraButton() }, "--light": { _ in tryLight() }, "--price": { _ in tryPrice() }, "--scroll": { _ in tryScrolling() },
        "--opening": { _ in timeOpening() }, "--keychain": { _ in tryKeychain(); exit(0) },
    ]

    static func startIfAsked() -> Bool {
        #if DISTRIBUTION
        if LicenseTrial.isAsked { LicenseTrial.start(); return true }
        if UpdateTrial.isAsked { UpdateTrial.start(); return true }
        #endif
        let options = CommandLine.arguments.dropFirst().filter { $0.hasPrefix("--") }
        // An unknown option would open the ordinary app.
        for option in options where trials[option] == nil && option != "--demo" && option != "--check-panel" {
            print("unknown option:", option)
            exit(2)
        }
        guard let option = options.first(where: { trials[$0] != nil }) else { return false }
        // project.yml gives it to every debug build. Without it, this could be the identifier of an app someone really uses.
        guard AppIdentity.identifier.hasSuffix(".debug") else {
            print("a trial only runs in a debug build with its own identifier")
            exit(2)
        }
        trials[option]!(Array(CommandLine.arguments.drop { $0 != option }.dropFirst()))
        return true
    }

    /// Black Bambu --connect <code>: the discovery, the connection and each state, on the standard output.
    private static func tryConnection(code: String) {
        setvbuf(stdout, nil, _IOLBF, 0)
        let serial = "0300AA000000000"
        tryKeychain()

        discovery.onFound = { print("discovered:", $0.name ?? "-", $0.model.name ?? "-"); discovery.stop() }
        discovery.start()

        let defaults = UserDefaults(suiteName: "trial")!
        defaults.removePersistentDomain(forName: "trial")
        let link = PrinterLink(host: "127.0.0.1", serial: serial, accessCode: code,
                               model: .detect(announced: nil, serial: serial), pins: CertificateMemory.temporary(), defaults: defaults)
        link.onStatus = { print("status:", $0) }
        link.onChange = { _, r in print("report:", r.phase, r.percent ?? -1, r.layer ?? -1, r.filament?.material ?? "-", r.jobName ?? "-") }
        link.start()
        Self.link = link
    }

    /// Black Bambu --ending: the return to the home screen, against tools/fake_printer.py --end 4 --next 45, or --end 4 --fail.
    /// Without a window, and with settings and a folder of its own.
    private static func tryEnding() {
        setvbuf(stdout, nil, _IOLBF, 0)
        let defaults = UserDefaults(suiteName: "trial")!, serial = "0300AA000000000"
        defaults.removePersistentDomain(forName: "trial")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("trial-ending")
        try? FileManager.default.removeItem(at: folder)
        var model = AppModel(defaults: defaults, folder: folder)
        model.notifier.enabled = false
        let printer = SavedPrinter(serial: serial, host: "127.0.0.1", name: "Trial", model: .detect(announced: "N1", serial: ""))

        func check(_ name: String, _ wanted: Bool) {
            let s = model.panelState
            print(s.isPrint == wanted && s.height == (wanted ? Theme.printHeight : Theme.homeHeight) ? "ok   " : "FAILED", name, ":", s.isPrint ? "print" : "home", "«\(s.title)»", s.isPrint ? s.step.text : s.message.title)
        }
        func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        /// The app closes and opens again, and time passes: the end noted in the cache moves back by as much.
        func age(_ seconds: Double) {
            model.shutdown()
            for file in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where file.lastPathComponent.hasPrefix("etat-") {
                guard var state = (try? Data(contentsOf: file)).flatMap({ try? JSONSerialization.jsonObject(with: $0) }) as? [String: Any],
                      state["observedEnd"] is Double else { print("FAILED no end time in the cache"); continue }
                for key in ["observedEnd", "failureSeenAt"] { if let date = state[key] as? Double { state[key] = date - seconds } }
                try? JSONSerialization.data(withJSONObject: state).write(to: file)
            }
            model = AppModel(defaults: defaults, folder: folder)
            model.connect()
        }
        func finish() {
            model.remove(printer)
            defaults.removePersistentDomain(forName: "trial")
            try? FileManager.default.removeItem(at: folder)
            exit(0)
        }
        Task {
            do { try model.add(printer, accessCode: "12345678") } catch { print("FAILED keychain", error); exit(1) }
            await wait(3)
            check("printing", true)
            await wait(4)
            check("just after the end", true)
            if case .failed = model.panelState.report.phase {
                age(EndedPage.delay * 20)
                check("failure never seen, three hours later", true)
                model.isPanelOpen = true
                model.panelClosed()
                check("failure just seen", true)
                age(EndedPage.delay - 3)
                check("failure seen, delay not over yet", true)
                await wait(4)
                check("failure seen, delay over", false)
                return finish()
            }
            age(EndedPage.delay - 8)   // the end is already two or three seconds old
            check("restarted before the delay", true)
            await wait(7)   // the delay ends with the panel closed: only the timer can act, the fake printer is silent
            check("delay over, panel closed", false)
            age(-8)
            check("a few seconds left", true)
            model.isPanelOpen = true
            await wait(10)
            check("delay over, panel open", true)
            model.panelClosed()
            check("panel closed again", false)
            model.isPanelOpen = true
            check("panel open again", false)
            for _ in 0..<40 where !model.panelState.report.phase.isWorking { await wait(1) }
            check("new print, panel open", true)
            model.panelClosed()
            finish()
        }
    }

    /// Alerts written on the standard output, never shown on the Mac.
    struct Printed: AlertOutlet {
        let start = Date()
        func askPermission() {}
        func say(_ text: String) { print(Int(Date().timeIntervalSince(start).rounded()), "s :", text) }
        func show(id: String, title: String, body: String) { say("ALERT \(id.count > 10 ? "end" : id) « \(title) » « \(body) »") }
        func withdraw(id: String) { say("withdrawn \(id)") }
    }

    /// Black Bambu --spool: the filament count, against tools/fake_printer.py --end 16. The weight of the file is invented.
    /// The app is restarted during the print.
    private static func trySpool() {
        setvbuf(stdout, nil, _IOLBF, 0)
        let defaults = UserDefaults(suiteName: "trial")!, serial = "0300AA000000000"
        defaults.removePersistentDomain(forName: "trial")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("trial-spool")
        try? FileManager.default.removeItem(at: folder)
        // Two spools that the print must not touch.
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let others = [("PLA", "F8D12F", 420), ("PETG", "FFFFFF", 800)].map { #"{"id":"\#(UUID())","kind":{"material":"\#($0.0)","colorHex":"\#($0.1)","isTransparent":false},"remaining":\#($0.2),"isFinished":false}"# }
        try? Data(#"{"spools":[\#(others.joined(separator: ","))],"chosen":{},"settled":[]}"#.utf8).write(to: folder.appendingPathComponent("bobines.json"))
        let alerts = Printed()
        func open() -> AppModel {
            AppModel(defaults: defaults, folder: folder, alerts: alerts) { _, _ in
                PlateFile(image: Data(), name: nil, usage: PlateUsage(grams: 160, filaments: []))
            }
        }
        var model = open()
        let printer = SavedPrinter(serial: serial, host: "127.0.0.1", name: "Trial", model: .detect(announced: "N1", serial: ""))
        func show(_ step: String) {
            let state = model.panelState
            let left = if case .one(let spool) = state.spool { Texts.grams(Grams.remaining(spool.remaining)) } else { "\(state.spool)" }
            alerts.say("\(step): left \(left), print \(state.jobGrams.map(Texts.grams) ?? "-"), short by \(state.shortage.map(Texts.grams) ?? "-"), progress \(state.percentText)")
        }
        func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        Task {
            do { try model.add(printer, accessCode: "12345678") } catch { print("FAILED keychain", error); exit(1) }
            await wait(2)
            show("nothing typed")
            model.open(.filament)
            model.open(.spool(nil))
            try! model.saveSpool(nil, SpoolEntry(weight: "100", untouched: nil, full: "1000", price: "20"))
            alerts.say("page after saving: \(model.pages)")
            show("spool typed")
            await wait(8)
            show("file read")
            @MainActor func running() -> [JobRecord] { model.history.records.filter { $0.result == .running } }
            let before = running(), others = model.spools.shelf.spools.dropLast().map(\.remaining), count = model.history.records.count
            model.shutdown()
            model = open()
            model.connect()
            await wait(3)
            show("restarted during the print")
            alerts.say("\(before.count == 1 && running().map(\.id) == before.map(\.id) && running().map(\.start) == before.map(\.start) && model.history.records.count == count ? "ok" : "FAILED") the same print goes on")
            await wait(7)
            show("finished")
            alerts.say("\(model.spools.shelf.spools.dropLast().map(\.remaining) == others ? "ok" : "FAILED") the \(others.count) other spools did not change")
            @MainActor func bill() {
                guard let job = model.pastJobs.first else { return alerts.say("FAILED nothing in the history") }
                alerts.say("history: \(job.usedGrams.map(Texts.grams) ?? "-"), cost \(job.cost.map { "\($0)" } ?? "-"), withdrawn \(job.shares?.compactMap(\.withdrawn) ?? [])")
            }
            bill()
            model.shutdown()
            model = open()
            model.connect()
            await wait(3)
            show("restarted")
            bill()
            model.remove(printer)
            defaults.removePersistentDomain(forName: "trial")
            try? FileManager.default.removeItem(at: folder)
            exit(0)
        }
    }

    /// Black Bambu --library: what a person does in the library when the filament changes, against tools/fake_printer.py --steps "3=FILAMENT:PLA:000000FF:GFA00
    /// 22=FILAMENT:PETG:000000FF:GFG00 26=FILAMENT:PETG:C8102EFF:GFG00 50=FILAMENT:PLA:000000FF:GFA00 72=FILAMENT:PETG:FFFFFFFF:GFG00 95=FILAMENT:PLA:000000FF:GFA00".
    /// Between two steps the printer is silent: the app has to read the announcement again by itself.
    private static func tryLibrary() {
        setvbuf(stdout, nil, _IOLBF, 0)
        let defaults = UserDefaults(suiteName: "trial")!, serial = "0300AA000000000"
        defaults.removePersistentDomain(forName: "trial")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("trial-library")
        try? FileManager.default.removeItem(at: folder)
        // A file from an early version, with a finished spool.
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? Data(#"{"spools":[{"id":"\#(UUID())","kind":{"material":"PLA","colorHex":"F8D12F","isTransparent":false},"name":"Done","remaining":0,"isFinished":true}],"chosen":{},"settled":[]}"#.utf8)
            .write(to: folder.appendingPathComponent("bobines.json"))
        let alerts = Printed(), model = AppModel(defaults: defaults, folder: folder, alerts: alerts)
        let printer = SavedPrinter(serial: serial, host: "127.0.0.1", name: "Trial", model: .detect(announced: "N1", serial: ""))
        func name(_ spool: FilamentSpool) -> String { "« \(spool.name ?? "-") » \(spool.kind.material) \(spool.kind.colorHex) \(Int(spool.remaining)) g" }
        func text() -> String {
            let state = model.panelState
            let place = switch state.spool {
            case .one(let spool): name(spool) + (state.isSpoolBack ? ", back" : "")
            case .unsaved(let isLater): isLater ? "not now" : "not saved"
            case .several: "\(state.identicalSpools) identical"
            case .unknown: "nothing to ask"
            }
            return "\(place); printer \(state.report.filament?.material ?? "-") \(state.report.filament?.colorHex ?? "-"); dot \(state.spoolSign == nil ? "no" : "yes"); pages \(model.pages)"
        }
        func entry(_ name: String, _ weight: String) -> SpoolEntry { try! SpoolEntry(name: name, weight: weight, untouched: nil, full: "", price: "") }
        func spool(_ name: String) -> FilamentSpool { model.spoolLibrary.first { $0.name == name }! }
        let steps: [Int: (String, () -> Void)] = [
            19: ("Save", { model.open(.filament); model.onFilament(.save) }),
            20: ("Black, 1000 g", { model.saveSpool(nil, entry("Black", "1000")); model.back() }),
            44: ("Save", { model.open(.filament); model.onFilament(.save) }),
            45: ("Red, 800 g", { model.saveSpool(nil, entry("Red", "800")) }),
            48: ("Not this one? (the page stays open)", { model.onFilament(.ask(.notThisOne)) }),
            67: ("Back", { model.back() }),
            68: ("Not this one?", { model.open(.filament); model.onFilament(.ask(.notThisOne)) }),
            69: ("Black 2, 300 g", { model.saveSpool(nil, entry("Black 2", "300")) }),
            89: ("It's one of my spools", { model.onFilament(.ask(.oneOfMine)) }),
            90: ("It's the red one", { model.pickSpool(spool("Red")) }),
            112: ("Choose", { model.onFilament(.ask(.identical)) }),
            113: ("It's Black 2", { model.pickSpool(spool("Black 2")) }),
            114: ("Not this one?, it's Done", { model.onFilament(.ask(.notThisOne)); model.pickSpool(spool("Done")) }),
            115: ("950 g", { model.refillSpool(spool("Done").id, entry("Done", "950")) }),
            116: ("My spools, history of Black, Edit, 990 g", {
                model.onFilament(.library)
                model.open(.spoolHistory(spool("Black").id))
                model.open(.spool(spool("Black").id))
                model.saveSpool(spool("Black").id, entry("Black", "990"))
                alerts.say("its lines: " + model.spools.events(spool("Black").id).map { "\(Texts.title($0)) \(Texts.grams($0))" }.joined(separator: ", "))
            }),
            117: ("Back, history of Done, Edit, Delete", {
                model.back()
                model.open(.spoolHistory(spool("Done").id))
                model.open(.spool(spool("Done").id))
                model.removeSpool(spool("Done").id)
            }),
            118: ("End", {}),
        ]
        Task {
            do { try model.add(printer, accessCode: "12345678") } catch { print("FAILED keychain", error); exit(1) }
            var shown = "", left = steps.sorted { $0.key < $1.key }
            let start = ContinuousClock.now
            while !left.isEmpty {
                if start.duration(to: .now) >= .seconds(left[0].key) {
                    let (title, step) = left.removeFirst().value
                    alerts.say("> " + title)
                    step()
                }
                let now = text()
                if now != shown { alerts.say(now); shown = now }
                try? await Task.sleep(for: .milliseconds(200))
            }
            alerts.say("at the end: " + model.spoolLibrary.map(name).joined(separator: ", "))
            model.remove(printer)
            defaults.removePersistentDomain(forName: "trial")
            try? FileManager.default.removeItem(at: folder)
            exit(0)
        }
    }

    /// Black Bambu --slots: one spool per AMS slot, against tools/fake_printer.py --scenario tools/scenarios/slots.json. An invented X1 Carbon:
    /// three spools to save, a print with two filaments, the black one moved from A1 to A4, then a second black one in A1.
    private static func trySlots() {
        setvbuf(stdout, nil, _IOLBF, 0)
        let defaults = UserDefaults(suiteName: "trial")!, serial = "0300AA000000000"
        defaults.removePersistentDomain(forName: "trial")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("trial-slots")
        try? FileManager.default.removeItem(at: folder)
        let alerts = Printed()
        let file = try! JSONDecoder().decode(PlateUsage.self, from: Data(#"{"grams":100,"filaments":[{"id":1,"type":"PLA","colorHex":"000000","grams":40},{"id":2,"type":"PLA","colorHex":"FFFFFF","grams":60}]}"#.utf8))
        func open() -> AppModel {
            AppModel(defaults: defaults, folder: folder, alerts: alerts) { _, _ in PlateFile(image: Data(), name: nil, usage: file) }
        }
        var model = open(), failures = 0
        func check(_ step: String, _ isRight: Bool) {
            if !isRight { failures += 1 }
            alerts.say("\(isRight ? "ok   " : "FAILED") \(step)")
        }
        func place(_ slot: Int) -> PlaceState { model.panelState.state(of: at(slot))! }
        /// Nil for an empty slot too: the app does not show it.
        func there(_ slot: Int) -> FilamentSpool? { model.panelState.state(of: at(slot))?.link.spool }
        func left(_ slot: Int) -> Int? { there(slot).map { Int($0.remaining.rounded()) } }
        func spool(_ name: String) -> FilamentSpool { model.spoolLibrary.first { $0.name == name }! }
        func entry(_ name: String, _ weight: String) -> SpoolEntry { try! SpoolEntry(name: name, weight: weight, untouched: nil, full: "", price: "") }
        func at(_ slot: Int) -> SpoolPlace { SpoolPlace(unit: 0, slot: slot) }
        let steps: [Int: () -> Void] = [
            18: {
                check("three slots to save, one empty", (0..<3).allSatisfy { place($0).link == .unsaved(isLater: false) } && model.panelState.state(of: at(3)) == nil && model.panelState.asksForALink)
                model.open(.filament)
                model.onFilament(.place(place(0)))
                check("A1, no other spool: New spool page", model.pages == [.filament, .spool(nil, at: at(0))])
                model.saveSpool(nil, entry("Black", "500"), at: at(0))
                model.onFilament(.place(place(1)))
                check("A2, another PLA exists: the question", model.pages == [.filament, .spoolQuestion(.notThisOne, at: at(1))])
                model.open(.spool(nil, at: at(1)))
                model.saveSpool(nil, entry("White", "50"), at: at(1))
                model.onFilament(.place(place(2)))
                model.saveSpool(nil, entry("Red", "300"), at: at(2))
                check("all three are linked, back to Filament", [left(0), left(1), left(2)] == [500, 50, 300] && model.pages == [.filament])
                model.back()
                check("nothing left to link", !model.panelState.asksForALink)
            },
            32: {
                check("printing: nothing withdrawn, the white one is short by 10 g", [left(0), left(1)] == [500, 50] && model.panelState.shortPlace?.place == at(1) && model.panelState.shortage == 10)
            },
            37: {
                model.shutdown()
                model = open()
                model.connect()
            },
            40: { check("app restarted during the print: nothing withdrawn", [left(0), left(1), left(2)] == [500, 50, 300]) },
            45: {
                check("finished: 40 g from the black one, the white one is empty, the red one did not move", spool("Black").remaining == 460 && spool("White").remaining == 0 && spool("Red").remaining == 300)
                check("one print, two withdrawals", model.pastJobs.count == 1 && model.pastJobs[0].shares?.count == 2)
            },
            46: {
                model.shutdown()
                model = open()
                model.connect()
            },
            47: { check("app restarted after the end: nothing withdrawn twice", spool("Black").remaining == 460) },
            65: { check("A1 emptied: the black one is gone from it and keeps its weight", model.panelState.state(of: at(0)) == nil && spool("Black").remaining == 460) },
            86: { check("back in A4: recognized", there(3)?.name == "Black" && left(3) == 460) },
            106: {
                check("a second black one in A1: never taken for the first", there(0) == nil && there(3)?.name == "Black")
                model.open(.filament)
                model.onFilament(.place(place(0)))
                check("the question, not an answer given for the person", model.pages == [.filament, .spoolQuestion(.notThisOne, at: at(0))])
                model.open(.spool(nil, at: at(0)))
                model.saveSpool(nil, entry("Black 2", "1000"), at: at(0))
                check("saved separately", left(0) == 1000 && left(3) == 460)
                model.onFilament(.place(place(3)))
                check("click on a linked slot: its page", model.pages == [.filament, .place(at(3))])
                model.open(.spool(spool("Black").id))
                model.removeSpool(spool("Black").id)
                check("Edit, Delete: back to Filament, the other black one stays in A1", model.pages == [.filament] && left(0) == 1000 && there(3) == nil)
            },
        ]
        Task {
            do { try model.add(SavedPrinter(serial: serial, host: "127.0.0.1", name: "Trial", model: .detect(announced: "BL-P001", serial: "")), accessCode: "12345678") } catch { print("FAILED keychain", error); exit(1) }
            let start = ContinuousClock.now
            for (time, step) in steps.sorted(by: { $0.key < $1.key }) {
                try? await Task.sleep(until: start + .seconds(time), clock: .continuous)
                step()
            }
            alerts.say(failures == 0 ? "all good" : "\(failures) FAILED")
            model.selected.map { model.remove($0) }
            defaults.removePersistentDomain(forName: "trial")
            try? FileManager.default.removeItem(at: folder)
            exit(failures == 0 ? 0 : 1)
        }
    }

    /// Black Bambu --pauses 30: the pause alerts, against tools/fake_printer.py --steps. They are written here, never shown
    /// on the Mac.
    private static func tryPauses(seconds: Double) {
        setvbuf(stdout, nil, _IOLBF, 0)
        let defaults = UserDefaults(suiteName: "trial")!, serial = "0300AA000000000"
        defaults.removePersistentDomain(forName: "trial")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("trial-pauses")
        try? FileManager.default.removeItem(at: folder)
        let model = AppModel(defaults: defaults, folder: folder, alerts: Printed())
        let printer = SavedPrinter(serial: serial, host: "127.0.0.1", name: "Trial", model: .detect(announced: "N1", serial: ""))
        do { try model.add(printer, accessCode: "12345678") } catch { print("FAILED keychain", error); exit(1) }
        Task {
            try? await Task.sleep(for: .seconds(seconds))
            model.remove(printer)
            defaults.removePersistentDomain(forName: "trial")
            try? FileManager.default.removeItem(at: folder)
            exit(0)
        }
    }

    /// Black Bambu --files <code> <fingerprint>: reads a file from tools/fake_files.py, with the right certificate,
    /// with another one, and with none known. In the last two cases the code must not leave the Mac.
    private static func tryFakeFiles(code: String, print fingerprint: String) {
        setvbuf(stdout, nil, _IOLBF, 0)
        var report = PrinterReport()
        report.jobName = "Headphone stand"
        let request = PlateRequest(report)!, serial = "0300AA000000000"
        Task {
            for (name, pin) in [("right certificate", fingerprint), ("another certificate", String(repeating: "0", count: 64)), ("no known certificate", nil)] {
                let pins = CertificateMemory.temporary()
                pins.setPin(pin, for: serial)
                let files = PrinterFiles(host: "127.0.0.1", serial: serial, accessCode: code, pins: pins, port: 9990)
                do {
                    let file = try await files.plate(request)
                    print("\(name): image \(file.image.count) bytes, readable \(FileImage(png: file.image) != nil), plate \(file.name ?? "-")")
                } catch { print("\(name) :", error) }
            }
            exit(0)
        }
    }

    /// Black Bambu --camera: the button and the video, without a window, against tools/fake_printer.py --camera image.jpg --camera-frames 3.
    /// A window that is never shown and believes it is in front: the trial does not take the person's keyboard.
    final class HiddenWindow: NSWindow {
        override var isKeyWindow: Bool { true }
        override var canBecomeKey: Bool { true }
    }

    /// Black Bambu --scroll: a full history of example data, scrolled frame by frame. Says how long each frame took.
    private static func tryScrolling() {
        setvbuf(stdout, nil, _IOLBF, 0)
        let files = FileManager.default, folder = files.temporaryDirectory.appendingPathComponent("trial-scroll"), images = folder.appendingPathComponent("images")
        try? files.removeItem(at: folder)
        let model = AppModel(defaults: UserDefaults(suiteName: "trial")!, folder: folder, alerts: Printed())
        try? files.createDirectory(at: images, withIntermediateDirectories: true)
        let pieces = [Pieces.vase, Pieces.stand, Pieces.box, Pieces.rail, Pieces.badge].compactMap(\.self).enumerated().map { i, piece in
            let url = folder.appendingPathComponent("piece-\(i).png")
            try? NSBitmapImageRep(cgImage: piece.image).representation(using: .png, properties: [:])?.write(to: url)
            return url
        }
        let colors = ["FFFFFF", "000000", "8E9089", "3B7BD8", "F2722B", "F2C94C", "C0392B"]
        let jobs = (0..<1000).map { i in
            let start = Date().addingTimeInterval(Double(-i) * 20_000)
            let job = JobRecord(name: "Part \(i)", start: start, end: start.addingTimeInterval(5000), result: .finished, materials: [.init(name: "PLA", colorHex: colors[i % colors.count])], grams: 40, cost: 0.8)
            try? files.linkItem(at: pieces[i % pieces.count], to: images.appendingPathComponent(job.id.uuidString + ".png"))
            return job
        }
        // Far from the screen: nothing covers what the person is doing.
        let window = NSWindow(contentRect: NSRect(x: -9000, y: -9000, width: Theme.width, height: Theme.homeHeight), styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = NSHostingView(rootView: HistoryScreen(jobs: jobs, printerName: "Trial", height: Theme.homeHeight, image: model.image))
        window.orderBack(nil)
        func scroller(_ view: NSView?) -> NSScrollView? { view as? NSScrollView ?? view?.subviews.lazy.compactMap(scroller).first }
        Task {
            try? await Task.sleep(for: .seconds(1))
            guard let scroll = scroller(window.contentView) else { print("FAILED no list"); exit(1) }
            for (name, step) in [("slowly, 600 points per second", 10.0), ("fast, 3000 points per second", 50), ("back to the top, 3000 points per second", -50), ("flung, 9000 points per second", 150)] {
                var times: [Double] = []
                for _ in 0..<300 {
                    let start = CACurrentMediaTime(), y = max(0, scroll.contentView.bounds.origin.y + step)
                    scroll.contentView.scroll(to: NSPoint(x: 0, y: y))
                    scroll.reflectScrolledClipView(scroll.contentView)
                    window.layoutIfNeeded(); window.displayIfNeeded(); CATransaction.flush()
                    times.append((CACurrentMediaTime() - start) * 1000)
                    try? await Task.sleep(for: .milliseconds(max(1, 16 - Int(times.last!))))
                }
                times.sort()
                print(name, String(format: ": median %.1f ms, 95%% under %.1f, worst %.1f, over 16 ms: %d of 300", times[150], times[285], times[299], times.count { $0 > 16.7 }))
            }
            print("final position:", scroll.contentView.bounds.origin.y, "height:", scroll.documentView?.frame.height ?? 0)
            try? files.removeItem(at: folder)
            exit(0)
        }
    }

    /// Black Bambu --keychain: an invented code under an invented serial number, erased at the end.
    private static func tryKeychain() {
        let serial = "TRIAL", item: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: AppIdentity.keychainService, kSecAttrAccount: serial]
        func label() -> String? {
            var out: CFTypeRef?
            let status = SecItemCopyMatching(item.merging([kSecReturnAttributes: true]) { $1 } as CFDictionary, &out)
            return status == errSecSuccess ? (out as? [CFString: Any])?[kSecAttrLabel] as? String : nil
        }
        func check(_ name: String, _ ok: Bool) { print("keychain, \(name) :", ok ? "ok" : "FAILED") }
        AccessCodeStore.delete(serial: serial)
        defer { AccessCodeStore.delete(serial: serial) }
        do {
            try AccessCodeStore.save("trial-one", serial: serial)
            check("a new entry", AccessCodeStore.read(serial: serial) == "trial-one" && label() == "Black Bambu")
            AccessCodeStore.delete(serial: serial)
            check("erased", try AccessCodeStore.load(serial: serial) == nil && label() == nil)

            // An entry that has another label.
            let old = "Another label"
            let status = SecItemAdd(item.merging([kSecValueData: Data("trial-old".utf8), kSecAttrLabel: old, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlock]) { $1 } as CFDictionary, nil)
            check("an entry with another label is read", status == errSecSuccess && AccessCodeStore.read(serial: serial) == "trial-old")
            try AccessCodeStore.save("trial-two", serial: serial)
            check("is replaced, and keeps its label", AccessCodeStore.read(serial: serial) == "trial-two" && label() == old)
            AccessCodeStore.delete(serial: serial)
            check("is erased", try AccessCodeStore.load(serial: serial) == nil && label() == nil)
        } catch { print("keychain: FAILED", error) }
    }

    /// Black Bambu --price: the "Price per kilo" field in the settings, without a printer and without showing anything.
    private static func tryPrice() {
        setvbuf(stdout, nil, _IOLBF, 0)
        let defaults = UserDefaults(suiteName: "trial")!
        defaults.removePersistentDomain(forName: "trial")
        let model = AppModel(defaults: defaults, folder: nil, alerts: Printed())
        let window = HiddenWindow(contentRect: NSRect(x: 0, y: 0, width: 375, height: 560), styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = NSHostingView(rootView: PanelView(model: model, placement: PanelPlacement()))
        func field() -> NSTextField? {
            func find(_ view: NSView?) -> NSTextField? { (view as? NSTextField).flatMap { $0.isEditable ? $0 : nil } ?? view?.subviews.lazy.compactMap(find).first }
            return find(window.contentView)
        }
        func check(_ step: String, _ isRight: Bool) { print(isRight ? "ok   " : "FAILED", step, ":", model.kiloPrice.map { "\($0)" } ?? "-", "field «\(field()?.stringValue ?? "none")»") }
        func wait(_ seconds: Double = 0.4) async { try? await Task.sleep(for: .seconds(seconds)) }
        func type(_ text: String) async {
            guard let field = field() else { return }
            window.makeFirstResponder(field)
            field.currentEditor()?.selectAll(nil)
            (field.currentEditor() as? NSTextView)?.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
            await wait()
        }
        func leave() async { window.makeFirstResponder(nil); await wait() }
        Task {
            model.isPanelOpen = true
            model.open(.settings)
            await wait(1)
            check("when opened, empty and without a cursor", field()?.stringValue == "" && field()?.currentEditor() == nil && model.kiloPrice == nil)
            await type("24,99")
            check("while typing, nothing is kept yet", model.kiloPrice == nil)
            await leave()
            check("when leaving the field", model.kiloPrice == 24.99)
            await type("twenty")
            await leave()
            check("unreadable, the old one stays", model.kiloPrice == 24.99 && field()?.stringValue == "twenty")
            await type("18")
            model.back()
            await wait(1)
            check("when leaving the page", model.kiloPrice == 18)
            check("kept after a restart", AppModel(defaults: defaults, folder: nil, alerts: Printed()).kiloPrice == 18)
            model.open(.settings)
            await wait(1)
            check("when opened again", field()?.stringValue == "18")
            await type("21")
            model.panelClosed()
            await wait(1)
            check("when closing the panel", model.kiloPrice == 21)
            model.isPanelOpen = true
            model.open(.settings)
            await wait(1)
            await type(" ")
            await leave()
            check("erased", model.kiloPrice == nil && defaults.object(forKey: SavedNames.kiloPrice) == nil)
            defaults.removePersistentDomain(forName: "trial")
            exit(0)
        }
    }
    private static func tryCameraButton() {
        setvbuf(stdout, nil, _IOLBF, 0)
        let defaults = UserDefaults(suiteName: "trial")!, serial = "0300AA000000000"
        defaults.removePersistentDomain(forName: "trial")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("trial-camera")
        try? FileManager.default.removeItem(at: folder)
        let model = AppModel(defaults: defaults, folder: folder)
        model.notifier.enabled = false
        let printer = SavedPrinter(serial: serial, host: "127.0.0.1", name: "Trial", model: .detect(announced: "N1", serial: ""))
        func name(_ state: CameraFeed.State) -> String {
            switch state {
            case .hidden: "none"
            case .ready: "button"
            case .connecting: "connecting"
            case .live(let image): "video \(image.picture.width) x \(image.picture.height)"
            case .silent: "no answer"
            }
        }
        func check(_ step: String, _ wanted: String, after seconds: Double = 1.5) async {
            try? await Task.sleep(for: .seconds(seconds))
            let state = name(model.panelState.camera)
            print(state.hasPrefix(wanted) ? "ok   " : "FAILED", step, ":", state)
        }
        Task {
            do { try model.add(printer, accessCode: "12345678") } catch { print("FAILED keychain", error); exit(1) }
            await check("panel closed", "none", after: 3)
            model.isPanelOpen = true
            await check("panel open", "button")
            model.camera.toggle()
            await check("click", "video")
            model.open(.settings)
            await check("settings page open", "button", after: 0)
            model.back()
            await check("back", "button")
            model.camera.toggle()
            await check("click", "video")
            model.panelClosed()
            await check("panel closed", "button", after: 0)
            model.isPanelOpen = true
            await check("panel open again", "button")
            model.camera.toggle()
            await check("the camera has just gone silent", "video", after: 8)
            await check("silent for ten seconds", "no answer", after: 6)
            model.connect()
            await check("connection lost", "none", after: 0)
            model.panelClosed()
            model.remove(printer)
            defaults.removePersistentDomain(forName: "trial")
            try? FileManager.default.removeItem(at: folder)
            exit(0)
        }
    }

    /// Black Bambu --light: the light button, against tools/fake_printer.py --light "ok ok refused silent".
    private static func tryLight() {
        setvbuf(stdout, nil, _IOLBF, 0)
        let defaults = UserDefaults(suiteName: "trial")!
        defaults.removePersistentDomain(forName: "trial")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("trial-light")
        try? FileManager.default.removeItem(at: folder)
        let model = AppModel(defaults: defaults, folder: folder)
        model.notifier.enabled = false
        let printer = SavedPrinter(serial: "0300AA000000000", host: "127.0.0.1", name: "Trial", model: .detect(announced: "N1", serial: ""))
        func check(_ step: String, _ wanted: String, after seconds: Double = 1) async {
            try? await Task.sleep(for: .seconds(seconds))
            let state = model.panelState, light = state.light
            let shown = light.map { ($0.isOn ? "on" : "off") + ($0.step == .waiting ? ", waiting" : "") } ?? "none"
            let all = [shown, state.lightNote].compactMap { $0 }.joined(separator: ", ")
            print(all == wanted ? "ok   " : "FAILED", step, ":", all)
        }
        Task {
            do { try model.add(printer, accessCode: "12345678") } catch { print("FAILED keychain", error); exit(1) }
            await check("connected", "off", after: 3)
            model.isPanelOpen = true
            await check("panel open, no click", "off")
            model.switchLight()
            await check("click", "off, waiting", after: 0)
            await check("report", "on")
            model.switchLight()
            await check("click", "off")
            model.switchLight()
            await check("refused", "off, " + String(localized: "L'imprimante a refusé la commande."))
            model.switchLight()
            await check("click, silent printer", "off, waiting")
            await check("after five seconds", "off, " + String(localized: "La lumière ne répond pas."), after: 5)
            model.panelClosed()
            await check("panel closed", "off", after: 0)
            model.isPanelOpen = true
            model.switchLight()
            await check("click", "on")
            model.connect()
            await check("connection lost", "none", after: 0)
            await check("connection back", "on", after: 3)
            model.panelClosed()
            model.remove(printer)
            defaults.removePersistentDomain(forName: "trial")
            try? FileManager.default.removeItem(at: folder)
            exit(0)
        }
    }

    /// Black Bambu --opening: how long the panel takes to open, then to show its first 3D frame. Going from home to print rebuilds the machine.
    /// Example data, no connection.
    private static func timeOpening() {
        setvbuf(stdout, nil, _IOLBF, 0)
        let model = AppModel()
        model.demo = DemoStates.named("idle-external")
        let controller = PanelController(model: model)
        Task {
            try? await Task.sleep(for: .seconds(1))
            for name in ["idle-external", "idle-external", "pause-manual", "idle-external", "pause-manual", "idle-external"] {
                model.demo = DemoStates.named(name)
                let start = ContinuousClock.now
                controller.open()
                let opened = ContinuousClock.now
                _ = find(controller.panel.contentView)?.snapshot()
                let drawn = ContinuousClock.now
                print(name, ": opened in", opened - start, "| drawing on top", drawn - opened)
                try? await Task.sleep(for: .seconds(0.6))
                controller.close()
                try? await Task.sleep(for: .seconds(0.6))
            }
            NSApp.terminate(nil)
        }
    }

    /// Black Bambu --demo print-compact --check-panel: opens the real panel, checks its place and its animation, then quits.
    static func checkPanelIfAsked(_ controller: PanelController, _ model: AppModel) {
        guard CommandLine.arguments.contains("--check-panel") else { return }
        setvbuf(stdout, nil, _IOLBF, 0)
        Task {
            try? await Task.sleep(for: .seconds(1))
            controller.open()
            try? await Task.sleep(for: .seconds(1.5))
            let panel = controller.panel
            print("menu bar: «\(controller.item.button?.title ?? "")», icon \(controller.item.button?.image?.isTemplate == true ? "template" : "MISSING")")
            print("panel visible:", panel.isVisible, "keyboard:", panel.isKeyWindow, "size:", panel.frame.size)
            if let button = controller.item.button, let window = button.window, let screen = window.screen {
                let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
                print("under the icon:", anchor.minY - panel.frame.maxY, "pt, inside the screen:", screen.frame.contains(panel.frame))
            }
            guard let view = find(panel.contentView) else { print("3D drawing: MISSING"); return NSApp.terminate(nil) }
            let first = view.snapshot().tiffRepresentation
            try? await Task.sleep(for: .seconds(0.7))
            let image = view.snapshot()
            print("animation:", first != image.tiffRepresentation ? "moves" : "STILL", "running:", view.isPlaying)
            if let tiff = image.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                print("PNG", png.base64EncodedString())
            }
            // A page opened on top stops the drawing; it starts again on the way back. The window itself never changes size.
            let size = panel.frame.size, height = model.panelHeight
            for page in [AppModel.Page.filament, .history, .settings] {
                model.open(page)
                try? await Task.sleep(for: .seconds(0.6))
                let stopped = !view.isPlaying, same = model.panelHeight == height && panel.frame.size == size
                model.back()
                try? await Task.sleep(for: .seconds(0.6))
                print("page \(page) :", stopped ? "drawing stopped" : "DRAWING STILL RUNNING", same ? "same height" : "HEIGHT CHANGED", view.isPlaying ? "back ok" : "STILL AFTER BACK")
            }
            controller.close()
            try? await Task.sleep(for: .seconds(0.6))
            print("closed:", !panel.isVisible, "animation stopped:", !view.isPlaying)
            NSApp.terminate(nil)
        }
    }

    private static func find(_ view: NSView?) -> SCNView? {
        guard let view else { return nil }
        if let scene = view as? SCNView { return scene }
        return view.subviews.lazy.compactMap { find($0) }.first
    }
}
#endif
