import EmberwickCore

/// Shows either picture of the game: the layers of the pixel art, or the triangles of the low-poly world.
/// The second is drawn anew for every refresh of the screen, and the first only moved.
#if !canImport(CWindows)  // It has one thread, and no actors.
@MainActor
#endif
final class Graphics {
    private let gl: OpenGL
    private let pictures: UInt32, shadows: UInt32
    /// For what is simply there, and for what may turn to glass.
    private let scenes: [(program: UInt32, uniforms: Int32, pass: Int32)]
    private let place: Int32, seam: Int32, shadowUniforms: Int32
    private let shadowMap: UInt32, shadowBuffer: UInt32
    /// What has a line around it: how deep, and how wide. As large as the view, or twice that.
    private let lines: UInt32, linesUniforms: Int32
    private let edgeDepth: UInt32, edgeKind: UInt32, edgeBuffer: UInt32
    /// What `Shaders.spreadFragment` found in that. Only as wide as the view.
    private let spread: UInt32, spreadUniforms: Int32, edgeSpread: UInt32, spreadBuffer: UInt32
    private var edgeSize: (width: Int32, height: Int32) = (0, 0)
    /// Pictures need no vertices, but OpenGL insists on having somewhere to keep them.
    private let nothing: UInt32
    /// Back, player, front, interface.
    private var layers: [(texture: UInt32, width: Int32, height: Int32)] = []
    private var slots: [Int: (array: UInt32, buffer: UInt32)] = [:]

    init() throws(GraphicsError) {
        gl = try OpenGL()
        pictures = try gl.program(Shaders.pictureVertex, Shaders.pictureFragment)
        var made: [(program: UInt32, uniforms: Int32, pass: Int32)] = []
        for text in [Shaders.fragment, Shaders.glassFragment] {
            let p = try gl.program(Shaders.vertex, text)
            gl.useProgram(p)
            gl.uniform1i(gl.uniformLocation(p, "shadowMap"), 0)
            made.append((p, gl.uniformLocation(p, "u"), gl.uniformLocation(p, "pass")))
        }
        scenes = made
        shadows = try gl.program(Shaders.shadowVertex, Shaders.shadowFragment)
        lines = try gl.program(Shaders.linesVertex, Shaders.linesFragment)
        linesUniforms = gl.uniformLocation(lines, "u")
        spread = try gl.program(Shaders.linesVertex, Shaders.spreadFragment)
        spreadUniforms = gl.uniformLocation(spread, "u")
        for p in [lines, spread] {
            gl.useProgram(p)
            gl.uniform1i(gl.uniformLocation(p, "edgeDepth"), 1)
            gl.uniform1i(gl.uniformLocation(p, "edgeKind"), 2)
        }
        gl.useProgram(lines)
        gl.uniform1i(gl.uniformLocation(lines, "edgeSpread"), 3)
        edgeSpread = gl.make(gl.genTextures)
        spreadBuffer = gl.make(gl.genFramebuffers)
        edgeDepth = gl.make(gl.genTextures)
        edgeKind = gl.make(gl.genTextures)
        edgeBuffer = gl.make(gl.genFramebuffers)
        place = gl.uniformLocation(pictures, "place")
        seam = gl.uniformLocation(pictures, "seam")
        shadowUniforms = gl.uniformLocation(shadows, "u")
        nothing = gl.make(gl.genVertexArrays)

        shadowMap = gl.make(gl.genTextures)
        gl.bindTexture(GL.texture2D, shadowMap)
        let n = Int32(LowPolyRenderer.shadowSize)
        gl.texImage(GL.texture2D, 0, Int32(GL.depthComponent24), n, n, 0, GL.depthComponent, GL.unsignedInt, nil)
        for (what, value) in [(GL.minFilter, GL.linear), (GL.magFilter, GL.linear), (GL.wrapS, GL.clampToEdge), (GL.wrapT, GL.clampToEdge),
                              (GL.compareMode, GL.compareToTexture), (GL.compareFunc, Int32(GL.lessOrEqual))] { gl.texParameter(GL.texture2D, what, value) }
        shadowBuffer = gl.make(gl.genFramebuffers)
        gl.bindFramebuffer(GL.framebuffer, shadowBuffer)
        gl.framebufferTexture(GL.framebuffer, GL.depthAttachment, GL.texture2D, shadowMap, 0)
        gl.drawBuffers(1, [0])
        gl.readBuffer(0)
        guard gl.checkFramebuffer(GL.framebuffer) == GL.framebufferComplete else { throw GraphicsError("Cannot draw shadows") }
        gl.bindFramebuffer(GL.framebuffer, 0)
        // Always on in OpenGL ES, which has no switch for it.
        if !OpenGL.embedded { gl.enable(GL.multisample) }
    }

    // MARK: - Pictures

    /// `pixels` are ARGB. Whatever size the layer had before, it has this one now.
    private func upload(_ pixels: [UInt32], _ k: Int, _ width: Int, _ height: Int) {
        while layers.count <= k {
            let t = gl.make(gl.genTextures)
            gl.bindTexture(GL.texture2D, t)
            for (what, value) in [(GL.minFilter, GL.nearest), (GL.magFilter, GL.nearest), (GL.wrapS, GL.clampToEdge), (GL.wrapT, GL.clampToEdge)] {
                gl.texParameter(GL.texture2D, what, value)
            }
            if OpenGL.embedded {
                gl.texParameter(GL.texture2D, GL.swizzleRed, GL.blue)
                gl.texParameter(GL.texture2D, GL.swizzleBlue, GL.red)
            }
            layers.append((t, 0, 0))
        }
        let w = Int32(width), h = Int32(height)
        // OpenGL ES cannot take blue first. There, the texture swaps it with red when it is read.
        let order = OpenGL.embedded ? GL.rgba : GL.bgra
        gl.bindTexture(GL.texture2D, layers[k].texture)
        pixels.withUnsafeBytes { bytes in
            if layers[k].width == w && layers[k].height == h {
                gl.texSubImage(GL.texture2D, 0, 0, 0, w, h, order, GL.unsignedByte, bytes.baseAddress)
            } else {
                gl.texImage(GL.texture2D, 0, Int32(GL.rgba8), w, h, 0, order, GL.unsignedByte, bytes.baseAddress)
                layers[k].width = w
                layers[k].height = h
            }
        }
    }

    private func upload(_ l: Layers) {
        for (k, pixels) in [l.back, l.player, l.front].enumerated() { upload(pixels, k, l.layerWidth, l.layerHeight) }
        uploadInterface(l)
    }
    /// What `draw` needs of it, after the game has changed.
    func refresh(_ view: PixelRenderer) {
        if view.interface.looks.shows.pixels {
            view.render()
            upload(view.layers)
        } else {
            view.renderInterface()
            uploadInterface(view.layers)
        }
    }

    private func uploadInterface(_ l: Layers) {
        while layers.count < 3 { upload([0], layers.count, 1, 1) }
        upload(l.ui, 3, l.width, l.height)
    }

    /// Where the view of the pixel art goes in the window. It may be cut off, or leave a border around it.
    private struct Frame { var x: Int32, y: Int32, w: Int32, h: Int32 }

    private func frame(_ view: Layers, scale: Int, width: Int32, height: Int32) -> Frame {
        let w = Int32(view.width * scale), h = Int32(view.height * scale)
        return Frame(x: (width - w) / 2, y: (height - h) / 2, w: w, h: h)
    }

    /// `cut` is where the pictures end, in game pixels at the top and at the bottom.
    private func show(_ which: [(layer: Int, at: Vec2)], _ view: Layers, cut: (top: Int, bottom: Int)? = nil, scale: Int, width: Int32, height: Int32) {
        let s = Int32(scale), f = frame(view, scale: scale, width: width, height: height)
        gl.viewport(0, 0, width, height)
        gl.disable(GL.depthTest)
        gl.enable(GL.blend)
        gl.blendFunc(GL.one, GL.oneMinusAlpha)
        gl.enable(GL.scissorTest)
        gl.scissor(f.x, height - f.y - f.h, f.w, f.h)
        gl.useProgram(pictures)
        gl.bindVertexArray(nothing)
        if let cut {
            let slope = Float(cut.top - cut.bottom) * Float(scale) / Float(f.h)
            gl.uniform2f(seam, Float(f.x) + Float(cut.bottom * scale) - slope * Float(height - f.y - f.h), slope)
        } else { gl.uniform2f(seam, 1e9, 0) }
        for (k, at) in which {
            let x = Float(f.x) + at.x, y = Float(f.y) + at.y
            let w = Float(layers[k].width * s), h = Float(layers[k].height * s)
            gl.bindTexture(GL.texture2D, layers[k].texture)
            gl.uniform4f(place, x / Float(width) * 2 - 1, 1 - y / Float(height) * 2, (x + w) / Float(width) * 2 - 1, 1 - (y + h) / Float(height) * 2)
            gl.drawArrays(GL.triangleStrip, 0, 4)
        }
        gl.disable(GL.scissorTest)
    }

    private func clear(_ x: Int32, _ y: Int32, _ w: Int32, _ h: Int32) {
        guard w > 0, h > 0 else { return }
        gl.enable(GL.scissorTest)
        gl.scissor(x, y, w, h)
        gl.clearColor(0x1A / 255, 0x14 / 255, 0x23 / 255, 1)
        gl.clear(GL.colorBit)
        gl.disable(GL.scissorTest)
    }

    /// Whatever there is to see: one look or the other, or both with a seam between them, and the interface on top. `frame` of
    /// the low-poly renderer comes first. Draws into whatever `target` is, 0 being the window.
    func draw(_ view: PixelRenderer, _ world: LowPolyRenderer?, blend: Float, scale: Int, width: Int32, height: Int32, target: UInt32 = 0) {
        let shows = view.interface.looks.shows
        if shows.triangles, let world {
            let w = Int32(world.picture.width), h = Int32(world.picture.height)
            if w == width && h == height { drawScene(world, width: w, height: h, target: target) } else {
                fitSmall(w, h)
                drawScene(world, width: w, height: h, target: small!.smooth)
                gl.bindFramebuffer(GL.readFramebuffer, small!.smooth)
                gl.bindFramebuffer(GL.drawFramebuffer, small!.plain)
                gl.blitFramebuffer(0, 0, w, h, 0, 0, w, h, GL.colorBit, UInt32(GL.nearest))
                gl.bindFramebuffer(GL.framebuffer, target)
                gl.viewport(0, 0, width, height)
                gl.disable(GL.depthTest)
                gl.disable(GL.blend)
                gl.useProgram(pictures)
                gl.bindVertexArray(nothing)
                gl.bindTexture(GL.texture2D, small!.texture)
                gl.uniform2f(seam, 1e9, 0)
                gl.uniform4f(place, -1, -1, 1, 1)
                gl.drawArrays(GL.triangleStrip, 0, 4)
            }
        }
        gl.bindFramebuffer(GL.framebuffer, target)
        if !shows.triangles { clear(0, 0, width, height) }
        if shows.pixels {
            // Layers land on screen pixels, not game pixels, so scrolling is several times finer than the art itself.
            let o = view.placement(blend: blend, scale: scale)
            show([(0, o.world), (1, o.player), (2, o.world)], view.layers, cut: shows.triangles ? view.interface.seam : nil, scale: scale, width: width, height: height)
            if shows.triangles {
                // In a window of an odd shape, both have the border that the pixel art needs.
                let f = frame(view.layers, scale: scale, width: width, height: height)
                clear(0, 0, f.x, height)
                clear(f.x + f.w, 0, width - f.x - f.w, height)
                clear(0, 0, width, height - f.y - f.h)
                clear(0, height - f.y, width, f.y)
            }
        }
        show([(3, .zero)], view.layers, scale: scale, width: width, height: height)
    }

    // MARK: - Triangles

    /// Where the scene is drawn if it is smaller than the view: with several samples a pixel, and then with one.
    private var small: (smooth: UInt32, plain: UInt32, texture: UInt32, color: UInt32, depth: UInt32, width: Int32, height: Int32)?

    private func fitSmall(_ width: Int32, _ height: Int32) {
        if let s = small, s.width == width, s.height == height { return }
        var s = small ?? (gl.make(gl.genFramebuffers), gl.make(gl.genFramebuffers), gl.make(gl.genTextures), gl.make(gl.genRenderbuffers), gl.make(gl.genRenderbuffers), 0, 0)
        (s.width, s.height) = (width, height)
        gl.bindFramebuffer(GL.framebuffer, s.smooth)
        for (buffer, format, place) in [(s.color, GL.rgba8, GL.colorAttachment), (s.depth, GL.depthComponent24, GL.depthAttachment)] {
            gl.bindRenderbuffer(GL.renderbuffer, buffer)
            gl.renderbufferStorage(GL.renderbuffer, 4, format, width, height)
            gl.framebufferRenderbuffer(GL.framebuffer, place, GL.renderbuffer, buffer)
        }
        gl.bindFramebuffer(GL.framebuffer, s.plain)
        gl.bindTexture(GL.texture2D, s.texture)
        gl.texImage(GL.texture2D, 0, Int32(GL.rgba8), width, height, 0, GL.rgba, GL.unsignedByte, nil)
        for (what, value) in [(GL.minFilter, GL.linear), (GL.magFilter, GL.linear), (GL.wrapS, GL.clampToEdge), (GL.wrapT, GL.clampToEdge)] {
            gl.texParameter(GL.texture2D, what, value)
        }
        gl.framebufferTexture(GL.framebuffer, GL.colorAttachment, GL.texture2D, s.texture, 0)
        small = s
    }

    private func take(_ scene: LowPolyRenderer) {
        for (slot, vertices) in scene.takeUploads() {
            if vertices.isEmpty {
                if slot != 0, var old = slots.removeValue(forKey: slot) {
                    gl.deleteVertexArrays(1, &old.array)
                    gl.deleteBuffers(1, &old.buffer)
                }
                continue
            }
            if slots[slot] == nil {
                let s = (array: gl.make(gl.genVertexArrays), buffer: gl.make(gl.genBuffers))
                gl.bindVertexArray(s.array)
                gl.bindBuffer(GL.arrayBuffer, s.buffer)
                let stride = Int32(MemoryLayout<Vertex>.stride)
                for (k, (count, type, offset)) in [(Int32(3), GL.float, 0), (3, GL.float, 12), (4, GL.unsignedByte, 24), (4, GL.unsignedByte, 28)].enumerated() {
                    gl.enableAttribute(UInt32(k))
                    gl.attribute(UInt32(k), count, type, type == GL.float ? 0 : 1, stride, UnsafeRawPointer(bitPattern: offset))
                }
                slots[slot] = s
            }
            gl.bindBuffer(GL.arrayBuffer, slots[slot]!.buffer)
            vertices.withUnsafeBytes { gl.bufferData(GL.arrayBuffer, $0.count, $0.baseAddress, slot == 0 ? GL.streamDraw : GL.staticDraw) }
        }
    }

    /// A new game starts with an empty world.
    func forgetScene() {
        for var s in slots.values {
            gl.deleteVertexArrays(1, &s.array)
            gl.deleteBuffers(1, &s.buffer)
        }
        slots = [:]
    }

    /// Makes room for the edges in a view of this size.
    private func fitEdges(_ view: Int32, _ width: Int32, _ height: Int32) {
        guard edgeSize != (width, height) else { return }
        edgeSize = (width, height)
        for (k, texture) in [edgeDepth, edgeKind, edgeSpread].enumerated() {
            gl.bindFramebuffer(GL.framebuffer, k == 2 ? spreadBuffer : edgeBuffer)
            gl.activeTexture(GL.texture0 + 1 + UInt32(k))
            gl.bindTexture(GL.texture2D, texture)
            if k == 0 {
                gl.texImage(GL.texture2D, 0, Int32(GL.depthComponent24), width, height, 0, GL.depthComponent, GL.unsignedInt, nil)
            } else {
                gl.texImage(GL.texture2D, 0, Int32(GL.rgba8), k == 2 ? view : width, height, 0, GL.rgba, GL.unsignedByte, nil)
            }
            for (what, value) in [(GL.minFilter, GL.nearest), (GL.magFilter, GL.nearest), (GL.wrapS, GL.clampToEdge), (GL.wrapT, GL.clampToEdge)] {
                gl.texParameter(GL.texture2D, what, value)
            }
            gl.framebufferTexture(GL.framebuffer, k == 0 ? GL.depthAttachment : GL.colorAttachment, GL.texture2D, texture, 0)
        }
        gl.activeTexture(GL.texture0)
    }

    private func drawScene(_ world: LowPolyRenderer, width: Int32, height: Int32, target: UInt32) {
        take(world)
        let fine = Int32(world.edgeScale)
        fitEdges(width, width * fine, height * fine)
        gl.enable(GL.depthTest)
        gl.disable(GL.blend)
        gl.depthMask(1)
        gl.depthFunc(GL.lessOrEqual)
        gl.bindFramebuffer(GL.framebuffer, shadowBuffer)
        gl.viewport(0, 0, Int32(LowPolyRenderer.shadowSize), Int32(LowPolyRenderer.shadowSize))
        gl.clear(GL.depthBit)
        gl.useProgram(shadows)
        gl.uniform4fv(shadowUniforms, Int32(Shaders.uniformCount), world.uniforms)
        var pass = LowPolyRenderer.Pass.shadow
        func begin() {
            gl.useProgram(lines)
            gl.uniform4fv(linesUniforms, Int32(Shaders.uniformCount), world.uniforms)
            gl.useProgram(spread)
            gl.uniform4fv(spreadUniforms, Int32(Shaders.uniformCount), world.uniforms)
            for s in scenes {
                gl.useProgram(s.program)
                gl.uniform4fv(s.uniforms, Int32(Shaders.uniformCount), world.uniforms)
            }
            gl.bindTexture(GL.texture2D, shadowMap)
            gl.blendFunc(GL.one, GL.oneMinusAlpha)
        }
        for d in world.draws {
            if d.pass != pass {
                if pass == .shadow { begin() }
                if pass == .edges {
                    gl.bindFramebuffer(GL.framebuffer, spreadBuffer)
                    gl.viewport(0, 0, width, height * fine)
                    gl.disable(GL.depthTest)
                    gl.useProgram(spread)
                    gl.bindVertexArray(nothing)
                    gl.drawArrays(GL.triangles, 0, 3)
                    gl.enable(GL.depthTest)
                }
                // First the edges, and then everything that is seen.
                if pass == .shadow || pass == .edges {
                    let edges = d.pass == .edges
                    gl.bindFramebuffer(GL.framebuffer, edges ? edgeBuffer : target)
                    gl.viewport(0, 0, edges ? width * fine : width, edges ? height * fine : height)
                    if edges { gl.clearColor(0, 0, 0, 0) } else { gl.clearColor(0.1, 0.12, 0.2, 1) }
                    gl.clear(GL.colorBit | GL.depthBit)
                }
                pass = d.pass
                gl.depthMask(pass.leavesDepth ? 1 : 0)
                if pass.blends { gl.enable(GL.blend) } else { gl.disable(GL.blend) }
                if pass == .sign { gl.disable(GL.depthTest) }
                if pass == .lines {
                    gl.useProgram(lines)
                    gl.bindVertexArray(nothing)
                    gl.drawArrays(GL.triangles, Int32(d.first), Int32(d.count))
                    continue
                }
                let scene = scenes[pass.mayBeGlass ? 1 : 0]
                gl.useProgram(scene.program)
                gl.uniform1f(scene.pass, Float(pass.rawValue))
            }
            guard let s = slots[d.slot] else { continue }
            gl.bindVertexArray(s.array)
            gl.drawArrays(GL.triangles, Int32(d.first), Int32(d.count))
        }
        gl.depthMask(1)
    }

    // MARK: - Captures

    /// Somewhere to draw that is not a window, and its pixels.
    private var canvas: (smooth: UInt32, plain: UInt32, width: Int32, height: Int32)?

    func capture(_ view: PixelRenderer, _ world: LowPolyRenderer, scale: Int, width: Int32, height: Int32) -> [UInt32] {
        if canvas == nil {
            let buffers = (gl.make(gl.genFramebuffers), gl.make(gl.genFramebuffers))
            for (buffer, samples) in [(buffers.0, Int32(4)), (buffers.1, 0)] {
                gl.bindFramebuffer(GL.framebuffer, buffer)
                for (format, place) in [(GL.rgba8, GL.colorAttachment), (GL.depthComponent24, GL.depthAttachment)] {
                    let r = gl.make(gl.genRenderbuffers)
                    gl.bindRenderbuffer(GL.renderbuffer, r)
                    gl.renderbufferStorage(GL.renderbuffer, samples, format, width, height)
                    gl.framebufferRenderbuffer(GL.framebuffer, place, GL.renderbuffer, r)
                }
            }
            canvas = (buffers.0, buffers.1, width, height)
        }
        let c = canvas!
        draw(view, world, blend: 1, scale: scale, width: width, height: height, target: c.smooth)
        gl.bindFramebuffer(GL.readFramebuffer, c.smooth)
        gl.bindFramebuffer(GL.drawFramebuffer, c.plain)
        gl.blitFramebuffer(0, 0, width, height, 0, 0, width, height, GL.colorBit, UInt32(GL.nearest))
        gl.bindFramebuffer(GL.framebuffer, c.plain)
        var up = [UInt32](repeating: 0, count: Int(width * height))
        up.withUnsafeMutableBytes { gl.readPixels(0, 0, width, height, GL.bgra, GL.unsignedByte, $0.baseAddress) }
        gl.bindFramebuffer(GL.framebuffer, 0)
        // OpenGL counts rows from the bottom.
        let w = Int(width), h = Int(height)
        return (0..<h).flatMap { y in up[((h - 1 - y) * w)..<((h - y) * w)] }
    }
}
