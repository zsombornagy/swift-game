#if canImport(CWindows)
import CSDL2
import CWindows

// What System.swift and SaveFile.swift are on a Mac, with no Foundation, and what Embedded Swift expects of a C library
// that Windows lacks. Only scripts/build-windows.sh compiles this.

private func wide(_ text: String) -> [UInt16] { Array(text.utf16) + [0] }

/// Those of the main program, as Unicode, which `main` would not get.
func arguments() -> [String] {
    var count: Int32 = 0
    guard let all = CommandLineToArgvW(GetCommandLineW(), &count) else { return [] }
    return (1..<max(1, Int(count))).compactMap { k in
        guard let start = all[k] else { return nil }
        var n = 0
        while start[n] != 0 { n += 1 }
        return String(decoding: UnsafeBufferPointer(start: start, count: n), as: UTF16.self)
    }
}

/// A program with a window has no console of its own, but it can use the one it was started from.
private func print(_ bytes: [UInt8], to which: Int32) {
    _ = AttachConsole(UInt32.max)
    var written: UInt32 = 0
    _ = WriteFile(GetStdHandle(UInt32(bitPattern: which)), bytes, UInt32(bytes.count), &written, nil)
}
func writeOut(_ text: [UInt8]) { print(text, to: -11) }
func print(_ text: String) { writeOut(Array(text.utf8) + [10]) }
func complain(_ text: String) { print(Array(text.utf8) + [10], to: -12) }
func leave(_ code: Int32) -> Never { exit(code) }
func failToStart(_ why: String) -> Never {
    complain(why)
    SDL_ShowSimpleMessageBox(SDL_MESSAGEBOX_ERROR.rawValue, "Emberwick", why, nil)
    exit(1)
}

func read(_ path: String) -> [UInt8]? {
    var size = 0
    guard let bytes = SDL_LoadFile(path, &size) else { return nil }
    defer { SDL_free(bytes) }
    return Array(UnsafeRawBufferPointer(start: bytes, count: size))
}
func write(_ bytes: [UInt8], to path: String) -> Bool {
    guard let file = SDL_RWFromFile(path, "wb") else { return false }
    let written = SDL_RWwrite(file, bytes, 1, bytes.count)
    return SDL_RWclose(file) == 0 && written == bytes.count
}
func makeFolder(_ path: String) { _ = CreateDirectoryW(wide(path), nil) }

/// A small file that lasts, such as the journey, in AppData\Roaming\Emberwick.
final class SaveFile {
    private let path: String?
    private var complained = false

    init(_ name: String) {
        // This also makes the folder.
        let folder = SDL_GetPrefPath(nil, "Emberwick")
        path = folder.map { String(cString: $0) + name }
        SDL_free(folder)
    }

    func read() -> [UInt8]? { path.flatMap { Emberwick.read($0) } }

    /// Returns whether it worked.
    @discardableResult
    func write(_ text: [UInt8]) -> Bool {
        guard let path else { return false }
        // A crash halfway must not cost the old one. 1 replaces it, and 8 waits for the disk.
        if Emberwick.write(text, to: path + ".new"), MoveFileExW(wide(path + ".new"), wide(path), 1 | 8) != 0 { return true }
        if !complained { complain("Cannot save the game.") }
        complained = true
        return false
    }
}

// MARK: - For Embedded Swift

/// What `malloc` returns is aligned to 16 bytes, and nothing in the game wants more.
@_cdecl("posix_memalign")
public func alignedMemory(_ out: UnsafeMutablePointer<UnsafeMutableRawPointer?>, _ alignment: Int, _ size: Int) -> Int32 {
    precondition(alignment <= 16)
    out.pointee = malloc(UInt(size))
    return out.pointee == nil ? 12 : 0
}

@_cdecl("arc4random_buf")
public func randomBytes(_ out: UnsafeMutableRawPointer, _ count: Int) { _ = SystemFunction036(out, UInt32(count)) }

// The library that has these tables is not made for Windows. Plain ASCII never looks at them, and for
// everything else these answers mean that a character is whole by itself.
@_cdecl("_swift_stdlib_getNormData") public func normData(_ c: UInt32) -> UInt16 { 0 }
@_cdecl("_swift_stdlib_getComposition") public func composition(_ a: UInt32, _ b: UInt32) -> UInt32 { .max }
@_cdecl("_swift_stdlib_getDecompositionEntry") public func decompositionEntry(_ c: UInt32) -> UInt32 { .max }
@_cdecl("_swift_stdlib_getGraphemeBreakProperty") public func graphemeBreak(_ c: UInt32) -> UInt8 { .max }
@_silgen_name("_swift_stdlib_nfd_decompositions") public nonisolated(unsafe) var decompositions: UInt = 0
@_cdecl("_swift_stdlib_isExtendedPictographic") public func pictographic(_ c: UInt32) -> Bool { false }
@_cdecl("_swift_stdlib_isInCB_Consonant") public func consonant(_ c: UInt32) -> Bool { false }
#endif
