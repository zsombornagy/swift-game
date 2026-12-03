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
        let hem: Float = o.long ? 0.2 : 2.6, flow = sin(s.step) * 0.5
        // A dark inside, and cloth in layers over it.
        post(0, 0, from: hem + 1, to: 7, 3.9, 3, sides: 9, o.robe.1 * 0.6)
        post(0, 0, from: 6, to: 11, 3.2, 2.2, sides: 9, o.robe.0 * 0.75)
        drape(at: 7, 2.9, down: 7 - hem, flare: 2.0, count: 11, [o.robe.1, o.robe.1 * 0.86, o.robe.1 * 1.12], sway: flow, seed: 3)
        post(0, 0, from: 5.9, to: 6.9, 3.6, 3.5, sides: 10, Paint("d"))
        block(V3(0, 6.4, 3.4), V3(0.7, 0.7, 0.5), Paint("y"))
        for (side, lift) in [(Float(-1), s.arms.0), (1, s.arms.1)] {
            let was = pose
            pose = pose.moved(side * 2.9, 10, 0).rolled(side * -0.35 * (1 - abs(lift) * 0.3)).pitched(-lift + swing * side * 0.8)
            // Lifted arms point forward, and up beyond that.
            post(0, 0, from: -4.6, to: 0.6, 1.25, 1.1, sides: 7, o.robe.0 * 0.9)
            drape(at: -2.4, 1.0, down: 2.6, flare: 0.9, count: 6, [o.robe.0, o.robe.1], sway: 0, seed: 4)
            blob(V3(0, -5.5, 0), 1.15, [o.skin * 0.93, o.skin], lumps: 0, detail: 2)
            pose = was
        }
        // Over the shoulders.
        drape(at: 11.3, 1.9, down: 4.1, flare: 2.5, count: 10, [o.robe.0, o.robe.0 * 0.88, o.robe.0 * 1.12], sway: flow * 0.5, seed: 5)
        drape(at: 12, 1.9, down: 2.0, flare: 1.7, count: 9, [o.scarf, o.scarf * 0.86], sway: 0, seed: 6)
        // The head is large, as it is in the pixel art.
        pose = pose.moved(0, 15, 0).turned(s.look).pitched(s.nod)
        blob(V3(0, 0, 0), V3(3.6, 3.8, 3.5), [o.skin * 0.90, o.skin], seed: 2, lumps: 0.02)
        for x in [Float(-1.4), 1.4] {
            blob(V3(x, s.blink ? -0.5 : -0.2, 3.3), V3(0.55, s.blink ? 0.2 : 1.0, 0.4), [Paint("K")], lumps: 0, detail: 2)
        }
        if let hood = o.hood {
            // Open in front: a shell around the back of the head, with a rim, a point that falls back, and a torn hem on the shoulders.
            blob(V3(0, 0.9, -1.1), V3(4.5, 4.6, 4.2), [o.robe.1, hood * 0.9, hood * 1.08], seed: 5, lumps: 0.05)
            let tip = V3(sin(s.step * 0.5) * 0.8, 7.6, -6.4)
            for k in 0..<8 {
                let a = Float(k) / 8 * 2 * .pi, out = V3(sin(a), 0.5, cos(a)).unit, root = V3(out.x * 3.2, 3.4 - out.z * 0.2, -1.2 + out.z * 3.0)
                piece(root, tip - root, V3(cos(a), 0, -sin(a)) * 1.5, out, hood * (k % 2 == 0 ? 1 : 0.93), hood * 1.12)
            }
            for k in 0..<11 {
                let a = 0.95 + Float(k) / 10 * (2 * .pi - 1.9), out = V3(sin(a), 0, cos(a)), p = k % 2 == 0 ? hood : hood * 0.88
                piece(V3(out.x * 4.0, 0.4, out.z * 3.8 - 1.1), V3(out.x * 1.1, k % 2 == 0 ? -5.4 : -4.6, out.z * 1.1), V3(out.z, 0, -out.x) * 1.7, (out + V3(0, 0.3, 0)).unit, p, p * 0.9)
            }
            for k in 0..<14 {
                let a = -2.05 + Float(k) / 14 * 4.1, b = a + 4.1 / 14
                beam(V3(sin(a) * 4.2, cos(a) * 4.3 + 0.4, 2.0), V3(sin(b) * 4.2, cos(b) * 4.3 + 0.4, 2.0), 0.75, 0.75, sides: 5, hood * 1.12)
            }
        } else {
            blob(V3(0, 1.1, -0.9), V3(3.8, 3.4, 3.4), [o.hair * 0.6, o.hair * 0.7], seed: 5, lumps: 0.06, detail: 2)
            coat(V3(0, 1.0, -0.6), V3(3.9, 3.7, 3.7), [o.hair * 0.78, o.hair, o.hair * 1.14], count: 46, long: 3.4, wide: 1.0, lift: 0.22, open: 0.45, seed: 12)
        }
        pose = whole
    }

    // MARK: - What they are covered with

    /// One strip of cloth, hair or moss, or one feather: widest in its middle, ending in a point, and lit as if it were part of what it
    /// lies on. `along` runs from the root to the tip, and `across` is half its width.
    mutating func piece(_ root: V3, _ along: V3, _ across: V3, _ normal: V3, _ from: Paint, _ to: Paint) {
        let mid = root + along * 0.5, n = (pose(normal) - pose.o + LowPolyRenderer.back * 0.2).unit, between = from.mixed(to, 0.5)
        func put(_ p: V3, _ c: Paint) -> Soft { (pose(p), n, c) }
        // Seen from its edge, a strip would be cut up by its own line.
        let was = outline, facing = abs((pose(along.cross(across)) - pose.o).unit.dot(LowPolyRenderer.back))
        outline *= smoothstep(0.15, 0.5, facing)
        defer { outline = was }
        let a = put(root - across * 0.6, from), b = put(root + across * 0.6, from), c = put(mid + across, between), d = put(mid - across, between)
        soft(a, b, c)
        soft(a, c, d)
        soft(d, c, put(root + along, to))
    }

    /// Strips that hang around a ring of the radius `r`, every other one a little longer.
    mutating func drape(at y: Float, _ r: Float, down: Float, flare: Float, count n: Int, _ paints: [Paint], sway: Float, seed: Int) {
        for k in 0..<n {
            let a = (Float(k) + 0.5) / Float(n) * 2 * .pi, out = V3(sin(a), 0, cos(a)), h = Float(Self.scatter(seed, k) & 255) / 255
            let wide = .pi * (r + flare * 0.5) / Float(n) * 1.5, long = down * (k % 2 == 0 ? 1 : 0.84) * (0.94 + h * 0.1)
            // Every other one lies on top of its neighbors.
            let bend = V3(0, 0, sway * (0.6 + h)), r = k % 2 == 0 ? r : r + 0.15
            let p = paints[k % paints.count]
            piece(V3(out.x * r, y, out.z * r), out * flare + bend - V3(0, long, 0), V3(out.z, 0, -out.x) * wide, (out + V3(0, 0.35, 0)).unit, p * 0.92, p * 1.08)
        }
    }

    /// Covers a ball with strips that run back from its top and down. `lift` is how far they stand off. In front, nothing grows
    /// beyond `open`, where a face can be.
    mutating func coat(_ c: V3, _ r: V3, _ ramp: [Paint], count n: Int, long: Float, wide: Float, lift: Float, open: Float = 2, low: Float = -0.7, seed: Int) {
        for k in 0..<n {
            let y = 1 - 2 * (Float(k) + 0.5) / Float(n)
            guard y > low else { break }
            let h = Self.scatter(seed, k), h1 = Float(h & 255) / 255, h2 = Float(h >> 8 & 255) / 255
            let a = Float(k) * 2.399963 + h1 * 0.4, flat = (1 - y * y).squareRoot(), dir = V3(sin(a) * flat, y, cos(a) * flat)
            if dir.z > open * (y < 0.72 ? 1 : 0.6) && y < 0.93 { continue }
            let out = (dir / r).unit
            // The viewer sees nothing of the far side.
            if (pose(out) - pose.o).unit.dot(LowPolyRenderer.back) < -0.35 { continue }
            let fall = V3((h2 - 0.5) * 0.7, -1, -0.55), flow = (fall - out * fall.dot(out)).unit, side = flow.cross(out).unit
            let t = clamp((y + 1) / 2 * 0.8 + h2 * 0.35 - 0.08, 0, 0.999), paint = ramp[Int(t * Float(ramp.count))]
            let length = long * (0.8 + h1 * 0.4)
            let along: V3 = flow * length + out * (lift * length)
            piece(c + dir * r * 0.95, along, side * wide, out, paint * 0.88, paint * 1.1)
        }
    }

    // MARK: - Villagers

    mutating func villager(_ n: NPC, look: Float, tick: Float, blink: Bool) {
        let breath = sin(tick * 0.03 + Float(n.role.rawValue)) * 0.04
        var s = Stance(arms: (0.1 + breath, 0.1 + breath), look: look, blink: blink)
        switch n.role {
        case .elder:
            s.arms.1 = 0.7
            person(Outfit(robe: (Paint("v"), Paint("p")), scarf: Paint("V"), hair: Paint("S"), long: true), s)
            for k in 0..<7 {
                let x = (Float(k) - 3) * 0.75
                piece(V3(x, 13.6 - abs(x) * 0.1, 3.1 - abs(x) * 0.25), V3(-x * 0.35, -6.4 + abs(x) * 0.9, 0.9), V3(0.75, 0, 0), V3(x * 0.2, 0.2, 1).unit, Paint("S"), Paint("W"))
            }
            // A staff with a small light.
            beam(V3(5.2, 0, 4), V3(5.2, 19, 4), 0.7, 0.6, Paint("b"))
            glow = 0.9
            blob(V3(5.2, 20.5, 4), 1.7, Paint.ramp("yY"), seed: 1, lumps: 0.1, detail: 2)
            glow = 0
        case .smith:
            s.arms.1 = 0.35 + sin(tick * 0.05) * 0.12
            person(Outfit(robe: (Paint("F"), Paint("B")), scarf: Paint("o"), hair: Paint("o"), legs: Paint("n"), size: 1.08), s)
            box(V3(-3.2, 2.6, 2.4), V3(3.2, 9.8, 4.9), Paint("B"), top: Paint("t"))
            for k in 0..<7 {
                let x = (Float(k) - 3) * 0.75
                piece(V3(x, 13.6 - abs(x) * 0.1, 3.1 - abs(x) * 0.25), V3(-x * 0.35, -4.2 + abs(x) * 0.9, 0.9), V3(0.75, 0, 0), V3(x * 0.2, 0.2, 1).unit, Paint("o"), Paint("O"))
            }
            block(V3(5.1, 5.5, 4), V3(0.6, 0.6, 4), Paint("t"))
            block(V3(5.1, 5.5, 8), V3(1.5, 2.4, 1.6), Paint("N"))
        case .baker:
            person(Outfit(robe: (Paint("R"), Paint("r")), scarf: Paint("W"), hair: Paint("b")), s)
            box(V3(-2.7, 2.4, 2.6), V3(2.7, 10, 4.9), Paint("W"))
            post(0, -0.4, from: 17.6, to: 20, 3.6, 3.8, sides: 12, Paint("W"))
            for k in 0..<6 {
                let a = Float(k) / 6 * 2 * .pi
                blob(V3(sin(a) * 2.5, 21, cos(a) * 2.5 - 0.4), V3(2.3, 2.1, 2.3), Paint.ramp("SWW"), seed: 4 + k, lumps: 0.1, detail: 2)
            }
            blob(V3(0, 22, -0.4), V3(2.6, 1.9, 2.6), Paint.ramp("SWW"), seed: 3, lumps: 0.1, detail: 2)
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

    /// `stretch` is above 1 in the air and below it when it lands. Twins are two in one, with a face for each.
    mutating func slime(_ b: Biome, stretch: Float, twins: Bool = false) {
        let was = pose
        pose = pose.scaled(1 / stretch.squareRoot(), stretch, 1 / stretch.squareRoot())
        let ramp = Paint.ramp(Self.slimes[b.rawValue])
        // A tuft of whatever grows there, got up and walking.
        blob(V3(0, 4.4, 0), V3(6.4, 5.0, 5.8), [ramp[0] * 0.45, ramp[0] * 0.6], seed: 1, lumps: 0.04, detail: 2)
        coat(V3(0, 4.6, 0), V3(6.6, 5.4, 6.0), [ramp[0] * 0.85, ramp[0], ramp[1], ramp[2], ramp[3]], count: 92, long: 4.6, wide: 1.25, lift: 0.34, seed: 21 + b.rawValue)
        for k in 0..<5 {
            let a = Float(k) * 1.26, out = V3(sin(a), 0, cos(a))
            piece(V3(out.x * 0.8, 9, out.z * 0.8), V3(out.x * 2.4, 4.2 - Float(k % 2), out.z * 2.4), V3(out.z, 0, -out.x) * 0.9, V3(0, 1, 0), ramp[2], ramp[3])
        }
        let body = pose
        for face in 0..<(twins ? 2 : 1) {
            if twins { pose = (face == 0 ? body.moved(0, -1.2, 0).turned(-0.45) : body.moved(0, 1.4, -0.2).turned(0.5)).scaled(0.95, 0.8, 1) }
            for x in [Float(-2.3), 2.3] {
                blob(V3(x, 5.2, 6.0), V3(1.8, 2.0, 1.2), [Paint("K")], lumps: 0, detail: 2)
                glow = 0.9
                blob(V3(x, 5.3, 6.9), V3(0.95, 1.15, 0.6), [Paint("Y")], lumps: 0, detail: 2)
                glow = 0
            }
        }
        pose = was
    }

    mutating func bat(flap: Float, dive: Bool) {
        let fur = Paint.ramp("kpv")
        blob(V3(0, 8, 0), V3(3.0, 3.1, 2.9), [fur[0], fur[0]], seed: 2, lumps: 0.1, detail: 2)
        coat(V3(0, 8, 0), V3(3.2, 3.3, 3.1), [fur[0], fur[1], fur[2]], count: 44, long: 2.9, wide: 0.8, lift: 0.4, open: 0.8, seed: 31)
        for s in [Float(-1), 1] {
            post(s * 2, 0.4, from: 10.4, to: 14.4, 1.2, 0.1, sides: 4, Paint("p"))
            glow = 1
            blob(V3(s * 1.4, 8.8, 3.1), V3(0.8, 0.75, 0.5), [Paint("y")], lumps: 0, detail: 2)
            glow = 0
            post(s * 0.8, 3, from: 6.6, to: 5.2, 0.4, 0.1, sides: 3, Paint("W"))
            let a = dive ? -0.5 : flap
            let joint = V3(s * (3 + cos(a) * 5.5), 9 + sin(a) * 5.5, -0.5), tip = V3(s * (3 + cos(a) * 5.5 + cos(a * 1.8) * 6), 9 + sin(a) * 5.5 + sin(a * 1.8) * 5, -2.5)
            let root = V3(s * 2.4, 9.4, 0), low = V3(s * 2.6, 6.2, -2.4), mid = V3(joint.x, joint.y - 4.4, -4)
            // Ragged skin hangs from the arm, longest at the elbow.
            for k in 0..<7 {
                let t = Float(k) / 6, p = t < 0.5 ? root + (joint - root) * (t * 2) : joint + (tip - joint) * (t * 2 - 1)
                let end = t < 0.5 ? low + (mid - low) * (t * 2) : mid + (tip - mid) * (t * 2 - 1)
                piece(p, (end - p) * 1.25 + V3(s * 0.5, 0, -1.2), (tip - root).unit * 1.35, V3(0, 1, 0.2).unit, Paint(k % 2 == 0 ? "v" : "p"), Paint("V").mixed(Paint("v"), 0.5))
            }
            beam(root, joint, 0.6, 0.5, sides: 3, Paint("k"))
            beam(joint, tip, 0.5, 0.2, sides: 3, Paint("k"))
        }
    }

    /// A hood with nothing in it but two eyes.
    mutating func husk(walk: Float, casting: Float) {
        let cloth = Paint.ramp("dbB"), drag = sin(walk) * 0.7
        // Withered strips in four layers, and nobody inside.
        post(0, 0, from: 2.5, to: 12, 3.9, 2.4, sides: 9, cloth[0] * 0.6)
        drape(at: 6, 3.4, down: 6, flare: 2.3, count: 12, [cloth[0], cloth[1], cloth[0] * 0.8], sway: drag, seed: 41)
        drape(at: 9, 2.9, down: 5.4, flare: 2.4, count: 11, [cloth[1], cloth[0], cloth[1] * 1.1], sway: drag * 0.6, seed: 42)
        drape(at: 12, 2.2, down: 5, flare: 3.1, count: 10, [cloth[1], cloth[2] * 0.9, cloth[0]], sway: drag * 0.3, seed: 43)
        blob(V3(0, 13.6, -0.8), V3(4.1, 4.3, 3.8), [cloth[0] * 0.6, cloth[0] * 0.8], seed: 3, lumps: 0.07, detail: 2)
        coat(V3(0, 13.7, -0.5), V3(4.4, 4.7, 4.1), [cloth[0], cloth[1], cloth[2]], count: 50, long: 4.6, wide: 1.2, lift: 0.22, open: 0.42, seed: 44)
        for k in 0..<5 {
            let a = Float(k) * 1.26, out = V3(sin(a), 0, cos(a))
            piece(V3(out.x * 1.5, 17, out.z * 1.5 - 1.6), V3(-out.x * 1.2, 4.2, -out.z * 1.2 - 2.4), V3(out.z, 0, -out.x) * 1.2, (out + V3(0, 0.5, 0)).unit, cloth[1], cloth[2])
        }
        blob(V3(0, 13.2, 1.5), V3(3.4, 3.6, 3), [Paint("K")], seed: 1, lumps: 0)
        glow = 1
        for x in [Float(-1.4), 1.4] { blob(V3(x, 13.7, 4.3), V3(0.85, 0.95, 0.35), [Paint(casting > 0.5 ? "Y" : "O")], lumps: 0, detail: 2) }
        glow = 0
        for s in [Float(-1), 1] {
            let hand = V3(s * lerp(5, 5.6, casting), lerp(5.5, 18.5, casting), lerp(2.5, 1.5, casting))
            let arm = V3(s * 2.8, 10.6, 0)
            beam(arm, hand, 1.2, 1.1, sides: 7, cloth[1])
            // Tatters hang from the sleeves.
            for k in 0..<4 {
                let p = arm + (hand - arm) * (0.35 + Float(k) * 0.2)
                piece(p + V3(0, 0, Float(k) * 0.15), V3(s * 0.5, -3.6 - Float(k % 2), drag * 0.5 - 0.4), V3(0.9, 0, 0.5), V3(s * 0.4, 0.4, 0.8).unit, cloth[2], cloth[1])
            }
            blob(hand + V3(0, casting > 0.5 ? 1.4 : -0.8, 0), 1.2, [Paint("S")], lumps: 0, detail: 2)
        }
        if casting > 0.3 {
            glow = 1
            blob(V3(0, 21, 2), 2.8 * casting, Paint.ramp("oOy"), seed: 2, lumps: 0.2, detail: 2)
            glow = 0
        }
    }

    /// `raised` is how far the fists are above its head, 0 to 1.
    mutating func golem(walk: Float, coiled: Float, dazed: Bool, raised: Float = 0) {
        let stone = Paint.ramp("nNs"), was = pose
        let lean: Float = coiled * 0.5 + (dazed ? 0.25 : 0)
        for s in [Float(-1), 1] {
            let lift = max(0, sin(walk + (s > 0 ? 0 : .pi))) * 1.6
            block(V3(s * 4, 2.2 + lift, sin(walk + (s > 0 ? .pi : 0)) * 1.2), V3(2.7, 2.7, 3), stone[0], top: stone[1])
        }
        pose = pose.moved(0, 4.5 + cos(walk * 2) * 0.3 - coiled, 0).pitched(lean)
        faceted = true
        blob(V3(0, 5.2, 0), V3(8.0, 6.0, 6.2), stone, seed: 11, lumps: 0.24, detail: 2)
        blob(V3(0, 10.2, -0.8), V3(7.2, 3.6, 5.2), stone, seed: 14, lumps: 0.24, detail: 2)
        blob(V3(0, 13.4, 0), V3(5.0, 4.0, 4.4), [stone[0], stone[1], stone[2], stone[2]], seed: 17, lumps: 0.16, detail: 2)
        box(V3(-4.2, 14, 3.0), V3(4.2, 15.6, 5), stone[0], taper: 0.4)
        faceted = false
        glow = dazed ? 0.3 : 1
        for x in [Float(-2), 2] { block(V3(x, 12.8, 4.1), V3(1, 1, 0.5), Paint(coiled > 0.2 ? "O" : "C")) }
        // A crack with something alive in it.
        block(V3(0, 5.4, 6.2), V3(0.6, 2.6, 0.6), Paint(coiled > 0.2 ? "O" : "C"))
        glow = 0
        for s in [Float(-1), 1] {
            let swing = sin(walk + (s > 0 ? 0 : .pi)) * 2 - coiled * 4
            faceted = true
            blob(V3(s * 9.2, 9, swing * 0.4), V3(3.7, 3.6, 3.6), stone, seed: 5, lumps: 0.24, detail: 2)
            // The arm turns forward and up around the shoulder.
            func hang(_ down: Float) -> V3 { V3(s * (10.3 - raised * 1.4), 9 - down * cos(raised * 2.9), swing * down / 8.8 + down * sin(raised * 2.9)) }
            blob(hang(4.4), V3(2.6, 3.0, 2.6), stone, seed: 6, lumps: 0.24, detail: 2)
            blob(hang(8.8), V3(3.5, 3.4, 3.6), stone, seed: 8, lumps: 0.22, detail: 2)
            faceted = false
            coat(V3(s * 9.2, 9.6, swing * 0.4), V3(3.6, 3.4, 3.5), Paint.ramp("Ghw"), count: 30, long: 3.2, wide: 1, lift: 0.3, low: 0.25, seed: 51)
        }
        coat(V3(0, 11, -1.6), V3(7, 3.8, 4.6), Paint.ramp("Ghwl"), count: 56, long: 3.8, wide: 1.1, lift: 0.3, open: 0.3, low: 0.1, seed: 52)
        coat(V3(0, 14, -0.4), V3(4.6, 4, 4.2), Paint.ramp("Ghwl"), count: 34, long: 3, wide: 1, lift: 0.35, open: 0.5, low: 0.45, seed: 53)
        pose = was
    }

    /// The Hollow King: a crown, a hood full of nothing, and a lot of robe. `burning` runs from 0 to 1 as the sun inside him
    /// breaks out.
    /// `power` is the land whose colors he wears, `before` the one whose colors they replace, and `turned` how far that is.
    mutating func king(tick: Float, rage: Float, burning: Float = 0, power: Biome? = nil, before: Biome? = nil, turned: Float = 1) {
        let light = burning * burning
        func worn(_ c: Character, _ b: Biome?) -> Paint {
            guard let b, let k = ["V", "v", "p"].firstIndex(of: c) else { return Paint(c) }
            let colors: [Character] = switch b {
            case .meadow: ["V", "v", "p"]
            case .autumn: ["y", "o", "r"]
            case .fen: ["l", "w", "h"]
            case .snow: ["i", "C", "U"]
            }
            return Paint(colors[k])
        }
        func cloth(_ c: Character) -> Paint { worn(c, before).mixed(worn(c, power), turned).mixed(Paint("Y"), light) }
        glow = light
        let dark = cloth("k"), plum = cloth("p"), violet = cloth("v"), bright = cloth("V"), drift = sin(tick * 0.06)
        // A cloak of feathers in many layers. The lowest trail below him, since he never touches the ground.
        post(0, 0, from: 5, to: 24, 6.6, 6, sides: 14, dark)
        drape(at: 11, 6.6, down: 11, flare: 2.6, count: 18, [dark, plum, violet * 0.8], sway: drift * 1.8, seed: 61)
        drape(at: 15, 6.8, down: 9, flare: 3.2, count: 17, [plum, dark, violet], sway: drift * 1.2, seed: 62)
        drape(at: 19.5, 6.6, down: 8.4, flare: 3.8, count: 16, [plum, violet, plum], sway: drift * 0.7, seed: 63)
        drape(at: 24, 5.2, down: 8, flare: 5.4, count: 15, [violet, plum, violet], sway: drift * 0.3, seed: 64)
        block(V3(0, 21.5, 7.4), V3(1.5, 1.5, 0.8), cloth("y"))
        for s in [Float(-1), 1] {
            let lift = rage * 9 + sin(tick * 0.04 + s) * 1.2
            blob(V3(s * 9, 22, 0), V3(4.4, 3.8, 4.2), [dark, plum], seed: 7, lumps: 0.12, detail: 2)
            coat(V3(s * 9, 22.2, 0), V3(5, 4.4, 4.8), [plum, violet, violet, bright], count: 56, long: 6.2, wide: 1.5, lift: 0.36, seed: 65)
            let hand = V3(s * 14.5, 11 + lift, 5)
            beam(V3(s * 10.5, 20, 0), hand, 2.6, 2.2, sides: 9, plum)
            for k in 0..<8 {
                let p = V3(s * 10.5, 20, 0) + (hand - V3(s * 10.5, 20, 0)) * (0.2 + Float(k / 2) * 0.24), side: Float = k % 2 == 0 ? -1 : 1
                piece(p + V3(0, 0.6, side * 1.6), V3(s * 1.4, -6.2 + rage * 1.5, side * 1.4 + drift), V3(1.5, 0, 0.6), V3(s * 0.6, 0.4, side * 0.6).unit, k % 3 == 0 ? violet : plum, bright)
            }
            for f in 0..<3 {
                let root = hand + V3(Float(f - 1) * 1.6, -1, 1)
                beam(root, root + V3(Float(f - 1) * 1.1, -4.5 + rage * 5, 2.4), 0.8, 0.3, sides: 4, cloth("S"))
            }
        }
        blob(V3(0, 29, -1.2), V3(6.6, 6.6, 6.2), [dark, dark], seed: 4, lumps: 0.05, detail: 2)
        coat(V3(0, 29, -0.8), V3(7.1, 7.0, 6.6), [dark, plum, plum, violet], count: 74, long: 6.4, wide: 1.6, lift: 0.24, open: 0.45, seed: 66)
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
