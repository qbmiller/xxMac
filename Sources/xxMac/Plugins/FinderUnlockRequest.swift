import Darwin
import Foundation

struct FinderUnlockTarget: Codable {
    let url: URL
    let device: dev_t
    let inode: ino_t

    init?(_ url: URL) {
        var info = stat()
        guard url.isFileURL, lstat(url.path, &info) == 0,
              Self.isEligible(info) else { return nil }
        self.url = url
        device = info.st_dev
        inode = info.st_ino
    }

    private static func isEligible(_ info: stat) -> Bool {
        let restrictedFlags = UInt32(SF_IMMUTABLE | SF_APPEND | UF_APPEND)
        return info.st_mode & S_IFMT == S_IFREG
            && info.st_uid == geteuid()
            && info.st_flags & restrictedFlags == 0
            && (info.st_flags & UInt32(UF_IMMUTABLE) != 0 || info.st_mode & S_IWUSR == 0)
    }

    func unlock() throws {
        guard url.isFileURL else { throw POSIXError(.EINVAL) }
        let fd = open(url.path, O_EVTONLY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw Self.currentError() }
        defer { close(fd) }

        var info = stat()
        guard fstat(fd, &info) == 0 else { throw Self.currentError() }
        guard info.st_dev == device, info.st_ino == inode else { throw POSIXError(.ESTALE) }
        guard Self.isEligible(info) else { return }

        let locked = info.st_flags & UInt32(UF_IMMUTABLE) != 0
        if locked && fchflags(fd, info.st_flags & ~UInt32(UF_IMMUTABLE)) != 0 {
            throw Self.currentError()
        }
        if info.st_mode & S_IWUSR == 0 {
            let permissions = info.st_mode & ~mode_t(S_IFMT)
            if fchmod(fd, permissions | S_IWUSR) != 0 {
                let error = Self.currentError()
                if locked { fchflags(fd, info.st_flags) }
                throw error
            }
        }
        guard fstat(fd, &info) == 0 else { throw Self.currentError() }
        guard !Self.isEligible(info), access(url.path, W_OK) == 0 else { throw POSIXError(.EACCES) }
    }

    private static func currentError() -> POSIXError {
        POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
}

// The public xxmac URL carries only a one-time ID, never a file path.
struct FinderUnlockRequest: Codable {
    let targets: [FinderUnlockTarget]
    private let created: Date

    init(targets: [FinderUnlockTarget]) {
        self.targets = targets
        created = .now
    }

    private static func requestFile(_ id: UUID) throws -> URL {
        // The Finder Sync process has a container-specific NSHomeDirectory.
        guard let home = getpwuid(getuid())?.pointee.pw_dir else { throw POSIXError(.ENOENT) }
        let directory = URL(fileURLWithPath: String(cString: home), isDirectory: true)
            .appendingPathComponent("Library/Application Support/xxMac/FinderUnlock", isDirectory: true)
        return directory.appendingPathComponent(id.uuidString).appendingPathExtension("json")
    }

    func submit() throws -> URL {
        let id = UUID()
        let file = try Self.requestFile(id)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                               withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(self).write(to: file, options: .atomic)
        return URL(string: "xxmac://finder-unlock/\(id.uuidString)")!
    }

    static func consume(_ url: URL) throws -> [FinderUnlockTarget] {
        guard let id = UUID(uuidString: url.lastPathComponent),
              url.absoluteString == "xxmac://finder-unlock/\(id.uuidString)" else { return [] }
        let file = try requestFile(id)
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        let data = try Data(contentsOf: file)
        try FileManager.default.removeItem(at: file)
        let request = try JSONDecoder().decode(Self.self, from: data)
        guard abs(request.created.timeIntervalSinceNow) < 60 else { throw POSIXError(.ETIMEDOUT) }
        return request.targets
    }
}
