import Foundation

/// Only one copy of the app at a time: two would send every alert twice and write the same history.
/// A lock on a file, not a list of open apps: it settles it even if two start together,
/// and macOS gives it back as soon as the app stops, even abruptly.
public final class OnlyOne {
    private let file: Int32

    /// nil if another copy already holds the lock. The lock lasts as long as the object.
    public init?(directory: URL) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        file = open(directory.appendingPathComponent(SavedNames.lock).path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        // Only a lock already taken stops the app: an unreadable folder must not keep it from opening.
        if file >= 0, flock(file, LOCK_EX | LOCK_NB) != 0, errno == EWOULDBLOCK {
            close(file)
            return nil
        }
    }

    deinit { if file >= 0 { close(file) } }
}
