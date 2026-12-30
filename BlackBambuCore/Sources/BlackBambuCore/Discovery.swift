import BambuLAN
import Foundation
import Observation

/// The printers that announce themselves on the local network (UDP 2021).
@MainActor
@Observable
public final class PrinterDiscovery {
    public struct Found: Identifiable, Equatable, Sendable {
        public var serial: String
        public var host: String
        public var name: String?
        public var model: PrinterModel
        public var id: String { serial }

        public init(serial: String, host: String, name: String?, model: PrinterModel) {
            self.serial = serial
            self.host = host
            self.name = name
            self.model = model
        }
    }

    public private(set) var printers: [Found] = []
    public private(set) var failed = false
    @ObservationIgnored public var onFound: ((Found) -> Void)?
    @ObservationIgnored private var table = DiscoveryTable()
    @ObservationIgnored private var listener: BambuDiscovery?

    public init() {}

    /// A fixed list, for previews and captures.
    public init(sample: [Found]) { printers = sample }

    public var isRunning: Bool { listener != nil }

    public func start() {
        guard listener == nil else { return }
        failed = false
        let listener = BambuDiscovery(
            onPrinter: { [weak self] printer in Task { @MainActor in self?.note(printer) } },
            onState: { [weak self] listening, error in
                Task { @MainActor in
                    guard let self, self.listener != nil else { return }
                    self.failed = !listening && error != nil
                }
            }
        )
        self.listener = listener
        listener.start()
    }

    public func stop() {
        listener?.stop()
        listener = nil
    }

    private func note(_ p: DiscoveredPrinter) {
        // An announcement without a local address must never receive the access code.
        guard isPrivateAddress(p.host) else { return }
        table.note(p)
        let list = table.list().map(Self.found)
        if list != printers { printers = list }
        onFound?(Self.found(p))
    }

    private static func found(_ p: DiscoveredPrinter) -> Found {
        Found(serial: p.serial, host: p.host, name: p.name, model: .detect(announced: p.model, serial: p.serial))
    }
}

extension String {
    /// Japanese, Chinese and Korean keyboards also type wide digits and punctuation: "１２３", "。". They are worth ours.
    var narrowed: String {
        (applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? self).replacing("\u{FF61}", with: ".").replacing("\u{FF64}", with: ",")
    }
}

/// What the person typed by hand.
public enum ManualEntry {
    /// An address on the local network, or a name without a public domain ("printer.local").
    public static func host(_ raw: String) -> String? {
        guard let host = cleanedHost(raw.narrowed) else { return nil }
        if isPrivateAddress(host) { return host }
        let looksLikeIP = host.allSatisfy { $0.isNumber || $0 == "." || $0 == ":" }
        guard !looksLikeIP else { return nil }
        return host.lowercased().hasSuffix(".local") || !host.contains(".") ? host : nil
    }

    public static func serial(_ raw: String) -> String? {
        let s = raw.narrowed.uppercased().filter { !$0.isWhitespace && $0 != "-" }
        guard (10...20).contains(s.count), s.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return nil }
        return s
    }

    public static func accessCode(_ raw: String) -> String? {
        let s = raw.narrowed.trimmingCharacters(in: .whitespacesAndNewlines)
        return (4...32).contains(s.count) && s.allSatisfy { $0.isASCII && !$0.isWhitespace } ? s : nil
    }
}
