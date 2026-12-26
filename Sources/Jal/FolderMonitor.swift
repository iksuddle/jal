import CoreServices
import Foundation

/// Listen for changes across the application directories, including subfolders
/// such as Utilities and a ~/Applications directory created after Jal starts.
@MainActor
final class FolderMonitor {
    private let stream: FSEventStreamRef
    private let handler: Handler

    private final class Handler: Sendable {
        let changed: @MainActor () -> Void
        init(_ changed: @escaping @MainActor () -> Void) {
            self.changed = changed
        }
    }

    init?(folders: [URL], changed: @escaping @MainActor () -> Void) {
        handler = Handler(changed)
        var context = FSEventStreamContext()
        context.info = Unmanaged.passUnretained(handler).toOpaque()

        let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
            guard let info else { return }
            let handler = Unmanaged<Handler>.fromOpaque(info).takeUnretainedValue()
            MainActor.assumeIsolated { handler.changed() }
        }
        let paths = folders.map(\.path) as CFArray
        guard let stream = FSEventStreamCreate(
            nil, callback, &context, paths,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 1, 0
        ) else { return nil }
        FSEventStreamSetDispatchQueue(stream, .main)
        guard FSEventStreamStart(stream) else {
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            return nil
        }
        self.stream = stream
    }

    isolated deinit {
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }
}
