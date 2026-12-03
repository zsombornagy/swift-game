/// The houses of the village and the traders' huts, one for every `HouseKind`.
///
/// The middle of the front wall's foot is at the origin. A house covers four tiles by two, so it reaches from -32 to 32 and
/// back to -32, and it looks toward the viewer. Windows are where `House.lights` says.
extension Mesh {
    mutating func house(_ kind: HouseKind) {
        switch kind {
        case .elderHall: elderHall()
        case .smithy: smithy()
        case .bakery: bakery()
        case .cottage: cottage()
        case .barn: barn()
        case .meadowHut: hut(.meadow)
        case .autumnHut: hut(.autumn)
        case .fenHut: hut(.fen)
        case .snowHut: hut(.snow)
        }
    }

    /// Where smoke comes out, if it does.
    static func chimney(_ kind: HouseKind) -> V3? {
        switch kind {
        case .smithy: V3(-18, 66, -12)
        case .bakery: V3(23, 60, -10)
        case .cottage: V3(-18, 58, -22)
        case .meadowHut, .autumnHut, .fenHut, .snowHut: V3(17, 56, -20)
        case .elderHall, .barn: nil
        }
    }

    // MARK: - Parts

    private mutating func walls(_ x0: Float, _ x1: Float, _ high: Float, _ paint: Paint, timber: Paint? = nil, plinth: Paint = Paint("N")) {
        box(V3(x0, -2, -30), V3(x1, high, 0), paint)
        box(V3(x0 - 1, -3, -31), V3(x1 + 1, 4, 1), plinth, top: Paint("s"))
        guard let timber else { return }
        for x in [x0, x1 - 2.6] { for z in [Float(-30.4), -2.2] { box(V3(x - 0.5, 3, z), V3(x + 3.1, high + 0.1, z + 2.8), timber) } }
        box(V3(x0 - 0.5, high - 3, -0.4), V3(x1 + 0.5, high + 0.2, 0.75), timber)
    }

    /// Along x, with the ridge in the middle. Courses of shingles, each a little further out than the one above.
    private mutating func roof(_ x0: Float, _ x1: Float, eaves: Float, ridge: Float, _ ramp: [Paint], front: Float = 5, hip: Float = 0, courses: Int = 7, gable: Paint? = nil) {
        let mid: Float = -15, reach: Float = mid * -1 + front
        if let gable { prism([V3(-30, eaves, 0), V3(0, eaves, 0), V3(mid, ridge - 2, 0)], turnedFrom: x0 + 5, to: x1 - 5, gable) }
        for side in [Float(1), -1] {
            for k in 0..<courses {
                let t0 = Float(k) / Float(courses), t1 = Float(k + 1) / Float(courses)
                let zLow = mid + side * reach * (1 - t0), zHigh = mid + side * reach * (1 - t1)
                let yLow = lerp(eaves - 3, ridge, t0), yHigh = lerp(eaves - 3, ridge, t1) + 0.8
                let a0 = x0 + hip * t0, b0 = x1 - hip * t0, a1 = x0 + hip * t1, b1 = x1 - hip * t1
                // Tiles differ from one to the next.
                let parts = 11
                for j in 0...parts {
                    // Every other course is half a tile further along.
                    let shift: Float = k % 2 == 0 ? 0 : 0.5
                    let u = max(0, (Float(j) - shift) / Float(parts)), v = min(1, (Float(j) + 1 - shift) / Float(parts))
                    if v - u < 0.001 { continue }
                    let plain = ramp[1], h = Mesh.scatter(k * 13 + j, Int(side) + 3) % 6
                    let paint = h == 0 ? plain.mixed(ramp[2], 0.75) : h < 3 ? plain.mixed(ramp[0], 0.45) : plain
                    let p = V3(lerp(a0, b0, u), yLow, zLow), q = V3(lerp(a0, b0, v), yLow, zLow)
                    quad(p, q, V3(lerp(a1, b1, v), yHigh, zHigh), V3(lerp(a1, b1, u), yHigh, zHigh), paint)
                    // Up to the top of the course below, or low light gets through and draws stripes on the ground.
                    let up = V3(0, k == 0 ? 0 : 0.8, 0)
                    quad(p - V3(0, 1.8, 0), q - V3(0, 1.8, 0), q + up, p + up, ramp[0])
                }
                if hip == 0 {
                    // Deep enough that no light gets in between the courses.
                    for x in [x0, x1] { quad(V3(x, yLow, zLow), V3(x, yHigh, zHigh), V3(x, yHigh - 4.2, zHigh), V3(x, yLow - 4.2, zLow), ramp[0]) }
                }
            }
        }
        if hip > 0 {
            for (a, b) in [(x0, x0 + hip), (x1, x1 - hip)] { triangle(V3(a, eaves - 3, mid - reach), V3(a, eaves - 3, mid + reach), V3(b, ridge, mid), ramp[0].mixed(ramp[1], 0.5)) }
        }
        box(V3(x0 + hip - 0.6, ridge - 1, mid - 1.4), V3(x1 - hip + 0.6, ridge + 1.4, mid + 1.4), ramp[0], top: ramp[2])
    }

    private mutating func door(_ x: Float, _ w: Float = 11, _ h: Float = 19, _ paint: Paint = Paint("b")) {
        box(V3(x - w / 2 - 1.2, 0, 0), V3(x + w / 2 + 1.2, h + 1.4, 1.2), Paint("d"))
        for k in 0..<3 {
            let a = x - w / 2 + Float(k) * w / 3
            box(V3(a + 0.2, 0.5, 0.8), V3(a + w / 3 - 0.2, h, 1.9), paint)
        }
        block(V3(x + w / 2 - 2, h * 0.5, 2.2), V3(0.7, 0.7, 0.6), Paint("y"))
        box(V3(x - w / 2 - 2, -2, 0), V3(x + w / 2 + 2, 1.15, 4.5), Paint("N"), top: Paint("s"))
    }

    private mutating func window(_ x: Float, _ y: Float, _ w: Float = 9, _ h: Float = 8, z: Float = 0) {
        box(V3(x - w / 2 - 1, y - 1, z), V3(x + w / 2 + 1, y + h + 1, z + 1), Paint("d"))
        glow = 1
        box(V3(x - w / 2, y, z + 0.2), V3(x + w / 2, y + h, z + 1.3), Paint("y"))
        glow = 0
        box(V3(x - 0.5, y, z + 0.5), V3(x + 0.5, y + h, z + 1.8), Paint("d"))
        box(V3(x - w / 2, y + h / 2 - 0.5, z + 0.5), V3(x + w / 2, y + h / 2 + 0.5, z + 1.8), Paint("d"))
        box(V3(x - w / 2 - 1.6, y - 2, z), V3(x + w / 2 + 1.6, y - 0.8, z + 2.2), Paint("B"))
    }

    private mutating func flowerBox(_ x: Float, _ y: Float) {
        box(V3(x - 5.5, y - 3, 0.8), V3(x + 5.5, y, 3.8), Paint("d"), top: Paint("B"))
        for k in 0..<5 { block(V3(x - 4 + Float(k) * 2, y + 1, 2.4), V3(0.9, 1.2, 0.9), Paint(["P", "y", "W", "P", "V"][k])) }
    }

    private mutating func chimney(_ x: Float, _ z: Float, _ from: Float, _ to: Float, _ half: Float, _ ramp: String) {
        let c = Paint.ramp(ramp)
        var y = from, k = 0
        while y < to - 0.1 {
            let end = min(to, y + 5), inset: Float = k % 2 == 0 ? 0 : 0.4
            box(V3(x - half + inset, y, z - half + inset), V3(x + half - inset, end, z + half - inset), k % 3 == 1 ? c[2] : c[1])
            y = end
            k += 1
        }
        box(V3(x - half - 1, to, z - half - 1), V3(x + half + 1, to + 2.4, z + half + 1), c[2], top: Paint("K"))
    }

    // MARK: - Buildings

    /// The oldest house: a tall front gable with a stained glass window, and a lantern either side of the door.
    private mutating func elderHall() {
        let purple = Paint.ramp("pvV"), timber = Paint("b")
        walls(-30, 30, 25, Paint("T"), timber: timber)
        roof(-34, 34, eaves: 25, ridge: 49, purple, gable: Paint("t"))
        // The gable stands in front of the roof.
        box(V3(-14, -2, -10), V3(14, 33, 4), Paint("T"))
        prism([V3(-14, 33, 0), V3(14, 33, 0), V3(0, 61, 0)], from: -14, to: 4, Paint("T"))
        for side in [Float(-1), 1] {
            let parts = 9
            for k in 0..<parts {
                let a = Float(k) / Float(parts), b = Float(k + 1) / Float(parts)
                let p = V3(side * lerp(18, 0, a), lerp(27, 64, a), 0), q = V3(side * lerp(18, 0, b), lerp(27, 64, b) + 0.6, 0)
                let front = V3(0, 0, 7), back = V3(0, 0, -15)
                quad(p + front, q + front, q + back, p + back, purple[k % 3 == 1 ? 2 : 1])
                quad(p + front, p + front - V3(0, 2.6, 0), q + front - V3(0, 2.6, 0), q + front, purple[0])
            }
            box(V3(side * 14 - 1.4, 0, 2), V3(side * 14 + 1.4, 33, 5.2), timber)
        }
        box(V3(-15, 32, 3.6), V3(15, 34.5, 5.4), timber)
        // Four colors of glass.
        for (k, c) in ["y", "P", "V", "C"].enumerated() {
            for j in 0..<4 {
                let a = Float(k * 4 + j) / 16 * 2 * .pi, b = a + .pi / 8
                glow = 1
                triangle(V3(0, 44, 5.1), V3(sin(a) * 6, 44 + cos(a) * 6, 5.1), V3(sin(b) * 6, 44 + cos(b) * 6, 5.1), Paint(Character(c)))
                glow = 0
                quad(V3(sin(a) * 6, 44 + cos(a) * 6, 5.4), V3(sin(a) * 7.8, 44 + cos(a) * 7.8, 5.4), V3(sin(b) * 7.8, 44 + cos(b) * 7.8, 5.4), V3(sin(b) * 6, 44 + cos(b) * 6, 5.4), timber)
            }
        }
        box(V3(-6, 43.5, 5), V3(6, 44.5, 5.7), Paint("d"))
        box(V3(-0.5, 38, 5), V3(0.5, 50, 5.7), Paint("d"))
        window(-21.5, 9)
        window(21.5, 9)
        let was = pose
        pose = pose.moved(0, 0, 4)
        door(0, 13, 22)
        for x in [Float(-10), 10] {
            block(V3(x, 20, 1.2), V3(1.4, 0.5, 1.4), Paint("n"))
            glow = 1
            block(V3(x, 17.4, 1.2), V3(1.1, 2, 1.1), Paint("O"))
            glow = 0
        }
        pose = was
    }

    /// Blue slate, a forge chimney, and an open front with an anvil in it.
    private mutating func smithy() {
        let blue = Paint.ramp("uUc").map { $0.mixed(Paint("N"), 0.15) }, stone = Paint.ramp("nNs")
        // Only three walls: the left half is open.
        box(V3(-30, -2, -30), V3(30, 24, -24), stone[1])
        box(V3(-30, -2, -30), V3(-25, 24, 0), stone[1])
        box(V3(3, -2, -30), V3(30, 24, 0), stone[1])
        box(V3(-31, -3, -31), V3(31, 1, 1), stone[0], top: stone[1])
        for k in 0..<16 {
            let h = Mesh.scatter(k, 5), x = 4 + Float(h % 24), y = 2 + Float(h >> 8 & 15) * 1.3 + Float(k) * 0.05
            // They overlap, so each sticks out a little more than the one before.
            box(V3(x, y, -0.4), V3(min(29.5, x + 5), y + 2.8, 0.2 + Float(k) * 0.05), k % 3 == 0 ? stone[0] : stone[2])
        }
        box(V3(-31, 22, -1), V3(31, 25, 1.4), Paint("b"))
        box(V3(-12, 0, -2), V3(-9.4, 23, 0.6), Paint("b"))
        // The forge.
        box(V3(-25, 0, -24), V3(-10, 9, -12), stone[0], top: Paint("K"))
        glow = 1
        box(V3(-23, 9, -22), V3(-12, 10.4, -14), Paint("o"), top: Paint("O"))
        box(V3(-20, 10, -20), V3(-15, 11.6, -16), Paint("y"), top: Paint("Y"))
        glow = 0
        box(V3(-2.5, 0, -11), V3(2.5, 4, -5), Paint("b"), top: Paint("B"))
        box(V3(-5, 4, -10), V3(5, 8, -6), Paint("n"), top: Paint("N"), taper: 0.5)
        roof(-34, 34, eaves: 25, ridge: 44, blue, gable: stone[1])
        chimney(-18, -12, 22, 62, 7, "nNs")
        door(16, 11, 19)
        // Tools on the wall.
        for (x, h) in [(Float(24.5), Float(8)), (27.5, 6)] { box(V3(x, 18 - h, 0.6), V3(x + 1, 19, 1.6), Paint("t")); block(V3(x + 0.5, 18.4, 1.3), V3(1.5, 1, 0.7), Paint("s")) }
    }

    /// Thatch, a striped awning over a counter full of loaves, and an oven at the side.
    private mutating func bakery() {
        walls(-30, 22, 23, Paint("T"), timber: Paint("b"))
        roof(-35, 27, eaves: 24, ridge: 52, Paint.ramp("tTT").map { $0.mixed(Paint("e"), 0.45) }, front: 6, hip: 7, courses: 6)
        box(V3(-27, 0, 0), V3(-1, 8, 6), Paint("B"), top: Paint("t"))
        glow = 0.9
        box(V3(-26, 9, -0.2), V3(-2, 19, 0.5), Paint("y"))
        glow = 0
        for k in 0..<5 { blob(V3(-23 + Float(k) * 4.6, 9.4, 3), V3(2, 1.5, 1.6), Paint.ramp("BtT"), seed: k, lumps: 0.06, detail: 2) }
        for k in 0..<7 {
            let x = -28 + Float(k) * 4
            quad(V3(x, 21, 0.5), V3(x + 4, 21, 0.5), V3(x + 4, 16.4, 9), V3(x, 16.4, 9), Paint(k % 2 == 0 ? "R" : "W"))
            triangle(V3(x, 16.4, 9), V3(x + 4, 16.4, 9), V3(x + 2, 14, 9), Paint(k % 2 == 0 ? "R" : "W"))
        }
        door(10, 11, 19)
        // The oven.
        box(V3(20, -2, -20), V3(32, 15, 1.2), Paint("R"), top: Paint("P"))
        chimney(23, -10, 10.6, 57, 4.4, "rRP")
        box(V3(22.5, 2, 0.6), V3(29.5, 9, 1.5), Paint("K"))
        glow = 1
        box(V3(23.6, 2.4, 1), V3(28.4, 6, 1.8), Paint("O"))
        box(V3(24.8, 2.4, 1.2), V3(27.2, 4.4, 2), Paint("Y"))
        glow = 0
    }

    /// A small red one with a wood store leaning on it, and a kite that has not come down again.
    private mutating func cottage() {
        walls(-28, 12, 21, Paint("T"), timber: Paint("b"))
        roof(-32, 16, eaves: 22, ridge: 44, Paint.ramp("rRP"), gable: Paint("T"))
        chimney(-18, -22, 24, 55, 3.6, "nNs")
        window(-19, 8, 10, 8)
        flowerBox(-19, 7)
        door(1, 11, 18)
        for x in [Float(13), 29] { box(V3(x, -2, -2), V3(x + 2, 15, 0), Paint("b")) }
        box(V3(13, -2, -24), V3(31, 14, -22), Paint("b"))
        quad(V3(12, 20, -24), V3(33, 15, -24), V3(33, 13, 3), V3(12, 18, 3), Paint("U"))
        quad(V3(12, 16.6, 3), V3(33, 11.6, 3), V3(33, 13, 3), V3(12, 18, 3), Paint("u"))
        for row in 0..<4 {
            for k in 0..<4 { beam(V3(16.5 + Float(k) * 3.7 + Float(row % 2) * 0.6, 1.4 + Float(row) * 2.7, -18), V3(16.5 + Float(k) * 3.7 + Float(row % 2) * 0.6, 1.4 + Float(row) * 2.7, -3), 1.5, 1.5, sides: 9, Paint((k + row) % 3 == 0 ? "t" : "B")) }
        }
        let was = pose
        pose = pose.moved(12, 44, -4).rolled(0.5).pitched(-0.6)
        triangle(V3(0, 7, 0), V3(-4.5, 1, 0), V3(0, 1, 0.8), Paint("C"))
        triangle(V3(0, 7, 0), V3(0, 1, 0.8), V3(4.5, 1, 0), Paint("y"))
        triangle(V3(0, -6, 0), V3(0, 1, 0.8), V3(-4.5, 1, 0), Paint("y"))
        triangle(V3(0, -6, 0), V3(4.5, 1, 0), V3(0, 1, 0.8), Paint("P"))
        pose = was
    }

    /// Red boards, white trim, and hay in the loft.
    private mutating func barn() {
        let outline = [V3(-29, 0, 0), V3(29, 0, 0), V3(29, 27, 0), V3(20, 45, 0), V3(0, 57, 0), V3(-20, 45, 0), V3(-29, 27, 0)]
        prism(outline.map { V3($0.x, $0.y - ($0.y == 0 ? 2 : 0), 0) }, from: -30, to: 0, Paint("R"))
        for k in 0..<13 { let x = -27 + Float(k) * 4.4; box(V3(x, 0, -0.2), V3(x + 0.7, 27, 0.5), Paint("r")) }
        // The roof folds over the walls.
        let fold = [V3(32, 23, 0), V3(21.5, 46, 0), V3(0, 59.5, 0), V3(-21.5, 46, 0), V3(-32, 23, 0)]
        let green = Paint.ramp("gGh")
        for k in 0..<4 {
            let a = fold[k], b = fold[k + 1], parts = 4
            for j in 0..<parts {
                let t0 = Float(j) / Float(parts), t1 = Float(j + 1) / Float(parts), z0: Float = -33, z1: Float = 4
                let p = a + (b - a) * t0, q = a + (b - a) * t1
                quad(V3(p.x, p.y, z1), V3(p.x, p.y, z0), V3(q.x, q.y, z0), V3(q.x, q.y, z1), green[(j + k) % 3 == 0 ? 2 : 1])
                quad(V3(p.x, p.y, z1), V3(q.x, q.y, z1), V3(q.x, q.y - 3, z1), V3(p.x, p.y - 3, z1), Paint("S"))
            }
        }
        // Doors with a cross each.
        for s in [Float(-1), 1] {
            let x = s * 8.2
            box(V3(x - 7.6, 0, 0.3), V3(x + 7.6, 20.8, 1.2), Paint("R") * 1.06)
            for y in [Float(0.6), 19.4] { box(V3(x - 7.8, y, 0.8), V3(x + 7.8, y + 1.6, 2), Paint("S")) }
            for dx in [Float(-7.8), 6.2] { box(V3(x + dx, 0.6, 0.8), V3(x + dx + 1.6, 20.9, 1.9), Paint("S")) }
            beam(V3(x - 6.6, 2, 1.5), V3(x + 6.6, 19.6, 1.5), 0.9, 0.9, Paint("S"))
            beam(V3(x - 6.6, 19.6, 1.5), V3(x + 6.6, 2, 1.5), 0.9, 0.9, Paint("S"))
        }
        box(V3(-8.5, 30, 0), V3(8.5, 43.5, 1), Paint("S"))
        box(V3(-7, 31.5, 0.3), V3(7, 42, 1.3), Paint("K"))
        blob(V3(0, 33, 1), V3(6.6, 3.6, 2.4), Paint.ramp("ayY"), seed: 3, lumps: 0.25)
        glow = 1
        block(V3(-21.5, 17, 1.6), V3(1.3, 2, 1.2), Paint("O"))
        glow = 0
        block(V3(-21.5, 19.6, 1.6), V3(1.6, 0.6, 1.5), Paint("n"))
    }

    /// A trader's hut: a shaggy roof in the colors of the land, over a shelf of potions.
    private mutating func hut(_ land: Biome) {
        let roof = Paint.ramp(["GhwHl", "aoOOy", "mMGqQ", "xXXZW"][land.rawValue])
        walls(-26, 26, 20, Paint("B"), timber: Paint("d"))
        for k in 0..<9 { box(V3(-25 + Float(k) * 5.8, 4, -0.1), V3(-24.3 + Float(k) * 5.8, 19.5, 0.5), Paint("b")) }
        // High and short in front, or it would hide the shelf from above.
        blob(V3(0, 26, -16), V3(37, 20, 21), roof, seed: land.rawValue + 4, lumps: 0.05, detail: 4)
        // Straw hangs over the edge.
        let n = 64
        for k in 0..<n {
            let a = Float(k) / Float(n) * 2 * .pi, b = a + 0.12, long: Float = 2 + Float(Mesh.scatter(k, 3) % 3)
            func rim(_ t: Float, _ y: Float, _ r: Float) -> V3 { V3(sin(t) * 36 * r, y, -16 + cos(t) * 20.5 * r) }
            triangle(rim(a, 27, 0.99), rim(b, 27, 0.99), rim(a + 0.06, 26 - long, 1.03), roof[k % 3])
        }
        chimney(17, -20, 30, 53, 3.6, "zDs")
        glow = 0.95
        box(V3(-19, 9, 0), V3(-1, 18, 0.8), Paint("y"))
        glow = 0
        box(V3(-21, 6.5, 0), V3(1, 8.5, 4), Paint("t"))
        for (k, c) in ["R", "h", "v", "c"].enumerated() {
            let x = -17 + Float(k) * 4.4
            post(x, 2, from: 8.5, to: 12, 1.6, 1.4, sides: 9, Paint(Character(c)))
            post(x, 2, from: 12, to: 14, 0.6, 0.6, sides: 8, Paint("S"))
        }
        door(13, 11, 17)
        glow = 1
        block(V3(3.5, 14, 1.6), V3(1.2, 1.8, 1.1), Paint(land == .snow ? "C" : land == .fen ? "l" : "O"))
        glow = 0
        if land == .autumn || land == .fen {
            for (x, y, z) in [(Float(-14), Float(38), Float(0)), (-3, 43, -2), (16, 35, 1)] {
                let was = pose
                pose = pose.moved(x, y - 1, z)
                mushrooms(Paint("R"), Int(x) + 40)
                pose = was
            }
        }
    }
}
