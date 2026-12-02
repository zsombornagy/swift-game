/// Minimal 24-bit BMP writer, for headless screenshots.
public func encodeBMP(_ pixels: [UInt32], width: Int, height: Int) -> [UInt8] {
    let stride = (width * 3 + 3) & ~3, size = stride * height
    var d: [UInt8] = []
    d.reserveCapacity(54 + size)
    func u16(_ v: Int) { d.append(UInt8(v & 255)); d.append(UInt8(v >> 8 & 255)) }
    func u32(_ v: Int) { u16(v & 0xFFFF); u16(v >> 16 & 0xFFFF) }
    d.append(contentsOf: [0x42, 0x4D])
    u32(54 + size); u32(0); u32(54)
    u32(40); u32(width); u32(height); u16(1); u16(24); u32(0); u32(size); u32(2835); u32(2835); u32(0); u32(0)
    for y in (0..<height).reversed() {
        for x in 0..<width {
            let c = pixels[y * width + x]
            d.append(UInt8(c & 255)); d.append(UInt8(c >> 8 & 255)); d.append(UInt8(c >> 16 & 255))
        }
        for _ in 0..<(stride - width * 3) { d.append(0) }
    }
    return d
}
