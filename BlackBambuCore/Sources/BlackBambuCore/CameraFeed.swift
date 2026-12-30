import CoreGraphics
import Foundation
import ImageIO
import Observation

/// A picture ready to show. In memory only: nothing here knows how to write it.
public struct CameraImage: Equatable, @unchecked Sendable, CustomStringConvertible, CustomReflectable {
    public let picture: CGImage
    /// The panel shows the picture on 347 points, two pixels per point: decoding it larger would be useless.
    static let width = 800

    public init(_ picture: CGImage) { self.picture = picture }

    init?(_ frame: CameraFrame) {
        // What comes from the network is bounded before it is decoded.
        guard let size = frame.size, (1...4096).contains(size.width), (1...4096).contains(size.height),
              let source = CGImageSourceCreateWithData(frame.jpeg as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let picture = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: Self.width,
                  kCGImageSourceShouldCacheImmediately: true,
              ] as CFDictionary)
        else { return nil }
        self.picture = picture
    }

    public static func == (a: CameraImage, b: CameraImage) -> Bool { a.picture === b.picture }
    public var description: String { "CameraImage" }
    public var customMirror: Mirror { Mirror(self, children: []) }
}

/// What the camera button shows and controls. The video only runs if the person asked for it, and nothing starts it again by itself.
@MainActor
@Observable
public final class CameraFeed {
    public enum State: Equatable, Sendable {
        /// No camera to show: another model, printer out of reach, or port closed.
        case hidden
        case ready
        case connecting
        case live(CameraImage)
        /// No picture in time. Stays until the next click or until it is closed.
        case silent
    }

    public private(set) var state = State.hidden

    @ObservationIgnored private let patience: Duration
    @ObservationIgnored private var camera: PrinterCamera?
    @ObservationIgnored private var check: Task<Void, Never>?
    @ObservationIgnored private var listening: Task<Void, Never>?
    @ObservationIgnored private var deadline: Task<Void, Never>?

    /// A connection is open, or being opened.
    public var isRunning: Bool {
        switch state {
        case .connecting, .live: true
        case .hidden, .ready, .silent: false
        }
    }

    /// - Parameter patience: for the first picture, then between two pictures.
    public init(patience: Duration = .seconds(10)) { self.patience = patience }

    /// The camera to offer, nil if there is none. The button only appears if its port accepts a connection; this check sends nothing.
    public func offer(_ camera: PrinterCamera?) {
        check?.cancel()
        self.camera = camera
        guard let camera else {
            cut()
            return set(.hidden)
        }
        check = Task { [weak self] in
            let isOpen = await Task.detached(priority: .userInitiated) { camera.isReachable() }.value
            guard !Task.isCancelled, let self else { return }
            if !isOpen { if listening == nil { set(.hidden) } } else if state == .hidden { set(.ready) }
        }
    }

    /// The click on the button: see the camera, cancel the connection, or go back to the file.
    public func toggle() {
        switch state {
        case .hidden: break
        case .ready, .silent: start()
        case .connecting, .live: stop()
        }
    }

    /// Cuts at once: panel closed, another page, screen off. The picture goes away with the connection.
    public func stop() {
        cut()
        if state != .hidden { set(.ready) }
    }

    private func start() {
        guard let camera else { return }
        cut()
        set(.connecting)
        wait()
        listening = Task { [weak self] in
            do {
                for try await frame in camera.frames() {
                    let image = await Task.detached(priority: .userInitiated) { CameraImage(frame) }.value
                    guard !Task.isCancelled, let self else { return }
                    guard let image else { continue }   // damaged: wait for the next one
                    set(.live(image))
                    wait()
                }
            } catch {}
            if !Task.isCancelled { self?.giveUp() }
        }
    }

    private func wait() {
        deadline?.cancel()
        deadline = Task { [weak self, patience] in
            try? await Task.sleep(for: patience)
            if !Task.isCancelled { self?.giveUp() }
        }
    }

    private func giveUp() {
        cut()
        set(.silent)
    }

    /// Cancelling the listening task closes the connection.
    private func cut() {
        listening?.cancel()
        deadline?.cancel()
        (listening, deadline) = (nil, nil)
    }

    private func set(_ new: State) { if state != new { state = new } }
}
