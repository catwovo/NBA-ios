import Foundation

actor NBACacheStore {
    static let shared = NBACacheStore()

    private struct CacheEnvelope<T: Codable>: Codable {
        let updatedAt: Date
        let value: T
    }

    private let memory = NSCache<NSString, NSData>()
    private let cacheDir: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init() {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.cacheDir = base.appendingPathComponent("NBACache", isDirectory: true)
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        memory.countLimit = 120
    }

    func load<T: Codable>(_ type: T.Type, key: String, maxAge: TimeInterval? = nil) -> T? {
        let safeKey = sanitizedKey(key)
        let nsKey = safeKey as NSString

        if let memData = memory.object(forKey: nsKey) as Data?,
           let envelope = try? decoder.decode(CacheEnvelope<T>.self, from: memData) {
            if let maxAge, Date().timeIntervalSince(envelope.updatedAt) > maxAge {
                return nil
            }
            return envelope.value
        }

        let fileURL = cacheDir.appendingPathComponent(safeKey + ".json")
        guard let diskData = try? Data(contentsOf: fileURL),
              let envelope = try? decoder.decode(CacheEnvelope<T>.self, from: diskData) else {
            return nil
        }

        if let maxAge, Date().timeIntervalSince(envelope.updatedAt) > maxAge {
            return nil
        }

        memory.setObject(diskData as NSData, forKey: nsKey)
        return envelope.value
    }

    func save<T: Codable>(_ value: T, key: String) {
        let safeKey = sanitizedKey(key)
        let envelope = CacheEnvelope(updatedAt: Date(), value: value)
        guard let data = try? encoder.encode(envelope) else { return }

        memory.setObject(data as NSData, forKey: safeKey as NSString)
        let fileURL = cacheDir.appendingPathComponent(safeKey + ".json")
        try? data.write(to: fileURL, options: .atomic)
    }

    func clearAll() {
        memory.removeAllObjects()
        if let files = try? FileManager.default.contentsOfDirectory(at: cacheDir, includingPropertiesForKeys: nil) {
            for file in files {
                try? FileManager.default.removeItem(at: file)
            }
        }
        ImageLoader.sharedCache.removeAllCachedResponses()
    }

    func totalCacheSizeString() -> String {
        var total: Int64 = 0
        if let files = try? FileManager.default.contentsOfDirectory(
            at: cacheDir,
            includingPropertiesForKeys: [.fileSizeKey]
        ) {
            for file in files {
                let size = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                total += Int64(size)
            }
        }
        total += Int64(ImageLoader.sharedCache.currentDiskUsage)
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: total)
    }

    private func sanitizedKey(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        return raw.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
            .map(String.init)
            .joined()
    }
}
