import EmberwickCore

/// An animated GIF. No dithering: it would crawl from one picture to the next.
struct Gif {
    private var bytes: [UInt8] = Array("GIF89a".utf8)
    private let width: Int, height: Int
    /// What is on the screen, so that only what changed has to be written.
    private var shown: [UInt32]

    private mutating func put(_ v: Int) { bytes += [UInt8(v & 255), UInt8(v >> 8 & 255)] }

    init(width: Int, height: Int) {
        (self.width, self.height) = (width, height)
        shown = [UInt32](repeating: .max, count: width * height)
        put(width)
        put(height)
        bytes += [0x70, 0, 0, 0x21, 0xFF, 11] + Array("NETSCAPE2.0".utf8) + [3, 1, 0, 0, 0]
    }

    var finished: [UInt8] { bytes + [0x3B] }

    /// Pictures that look alike and share their 255 colors. `delay` is in hundredths of a second.
    mutating func add(_ scene: [Picture], delay: Int) {
        let colors = Colors(scene)
        for p in scene {
            var numbers = [UInt8](repeating: 255, count: p.pixels.count)
            for i in p.pixels.indices {
                let k = colors.number(p.pixels[i]), c = colors.palette[k]
                if shown[i] != c { numbers[i] = UInt8(k) }
                shown[i] = c
            }
            bytes += [0x21, 0xF9, 4, 1 << 2 | 1]
            put(delay)
            bytes += [255, 0, 0x2C]
            for v in [0, 0, width, height] { put(v) }
            bytes.append(0x87)
            for c in colors.palette { bytes += [UInt8(c >> 16 & 255), UInt8(c >> 8 & 255), UInt8(c & 255)] }
            bytes += [UInt8](repeating: 0, count: (256 - colors.palette.count) * 3)
            compress(numbers)
        }
    }

    /// LZW, as GIF wants it.
    private mutating func compress(_ numbers: [UInt8]) {
        var out: [UInt8] = [], hold: UInt32 = 0, held = 0, size = 9, next = 258
        var table = [Int16](repeating: -1, count: 4096 * 256), used: [Int] = []
        func emit(_ code: Int) {
            hold |= UInt32(code) << UInt32(held)
            held += size
            while held >= 8 {
                out.append(UInt8(hold & 255))
                hold >>= 8
                held -= 8
            }
        }
        emit(256)
        var code = Int(numbers[0])
        for n in numbers.dropFirst() {
            let at = code * 256 + Int(n)
            if table[at] >= 0 {
                code = Int(table[at])
                continue
            }
            emit(code)
            if next < 4096 {
                table[at] = Int16(next)
                used.append(at)
                if next == 1 << size { size += 1 }
                next += 1
            } else {
                emit(256)
                for u in used { table[u] = -1 }
                used = []
                (size, next) = (9, 258)
            }
            code = Int(n)
        }
        emit(code)
        emit(257)
        if held > 0 { out.append(UInt8(hold & 255)) }
        bytes.append(8)
        var at = 0
        while at < out.count {
            let n = min(255, out.count - at)
            bytes.append(UInt8(n))
            bytes += out[at..<(at + n)]
            at += n
        }
        bytes.append(0)
    }
}

/// The 255 colors that suit some pictures best: all colors are in one box, and the box that is worst off is cut in two, again and again.
private struct Colors {
    private(set) var palette: [UInt32] = []
    private var numbers: [UInt8]

    /// Six bits of each.
    private static func cell(_ c: UInt32) -> Int { Int(c >> 18 & 63) << 12 | Int(c >> 10 & 63) << 6 | Int(c >> 2 & 63) }
    private static func part(_ cell: Int, _ axis: Int) -> Int { cell >> (12 - axis * 6) & 63 }
    func number(_ c: UInt32) -> Int { Int(numbers[Self.cell(c)]) }

    init(_ pictures: [Picture]) {
        var counts = [Int](repeating: 0, count: 1 << 18)
        for p in pictures { for c in p.pixels { counts[Self.cell(c)] += 1 } }
        numbers = [UInt8](repeating: 0, count: 1 << 18)

        struct Box { var cells: [Int], axis = 0, error = 0.0, middle = 0.0 }
        func box(_ cells: [Int]) -> Box {
            var b = Box(cells: cells)
            for axis in 0..<3 {
                var n = 0.0, sum = 0.0, squares = 0.0
                for c in cells {
                    // Rare colors count for more than their share, or small bright things would lose theirs.
                    let w = Double(counts[c]).squareRoot(), v = Double(Self.part(c, axis))
                    n += w
                    sum += w * v
                    squares += w * v * v
                }
                let error = squares - sum * sum / n
                if error > b.error { (b.axis, b.error, b.middle) = (axis, error, sum / n) }
            }
            return b
        }
        var boxes = [box(counts.indices.filter { counts[$0] > 0 })]
        while boxes.count < 255, let k = boxes.indices.max(by: { boxes[$0].error < boxes[$1].error }), boxes[k].error > 0 {
            let b = boxes[k]
            boxes[k] = box(b.cells.filter { Double(Self.part($0, b.axis)) <= b.middle })
            boxes.append(box(b.cells.filter { Double(Self.part($0, b.axis)) > b.middle }))
        }
        for (k, b) in boxes.enumerated() {
            var n = 0, sum = [0, 0, 0]
            for c in b.cells {
                numbers[c] = UInt8(k)
                n += counts[c]
                for axis in 0..<3 { sum[axis] += counts[c] * Self.part(c, axis) }
            }
            let c = sum.map { UInt32(($0 * 255 / 63 + n / 2) / max(1, n)) }
            palette.append(c[0] << 16 | c[1] << 8 | c[2])
        }
    }
}
