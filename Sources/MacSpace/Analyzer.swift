import SwiftUI

enum AnalyzerLocation: Hashable {
    case root
    case folder(URL)
    case group(String, [URL])

    var key: String {
        switch self {
        case .root: return "root"
        case .folder(let url): return url.standardizedFileURL.path
        case .group(let name, _): return "group:" + name
        }
    }

    var title: String {
        switch self {
        case .root: return "Macintosh HD"
        case .folder(let url): return url.lastPathComponent
        case .group(let name, _): return name
        }
    }
}

struct AnalyzerEntry: Identifiable, Hashable {
    let id: String
    let name: String
    let size: Int64
    let url: URL?
    let target: AnalyzerLocation?
    let color: Color?
    var note: String?

    static func == (a: AnalyzerEntry, b: AnalyzerEntry) -> Bool { a.id == b.id && a.size == b.size }
    func hash(into h: inout Hasher) { h.combine(id) }

    /// Measures the direct children of a folder (or the members of a group) in parallel.
    static func measureChildren(of location: AnalyzerLocation, showHidden: Bool) -> [AnalyzerEntry] {
        let urls: [URL]
        switch location {
        case .root: return []
        case .folder(let url): urls = Scanner.children(url, includeHidden: showHidden)
        case .group(_, let members): urls = members
        }
        var entries = [AnalyzerEntry?](repeating: nil, count: urls.count)
        entries.withUnsafeMutableBufferPointer { buffer in
            DispatchQueue.concurrentPerform(iterations: urls.count) { i in
                let url = urls[i]
                let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .isSymbolicLinkKey])
                let isFolder = values?.isDirectory == true && values?.isPackage != true && values?.isSymbolicLink != true
                let size = SizeCalculator.measure(url).size
                buffer[i] = AnalyzerEntry(id: url.standardizedFileURL.path, name: url.lastPathComponent, size: size,
                                          url: url, target: isFolder ? .folder(url) : nil, color: nil)
            }
        }
        return entries.compactMap { $0 }.filter { $0.size > 0 }.sorted { $0.size > $1.size }
    }
}

/// Squarified treemap layout (Bruls, Huizing & van Wijk).
enum Treemap {
    static func layout(_ values: [Double], in rect: CGRect) -> [CGRect] {
        let total = values.reduce(0, +)
        guard total > 0, rect.width > 0, rect.height > 0 else { return values.map { _ in .zero } }
        let scale = rect.width * rect.height / total
        let areas = values.map { max($0, 0) * scale }
        var result: [CGRect] = []
        var remaining = rect
        var i = 0
        while i < areas.count {
            let side = min(remaining.width, remaining.height)
            var row = [areas[i]]
            var j = i + 1
            while j < areas.count, worst(row + [areas[j]], side) <= worst(row, side) {
                row.append(areas[j])
                j += 1
            }
            let sum = row.reduce(0, +)
            if remaining.width >= remaining.height {
                let w = sum / max(remaining.height, 1)
                var y = remaining.minY
                for a in row {
                    let h = a / max(w, 0.0001)
                    result.append(CGRect(x: remaining.minX, y: y, width: w, height: h))
                    y += h
                }
                remaining = CGRect(x: remaining.minX + w, y: remaining.minY, width: remaining.width - w, height: remaining.height)
            } else {
                let h = sum / max(remaining.width, 1)
                var x = remaining.minX
                for a in row {
                    let w = a / max(h, 0.0001)
                    result.append(CGRect(x: x, y: remaining.minY, width: w, height: h))
                    x += w
                }
                remaining = CGRect(x: remaining.minX, y: remaining.minY + h, width: remaining.width, height: remaining.height - h)
            }
            i = j
        }
        return result
    }

    private static func worst(_ row: [Double], _ side: Double) -> Double {
        let s = row.reduce(0, +)
        guard let mx = row.max(), let mn = row.min(), s > 0, mn > 0 else { return .infinity }
        return max(side * side * mx / (s * s), s * s / (side * side * mn))
    }
}
