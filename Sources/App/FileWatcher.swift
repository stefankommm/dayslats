import Darwin
import Foundation

/// Watches `events.json` and its containing folder for outside changes using
/// `DispatchSource`. Watching both survives in-place writes and atomic
/// replace-by-rename (which unlinks the old file descriptor and writes a new
/// inode into the folder).
final class FileWatcher {
    let url: URL
    private let onChange: () -> Void
    private let queue = DispatchQueue(label: "local.dayslats.filewatch")
    private var fileSource: DispatchSourceFileSystemObject?
    private var folderSource: DispatchSourceFileSystemObject?
    private var fileInode: ino_t?
    private var debounceWork: DispatchWorkItem?
    private var stopped = false

    /// Wait briefly for a burst of filesystem events (truncate + write, atomic
    /// rename) to settle before telling the model to reread.
    private let debounceInterval: TimeInterval

    init(url: URL, debounce: TimeInterval = 0.15, onChange: @escaping () -> Void) {
        self.url = url
        self.debounceInterval = debounce
        self.onChange = onChange
    }

    deinit {
        stop()
    }

    func start() {
        queue.async { [weak self] in
            guard let self, !self.stopped else { return }
            self.attachFolder()
            self.attachFileIfNeeded()
        }
    }

    /// Re-attaches to the file's current inode (e.g. right after the app's own
    /// atomic save replaced the file) without firing a change callback.
    func refreshFileWatch() {
        queue.async { [weak self] in
            guard let self, !self.stopped else { return }
            if self.folderSource == nil { self.attachFolder() }
            self.attachFileIfNeeded()
        }
    }

    func stop() {
        queue.sync {
            stopped = true
            debounceWork?.cancel()
            debounceWork = nil
            fileSource?.cancel()
            fileSource = nil
            folderSource?.cancel()
            folderSource = nil
            fileInode = nil
        }
    }

    private func attachFolder() {
        folderSource?.cancel()
        folderSource = nil
        let folderPath = url.deletingLastPathComponent().path
        let fd = open(folderPath, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename, .delete, .revoke],
            queue: queue)
        source.setEventHandler { [weak self] in
            guard let self, !self.stopped else { return }
            // An atomic save replaces the file's inode in this folder.
            self.attachFileIfNeeded()
            self.scheduleNotify()
        }
        source.setCancelHandler { close(fd) }
        folderSource = source
        source.resume()
    }

    private func attachFileIfNeeded() {
        var st = stat()
        guard stat(url.path, &st) == 0 else {
            fileSource?.cancel()
            fileSource = nil
            fileInode = nil
            return
        }
        if fileSource != nil, fileInode == st.st_ino { return }
        fileSource?.cancel()
        fileSource = nil
        fileInode = nil

        let fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else { return }
        fileInode = st.st_ino
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .delete, .rename, .extend, .attrib, .revoke],
            queue: queue)
        source.setEventHandler { [weak self] in
            guard let self, !self.stopped else { return }
            let flags = source.data
            if flags.contains(.delete) || flags.contains(.rename) || flags.contains(.revoke) {
                self.fileSource?.cancel()
                self.fileSource = nil
                self.fileInode = nil
                self.attachFileIfNeeded()
            }
            self.scheduleNotify()
        }
        source.setCancelHandler { close(fd) }
        fileSource = source
        source.resume()
    }

    private func scheduleNotify() {
        debounceWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.stopped else { return }
            self.attachFileIfNeeded()
            DispatchQueue.main.async { [weak self] in
                self?.onChange()
            }
        }
        debounceWork = work
        queue.asyncAfter(deadline: .now() + debounceInterval, execute: work)
    }
}
