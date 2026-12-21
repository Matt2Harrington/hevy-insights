import Foundation

/// Keeps the snapshot in one JSON file so a launch does not refetch the whole history.
public actor SnapshotCache {
    private let directory: URL
    private var file: URL { directory.appendingPathComponent("hevy-snapshot.json") }

    /// The file is `<directory>/hevy-snapshot.json`. The directory is created on the first save.
    public init(directory: URL) {
        self.directory = directory
    }

    /// Nil when there is no cache. A file that cannot be read is treated the same way:
    /// the next sync then fetches everything again.
    public func load() -> HevySnapshot? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        // Dates use the coders' default strategy on both sides, which keeps them exact.
        return try? JSONDecoder().decode(HevySnapshot.self, from: data)
    }

    public func save(_ snapshot: HevySnapshot) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(snapshot).write(to: file, options: .atomic)
    }

    /// Removes every byte of Hevy data this cache wrote. Hevy's developer terms require
    /// deleting user data on disconnect. No error when nothing is there.
    public func deleteAll() throws {
        do {
            try FileManager.default.removeItem(at: file)
        } catch CocoaError.fileNoSuchFile {
            // Nothing was cached.
        }
    }
}
