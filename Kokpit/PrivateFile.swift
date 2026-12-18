import Darwin
import Foundation

/// Geçici dosya da ilk bayttan itibaren yalnızca sahibine açık olmalı.
/// Son dizinde veya dosyada sembolik bağlantı izleme.
enum PrivateFile {
    static func write(_ data: Data, to url: URL, privateDirectory: Bool = false) throws {
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let parent = open(directory.path, O_DIRECTORY | O_NOFOLLOW | O_RDONLY | O_CLOEXEC)
        guard parent >= 0 else { throw CocoaError(.fileWriteNoPermission) }
        defer { close(parent) }
        if privateDirectory && fchmod(parent, 0o700) != 0 { throw CocoaError(.fileWriteNoPermission) }
        let name = ".kokpit-" + UUID().uuidString
        let fd = openat(parent, name, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw CocoaError(.fileWriteUnknown) }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { unlinkat(parent, name, 0) }
        try handle.write(contentsOf: data)
        try handle.close()
        guard renameat(parent, name, parent, url.lastPathComponent) == 0 else { throw CocoaError(.fileWriteUnknown) }
    }

    static func read(_ url: URL) -> Data? {
        let parent = open(url.deletingLastPathComponent().path, O_DIRECTORY | O_NOFOLLOW | O_RDONLY | O_CLOEXEC)
        guard parent >= 0 else { return nil }
        defer { close(parent) }
        let fd = openat(parent, url.lastPathComponent, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { return nil }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
              info.st_uid == geteuid(), info.st_nlink == 1, info.st_mode & 0o077 == 0 else { return nil }
        return try? handle.readToEnd()
    }
}
