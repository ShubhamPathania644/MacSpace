import CryptoKit
import Foundation

struct DuplicateGroup: Identifiable {
    let id: String
    let name: String
    /// Size of each copy.
    let size: Int64
    var copies: [CleanupItem]
    /// The copy MacSpace suggests keeping.
    let keepID: String

    var savings: Int64 { size * Int64(max(copies.count - 1, 0)) }
}

/// Finds files with identical contents: same size → same first/last 64 KB → same SHA-256.
enum DuplicateFinder {
    static func find(_ candidates: [Scanner.FileRef], progress: @escaping @Sendable (Double) -> Void) -> [DuplicateGroup] {
        // 1. Same size, ignoring hard links to the same file.
        var bySize: [Int64: [Scanner.FileRef]] = [:]
        for ref in candidates { bySize[ref.size, default: []].append(ref) }
        let sizeGroups: [[Scanner.FileRef]] = bySize.values.compactMap { refs in
            var seenInodes = Set<UInt64>()
            let unique = refs.filter { ref in ref.inode.map { seenInodes.insert($0).inserted } ?? true }
            return unique.count > 1 ? unique : nil
        }

        let totalBytes = Double(sizeGroups.reduce(Int64(0)) { $0 + $1.reduce(0) { $0 + $1.size } })
        var processed: Double = 0
        var groups: [DuplicateGroup] = []

        for refs in sizeGroups {
            // 2. Quick fingerprint of the start and end of each file.
            var byQuick: [String: [Scanner.FileRef]] = [:]
            for ref in refs {
                if let q = quickHash(ref.path, size: ref.size) { byQuick[q, default: []].append(ref) }
            }
            // 3. Full content hash for the files that still match.
            for quickMatches in byQuick.values where quickMatches.count > 1 {
                var byFull: [String: [Scanner.FileRef]] = [:]
                for ref in quickMatches {
                    if let h = fullHash(ref.path) { byFull[h, default: []].append(ref) }
                }
                for (hash, same) in byFull where same.count > 1 {
                    groups.append(makeGroup(hash: hash, refs: same))
                }
            }
            processed += Double(refs.reduce(Int64(0)) { $0 + $1.size })
            if totalBytes > 0 { progress(min(processed / totalBytes, 1)) }
        }
        progress(1)
        return groups.sorted { $0.savings > $1.savings }
    }

    private static func makeGroup(hash: String, refs: [Scanner.FileRef]) -> DuplicateGroup {
        // Prefer keeping a copy that is not in Downloads/Desktop, has no "copy" suffix, and is oldest.
        func penalty(_ ref: Scanner.FileRef) -> Int {
            let p = ref.path.lowercased()
            var score = 0
            if p.contains("/downloads/") || p.contains("/desktop/") { score += 2 }
            if p.contains(" copy") || p.range(of: #" \(\d+\)\.[^/]+$"#, options: .regularExpression) != nil { score += 3 }
            return score
        }
        let keep = refs.min {
            (penalty($0), $0.modified ?? .distantFuture, $0.path.count) < (penalty($1), $1.modified ?? .distantFuture, $1.path.count)
        }!
        let copies = refs.map { ref in
            CleanupItem.file(URL(fileURLWithPath: ref.path), name: URL(fileURLWithPath: ref.path).lastPathComponent,
                             safety: .review, measure: Measurement(size: ref.size, files: 1, modified: ref.modified))
        }
        return DuplicateGroup(id: hash, name: URL(fileURLWithPath: keep.path).lastPathComponent, size: keep.size,
                              copies: copies, keepID: URL(fileURLWithPath: keep.path).standardizedFileURL.path)
    }

    private static let chunk = 64 * 1024

    private static func quickHash(_ path: String, size: Int64) -> String? {
        guard let h = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? h.close() }
        var hasher = SHA256()
        if let head = try? h.read(upToCount: chunk) { hasher.update(data: head) }
        if size > Int64(chunk * 2) {
            try? h.seek(toOffset: UInt64(size) - UInt64(chunk))
            if let tail = try? h.read(upToCount: chunk) { hasher.update(data: tail) }
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func fullHash(_ path: String) -> String? {
        guard let h = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? h.close() }
        var hasher = SHA256()
        while true {
            let data: Data? = autoreleasepool { try? h.read(upToCount: 1 << 20) }
            guard let data, !data.isEmpty else { break }
            hasher.update(data: data)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
