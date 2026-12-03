/// The player, villagers and monsters. Their feet are at the origin of the mesh's pose and they look along z. They are about
/// as tall and wide as in the pixel art, so that what looks like a hit is one.
extension Mesh {
    struct Outfit {
        /// Light and dark.
        var robe: (Paint, Paint), scarf: Paint, hair: Paint
        var skin = Paint("F")
        var hood: Paint?
        var legs = Paint("d")
        var size: Float = 1
        /// A robe reaches the ground, and a coat shows the legs.
        var long = false
    }

    /// How the parts of somebody are held.
    struct Stance {
        var step: Float = 0
        /// How far arms are lifted forward, left and right, and the look to one side.
        var arms: (Float, Float) = (0, 0)
        var look: Float = 0, nod: Float = 0
        var blink = false
    }

    mutating func person(_ o: Outfit, _ s: Stance) {
        let whole = pose
        pose = pose.scaled(o.size)
        let swing = sin(s.step) * 0.75, bob = abs(cos(s.step)) * 0.7
        if !o.long {
            for side in [Float(-1), 1] {
                let was = pose
                pose = pose.moved(side * 1.9, 4, 0).pitched(-swing * side)
                post(0, 0, from: -3.4, to: 0.6, 1.2, 1.4, sides: 8, o.legs)
                blob(V3(0, -3.1, 0.5), V3(1.4, 1.1, 2), [o.legs * 0.75, o.legs * 0.85], lumps: 0, detail: 2)
                pose = was
            }
        }
        pose = pose.moved(0, bob, 0)
        let hem: Float = o.long ? 0.2 : 2.8
        post(0, 0, from: hem, to: 6, 4.6, 3.7, sides: 12, o.robe.1)
        post(0, 0, from: 6, to: 9, 3.7, 3.3, sides: 12, o.robe.0)
        post(0, 0, from: 9, to: 11, 3.3, 2.2, sides: 12, o.robe.0)
        post(0, 0, from: 5.3, to: 6.5, 3.95, 3.85, sides: 12, Paint("d"))
        block(V3(0, 5.9, 3.7), V3(0.8, 0.8, 0.5), Paint("y"))
        for (side, lift) in [(Float(-1), s.arms.0), (1, s.arms.1)] {
            let was = pose
            pose = pose.moved(side * 2.9, 10, 0).rolled(side * -0.35 * (1 - abs(lift) * 0.3)).pitched(-lift + swing * side * 0.8)
            // Lifted arms point forward, and up beyond that.
            post(0, 0, from: -5, to: 0.6, 1.5, 1.2, sides: 8, o.robe.0)
            blob(V3(0, -5.5, 0), 1.25, [o.skin * 0.93, o.skin], lumps: 0, detail: 2)
            pose = was
        }
        post(0, 0, from: 10, to: 11.8, 3.5, 2.8, sides: 12, o.scarf, top: o.scarf)
        // The head is large, as it is in the pixel art.
        pose = pose.moved(0, 15, 0).turned(s.look).pitched(s.nod)
        blob(V3(0, 0, 0), V3(3.9, 4, 3.7), [o.skin * 0.93, o.skin], seed: 2, lumps: 0.02)
        for x in [Float(-1.5), 1.5] {
            blob(V3(x, s.blink ? -0.5 : -0.2, 3.5), V3(0.6, s.blink ? 0.2 : 1.1, 0.4), [Paint("K")], lumps: 0, detail: 2)
        }
        if let hood = o.hood {
            let ramp = [o.robe.1, hood, hood * 1.1]
            // Open in front: a shell around the back of the head, with a rim.
            blob(V3(0, 0.9, -1.1), V3(4.9, 4.9, 4.4), ramp, seed: 5, lumps: 0.03)
            post(0, -2.4, from: 4, to: 8, 2.6, 0.3, sides: 9, hood)
            for k in 0..<14 {
                let a = -2.05 + Float(k) / 14 * 4.1, b = a + 4.1 / 14
                let p = V3(sin(a) * 4.5, cos(a) * 4.6 + 0.4, 2.1), q = V3(sin(b) * 4.5, cos(b) * 4.6 + 0.4, 2.1)
                beam(p, q, 0.85, 0.85, sides: 5, hood * 1.06)
            }
        } else {
            blob(V3(0, 1.4, -0.9), V3(4.3, 3.7, 3.9), [o.hair * 0.85, o.hair], seed: 5, lumps: 0.06)
        }
        pose = whole
    }

    // MARK: - Villagers

    mutating func villager(_ n: NPC, look: Float, tick: Float, blink: Bool) {
        let breath = sin(tick * 0.03 + Float(n.role.rawValue)) * 0.04
        var s = Stance(arms: (0.1 + breath, 0.1 + breath), look: look, blink: blink)
        switch n.role {
        case .elder:
            s.arms.1 = 0.7
            person(Outfit(robe: (Paint("v"), Paint("p")), scarf: Paint("V"), hair: Paint("S"), long: true), s)
            blob(V3(0, 11.2, 3), V3(2.7, 3.6, 1.6), Paint.ramp("sSW"), seed: 8, lumps: 0.08, detail: 2)
            // A staff with a small light.
            beam(V3(5.2, 0, 4), V3(5.2, 19, 4), 0.7, 0.6, Paint("b"))
            glow = 0.9
            blob(V3(5.2, 20.5, 4), 1.7, Paint.ramp("yY"), seed: 1, lumps: 0.1, detail: 2)
            glow = 0
        case .smith:
            s.arms.1 = 0.35 + sin(tick * 0.05) * 0.12
            person(Outfit(robe: (Paint("F"), Paint("B")), scarf: Paint("o"), hair: Paint("o"), legs: Paint("n"), size: 1.08), s)
            box(V3(-3.2, 2.6, 2.4), V3(3.2, 9.8, 4.9), Paint("B"), top: Paint("t"))
            blob(V3(0, 12.6, 3.1), V3(3.1, 2.8, 1.7), Paint.ramp("roO"), seed: 8, lumps: 0.08, detail: 2)
            block(V3(5.1, 5.5, 4), V3(0.6, 0.6, 4), Paint("t"))
            block(V3(5.1, 5.5, 8), V3(1.5, 2.4, 1.6), Paint("N"))
        case .baker:
            person(Outfit(robe: (Paint("R"), Paint("r")), scarf: Paint("W"), hair: Paint("b")), s)
            box(V3(-2.7, 2.4, 2.6), V3(2.7, 10, 4.9), Paint("W"))
            post(0, -0.4, from: 17.6, to: 20, 3.6, 3.8, sides: 12, Paint("W"))
            blob(V3(0, 21, -0.4), V3(4.7, 2.5, 4.5), Paint.ramp("SWW"), seed: 4, lumps: 0.1)
        case .child:
            s.step = sin(tick * 0.045) > 0.72 ? tick * 0.3 : 0
            person(Outfit(robe: (Paint("H"), Paint("U")), scarf: Paint("l"), hair: Paint("t"), legs: Paint("U"), size: 0.76), s)
        case .trader:
            let c = Paint.ramp(["hGHo", "roPO", "qMQO", "Xxxr"][n.land.rawValue])
            person(Outfit(robe: (c[0], c[1]), scarf: n.land == .snow ? Paint("R") : c[3], hair: c[1], hood: c[0], long: true), s)
            // A pack full of bottles.
            box(V3(-3.4, 4, -6.4), V3(3.4, 11, -2.6), Paint("B"), top: Paint("b"))
            for (k, p) in Paint.ramp("RvC").enumerated() { post(-2.2 + Float(k) * 2.2, -4.6, from: 11, to: 13.6, 0.9, 0.7, sides: 8, p) }
        }
    }

    // MARK: - Monsters

    private static let slimes = ["hwHl", "oOyY", "pvvV", "xXZW"]

    /// `stretch` is above 1 in the air and below it when it lands.
    mutating func slime(_ b: Biome, stretch: Float) {
        let was = pose
        pose = pose.scaled(1 / stretch.squareRoot(), stretch, 1 / stretch.squareRoot())
        blob(V3(0, 4.6, 0), V3(7.6, 5.9, 6.8), Paint.ramp(Self.slimes[b.rawValue]), seed: 1, lumps: 0.04, detail: 4)
        for x in [Float(-2.4), 2.4] {
            blob(V3(x, 5.4, 6.1), V3(1.15, 1.6, 0.9), [Paint("K")], lumps: 0, detail: 2)
            blob(V3(x - 0.3, 6.1, 6.9), V3(0.45, 0.45, 0.3), [Paint("W")], lumps: 0, detail: 1)
        }
        blob(V3(-3, 9, 2.6), V3(1.5, 0.7, 1.1), [Paint("W")], lumps: 0, detail: 2)
        pose = was
    }

    mutating func bat(flap: Float, dive: Bool) {
        let fur = Paint.ramp("kpv")
        blob(V3(0, 8, 0), V3(3.6, 3.7, 3.4), fur, seed: 2, lumps: 0.1)
        for s in [Float(-1), 1] {
            post(s * 2, 0.4, from: 10.4, to: 14.4, 1.2, 0.1, sides: 4, Paint("p"))
            glow = 1
            blob(V3(s * 1.4, 8.8, 3.1), V3(0.8, 0.75, 0.5), [Paint("y")], lumps: 0, detail: 2)
            glow = 0
            post(s * 0.8, 3, from: 6.6, to: 5.2, 0.4, 0.1, sides: 3, Paint("W"))
            let a = dive ? -0.5 : flap
            let joint = V3(s * (3 + cos(a) * 5.5), 9 + sin(a) * 5.5, -0.5), tip = V3(s * (3 + cos(a) * 5.5 + cos(a * 1.8) * 6), 9 + sin(a) * 5.5 + sin(a * 1.8) * 5, -2.5)
            let root = V3(s * 2.4, 9.4, 0), low = V3(s * 2.6, 6.2, -2.4), mid = V3(joint.x, joint.y - 4.4, -4)
            triangle(root, joint, low, Paint("v"))
            triangle(low, joint, mid, Paint("p"))
            triangle(joint, tip, mid, Paint("v"))
            beam(root, joint, 0.6, 0.5, sides: 3, Paint("k"))
            beam(joint, tip, 0.5, 0.2, sides: 3, Paint("k"))
        }
    }

    /// A hood with nothing in it but two eyes.
    mutating func husk(walk: Float, casting: Float) {
        let cloth = Paint.ramp("dbB"), n = 14
        // A torn hem.
        for k in 0..<n {
            let a = Float(k) / Float(n) * 2 * .pi, b = Float(k + 1) / Float(n) * 2 * .pi, drag = sin(walk + Float(k)) * 0.7
            let p = V3(sin(a) * 4.8, 3, cos(a) * 4.4), q = V3(sin(b) * 4.8, 3, cos(b) * 4.4)
            triangle(p, q, V3((p.x + q.x) * 0.55, k % 2 == 0 ? 0 : 0.9, (p.z + q.z) * 0.55 + drag), cloth[k % 2])
        }
        post(0, 0, from: 3, to: 12, 4.8, 3, sides: n, cloth[1])
        blob(V3(0, 13.6, -0.5), V3(4.8, 4.9, 4.5), cloth, seed: 3, lumps: 0.07)
        post(0, -2.6, from: 16, to: 19.5, 2, 0.2, sides: 8, cloth[1])
        blob(V3(0, 13.2, 1.5), V3(3.4, 3.6, 3), [Paint("K")], seed: 1, lumps: 0)
        glow = 1
        for x in [Float(-1.4), 1.4] { blob(V3(x, 13.7, 4.3), V3(0.85, 0.95, 0.35), [Paint(casting > 0.5 ? "Y" : "O")], lumps: 0, detail: 2) }
        glow = 0
        for s in [Float(-1), 1] {
            let hand = V3(s * lerp(5, 5.6, casting), lerp(5.5, 18.5, casting), lerp(2.5, 1.5, casting))
            beam(V3(s * 2.8, 10.6, 0), hand, 1.3, 1.6, sides: 8, cloth[2])
            blob(hand + V3(0, casting > 0.5 ? 1.4 : -0.8, 0), 1.2, [Paint("S")], lumps: 0, detail: 2)
        }
        if casting > 0.3 {
            glow = 1
            blob(V3(0, 21, 2), 2.8 * casting, Paint.ramp("oOy"), seed: 2, lumps: 0.2, detail: 2)
            glow = 0
        }
    }

    mutating func golem(walk: Float, coiled: Float, dazed: Bool) {
        let stone = Paint.ramp("nNs"), was = pose
        let lean: Float = coiled * 0.5 + (dazed ? 0.25 : 0)
        for s in [Float(-1), 1] {
            let lift = max(0, sin(walk + (s > 0 ? 0 : .pi))) * 1.6
            block(V3(s * 4, 2.2 + lift, sin(walk + (s > 0 ? .pi : 0)) * 1.2), V3(2.7, 2.7, 3), stone[0], top: stone[1])
        }
        pose = pose.moved(0, 4.5 + cos(walk * 2) * 0.3 - coiled, 0).pitched(lean)
        blob(V3(0, 6.2, 0), V3(8.2, 6.8, 6.4), stone, seed: 11, lumps: 0.13)
        box(V3(-4.6, 10, -4), V3(4.6, 16.5, 4.2), stone[1], top: stone[2], taper: 0.9)
        box(V3(-4.4, 14, 3.4), V3(4.4, 15.6, 5), stone[0])
        glow = dazed ? 0.3 : 1
        for x in [Float(-2), 2] { block(V3(x, 12.8, 4.1), V3(1, 1, 0.5), Paint(coiled > 0.2 ? "O" : "C")) }
        // A crack with something alive in it.
        block(V3(0, 5.4, 6.2), V3(0.6, 2.6, 0.6), Paint(coiled > 0.2 ? "O" : "C"))
        glow = 0
        for s in [Float(-1), 1] {
            let swing = sin(walk + (s > 0 ? 0 : .pi)) * 2 - coiled * 4
            blob(V3(s * 9.4, 9, swing * 0.4), V3(3.3, 3.4, 3.3), stone, seed: 5, lumps: 0.15, detail: 2)
            box(V3(s * 10.4 - 2.6, -2.6, swing - 2.6), V3(s * 10.4 + 2.6, 5.6, swing + 2.8), stone[1], top: stone[2], taper: 0.5)
        }
        blob(V3(-3, 11.8, -2.4), V3(3.4, 1.6, 2.8), Paint.ramp("hw"), seed: 1, lumps: 0.2, detail: 2)
        pose = was
    }

    /// The Hollow King: a crown, a hood full of nothing, and a lot of robe. `burning` runs from 0 to 1 as the sun inside him
    /// breaks out.
    mutating func king(tick: Float, rage: Float, burning: Float = 0) {
        let light = burning * burning
        func cloth(_ c: Character) -> Paint { Paint(c).mixed(Paint("Y"), light) }
        let n = 18
        glow = light
        // Ragged strips trail below him, since he never touches the ground.
        for k in 0..<n {
            let a = Float(k) / Float(n) * 2 * .pi, b = Float(k + 1) / Float(n) * 2 * .pi, sway = sin(tick * 0.06 + Float(k) * 1.3) * 1.6
            let p = V3(sin(a) * 8, 11, cos(a) * 7), q = V3(sin(b) * 8, 11, cos(b) * 7)
            let low: Float = k % 2 == 0 ? 0 : 3.5
            quad(p, q, V3(q.x * 0.9 + sway * 0.5, low + 3.5, q.z * 0.9), V3(p.x * 0.9 + sway * 0.5, low + 3.5, p.z * 0.9), cloth(k % 3 == 0 ? "v" : "p"))
            triangle(V3(p.x * 0.9 + sway * 0.5, low + 3.5, p.z * 0.9), V3(q.x * 0.9 + sway * 0.5, low + 3.5, q.z * 0.9), V3((p.x + q.x) * 0.42 + sway, low, (p.z + q.z) * 0.42), cloth("p"))
        }
        post(0, 0, from: 11, to: 21, 8, 9.5, sides: n, cloth("p"))
        post(0, 0, from: 21, to: 26, 9.5, 5, sides: n, cloth("v"))
        for k in 0..<3 { box(V3(-5 + Float(k) * 4, 10, 6.4), V3(-3 + Float(k) * 4, 21, 9.6), cloth(k == 1 ? "V" : "v")) }
        block(V3(0, 22, 8.4), V3(1.6, 1.6, 0.8), cloth("y"))
        for s in [Float(-1), 1] {
            let lift = rage * 9 + sin(tick * 0.04 + s) * 1.2
            blob(V3(s * 9.5, 22, 0), V3(5.4, 4.6, 5), [cloth("p"), cloth("v"), cloth("V")], seed: 7, lumps: 0.12)
            let hand = V3(s * 14.5, 11 + lift, 5)
            beam(V3(s * 10.5, 20, 0), hand, 3, 3.9, sides: 9, cloth("v"))
            for f in 0..<3 {
                let root = hand + V3(Float(f - 1) * 1.6, -1, 1)
                beam(root, root + V3(Float(f - 1) * 1.1, -4.5 + rage * 5, 2.4), 0.8, 0.3, sides: 4, cloth("S"))
            }
        }
        blob(V3(0, 29, -0.8), V3(7.6, 7.4, 7), [cloth("k"), cloth("p"), cloth("p")], seed: 4, lumps: 0.05)
        blob(V3(0, 28.4, 2.6), V3(5.6, 5.6, 4.6), [cloth("K")], seed: 1, lumps: 0)
        glow = 1
        for x in [Float(-2.4), 2.4] {
            blob(V3(x, 29.4, 6.9), V3(1.5, 1.7, 0.7), [cloth("V")], lumps: 0, detail: 2)
            blob(V3(x, 29.4, 7.5), V3(0.8, 0.95, 0.35), [Paint("W")], lumps: 0, detail: 2)
        }
        glow = max(light, 0.35)
        post(0, -0.6, from: 33.5, to: 36.5, 6.8, 7.2, sides: 16, cloth("O"), top: cloth("K"))
        for k in 0..<5 {
            let a = Float(k) / 5 * 2 * .pi, x = sin(a) * 6.6, z = cos(a) * 6.6 - 0.6
            post(x, z, from: 36, to: k == 0 ? 43 : 41, 1.8, 0.1, sides: 4, cloth("y"))
        }
        block(V3(0, 35, 6.5), V3(1.1, 1.1, 0.7), cloth("P"))
        glow = 0
    }
}
