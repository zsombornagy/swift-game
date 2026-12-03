#if !canImport(CWindows)  // See Windows.swift.
import Foundation

// What the desktop version needs of a Mac or of Linux, besides SDL and `SaveFile`.

func arguments() -> [String] { Array(CommandLine.arguments.dropFirst()) }
func complain(_ text: String) { FileHandle.standardError.write(Data((text + "\n").utf8)) }
func writeOut(_ text: [UInt8]) { FileHandle.standardOutput.write(Data(text)) }
func leave(_ code: Int32) -> Never { exit(code) }
func failToStart(_ why: String) -> Never { complain(why); exit(1) }

func read(_ path: String) -> [UInt8]? { FileManager.default.contents(atPath: path).map { Array($0) } }
func write(_ bytes: [UInt8], to path: String) -> Bool { FileManager.default.createFile(atPath: path, contents: Data(bytes)) }
func makeFolder(_ path: String) { try? FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true) }
#endif
