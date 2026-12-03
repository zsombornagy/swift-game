#if os(iOS)
import Darwin
#else
import CSDL2
#endif
import EmberwickCore

struct GraphicsError: Error, CustomStringConvertible {
    let description: String
    init(_ what: String) { description = what }
}

/// The few functions of OpenGL 3.3 this needs. All of them are in OpenGL ES 3.0 too, which is what an iPhone has.
struct OpenGL {
    #if os(iOS)
    static let embedded = true
    private static let header = "#version 300 es\nprecision highp float;\nprecision highp int;\nprecision highp sampler2D;\n"
    /// The app is linked with OpenGL ES, so its functions are among its own.
    private static func address(_ name: String) -> UnsafeMutableRawPointer? { dlsym(UnsafeMutableRawPointer(bitPattern: -2), name) }  // RTLD_DEFAULT
    #else
    static let embedded = false
    private static let header = "#version 330 core\n"
    /// SDL finds them, so there is nothing more to link.
    private static func address(_ name: String) -> UnsafeMutableRawPointer? { SDL_GL_GetProcAddress(name) }
    #endif

    let enable: @convention(c) (UInt32) -> Void
    let disable: @convention(c) (UInt32) -> Void
    let viewport: @convention(c) (Int32, Int32, Int32, Int32) -> Void
    let scissor: @convention(c) (Int32, Int32, Int32, Int32) -> Void
    let clear: @convention(c) (UInt32) -> Void
    let clearColor: @convention(c) (Float, Float, Float, Float) -> Void
    let depthFunc: @convention(c) (UInt32) -> Void
    let depthMask: @convention(c) (UInt8) -> Void
    let blendFunc: @convention(c) (UInt32, UInt32) -> Void
    let pixelStore: @convention(c) (UInt32, Int32) -> Void
    let readPixels: @convention(c) (Int32, Int32, Int32, Int32, UInt32, UInt32, UnsafeMutableRawPointer?) -> Void

    let createShader: @convention(c) (UInt32) -> UInt32
    let shaderSource: @convention(c) (UInt32, Int32, UnsafePointer<UnsafePointer<CChar>?>?, UnsafePointer<Int32>?) -> Void
    let compileShader: @convention(c) (UInt32) -> Void
    let getShader: @convention(c) (UInt32, UInt32, UnsafeMutablePointer<Int32>?) -> Void
    let shaderLog: @convention(c) (UInt32, Int32, UnsafeMutablePointer<Int32>?, UnsafeMutablePointer<CChar>?) -> Void
    let createProgram: @convention(c) () -> UInt32
    let attachShader: @convention(c) (UInt32, UInt32) -> Void
    let linkProgram: @convention(c) (UInt32) -> Void
    let getProgram: @convention(c) (UInt32, UInt32, UnsafeMutablePointer<Int32>?) -> Void
    let useProgram: @convention(c) (UInt32) -> Void
    let uniformLocation: @convention(c) (UInt32, UnsafePointer<CChar>?) -> Int32
    let uniform1i: @convention(c) (Int32, Int32) -> Void
    let uniform1f: @convention(c) (Int32, Float) -> Void
    let uniform2f: @convention(c) (Int32, Float, Float) -> Void
    let uniform4f: @convention(c) (Int32, Float, Float, Float, Float) -> Void
    let uniform4fv: @convention(c) (Int32, Int32, UnsafePointer<Float>?) -> Void

    let genBuffers: @convention(c) (Int32, UnsafeMutablePointer<UInt32>?) -> Void
    let deleteBuffers: @convention(c) (Int32, UnsafePointer<UInt32>?) -> Void
    let bindBuffer: @convention(c) (UInt32, UInt32) -> Void
    let bufferData: @convention(c) (UInt32, Int, UnsafeRawPointer?, UInt32) -> Void
    let genVertexArrays: @convention(c) (Int32, UnsafeMutablePointer<UInt32>?) -> Void
    let deleteVertexArrays: @convention(c) (Int32, UnsafePointer<UInt32>?) -> Void
    let bindVertexArray: @convention(c) (UInt32) -> Void
    let enableAttribute: @convention(c) (UInt32) -> Void
    let attribute: @convention(c) (UInt32, Int32, UInt32, UInt8, Int32, UnsafeRawPointer?) -> Void
    let drawArrays: @convention(c) (UInt32, Int32, Int32) -> Void
    let drawCopies: @convention(c) (UInt32, Int32, Int32, Int32) -> Void

    let genTextures: @convention(c) (Int32, UnsafeMutablePointer<UInt32>?) -> Void
    let deleteTextures: @convention(c) (Int32, UnsafePointer<UInt32>?) -> Void
    let activeTexture: @convention(c) (UInt32) -> Void
    let bindTexture: @convention(c) (UInt32, UInt32) -> Void
    let texParameter: @convention(c) (UInt32, UInt32, Int32) -> Void
    let texImage: @convention(c) (UInt32, Int32, Int32, Int32, Int32, Int32, UInt32, UInt32, UnsafeRawPointer?) -> Void
    let texSubImage: @convention(c) (UInt32, Int32, Int32, Int32, Int32, Int32, UInt32, UInt32, UnsafeRawPointer?) -> Void

    let genFramebuffers: @convention(c) (Int32, UnsafeMutablePointer<UInt32>?) -> Void
    let bindFramebuffer: @convention(c) (UInt32, UInt32) -> Void
    let framebufferTexture: @convention(c) (UInt32, UInt32, UInt32, UInt32, Int32) -> Void
    let drawBuffers: @convention(c) (Int32, UnsafePointer<UInt32>?) -> Void
    let readBuffer: @convention(c) (UInt32) -> Void
    let checkFramebuffer: @convention(c) (UInt32) -> UInt32
    let genRenderbuffers: @convention(c) (Int32, UnsafeMutablePointer<UInt32>?) -> Void
    let bindRenderbuffer: @convention(c) (UInt32, UInt32) -> Void
    let renderbufferStorage: @convention(c) (UInt32, Int32, UInt32, Int32, Int32) -> Void
    let framebufferRenderbuffer: @convention(c) (UInt32, UInt32, UInt32, UInt32) -> Void
    let blitFramebuffer: @convention(c) (Int32, Int32, Int32, Int32, Int32, Int32, Int32, Int32, UInt32, UInt32) -> Void

    /// Needs a context.
    init() throws(GraphicsError) {
        func find<F>(_ name: String) throws(GraphicsError) -> F {
            guard let p = Self.address("gl" + name) else { throw GraphicsError("OpenGL has no gl\(name)") }
            return unsafeBitCast(p, to: F.self)
        }
        enable = try find("Enable"); disable = try find("Disable"); viewport = try find("Viewport"); scissor = try find("Scissor")
        clear = try find("Clear"); clearColor = try find("ClearColor"); depthFunc = try find("DepthFunc"); depthMask = try find("DepthMask")
        blendFunc = try find("BlendFunc"); pixelStore = try find("PixelStorei"); readPixels = try find("ReadPixels")
        createShader = try find("CreateShader"); shaderSource = try find("ShaderSource"); compileShader = try find("CompileShader")
        getShader = try find("GetShaderiv"); shaderLog = try find("GetShaderInfoLog"); createProgram = try find("CreateProgram")
        attachShader = try find("AttachShader"); linkProgram = try find("LinkProgram"); getProgram = try find("GetProgramiv")
        useProgram = try find("UseProgram"); uniformLocation = try find("GetUniformLocation"); uniform1i = try find("Uniform1i")
        uniform1f = try find("Uniform1f"); uniform2f = try find("Uniform2f"); uniform4f = try find("Uniform4f"); uniform4fv = try find("Uniform4fv")
        genBuffers = try find("GenBuffers"); deleteBuffers = try find("DeleteBuffers"); bindBuffer = try find("BindBuffer"); bufferData = try find("BufferData")
        genVertexArrays = try find("GenVertexArrays"); deleteVertexArrays = try find("DeleteVertexArrays"); bindVertexArray = try find("BindVertexArray")
        enableAttribute = try find("EnableVertexAttribArray"); attribute = try find("VertexAttribPointer"); drawArrays = try find("DrawArrays")
        drawCopies = try find("DrawArraysInstanced")
        genTextures = try find("GenTextures"); deleteTextures = try find("DeleteTextures"); activeTexture = try find("ActiveTexture")
        bindTexture = try find("BindTexture"); texParameter = try find("TexParameteri"); texImage = try find("TexImage2D"); texSubImage = try find("TexSubImage2D")
        genFramebuffers = try find("GenFramebuffers"); bindFramebuffer = try find("BindFramebuffer"); framebufferTexture = try find("FramebufferTexture2D")
        drawBuffers = try find("DrawBuffers"); readBuffer = try find("ReadBuffer"); checkFramebuffer = try find("CheckFramebufferStatus")
        genRenderbuffers = try find("GenRenderbuffers"); bindRenderbuffer = try find("BindRenderbuffer")
        renderbufferStorage = try find("RenderbufferStorageMultisample"); framebufferRenderbuffer = try find("FramebufferRenderbuffer")
        blitFramebuffer = try find("BlitFramebuffer")
    }

    func program(_ vertex: String, _ fragment: String) throws(GraphicsError) -> UInt32 {
        let p = createProgram()
        for (kind, text) in [(GL.vertexShader, vertex), (GL.fragmentShader, fragment)] {
            let s = createShader(kind)
            (Self.header + text).withCString { c in
                var source: UnsafePointer<CChar>? = c
                shaderSource(s, 1, &source, nil)
            }
            compileShader(s)
            var fine: Int32 = 0
            getShader(s, GL.compileStatus, &fine)
            if fine == 0 {
                var log = [CChar](repeating: 0, count: 2048)
                shaderLog(s, 2047, nil, &log)
                throw GraphicsError("A shader does not compile. " + log.withUnsafeBufferPointer { String(cString: $0.baseAddress!) })
            }
            attachShader(p, s)
        }
        linkProgram(p)
        var fine: Int32 = 0
        getProgram(p, GL.linkStatus, &fine)
        if fine == 0 { throw GraphicsError("The shaders do not fit together") }
        return p
    }

    func make(_ maker: (Int32, UnsafeMutablePointer<UInt32>?) -> Void) -> UInt32 {
        var n: UInt32 = 0
        maker(1, &n)
        return n
    }
}

/// Their numbers, from the OpenGL specification.
enum GL {
    static let triangles: UInt32 = 4, triangleStrip: UInt32 = 5, float: UInt32 = 0x1406, unsignedByte: UInt32 = 0x1401, unsignedInt: UInt32 = 0x1405
    static let depthTest: UInt32 = 0x0B71, blend: UInt32 = 0x0BE2, scissorTest: UInt32 = 0x0C11, multisample: UInt32 = 0x809D
    static let less: UInt32 = 0x0201, lessOrEqual: UInt32 = 0x0203, greater: UInt32 = 0x0204
    static let one: UInt32 = 1, oneMinusAlpha: UInt32 = 0x0303
    static let colorBit: UInt32 = 0x4000, depthBit: UInt32 = 0x0100
    static let vertexShader: UInt32 = 0x8B31, fragmentShader: UInt32 = 0x8B30, compileStatus: UInt32 = 0x8B81, linkStatus: UInt32 = 0x8B82
    static let arrayBuffer: UInt32 = 0x8892, staticDraw: UInt32 = 0x88E4, streamDraw: UInt32 = 0x88E0
    static let texture2D: UInt32 = 0x0DE1, texture0: UInt32 = 0x84C0
    static let minFilter: UInt32 = 0x2801, magFilter: UInt32 = 0x2800, wrapS: UInt32 = 0x2802, wrapT: UInt32 = 0x2803
    static let nearest: Int32 = 0x2600, linear: Int32 = 0x2601, clampToEdge: Int32 = 0x812F
    static let compareMode: UInt32 = 0x884C, compareFunc: UInt32 = 0x884D, compareToTexture: Int32 = 0x884E
    static let depthComponent: UInt32 = 0x1902, depthComponent24: UInt32 = 0x81A6, rgba8: UInt32 = 0x8058, rgba: UInt32 = 0x1908, bgra: UInt32 = 0x80E1
    static let swizzleRed: UInt32 = 0x8E42, swizzleBlue: UInt32 = 0x8E44, red: Int32 = 0x1903, blue: Int32 = 0x1905
    static let framebuffer: UInt32 = 0x8D40, readFramebuffer: UInt32 = 0x8CA8, drawFramebuffer: UInt32 = 0x8CA9, renderbuffer: UInt32 = 0x8D41
    static let colorAttachment: UInt32 = 0x8CE0, depthAttachment: UInt32 = 0x8D00, framebufferComplete: UInt32 = 0x8CD5
}
