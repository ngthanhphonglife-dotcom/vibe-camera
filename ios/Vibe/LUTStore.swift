import Foundation
import CoreImage

/// Bộ màu LUT (.cube) do người dùng tự nhập. Lưu trong Documents/LUTs.
final class LUTStore: ObservableObject {
    static let shared = LUTStore()
    @Published private(set) var names: [String] = []
    private var cache: [String: (Int, Data)] = [:]
    private let lock = NSLock()
    let dir: URL

    init() {
        dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("LUTs", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        reload()
    }

    func reload() {
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        let list = files.filter { $0.pathExtension.lowercased() == "cube" }
            .map { $0.deletingPathExtension().lastPathComponent }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        if Thread.isMainThread { names = list } else { DispatchQueue.main.async { self.names = list } }
    }

    enum ImportError: Error { case unreadable, invalid }

    /// Nhập file .cube; trả về tên bộ màu.
    @discardableResult
    func importFile(_ url: URL) throws -> String {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let text = try? String(contentsOf: url, encoding: .utf8) ?? String(contentsOf: url, encoding: .isoLatin1) else { throw ImportError.unreadable }
        guard let cube = LUTStore.parse(text) else { throw ImportError.invalid }
        var name = url.deletingPathExtension().lastPathComponent
            .replacingOccurrences(of: "/", with: "-")
        if name.isEmpty { name = "LUT" }
        let dest = dir.appendingPathComponent(name).appendingPathExtension("cube")
        try? FileManager.default.removeItem(at: dest)
        try text.write(to: dest, atomically: true, encoding: .utf8)
        lock.lock(); cache[name] = cube; lock.unlock()
        reload()
        return name
    }

    func delete(_ name: String) {
        try? FileManager.default.removeItem(at: dir.appendingPathComponent(name).appendingPathExtension("cube"))
        lock.lock(); cache[name] = nil; lock.unlock()
        reload()
    }

    /// Dữ liệu cho CIColorCube (kích thước, RGBA float).
    func cube(_ name: String) -> (Int, Data)? {
        lock.lock()
        if let c = cache[name] { lock.unlock(); return c }
        lock.unlock()
        let url = dir.appendingPathComponent(name).appendingPathExtension("cube")
        guard let text = try? String(contentsOf: url, encoding: .utf8), let c = LUTStore.parse(text) else { return nil }
        lock.lock(); cache[name] = c; lock.unlock()
        return c
    }

    static func parse(_ text: String) -> (Int, Data)? {
        var size = 0
        var minV: [Float] = [0, 0, 0], maxV: [Float] = [1, 1, 1]
        var values: [Float] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard let first = parts.first else { continue }
            switch first.uppercased() {
            case "LUT_3D_SIZE": size = Int(parts.dropFirst().first ?? "") ?? 0; continue
            case "DOMAIN_MIN": minV = parts.dropFirst().compactMap { Float($0) }; continue
            case "DOMAIN_MAX": maxV = parts.dropFirst().compactMap { Float($0) }; continue
            case "TITLE", "LUT_1D_SIZE", "LUT_3D_INPUT_RANGE": continue
            default: break
            }
            let nums = parts.prefix(3).compactMap { Float($0) }
            if nums.count == 3 { values.append(contentsOf: nums) }
        }
        guard size >= 2, size <= 128, values.count == size * size * size * 3,
              minV.count == 3, maxV.count == 3 else { return nil }
        var rgba = [Float](repeating: 1, count: size * size * size * 4)
        for i in 0..<(size * size * size) {
            for c in 0..<3 {
                let span = max(0.0001, maxV[c] - minV[c])
                rgba[i * 4 + c] = max(0, min(1, (values[i * 3 + c] - minV[c]) / span))
            }
        }
        return (size, rgba.withUnsafeBufferPointer { Data(buffer: $0) })
    }
}
