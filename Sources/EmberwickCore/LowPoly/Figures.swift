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
        /// On the back.
        var pack: Paint?
    }

    /// How the parts of somebody are held.
    struct Stance {
        var step: Float = 0
        /// How far arms are lifted forward, left and right, and the look to one side.
        var arms: (Float, Float) = (0, 0)
        var look: Float = 0, nod: Float = 0
        var blink = false
    }

    /// Returns the pose of the head, for what is on it or hangs from it.
    @discardableResult
    mutating func person(_ o: Outfit, _ s: Stance) -> Pose {
        let whole = pose
        pose = pose.scaled(o.size)
        let swing = sin(s.step) * 0.75, bob = abs(cos(s.step)) * 0.7
        if !o.long {
            for side in [Float(-1), 1] {
                let was = pose
                pose = pose.moved(side * 2, 4, 0).pitched(-swing * side)
                post(0, 0, from: -3.4, to: 0.6, 1.4, 1.6, sides: 10, o.legs)
                blob(V3(0, -3, 0.6), V3(1.8, 1.3, 2.5), [o.legs * 0.6, o.legs * 0.75], lumps: 0, detail: 2)
                pose = was
            }
        }
        pose = pose.moved(0, bob, 0)
        let hem: Float = o.long ? 0.2 : 2.4, flow = sin(s.step) * 0.5
        bell([(hem, 4.7), (hem + 2.2, 4.4), (7, 3.5), (10, 3.1), (12, 1.8)], [o.robe.1, o.robe.1, o.robe.0, o.robe.0, o.robe.0], deep: 0.9, points: o.long ? 9 : 7, cut: 0.9, sway: flow)
        bell([(5.9, 3.95), (7, 3.75)], [Paint("d")], deep: 0.92)
        block(V3(0, 6.4, 3.6), V3(0.9, 0.9, 0.5), Paint("y"))
        if let pack = o.pack {
            blob(V3(0, 8.4, -4), V3(3.4, 3.7, 2.3), [pack * 0.75, pack, pack * 1.15], lumps: 0, detail: 2)
            blob(V3(0, 10.4, -4.2), V3(3.5, 1.9, 2.5), [pack * 0.7, pack * 0.85], lumps: 0, detail: 2)
        }
        for (side, lift) in [(Float(-1), s.arms.0), (1, s.arms.1)] {
            let was = pose
            // Lifted arms point forward, and up beyond that, where they have to get past the head.
            let over = smoothstep(1.7, 2.9, lift)
            pose = pose.moved(side * (3.4 + over * 3), 10.4 + over * 3.5, over * 2.5).rolled(side * 0.68 * (1 - min(1, abs(lift) * 0.5))).pitched(-lift + swing * side * 0.8)
            bell([(-4.6, 1.7), (-2, 1.5), (0.4, 1.3), (1.2, 0.3)], [o.robe.1, o.robe.0, o.robe.0, o.robe.0], sides: 10)
            blob(V3(0, -5.2, 0), 1.45, [o.skin * 0.9, o.skin], lumps: 0, detail: 2)
            pose = was
        }
        blob(V3(0, 11.9, 0.3), V3(3.7, 1.6, 3.5), [o.scarf * 0.8, o.scarf], lumps: 0, detail: 2)
        // The head is large, as it is in the pixel art, and leans back a little, since the viewer is above.
        pose = pose.moved(0, 16, 0).turned(s.look).pitched(s.nod - 0.28).scaled(1.2)
        let head = pose
        blob(V3(0, 0, 0), V3(3.7, 3.6, 3.5), [o.skin * 0.90, o.skin, o.skin], seed: 2, lumps: 0)
        for x in [Float(-1.45), 1.45] {
            blob(V3(x, s.blink ? -0.7 : -0.4, 3.15), V3(0.68, s.blink ? 0.2 : 1.15, 0.5), [Paint("K")], lumps: 0, detail: 2)
        }
        if let hood = o.hood {
            // Round, open in front, with a rim and a small point that falls back.
            blob(V3(0, 0.8, -1.9), V3(4.7, 4.8, 4.2), [o.robe.1, hood * 0.92, hood, hood * 1.12], seed: 5, lumps: 0)
            blob(V3(0, 3.6, -4.9), V3(1.9, 1.8, 2.2), [hood * 0.92, hood], lumps: 0, detail: 2)
            func rim(_ k: Int, _ j: Int) -> Soft {
                let a = (Float(k) / 9 - 1) * 2.35, b = Float(j) / 6 * 2 * .pi, out = V3(sin(a), cos(a), 0), n = out * cos(b) + V3(0, 0, sin(b))
                return (pose(out * 4.05 + V3(0, 0.5, 1.1) + n * 0.8), (pose(n) - pose.o).unit, hood * 1.15)
            }
            for k in 0..<18 {
                for j in 0..<6 {
                    soft(rim(k, j), rim(k, j + 1), rim(k + 1, j + 1))
                    soft(rim(k, j), rim(k + 1, j + 1), rim(k + 1, j))
                }
            }
        } else {
            let hair = [o.hair * 0.7, o.hair, o.hair * 1.12]
            blob(V3(0, 1.1, -1.3), V3(4.2, 4.0, 3.9), hair, seed: 5, lumps: 0)
            for (k, x) in [Float(-2.7), -0.8, 1.3, 3.0].enumerated() {
                blob(V3(x, 2.9 - abs(x) * 0.42, 2.1 - abs(x) * 0.36), V3(1.5, 1.2, 1.3), [o.hair * 0.85, o.hair * 1.1], seed: k, lumps: 0, detail: 2)
            }
        }
        pose = whole
        return head
    }

    /// A beard, in the pose of a head.
    private mutating func beard(_ head: Pose, _ long: Float, _ paint: Paint) {
        let was = pose
        pose = head
        blob(V3(0, -1.4 - long * 0.5, 1.9), V3(2.8, long * 0.5 + 0.9, 1.6), [paint * 0.8, paint, paint * 1.1], lumps: 0, detail: 2)
        for x in [Float(-1.1), 1.1] { blob(V3(x, -1.8, 2.9), V3(1.3, 0.7, 0.8), [paint, paint * 1.1], lumps: 0, detail: 2) }
        pose = was
    }

    // MARK: - What they are made of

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

    /// Smooth and round, from the bottom up: how high, and how wide there. The lower edge may have `points`, which are as deep as `cut`:
    /// sharp ones if it is `torn`, and round ones otherwise. `arc` is how far it reaches to each side of the front.
    mutating func bell(_ rows: [(y: Float, r: Float)], _ paints: [Paint], deep: Float = 1, sides: Int = 18, points: Int = 0, cut: Float = 0, torn: Bool = false,
                       sway: Float = 0, arc: Float = .pi) {
        let n = points > 0 ? points * 4 : sides, top = rows[rows.count - 1].y, high = max(0.1, top - rows[0].y)
        func corner(_ j: Int, _ k: Int) -> Soft {
            let a = (Float(k) / Float(n) * 2 - 1) * arc, row = rows[j], t = Float(k % 4) / 4
            let up: Float = j > 0 || points == 0 ? 0 : cut * (torn ? abs(t * 2 - 1) : 1 - sin(t * .pi))
            let low = rows[max(0, j - 1)], over = rows[min(rows.count - 1, j + 1)]
            let place = V3(sin(a) * row.r, row.y + up, cos(a) * row.r * deep + sway * (top - row.y) / high)
            let out = V3(sin(a) * deep, (low.r - over.r) / max(0.1, over.y - low.y), cos(a))
            return (pose(place), (pose(out.unit) - pose.o).unit, paints[min(j, paints.count - 1)])
        }
        for j in 0..<(rows.count - 1) {
            for k in 0..<n {
                let a = corner(j, k), b = corner(j, k + 1), c = corner(j + 1, k + 1), d = corner(j + 1, k)
                soft(a, b, c)
                if rows[j + 1].r > 0 { soft(a, c, d) }
            }
        }
    }

    // MARK: - Villagers

    private mutating func apron(_ paint: Paint) {
        bell([(2.9, 5.0), (5, 4.6), (7, 4.1), (10.4, 3.5)], [paint * 0.85, paint, paint, paint], deep: 0.93, arc: 0.95)
    }

    mutating func villager(_ n: NPC, look: Float, tick: Float, blink: Bool) {
        let breath = sin(tick * 0.03 + Float(n.role.rawValue)) * 0.04
        var s = Stance(arms: (0.1 + breath, 0.1 + breath), look: look, blink: blink)
        switch n.role {
        case .elder:
            s.arms.1 = 0.7
            beard(person(Outfit(robe: (Paint("v"), Paint("p")), scarf: Paint("V"), hair: Paint("S"), long: true), s), 5, Paint("S"))
            // A staff with a small light.
            beam(V3(5.2, 0, 4), V3(5.2, 19, 4), 0.7, 0.6, Paint("b"))
            glow = 0.9
            blob(V3(5.2, 20.5, 4), 1.7, Paint.ramp("yY"), seed: 1, lumps: 0.1, detail: 2)
            glow = 0
        case .smith:
            s.arms.1 = 0.35 + sin(tick * 0.05) * 0.12
            beard(person(Outfit(robe: (Paint("S"), Paint("N")), scarf: Paint("b"), hair: Paint("o"), legs: Paint("n"), size: 1.08), s), 2.6, Paint("o"))
            apron(Paint("B"))
            block(V3(5.1, 5.5, 4), V3(0.6, 0.6, 4), Paint("t"))
            block(V3(5.1, 5.5, 8), V3(1.5, 2.4, 1.6), Paint("N"))
        case .baker:
            let head = person(Outfit(robe: (Paint("R"), Paint("r")), scarf: Paint("W"), hair: Paint("b")), s), was = pose
            apron(Paint("W"))
            pose = head
            bell([(2.4, 3.9), (4.8, 3.6)], [Paint("S"), Paint("W")])
            for k in 0..<6 {
                let a = Float(k) / 6 * 2 * .pi
                blob(V3(sin(a) * 2.5, 5.6, cos(a) * 2.5), V3(2.3, 2.1, 2.3), Paint.ramp("SWW"), lumps: 0, detail: 2)
            }
            blob(V3(0, 6.6, 0), V3(2.8, 2.1, 2.8), Paint.ramp("SWW"), lumps: 0, detail: 2)
            pose = was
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
        // Round and wide, with whatever grows there on its head.
        bell([(0, 6.9), (1.6, 7.5), (3.8, 7.2), (6.2, 6.1), (8.2, 4.4), (9.5, 2.3), (9.9, 0)], [ramp[0] * 0.8, ramp[0], ramp[1], ramp[2], ramp[2].mixed(ramp[3], 0.5), ramp[3], ramp[3]],
             deep: 0.92, points: 7, cut: 0.9)
        blob(V3(-3, 8.3, 1.8), V3(1.5, 0.7, 1.1), [ramp[3].mixed(Paint("W"), 0.6)], lumps: 0, detail: 2)
        switch b {
        case .meadow, .autumn:
            let leaf = Paint(b == .meadow ? "h" : "R")
            beam(V3(0, 9, 0), V3(0, 12, 0), 0.5, 0.4, sides: 5, Paint("b"))
            for x in [Float(-1), 1] { blob(V3(x * 2.3, 12.4, 0), V3(2.5, 0.8, 1.4), [leaf, leaf * 1.2], lumps: 0, detail: 2) }
        case .fen:
            bell([(9, 1.1), (12, 0.9)], [Paint("S")], sides: 10)
            bell([(11.4, 3.2), (12.4, 2.9), (13.6, 1.7), (14, 0)], [Paint("V"), Paint("V"), Paint("i"), Paint("i")])
        case .snow:
            for (x, high) in [(Float(0), Float(14.5)), (-2, 12.4), (2, 12)] { post(x, 0, from: 8.4, to: high, 1.3, 0.1, sides: 6, Paint("C")) }
        }
        let body = pose
        for face in 0..<(twins ? 2 : 1) {
            if twins { pose = (face == 0 ? body.moved(0, -1.2, 0.7).turned(-0.45) : body.moved(0, 1.4, 0.7).turned(0.5)).scaled(0.95, 0.8, 1) }
            for x in [Float(-2.3), 2.3] {
                blob(V3(x, 6.0, 5.5), V3(1.7, 2.0, 1.2), [Paint("K")], lumps: 0, detail: 2)
                glow = 0.9
                blob(V3(x, 6.7, 6.3), V3(0.9, 1.1, 0.6), [Paint("Y")], lumps: 0, detail: 2)
                glow = 0
            }
        }
        pose = was
    }

    mutating func bat(flap: Float, dive: Bool) {
        let fur = Paint.ramp("kpv")
        blob(V3(0, 8, 0), V3(3.7, 3.6, 3.4), [fur[0], fur[1], fur[2], fur[2]], seed: 2, lumps: 0)
        for s in [Float(-1), 1] {
            post(s * 2.1, 0.4, from: 10, to: 14.8, 1.6, 0.1, sides: 8, Paint("v"))
            glow = 1
            blob(V3(s * 1.5, 8.9, 3.1), V3(1, 1.1, 0.6), [Paint("y")], lumps: 0, detail: 2)
            glow = 0
            post(s * 0.9, 3.1, from: 6.8, to: 5, 0.5, 0.1, sides: 4, Paint("W"))
            let a = dive ? -0.5 : flap
            let joint = V3(s * (3 + cos(a) * 5.5), 9 + sin(a) * 5.5, -0.5), tip = V3(s * (3 + cos(a) * 5.5 + cos(a * 1.8) * 6), 9 + sin(a) * 5.5 + sin(a * 1.8) * 5, -2.5)
            let root = V3(s * 2.4, 9.4, 0)
            // Skin between fingers, with a round gap between every two.
            let ends = [tip, joint + V3(s * 2.6, -1.6, -7), joint + V3(-s * 1.8, -2.2, -7.5), V3(s * 1.8, 7.4, -4.4)]
            var edge = [ends[0]]
            for k in 1..<ends.count { edge.append((ends[k - 1] + ends[k]) * 0.36 + joint * 0.28); edge.append(ends[k]) }
            edge.append(root)
            let n = (pose(V3(0, 1, 0.2).unit) - pose.o).unit
            for k in 1..<edge.count { soft((pose(joint), n, Paint("v")), (pose(edge[k - 1]), n, Paint("V")), (pose(edge[k]), n, Paint("V"))) }
            beam(root, joint, 0.8, 0.7, sides: 6, Paint("k"))
            beam(joint, tip, 0.7, 0.3, sides: 6, Paint("k"))
        }
    }

    /// A hood with nothing in it but two eyes.
    mutating func husk(walk: Float, casting: Float) {
        let cloth = Paint.ramp("dbB"), drag = sin(walk) * 0.7
        // A torn robe and a cape, and nobody inside.
        bell([(0, 5.6), (3, 4.9), (8, 3.8), (12, 2.6)], [cloth[0] * 0.8, cloth[0], cloth[1], cloth[1]], points: 9, cut: 2.2, torn: true, sway: drag)
        bell([(6, 5.0), (8, 4.5), (11, 3.3), (12.6, 1.8)], [cloth[1], cloth[2], cloth[2], cloth[2]], points: 8, cut: 1.9, torn: true, sway: drag * 0.4)
        blob(V3(0, 14.2, -1), V3(5.0, 5.0, 4.6), [cloth[0], cloth[1], cloth[2], cloth[2]], seed: 3, lumps: 0)
        // Its tip hangs to one side.
        beam(V3(0, 17, -2.6), V3(1.8, 18.8, -4.4), 3, 1.9, sides: 10, cloth[2])
        beam(V3(1.8, 18.8, -4.4), V3(5.4, 17.6, -5), 1.9, 0.2, sides: 10, cloth[1])
        blob(V3(0, 13.8, 1.3), V3(3.9, 3.9, 3.2), [Paint("K")], seed: 1, lumps: 0)
        glow = 1
        for x in [Float(-1.4), 1.4] { blob(V3(x * 1.1, 14.2, 4.3), V3(1.05, 1.25, 0.45), [Paint(casting > 0.5 ? "Y" : "O")], lumps: 0, detail: 2) }
        glow = 0
        for s in [Float(-1), 1] {
            let hand = V3(s * lerp(5, 5.6, casting), lerp(5.5, 18.5, casting), lerp(2.5, 1.5, casting))
            let arm = V3(s * 2.8, 10.6, 0)
            beam(arm, hand, 1.4, 2.0, sides: 10, cloth[2])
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
            blob(V3(s * 9.2, 11.4, swing * 0.4), V3(3.5, 2.0, 3.3), Paint.ramp("Ghw"), lumps: 0, detail: 2)
        }
        for (c, r) in [(V3(-3.8, 12.2, -2.2), V3(3.6, 2.2, 3.4)), (V3(3.6, 12.4, -2.6), V3(3.8, 2.2, 3.2)), (V3(0, 16.6, -0.6), V3(4.2, 1.9, 3.8))] {
            blob(c, r, Paint.ramp("Ghwl"), lumps: 0, detail: 2)
        }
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
        // A torn cloak in four layers. The lowest trails below him, since he never touches the ground.
        bell([(0.5, 9.6), (5, 8.4), (11, 7)], [dark, plum * 0.8, dark], points: 11, cut: 3.6, torn: true, sway: drift * 1.8)
        bell([(5.6, 9.9), (10, 8.6), (15, 7.2)], [plum, plum, dark], points: 10, cut: 3.2, torn: true, sway: drift * 1.2)
        bell([(10.8, 10.2), (15, 8.8), (20, 7)], [violet, violet * 0.85, plum], points: 11, cut: 3.2, torn: true, sway: drift * 0.7)
        bell([(16, 10.4), (19, 9.2), (22.5, 7.4), (25.5, 4.4)], [bright, violet, violet, plum], points: 10, cut: 3, torn: true, sway: drift * 0.3)
        block(V3(0, 21.5, 8.2), V3(1.6, 1.6, 0.8), cloth("y"))
        for s in [Float(-1), 1] {
            let lift = rage * 9 + sin(tick * 0.04 + s) * 1.2
            // Shoulders of three feathers each, one over the other.
            blob(V3(s * 9, 22.6, 0), V3(5, 4.2, 4.8), [plum, violet, bright], seed: 7, lumps: 0)
            for k in 0..<3 {
                let z = Float(k - 1) * 3.4
                beam(V3(s * 9, 23.4, z * 0.6), V3(s * 16.4, 24.6 - abs(z) * 0.4, z * 1.3), 2.4, 0.2, sides: 8, k == 1 ? bright : violet)
            }
            let hand = V3(s * 14.5, 11 + lift, 5)
            beam(V3(s * 10.5, 20, 0), hand, 2.4, 3.6, sides: 12, violet)
            beam(hand, hand + (hand - V3(s * 10.5, 20, 0)) * 0.08, 3.6, 3.9, sides: 12, bright)
            for f in 0..<3 {
                let root = hand + V3(Float(f - 1) * 1.6, -1, 1)
                beam(root, root + V3(Float(f - 1) * 1.1, -4.5 + rage * 5, 2.4), 0.8, 0.3, sides: 4, cloth("S"))
            }
        }
        blob(V3(0, 29, -1), V3(7.4, 7.2, 6.8), [dark, plum, violet, violet], seed: 4, lumps: 0)
        blob(V3(0, 28.4, 2.4), V3(6, 5.9, 5), [cloth("K")], seed: 1, lumps: 0)
        glow = 1
        for x in [Float(-2.4), 2.4] {
            blob(V3(x * 1.1, 29.4, 6.9), V3(1.8, 2.1, 0.8), [cloth("V")], lumps: 0, detail: 2)
            blob(V3(x * 1.1, 29.4, 7.6), V3(0.9, 1.1, 0.4), [Paint("W")], lumps: 0, detail: 2)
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
