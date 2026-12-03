#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(CWindows)
import CWindows
#elseif canImport(WASILibc)
import WASILibc
#endif

// The only things the game needs from outside the standard library. Going
// straight to libm keeps Foundation out of the WebAssembly download.
func sin(_ x: Float) -> Float { sinf(x) }
func cos(_ x: Float) -> Float { cosf(x) }
func atan2(_ y: Float, _ x: Float) -> Float { atan2f(y, x) }
func pow(_ x: Float, _ y: Float) -> Float { powf(x, y) }

public struct Vec2: Equatable, Sendable {
    public var x: Float
    public var y: Float

    public init(_ x: Float, _ y: Float) { self.x = x; self.y = y }
    public init(angle: Float, length: Float = 1) {
        self.init(cos(angle) * length, sin(angle) * length)
    }

    public static let zero = Vec2(0, 0)

    public var length: Float { (x * x + y * y).squareRoot() }
    public var angle: Float { atan2(y, x) }
    public var normalized: Vec2 {
        let l = length
        return l > 0.0001 ? Vec2(x / l, y / l) : .zero
    }
    public var perpendicular: Vec2 { Vec2(-y, x) }
    public func distance(to o: Vec2) -> Float { (o - self).length }

    public static func + (a: Vec2, b: Vec2) -> Vec2 { Vec2(a.x + b.x, a.y + b.y) }
    public static func - (a: Vec2, b: Vec2) -> Vec2 { Vec2(a.x - b.x, a.y - b.y) }
    public static func * (a: Vec2, s: Float) -> Vec2 { Vec2(a.x * s, a.y * s) }
    public static func += (a: inout Vec2, b: Vec2) { a = a + b }
    public static func -= (a: inout Vec2, b: Vec2) { a = a - b }
    public static func *= (a: inout Vec2, s: Float) { a = a * s }
}

@inline(__always) func lerp(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }

@inline(__always) func clamp<T: Comparable>(_ v: T, _ lo: T, _ hi: T) -> T { min(max(v, lo), hi) }

func smoothstep(_ lo: Float, _ hi: Float, _ v: Float) -> Float {
    let t = clamp((v - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)
}

/// Signed shortest difference between two angles.
func angleDelta(_ a: Float, _ b: Float) -> Float {
    var d = (a - b).truncatingRemainder(dividingBy: 2 * .pi)
    if d > .pi { d -= 2 * .pi }
    if d < -.pi { d += 2 * .pi }
    return d
}

/// SplitMix64. Every random decision in the game goes through one of these,
/// which is what makes a (seed, input) pair fully reproducible.
public struct RNG: Sendable {
    private var state: UInt64
    public init(seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    /// Uniform in 0..<1.
    public mutating func unit() -> Float { Float(next() >> 40) / Float(1 << 24) }
    public mutating func range(_ lo: Float, _ hi: Float) -> Float { lo + (hi - lo) * unit() }
    public mutating func int(_ r: Range<Int>) -> Int {
        r.lowerBound + Int(next() % UInt64(r.count))
    }
    public mutating func chance(_ p: Float) -> Bool { unit() < p }
}

/// Hash-based value noise: no tables, random access, deterministic per seed.
struct Noise: Sendable {
    let seed: UInt32
    init(seed: UInt64) { self.seed = UInt32(truncatingIfNeeded: seed ^ (seed >> 32)) }

    @inline(__always) func hash(_ x: Int, _ y: Int) -> UInt32 {
        var h = seed &+ UInt32(truncatingIfNeeded: x) &* 0x27D4_EB2D
        h ^= UInt32(truncatingIfNeeded: y) &* 0x1656_67B1
        h = (h ^ (h >> 15)) &* 0x85EB_CA77
        h = (h ^ (h >> 13)) &* 0xC2B2_AE3D
        return h ^ (h >> 16)
    }
    @inline(__always) func cell(_ x: Int, _ y: Int) -> Float { Float(hash(x, y) >> 8) / Float(1 << 24) }

    func value(_ x: Float, _ y: Float) -> Float {
        let fx = x.rounded(.down), fy = y.rounded(.down)
        let ix = Int(fx), iy = Int(fy)
        var tx = x - fx, ty = y - fy
        tx = tx * tx * (3 - 2 * tx)
        ty = ty * ty * (3 - 2 * ty)
        return lerp(lerp(cell(ix, iy), cell(ix + 1, iy), tx),
                    lerp(cell(ix, iy + 1), cell(ix + 1, iy + 1), tx), ty)
    }
    func fbm(_ x: Float, _ y: Float, octaves: Int = 3) -> Float {
        var sum: Float = 0, amp: Float = 0.5, total: Float = 0, f: Float = 1
        for o in 0..<octaves {
            sum += value(x * f + Float(o) * 17.3, y * f - Float(o) * 9.1) * amp
            total += amp
            amp *= 0.5
            f *= 2
        }
        return sum / total
    }
}
