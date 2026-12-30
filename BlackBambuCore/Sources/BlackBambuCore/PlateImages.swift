import Foundation
import Observation
import os

/// The file image of each print, kept on this Mac next to the history.
///
/// One print, two tries at most: the printer is working, we do not disturb it any further.
@MainActor
@Observable
public final class PlateImages {
    public typealias Fetch = @Sendable (PrinterFiles, PlateRequest) async throws -> PlateFile

    static let maxTries = 2
    /// The time it takes for the file name to arrive after the state.
    static let firstDelay: TimeInterval = 5
    static let secondDelay: TimeInterval = 180

    @ObservationIgnored private let folder: URL?
    @ObservationIgnored private let history: JobHistory
    @ObservationIgnored private let fetch: Fetch
    @ObservationIgnored private var task: Task<Void, Never>?
    /// The request that stayed without an answer because the plate was not known.
    @ObservationIgnored private var undecided: (id: UUID, request: PlateRequest)?
    @ObservationIgnored private let log = Logger(subsystem: AppIdentity.identifier, category: "image")
    /// Changes when an image arrives, so that the panel draws itself again.
    private var arrivals = 0

    public init(directory: URL?, history: JobHistory, fetch: @escaping Fetch = { try await $0.plate($1) }) {
        folder = directory?.appendingPathComponent(SavedNames.images, isDirectory: true)
        self.history = history
        self.fetch = fetch
        removeOrphans()
    }

    /// The PNG of the file, as it was in the archive.
    public func data(for id: UUID) -> Data? {
        _ = arrivals
        return url(id).flatMap { try? Data(contentsOf: $0) }
    }

    /// To call with each report: only does something at the right moment.
    public func update(serial: String, report: PrinterReport, files: PrinterFiles?, now: Date = Date()) {
        guard task == nil, let files, Self.isOnPrinter(report.phase), let job = history.current(serial: serial, report: report), job.result == .running,
              isDue(job, now), !hasImage(job.id), let request = PlateRequest(report)
        else { return }
        // The same file and still no number: the answer would be the same. The try stays available.
        if let undecided, undecided == (job.id, request) { return }
        // Noted before the try: an app that quits on the way does not start over forever.
        history.edit(job.id) { ($0.imageTries, $0.imageTriedAt) = (($0.imageTries ?? 0) + 1, now) }
        task = Task { [weak self, fetch] in
            let result = await Result { try await fetch(files, request) }
            self?.finish(job.id, request, result)
        }
    }

    private func finish(_ id: UUID, _ request: PlateRequest, _ result: Result<PlateFile, any Error>) {
        task = nil
        switch result {
        case .success(let file):
            guard let folder, let url = url(id) else { return }
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? file.image.write(to: url, options: .atomic)
            if file.name != nil || file.usage != nil { history.edit(id) { ($0.plateName, $0.usage, $0.startup) = (file.name, file.usage, file.startup) } }
            log.info("image read, \(file.image.count) bytes")
            arrivals += 1
        case .failure(let error):
            // A number or a case, never a file name nor an address.
            log.error("image not read: \(String(describing: error), privacy: .public)")
            if Self.isFinal(error) { history.edit(id) { $0.imageTries = Self.maxTries } }
            // On the first try, it can still arrive. A cut or a refusal says nothing about it.
            if error as? FileError == .notFound { history.edit(id) { if ($0.imageTries ?? 0) >= Self.maxTries { $0.isFileMissing = true } } }
            if error as? FileError == .unknownPlate { undecided = (id, request) }
        }
    }

    /// What will not get better by insisting. The rest gets a second try: file not there yet or not
    /// complete yet, network cut, printer busy.
    static func isFinal(_ error: any Error) -> Bool {
        if let error = error as? StreamError { return error == .certificate }
        return switch error as? FileError {
        case .refused(530), .invalidName, .damaged, .tooBig, .noImage, .tooLong: true
        default: false
        }
    }

    private func isDue(_ job: JobRecord, _ now: Date) -> Bool {
        let tries = job.imageTries ?? 0
        guard tries < Self.maxTries else { return false }
        guard tries > 0, let last = job.imageTriedAt else { return now.timeIntervalSince(job.firstSeen) >= Self.firstDelay }
        return now.timeIntervalSince(last) >= Self.secondDelay
    }

    /// Is the file complete on the printer? Not while it is receiving it.
    private static func isOnPrinter(_ phase: PrintPhase) -> Bool {
        switch phase {
        case .printing, .paused: true
        case .preparing(.some(.downloading)), .preparing(nil): false
        case .preparing: true
        default: false
        }
    }

    private func url(_ id: UUID) -> URL? { folder?.appendingPathComponent(id.uuidString + ".png") }
    private func hasImage(_ id: UUID) -> Bool { url(id).map { FileManager.default.fileExists(atPath: $0.path) } ?? false }

    /// The images of prints that left the history.
    private func removeOrphans() {
        guard let folder, let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return }
        let known = Set(history.records.map { $0.id.uuidString + ".png" })
        for file in files where file.pathExtension == "png" && !known.contains(file.lastPathComponent) { try? FileManager.default.removeItem(at: file) }
    }
}

private extension Result where Failure == any Error {
    init(_ body: () async throws -> Success) async {
        do { self = .success(try await body()) } catch { self = .failure(error) }
    }
}
