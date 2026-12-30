import BambuLAN
import Foundation
import Observation
import os
import Security

public enum LinkStatus: Equatable, Sendable {
    case stopped
    /// Connecting, or connected without a report received since.
    case syncing
    case online
    case unreachable
    /// Connected, but the printer says nothing: often a wrong serial number.
    case silent
    case accessDenied
    case serialMismatch
    case certificateChanged
}

/// The connection to a printer: one subscription, "pushall" every 5 minutes at most, and the light when the person clicks.
/// Nothing else can leave (`PrinterRequest`).
///
/// Written on `MQTTSession` rather than on `BambuPrinter` of the same library, which files a printer that is
/// off under "code refused" after three tries, sends "pushall" again at each reconnection and gives no
/// access to the speed, the stage or the spools.
@MainActor
@Observable
public final class PrinterLink {
    public typealias TransportFactory = @MainActor (
        _ host: String, _ credentials: MQTTSession.Credentials, _ verify: @escaping @Sendable (Data) -> Bool
    ) -> any PrinterTransport

    public private(set) var status: LinkStatus = .stopped {
        didSet {
            guard status != oldValue else { return }
            if status != .online { settleLight() }
            onStatus?(status)
        }
    }
    public private(set) var report = PrinterReport()
    public private(set) var host: String
    public let serial: String
    private var lightStep = PrinterLight.Step.idle

    @ObservationIgnored public var onStatus: ((LinkStatus) -> Void)?
    @ObservationIgnored public var onChange: ((_ old: PrinterReport, _ new: PrinterReport) -> Void)?

    static let retryDelays: [TimeInterval] = [5, 10, 20, 40, 60]
    static let resyncInterval: TimeInterval = 15 * 60
    static let silenceDelay: TimeInterval = 30
    /// The time the printer has to confirm the light.
    public nonisolated static let lightPatience: Duration = .seconds(5)
    /// A printer that closes without answering after the TLS exchange usually refuses the code.
    static let silentRefusals = 3

    @ObservationIgnored private let accessCode: String
    @ObservationIgnored private let model: PrinterModel?
    @ObservationIgnored private let pins: any CertificatePinStore
    @ObservationIgnored private let gate: PushAllGate
    @ObservationIgnored private let cache: ReportCache
    @ObservationIgnored private let makeTransport: TransportFactory
    @ObservationIgnored private let log = Logger(subsystem: AppIdentity.identifier, category: "connection")

    /// At the moment of `onChange`: the previous state was received since this connection started, it does not come from the cache.
    /// Without this, a pause that began while the app was closed would pass for a new one.
    @ObservationIgnored public private(set) var isFollowing = false
    @ObservationIgnored private var hasHeardState = false

    @ObservationIgnored private var state: ReportState
    @ObservationIgnored private var transport: (any PrinterTransport)?
    @ObservationIgnored private var handshake = Handshake()
    @ObservationIgnored private var eventTask: Task<Void, Never>?
    @ObservationIgnored private var pushTask: Task<Void, Never>?
    @ObservationIgnored private var retryTask: Task<Void, Never>?
    @ObservationIgnored private var silenceTask: Task<Void, Never>?
    @ObservationIgnored private var failures = 0
    @ObservationIgnored private var refusals = 0
    @ObservationIgnored private var lastSave = Date.distantPast
    @ObservationIgnored private let lightPatience: Duration
    @ObservationIgnored private var lightSequence: String?
    @ObservationIgnored private var lightTask: Task<Void, Never>?
    @ObservationIgnored private var lastSequence = 0

    public init(
        host: String, serial: String, accessCode: String, model: PrinterModel? = nil,
        pins: any CertificatePinStore = UserDefaultsPinStore(key: SavedNames.certificates),
        defaults: UserDefaults = .standard,
        cacheDirectory: URL? = nil,
        lightPatience: Duration = PrinterLink.lightPatience,
        makeTransport: @escaping TransportFactory = PrinterLink.mqtt
    ) {
        self.host = host
        self.serial = serial
        self.accessCode = accessCode
        self.model = model
        state = ReportState(model: model)
        self.pins = pins
        self.makeTransport = makeTransport
        self.lightPatience = lightPatience
        gate = PushAllGate(serial: serial, defaults: defaults)
        cache = ReportCache(serial: serial, directory: cacheDirectory)
    }

    public nonisolated static let mqtt: TransportFactory = { host, credentials, verify in
        MQTTSession(host: host, port: BambuMQTT.port, credentials: credentials, keepAlive: BambuMQTT.keepAlive, verify: verify)
    }

    /// Estimated end time, nil if the printer does not give enough to work it out.
    public func estimatedEnd(now: Date = Date()) -> Date? {
        guard status == .online || status == .syncing else { return nil }
        return Estimate.end(remainingMinutes: report.remainingMinutes, changedAt: state.remainingChangedAt, phase: report.phase, now: now)
    }

    /// Real end time, nil if the app did not see it.
    public var finishedAt: Date? { report.phase.isWorking ? nil : state.observedEnd }

    /// When the home screen must replace the page of the finished print. Nil: no date.
    public var homeAt: Date? { state.homeAt }

    /// The failure has just been shown to the person.
    public func failureSeen(now: Date = Date()) {
        if state.markFailureSeen(now) { save(force: true) }
    }

    /// What it takes to read the current file on this printer, only when the connection works.
    public var files: PrinterFiles? {
        status == .online ? PrinterFiles(host: host, serial: serial, accessCode: accessCode, pins: pins) : nil
    }

    /// The camera of this printer, only when the connection works. To offer for the models that have one the app can read.
    public var camera: PrinterCamera? {
        status == .online ? PrinterCamera(host: host, serial: serial, accessCode: accessCode, pins: pins) : nil
    }

    /// Total duration of the finished print, nil if the app did not see its start or its end.
    public var jobDuration: TimeInterval? { state.jobDuration }

    // MARK: Light

    /// The light to show. Nil: the printer announces none, or the connection does not work.
    public var light: PrinterLight? {
        guard status == .online, let isOn = report.isLightOn else { return nil }
        return PrinterLight(isOn: isOn, step: lightStep)
    }

    /// The click of the person: turns on the light announced as off, or the other way round. A single request, never repeated by the app.
    /// The state on screen only changes with the next report.
    public func switchLight() {
        guard let light, light.step != .waiting, let transport else { return }
        settleLight()
        let sequence = nextSequence()
        (lightStep, lightSequence) = (.waiting, sequence)
        log.notice("light: \(light.isOn ? "turn off" : "turn on", privacy: .public)")
        transport.send(.light(on: !light.isOn), serial: serial, sequence: sequence)
        lightTask = Task { [weak self, lightPatience] in
            try? await Task.sleep(for: lightPatience)
            guard !Task.isCancelled, let self else { return }
            log.error("light: no confirmation")
            settleLight(.silent)
        }
    }

    /// The request is done, or forgotten: what follows is read in the reports. Also when the panel closes.
    public func settleLight(_ step: PrinterLight.Step = .idle) {
        lightTask?.cancel()
        (lightTask, lightSequence) = (nil, nil)
        if lightStep != step { lightStep = step }
    }

    // MARK: Start and stop

    public func start() {
        if let saved = cache.load(), state.lastMessage == nil {
            state = saved
            state.model = model
            report = state.report
        }
        failures = 0
        refusals = 0
        status = .syncing
        connect()
    }

    public func stop() {
        cancelTimers()
        retryTask?.cancel()
        closeTransport()
        save(force: true)
        status = .stopped
    }

    /// Forgets the last state and the certificate of a printer, connected or not: an open connection must be stopped before, otherwise it writes them again.
    /// The time of its last request stays: added again, it waits its 5 minutes.
    public static func forget(serial: String, pins: any CertificatePinStore, cacheDirectory: URL?) {
        ReportCache(serial: serial, directory: cacheDirectory).delete()
        pins.forget(serial)
    }

    /// The printer has just announced itself on the network: if we were waiting for it, we try again without delay.
    public func printerAnnounced(at newHost: String) {
        guard status == .unreachable || status == .syncing || status == .silent else { return }
        let moved = newHost != host
        guard moved || transport == nil else { return }   // a try is already running
        host = newHost
        failures = 0
        connect()
    }

    /// The Mac wakes up or changes network: the old connection is dead without saying so.
    public func reconnect() {
        switch status {
        case .stopped, .accessDenied, .serialMismatch, .certificateChanged: return
        default: break
        }
        failures = 0
        status = .syncing
        connect()
    }

    /// After the printer was replaced or reset.
    public func trustNewCertificate() {
        pins.forget(serial)
        start()
    }

    // MARK: Connection

    private func connect() {
        retryTask?.cancel()
        cancelTimers()
        closeTransport()

        let handshake = Handshake()
        self.handshake = handshake
        let serial = serial, pins = pins
        let transport = makeTransport(
            host,
            // "bobine": the first name of the app. Nothing reads it, the printer only wants two apps to have two names.
            .init(clientID: "bobine-" + String(UInt32.random(in: 0...UInt32.max), radix: 16), username: BambuMQTT.username, password: accessCode)
        ) { der in
            let verdict = CertificateCheck.judge(der, serial: serial, pins: pins)
            handshake.set(verdict == .wrongSerial ? .wrongSerial : .done)
            return verdict == .accepted
        }
        self.transport = transport
        eventTask = Task { [weak self] in
            for await event in transport.events {
                guard let self, self.transport === transport else { return }
                self.handle(event)
            }
        }
        transport.start()
    }

    private func closeTransport() {
        eventTask?.cancel()
        transport?.stop()
        transport = nil
    }

    private func cancelTimers() {
        pushTask?.cancel()
        silenceTask?.cancel()
    }

    private func handle(_ event: MQTTSession.Event) {
        switch event {
        case .connected(let der):
            log.info("connected")
            refusals = 0
            status = .syncing
            if let der { pins.commit(serial: serial, leafDER: der) }
            transport?.subscribe(BambuMQTT.reportTopic(serial: serial))
            schedulePushAll()
            silenceTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(Self.silenceDelay))
                guard !Task.isCancelled, let self, self.status == .syncing else { return }
                self.status = .silent
            }

        case .refused(let code):
            if MQTTConnectReturn(rawValue: code)?.isCredentialError == true {
                deny()
            }   // otherwise the closing follows, and it is what schedules the next try

        case .subscriptionRefused:
            silenceTask?.cancel()
            status = .silent

        case .message(_, let payload):
            receive(payload)

        case .certificateRejected:
            log.error("certificate refused")
            cancelTimers()
            transport = nil
            status = handshake.step == .wrongSerial ? .serialMismatch : .certificateChanged

        case .disconnected(_, let beforeConnack):
            cancelTimers()
            transport = nil
            guard status != .accessDenied else { return }
            if beforeConnack, handshake.step == .done {
                refusals += 1
                if refusals >= Self.silentRefusals { return deny() }
            }
            let wasLive = status == .online || status == .silent
            // The first cut often repairs itself: we keep the display and sync again.
            status = wasLive ? .syncing : .unreachable
            let delay = Self.retryDelays[min(failures, Self.retryDelays.count - 1)]
            failures += 1
            log.info("cut, new try in \(Int(delay)) s")
            retryTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { return }
                self?.connect()
            }
        }
    }

    private func deny() {
        log.error("access code refused")
        cancelTimers()
        retryTask?.cancel()
        closeTransport()
        status = .accessDenied   // insisting would make the printer block the app
    }

    private func receive(_ payload: Data) {
        if let reply = RequestReply(payload) {
            guard let lightSequence else { return }
            if reply.sequence == lightSequence, reply.isRefused {
                log.error("light: refused by the printer, \(reply.shape, privacy: .public)")
                settleLight(.refused)
            } else {
                // Accepted: the report confirms it. Another number: probably the answer to another app.
                log.notice("light: answer, \(reply.shape, privacy: .public), \(reply.sequence == lightSequence ? "to this request" : "with another number", privacy: .public)")
            }
            return
        }
        let old = report
        guard state.apply(payload) else { return }
        failures = 0
        silenceTask?.cancel()
        if status != .online { status = .online }
        let new = state.report
        isFollowing = hasHeardState
        if !hasHeardState, let news = ReportState.news(payload) {
            hasHeardState = true
            // The A1 and P1 only send what changes: a state received alone has just changed, even if it is the first.
            isFollowing = news == .change
        }
        if new != old {
            report = new
            if new.isLightOn != old.isLightOn { settleLight() }
            onChange?(old, new)
        }
        // The time of a start or an end cannot be found again: it is written at once.
        save(force: new.phase.isWorking != old.phase.isWorking)
    }

    private func save(force: Bool) {
        guard state.lastMessage != nil, force || Date().timeIntervalSince(lastSave) > 60 else { return }
        lastSave = Date()
        cache.save(state)
    }

    // MARK: pushall

    private func schedulePushAll() {
        pushTask?.cancel()
        pushTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let wait = self?.gate.wait() else { return }
                if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
                guard !Task.isCancelled, let self else { return }
                guard self.gate.wait() == 0 else { continue }
                self.sendPushAll()
                try? await Task.sleep(for: .seconds(Self.resyncInterval))
            }
        }
    }

    private func sendPushAll() {
        guard let transport else { return }
        gate.markSent()
        transport.send(.state, serial: serial, sequence: nextSequence())
    }

    /// One number per request: the answer of the printer repeats it.
    private func nextSequence() -> String {
        lastSequence = max(lastSequence + 1, Int(Date().timeIntervalSince1970))
        return String(lastSequence)
    }
}

/// Certificates kept for the time of a trial, not beyond.
public enum CertificateMemory {
    public static func temporary() -> any CertificatePinStore { MemoryPinStore() }
}

/// The certificate check, the same for the reports and for the files. Refused: the code does not leave.
enum CertificateCheck {
    enum Verdict { case accepted, wrongSerial, changed }

    static func judge(_ der: Data, serial: String, pins: any CertificatePinStore) -> Verdict {
        // The certificate carries the serial number.
        if let other = certificateSerial(der), other != serial.uppercased() { return .wrongSerial }
        return pins.matches(serial: serial, leafDER: der) ? .accepted : .changed
    }
}

/// Where the TLS exchange stands. Written from the network queue, read from the main actor.
private final class Handshake: @unchecked Sendable {
    enum Step { case none, done, wrongSerial }
    private let lock = NSLock()
    private var value = Step.none
    var step: Step { lock.withLock { value } }
    func set(_ s: Step) { lock.withLock { value = s } }
}

/// The serial number written in the certificate (common name), nil if it does not look like one.
func certificateSerial(_ der: Data) -> String? {
    guard let certificate = SecCertificateCreateWithData(nil, der as CFData),
          let name = SecCertificateCopySubjectSummary(certificate) as String?
    else { return nil }
    let s = name.trimmingCharacters(in: .whitespaces).uppercased()
    guard s.count == 15, s.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }), s.contains(where: \.isNumber) else { return nil }
    return s
}
