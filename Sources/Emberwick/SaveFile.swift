#if !canImport(CWindows)  // See Windows.swift.
import Foundation

/// A small file that lasts, such as the journey: in Application Support on a Mac, and in ~/.local/share on Linux.
final class SaveFile {
    private let url: URL?
    private var complained = false

    init(_ name: String) {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        url = folder?.appendingPathComponent("Emberwick/" + name)
    }

    func read() -> [UInt8]? { url.flatMap { try? Data(contentsOf: $0) }.map { Array($0) } }

    /// Returns whether it worked.
    @discardableResult
    func write(_ text: [UInt8]) -> Bool {
        guard let url else { return false }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            // A crash halfway must not cost the old one.
            try Data(text).write(to: url, options: .atomic)
            return true
        } catch {
            if !complained { FileHandle.standardError.write(Data("Cannot save the game. \(error.localizedDescription)\n".utf8)) }
            complained = true
            return false
        }
    }
}
#endif
