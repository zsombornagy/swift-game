/// What the graphics card runs. The same text works in OpenGL 3.3 and in WebGL 2, apart from the first line, which the
/// platform adds. Whoever draws has to set only `u`, `pass` and `shadowMap`.
///
/// As in the pixel art, light, mist, clouds and waves are computed at fixed places in the world.
public enum Shaders {
    /// How many groups of four numbers `u` holds.
    public static let uniformCount = Uniforms.count

    /// Out of the palette, so that a theme changes it.
    private static func color(_ key: Character) -> String {
        let p = Paint(key)
        return "(vec3(\(Int(p.r)), \(Int(p.g)), \(Int(p.b))) / 255.0)"
    }

    private static let shared = """
    uniform vec4 u[\(Uniforms.count)];
    uniform float pass;
    const float PI = 3.14159265;
    // Where a ray of sunlight through this point meets level ground. Using that as the place in the shadow map keeps
    // shadows perfectly still on the ground, however the camera moves and however slowly the sun does.
    vec3 shadowPlace(vec3 p) {
        vec2 ground = p.xz + u[\(Uniforms.sun)].xy * p.y;
        return vec3((ground - u[\(Uniforms.shadowArea)].xy) / u[\(Uniforms.shadowArea)].zw, (50.0 - p.y) / 130.0);
    }
    uint hash(ivec2 p) {
        uint h = uint(p.x) * 0x27D4EB2Du ^ uint(p.y) * 0x165667B1u;
        h = (h ^ (h >> 15)) * 0x85EBCA77u;
        h = (h ^ (h >> 13)) * 0xC2B2AE3Du;
        return h ^ (h >> 16);
    }
    float cell(ivec2 p) { return float(hash(p) >> 8) / 16777216.0; }
    float noise(vec2 p) {
        vec2 f = floor(p), t = p - f;
        ivec2 i = ivec2(f);
        t = t * t * (3.0 - 2.0 * t);
        return mix(mix(cell(i), cell(i + ivec2(1, 0)), t.x), mix(cell(i + ivec2(0, 1)), cell(i + ivec2(1, 1)), t.x), t.y);
    }

    """

    private static let move = """
    layout(location = 0) in vec3 position;
    layout(location = 1) in vec3 normal;
    layout(location = 2) in vec4 color;
    layout(location = 3) in vec4 extra;
    vec3 moved() {
        vec3 p = position;
        float time = u[\(Uniforms.origin)].w, sway = extra.x;
        float material = floor(extra.z * 255.0 + 0.5);
        if (material == 2.0) {
            p.y += sin(p.x * 0.11 + time * 0.021) * 0.7 + sin(p.z * 0.16 - time * 0.027 + p.x * 0.05) * 0.6;
            p.y += (noise(p.xz * 0.12 + time * 0.006) - 0.5) * 1.6;
        } else if (sway > 0.0 && material < 5.5) {
            // Gusts travel over the land.
            float gust = sin(time * 0.035 - p.x * 0.03 - p.z * 0.016) + 0.35 * sin(time * 0.083 + p.x * 0.11 + p.y * 0.1);
            // A clump of leaves moves in one piece, and less than loose ones. All its corners know where in the gust it is.
            float turn = (floor(extra.y * 255.0 + 0.5) - 1.0) / 254.0 * 2.0 * PI;
            if (material == 5.0 && turn >= 0.0) gust = 0.55 * sin(time * 0.035 - turn) + 0.12 * sin(time * 0.061 - turn * 3.0);
            p.x += gust * sway * 2.4;
            p.z += gust * sway * 0.9;
            if (material == 1.0) {
                vec2 away = p.xz - u[\(Uniforms.player)].xy;
                float near = max(0.0, 1.0 - length(away) / 15.0);
                p.xz += away / max(length(away), 1.0) * near * sway * 9.0;
                p.y -= near * sway * 4.0;
            }
        }
        return p;
    }

    """

    public static let shadowVertex = shared + move + """
    void main() {
        vec3 s = shadowPlace(moved());
        gl_Position = vec4(s.xy, s.z, 1.0);
    }
    """

    public static let shadowFragment = """
    void main() {}
    """

    public static let vertex = shared + move + """
    out vec3 at;
    out vec3 face;
    out vec4 paint;
    out vec4 kind;
    // The air between here and the viewer: its color, how much of it there is, and what the lamps add to it. And the shadow of clouds.
    // All of this changes slowly from place to place, so the corners are enough, and the pixels are spared the work.
    out vec4 mist;
    out vec4 air;
    uniform highp sampler2DShadow shadowMap;

    // Along a straight line, the light that mist throws back has an exact answer.
    vec3 litAir(vec3 toEye) {
        vec3 sum = vec3(0.0);
        int count = int(u[\(Uniforms.filter)].w);
        for (int i = 0; i < count; i++) {
            vec4 place = u[\(Uniforms.lamps) + i * 2];
            vec3 to = place.xyz - at;
            float along = dot(to, toEye), off2 = max(0.0, dot(to, to) - along * along), r2 = place.w * place.w;
            if (off2 >= r2) continue;
            float h = sqrt(off2 + r2 * 0.012), edge = 1.0 - off2 / r2;
            sum += u[\(Uniforms.lamps) + 1 + i * 2].rgb * (atan((160.0 - along) / h) + atan(along / h)) / h * place.w * edge * edge;
        }
        sum *= 0.055;
        // However many lamps there are, they never burn out to white.
        return sum / (1.0 + 1.15 * max(sum.r, max(sum.g, sum.b)));
    }

    // How much of the way to the viewer lies in the sun: shafts between the trees.
    float shafts(vec3 toEye) {
        // Leaves are small and many. Half of it is enough for them.
        int steps = extra.z > 0.018 && extra.z < 0.022 ? 5 : 10;
        float sum = 0.0, way = max(0.0, 70.0 - at.y) / max(toEye.y, 0.3);
        for (int i = 0; i < steps; i++) {
            vec3 s = shadowPlace(at + toEye * way * (float(i) + 0.5) / float(steps)) * 0.5 + 0.5;
            // Not `textureLod`: browsers on Windows turn that into something Direct3D only allows in fragment shaders.
            sum += texture(shadowMap, vec3(s.xy, s.z - 0.002));
        }
        return sum / float(steps);
    }

    void breathe() {
        float time = u[\(Uniforms.origin)].w, strength = u[\(Uniforms.ambient)].w * 0.50;
        vec3 eye = u[\(Uniforms.eye)].xyz, toEye = normalize(eye + u[\(Uniforms.origin)].xyz - at);
        vec3 shade = u[\(Uniforms.shade)].rgb, light = u[\(Uniforms.light)].rgb;
        // It lies low, drifts in banks, and parts around the player.
        vec2 m = (at + toEye * 12.0).xz;
        float bank = noise(vec2(m.x * 0.0085 - time * 0.0016, m.y * 0.013)) * 0.6 + noise(vec2(m.x * 0.022 + time * 0.0021, m.y * 0.033 + 7.0)) * 0.4;
        float parted = smoothstep(22.0, 120.0, length(at.xz - u[\(Uniforms.player)].xy));
        float column = exp(-max(at.y + 4.0, -6.0) / 15.0) / max(toEye.y, 0.3);
        float fog = 1.0 - exp(-column * (0.15 + 1.35 * smoothstep(0.22, 0.80, bank)) * u[\(Uniforms.sun)].w * (0.25 + 0.75 * parted));
        float depth = smoothstep(1.02, 1.55, distance(eye, at - u[\(Uniforms.origin)].xyz) / length(eye));
        float beam = strength > 0.01 ? shafts(toEye) : 0.0;
        mist = vec4(mix(shade * 1.55 + 0.03, light * 0.94, beam * min(1.0, strength * 2.2)), max(fog * 0.85, max(depth * 0.50, beam * beam * strength * 0.30)));
        air.rgb = litAir(toEye) * u[\(Uniforms.light)].w;
        float clouds = u[\(Uniforms.sun)].z;
        vec2 c = vec2(at.x * 0.0052 - time * 0.0011, at.z * 0.0075 + time * 0.0004);
        air.a = clouds > 0.0 ? 1.0 - clouds * smoothstep(0.50, 0.68, noise(c) * 0.67 + noise(c * 2.0 + 17.3) * 0.33) : 1.0;
    }

    void main() {
        at = moved();
        face = normal;
        paint = color;
        kind = extra;
        vec3 p = at - u[\(Uniforms.origin)].xyz;
        mat4 view = mat4(u[0], u[1], u[2], u[3]);
        gl_Position = view * vec4(p, 1.0);
        mist = vec4(0.0);
        air = vec4(0.0, 0.0, 0.0, 1.0);
        if (pass == 1.0) {
            float material = floor(extra.z * 255.0 + 0.5), wide = material == 4.0 || extra.w < 0.5 ? extra.w : (extra.w - 0.51) / 0.49;
            // The steeper a face is, the further back its line has to be, or it would cover the face itself. Round things and figures do not need it.
            vec3 back = normalize(u[\(Uniforms.eye)].xyz);
            float facing = max(abs(dot(normal, back)), 0.10);
            float far = material == 4.0 || material == 5.0 ? 2.5 : 1.6 + (wide * \(lineWidth) + 0.5) * sqrt(1.0 - min(facing * facing, 1.0)) / facing;
            vec4 behind = view * vec4(p - back * far, 1.0);
            gl_Position.z = behind.z / behind.w * gl_Position.w;
            mist = vec4(wide, far / \(deepest), 0.0, 1.0);
            return;
        }
        // No triangle is so large that it reaches into the view from out there.
        if (max(abs(gl_Position.x), abs(gl_Position.y)) < gl_Position.w * 1.7) breathe();
    }
    """

    /// For the passes `cut`, `veil` and `glass`. A shader that may leave pixels out keeps the graphics card from skipping what is
    /// hidden, so everything else has one that cannot.
    public static let glassFragment = "#define GLASS\n" + fragment
    public static let fragment = shared + """
    uniform highp sampler2DShadow shadowMap;
    in vec3 at;
    in vec3 face;
    in vec4 paint;
    in vec4 kind;
    in vec4 mist;
    in vec4 air;
    out vec4 result;

    float clear(vec3 p, vec4 kind) {
        if (kind.w < 0.5 || (kind.z > 0.001 && kind.z < 0.018)) return 0.0;
        float most = 0.0;
        for (int i = 0; i < \(Uniforms.windowLimit); i++) {
            vec4 w = u[\(Uniforms.windows) + i];
            if (w.w <= 0.0) continue;
            vec3 way = normalize(u[\(Uniforms.eye)].xyz + u[\(Uniforms.origin)].xyz - w.xyz), off = p - w.xyz;
            float nearer = dot(off, way);
            most = max(most, (1.0 - smoothstep(w.w * 0.55, w.w, length(off - way * nearer))) * smoothstep(0.0, 5.0, nearer));
        }
        return most;
    }

    float sunlight(vec3 p, vec3 n) {
        vec3 s = shadowPlace(p + n * 1.1) * 0.5 + 0.5;
        if (s.x < 0.0 || s.y < 0.0 || s.x > 1.0 || s.y > 1.0) return 1.0;
        s.z -= 0.0022;
        vec2 t = 1.0 / vec2(textureSize(shadowMap, 0));
        float sum = 0.0;
        // Each of them blends four texels already.
        for (int i = 0; i < 4; i++) sum += texture(shadowMap, vec3(s.xy + vec2(float(i & 1) - 0.5, float(i >> 1) - 0.5) * t * 2.2, s.z));
        return sum / 4.0;
    }

    float lum(vec3 c) { return dot(c, vec3(0.30, 0.55, 0.15)); }

    // What is drawn on the ground, as in the pixel art: patches of three tones, tufts in drifts, stones on the paths and a lip of turf beside
    // them. All of it lies still in the world and has edges as soft as one pixel is wide, so it does not shimmer.
    float inside(float d, float soft) { return clamp(0.5 - d / soft, 0.0, 1.0); }
    // How far a place is from a blade of grass that narrows from its foot to its tip, less than nothing within it.
    float blade(vec2 p, vec2 foot, vec2 tip, float wide) {
        vec2 a = p - foot, b = tip - foot;
        float t = clamp(dot(a, b) / dot(b, b), 0.0, 1.0);
        return length(a - b * t) - wide * (1.0 - t * 0.85);
    }
    vec3 drawing(vec3 c, int land, vec2 p, float edge) {
        vec2 soft2 = fwidth(p);
        float soft = max(max(soft2.x, soft2.y), 0.05);
        bool grass = land >= \(Ground.meadow.rawValue) && land <= \(Ground.fen.rawValue), path = land == \(Ground.path.rawValue), snow = land == \(Ground.snow.rawValue);
        bool fen = land == \(Ground.fen.rawValue), sand = land == \(Ground.sand.rawValue);
        if (land > \(Ground.path.rawValue)) return c;
        vec3 dark = c * vec3(0.62, 0.68, 0.80), shade = c * vec3(0.80, 0.85, 0.92), light = c * vec3(1.20, 1.15, 1.02);
        if (path) { shade = c * vec3(0.89, 0.89, 0.92); light = c * vec3(1.15, 1.12, 1.04); }
        if (sand) { shade = c * vec3(0.91, 0.92, 0.95); light = c * vec3(1.10, 1.09, 1.04); }
        // It is dark there, and less would not be seen.
        if (fen) { dark = c * vec3(0.48, 0.55, 0.66); shade = c * vec3(0.70, 0.78, 0.86); light = c * vec3(1.42, 1.34, 1.06); }
        if (snow) { dark = c * vec3(0.74, 0.82, 0.94); shade = c * vec3(0.84, 0.90, 0.99); light = c * 1.08; }
        vec2 q = p;
        // One tone of grass meets the next in a fringe of blades.
        if (grass) {
            float column = p.x / 2.4, side = abs(fract(column) - 0.5) * 2.0;
            q.y += (1.0 - side) * (2.0 + 5.0 * cell(ivec2(int(floor(column)), 500)));
        }
        float size = path ? 0.062 : snow || sand ? 0.030 : 0.042;
        float v = noise(q * vec2(size, size * 1.25)) * 0.66 + noise(vec2(q.x * 0.8 + q.y * 0.75, q.y * 1.0 - q.x * 0.6) * size * 2.1 + 31.0) * 0.34, dv = max(fwidth(v), 0.002);
        vec3 col = mix(c, light, clamp((v - 0.60) / dv + 0.5, 0.0, 1.0));
        col = mix(col, shade, clamp(((path ? 0.37 : 0.40) - v) / dv + 0.5, 0.0, 1.0));
        if (grass) {
            // Tufts, in drifts.
            vec2 box = vec2(12.0, 11.0), at0 = floor(p / box);
            ivec2 i = ivec2(at0);
            uint h = hash(i + ivec2(7000, 0));
            if (float(h & 255u) / 255.0 < noise(at0 * 0.21 + 33.0) * 1.1 - 0.22) {
                vec2 l = p - (at0 + 0.5) * box - vec2(float(h >> 8 & 15u) / 15.0 - 0.5, float(h >> 12 & 15u) / 15.0 - 0.5) * vec2(4.0, 3.0) - vec2(0.0, 2.4);
                l.x *= (h & 0x10000u) == 0u ? 1.0 : -1.0;
                float a = min(blade(l, vec2(-0.5, 0.0), vec2(-3.0, -3.0), 0.75), min(blade(l, vec2(0.0, 0.0), vec2(0.4, -5.0), 0.80), blade(l, vec2(0.6, 0.0), vec2(2.9, -3.8), 0.75)));
                col = mix(col, mix(dark, light, smoothstep(-1.2, -4.2, l.y)), inside(a, soft));
            }
        } else if (path) {
            vec2 box = vec2(13.0, 11.0), at0 = floor(p / box);
            uint h = hash(ivec2(at0) + ivec2(3000, 0));
            if (h % 5u == 0u && edge > 2.5) {
                vec2 l = p - (at0 + 0.5) * box - vec2(float(h >> 8 & 15u) / 15.0 - 0.5, float(h >> 12 & 15u) / 15.0 - 0.5) * vec2(7.0, 5.0);
                float r = 1.2 + float(h >> 16 & 7u) * 0.12;
                col = mix(col, dark, inside(length((l - vec2(0.2, 0.6)) * vec2(0.8, 1.0)) - r, soft));
                col = mix(col, mix(vec3(lum(light)), light, 0.35) * 1.08, inside(length(l * vec2(0.8, 1.0)) - r, soft));
            }
        }
        if (grass) {
            // Three small things in a group: daisies, fallen leaves or moss.
            vec2 box = vec2(23.0, 19.0), at0 = floor(p / box + 0.37);
            uint h = hash(ivec2(at0) + ivec2(9000, 0));
            if (h % 3u != 0u && noise(at0 * 0.35 + 60.0) > (land == \(Ground.meadow.rawValue) ? 0.60 : 0.50)) {
                vec2 l = p - (at0 + 0.13) * box - vec2(float(h >> 4 & 7u), float(h >> 7 & 7u)) * 0.6 + 2.0;
                for (int k = 0; k < 3; k++) {
                    uint r = h >> (10 + k * 6);
                    vec2 o = l - vec2(float(k) * 3.4 - 3.4, float(r & 7u) * 0.7 - 2.4);
                    float turn = float(r >> 3 & 7u) * 0.8;
                    o = vec2(o.x * cos(turn) + o.y * sin(turn), o.y * cos(turn) - o.x * sin(turn));
                    if (land == \(Ground.meadow.rawValue)) {
                        float far = length(o), petals = 1.15 + 0.45 * cos(atan(o.y, o.x + 0.0001) * 5.0);
                        col = mix(col, \(color("W")), inside(far - petals, soft));
                        col = mix(col, \(color("y")), inside(far - 0.5, soft));
                    } else if (fen) {
                        col = mix(col, mix(light, shade, 0.2), inside(length(o * vec2(0.6, 1.0)) - 1.5, soft));
                    } else {
                        vec3 leaf = (r & 1u) == 0u ? \(color("R")) : \(color("o"));
                        col = mix(col, leaf, inside(length(vec2(o.x * 0.55, abs(o.y) + 0.35)) - 1.05, soft));
                    }
                }
            }
        } else if (snow || sand) {
            // What the wind leaves behind: short, bent ridges, lit on one side.
            vec2 box = vec2(31.0, 13.0), at0 = floor(p / box);
            uint h = hash(ivec2(at0) + ivec2(5000, 0));
            if (noise(at0 * 0.4 + 12.0) > 0.46 && h % 4u != 0u) {
                vec2 l = p - (at0 + 0.5) * box - vec2(float(h >> 8 & 7u) - 3.5, float(h >> 11 & 7u) * 0.6 - 2.1);
                float half_ = 6.0 + float(h >> 14 & 7u) * 0.7, t = clamp(l.x / half_, -1.0, 1.0);
                l.y += (1.0 - t * t) * 2.2 - 1.1;
                float wide = 0.75 * (1.0 - t * t);
                col = mix(col, dark, inside(abs(l.y) - wide, soft) * step(abs(l.x), half_) * 0.75);
                col = mix(col, light, inside(abs(l.y - 1.2) - wide * 0.7, soft) * step(abs(l.x), half_));
            }
        }
        // The lip.
        float ragged = 0.9 + 1.3 * noise(p * 0.45);
        if (path) col = mix(col, dark, inside(edge - ragged, soft));
        return col;
    }

    void main() {
        vec3 filterColor = u[\(Uniforms.filter)].rgb;
        float time = u[\(Uniforms.origin)].w, glow = kind.y, material = floor(kind.z * 255.0 + 0.5);
        if (material == 3.0) { result = vec4(paint.rgb * paint.a * filterColor * 0.75, 0.0); return; }
        // What hides the player turns to glass around them, the more the nearer to the middle. `cut` leaves out that part,
        // `veil` finds out which of its faces are in front, and `glass` draws those.
        float glass = 0.0;
    #ifdef GLASS
        glass = clear(at, kind);
        if (pass <= 3.0 ? glass > 0.0 : glass <= 0.0) discard;
        if (pass == 5.0) { result = vec4(0.0); return; }
        // Water is drawn before the lines, and would not hide those below it.
        if (pass == 1.0) {
            if (at.y < \(GroundBuilder.waterLevel)) discard;
            result = vec4(mist.xy, 0.0, 1.0);
            return;
        }
    #endif

        vec3 shade = u[\(Uniforms.shade)].rgb, light = u[\(Uniforms.light)].rgb;
        vec3 toEye = normalize(u[\(Uniforms.eye)].xyz + u[\(Uniforms.origin)].xyz - at);
        bool figure = material == 4.0, leaf = material == 5.0;
        bool drawn = material == 6.0, ground = drawn || (material <= 1.0 && kind.w < 0.5);
        if (leaf || drawn) glow = 0.0;
        vec3 n = normalize(face), albedo = paint.rgb;
        if (drawn) albedo = drawing(albedo, int(kind.y * 255.0 + 0.5), at.xz, kind.x * \(GroundBuilder.reach));
        float alpha = paint.a * (1.0 - glass * 0.70), shine = 0.0, foam = 0.0;
        vec2 slope = u[\(Uniforms.sun)].xy;
        vec3 sun = normalize(vec3(-slope.x, 1.0, -slope.y));
        if (material == 2.0) {
            n = normalize(cross(dFdx(at), dFdy(at)));
            if (n.y < 0.0) n = -n;
            // Foam rolls in toward the shore, in broken lines.
            float shore = kind.w, broken = noise(at.xz * 0.09 + time * 0.004);
            float line = 0.5 + 0.5 * sin(shore * 13.0 - time * 0.03 + broken * 5.0);
            foam = smoothstep(0.86, 0.95, line * 0.45 + shore * 0.62 + (broken - 0.5) * 0.3);
            n = normalize(mix(vec3(0.0, 1.0, 0.0), n, 0.5));
            shine = pow(max(dot(reflect(-toEye, n), normalize(sun + vec3(0.0, 0.0, -0.9))), 0.0), 60.0);
        } else if (!leaf && dot(n, toEye) < 0.0) n = -n;

        float strength = u[\(Uniforms.ambient)].w * 0.50;
        float facing = min(max(dot(n, sun), 0.0) / sun.y, 1.35);
        // Things are light, half light or dark, with soft steps between. On the ground, those would draw lines around the hills.
        if (!ground) facing = 0.15 + 0.50 * smoothstep(0.30, 0.42, facing) + 0.50 * smoothstep(0.80, 0.92, facing);
        float direct = strength > 0.01 ? facing * sunlight(at, n * (leaf ? 4.0 : 1.0)) : 0.0;
        float open = 0.76 + 0.26 * dot(n, normalize(vec3(-0.45, 0.85, 0.40)));
        float lit = direct * strength * 2.0 * air.a;

        vec3 lamps = vec3(0.0);
        int count = int(u[\(Uniforms.filter)].w);
        for (int i = 0; i < count; i++) {
            vec4 place = u[\(Uniforms.lamps) + i * 2];
            vec3 to = place.xyz - at;
            float far = dot(to, to) / (place.w * place.w);
            if (far >= 1.0) continue;
            float fall = (1.0 - far) * (1.0 - far), facing = dot(n, normalize(to + vec3(0.0, 4.0, 0.0)));
            lamps += u[\(Uniforms.lamps) + 1 + i * 2].rgb * fall * (0.2 + 0.8 * max(facing, 0.0));
        }
        // The wave of light in the ending.
        vec4 ring = u[\(Uniforms.ring)];
        if (ring.w > 0.0) {
            float off = (length(at.xz - ring.xy) - ring.z) / ring.w;
            lamps += u[\(Uniforms.ringColor)].rgb * exp(-off * off * 3.0);
        }
        lamps /= 1.0 + 0.42 * max(lamps.r, lamps.g);

        vec3 col;
        if (material == 2.0) {
            col = mix(shade * 0.9, light, 0.10 + 0.25 * kind.w + foam * 0.4 + shine * 0.9 + (n.x - n.z) * 0.12);
            col = mix(col, albedo * (shade + light * 0.6), 0.35);
            alpha = max(alpha, 0.9);
        } else {
            // Two colors to a land, one for light and one for shade, and everything moves between them, some of its own color kept.
            float t = (0.20 + 0.80 * lum(albedo)) * (0.28 * open + lit * 0.80);
            vec3 two = mix(shade, light, clamp(t * 1.25, 0.0, 1.0));
            vec3 own = albedo * (mix(shade * 2.2 + 0.05, light * 1.14, clamp(0.10 * open + lit * 0.80, 0.0, 1.1)));
            col = mix(two, own, figure ? 0.90 : 0.68);
            float rim = pow(1.0 - clamp(dot(n, toEye), 0.0, 1.0), 2.5);
            if (!ground) col += light * rim * (figure ? 0.22 + 0.34 * lit : 0.08 + 0.26 * lit);
        }
        // The side of a crown away from the sun is darker than other things in the shade, or it looks flat.
        if (leaf) col *= mix(1.0, 0.70 + 0.30 * smoothstep(0.05, 0.60, direct), min(strength * 2.0, 1.0));
        // Stronger colors, but not in the light of lamps and in the mist.
        col = max(mix(vec3(lum(col)), col, 1.25), 0.0);
        col += albedo * lamps * u[\(Uniforms.shade)].w * (figure ? 0.62 : 1.0);
        col = mix(col, max(col, albedo * 1.12), glow);
        col = mix(col, mist.rgb, mist.a * (1.0 - glow * 0.7) * (figure ? 0.75 : 1.0));
        col += air.rgb * (figure ? 0.30 : 1.0);
        result = vec4(col * filterColor * alpha, alpha);
    }
    """

    /// How wide lines are, in game pixels, and how far back they can be.
    private static let lineWidth: Float = 0.9, deepest: Float = 17
    /// Covers the view with one triangle.
    public static let linesVertex = """
    void main() { gl_Position = vec4(gl_VertexID == 1 ? 3.0 : -1.0, gl_VertexID == 2 ? 3.0 : -1.0, 0.0, 1.0); }
    """
    /// What the next two share. Everything is in pixels of the picture of edges, which may have several for each one on the screen:
    /// `fine` in a row.
    private static let around = """
    uniform vec4 u[\(Uniforms.count)];
    uniform highp sampler2D edgeDepth;
    uniform sampler2D edgeKind;
    out vec4 result;
    // How far from the viewer.
    float away(float z) { return -0.5333333 * length(u[\(Uniforms.eye)].xyz) / (z * 2.0 - 1.0 - 1.1333333); }
    float wide() { return \(lineWidth) * float(textureSize(edgeDepth, 0).y) / (2.0 * \(LowPolyRenderer.lens) * length(u[\(Uniforms.eye)].xyz)); }
    // Every pixel, or for wide lines every second or third, so that they do not take longer. The closest come first.
    float apart(float radius) { return max(1.0, floor(radius / 4.0)); }
    float place(int i, float fine) {
        float side = (i & 1) == 0 ? 1.0 : -1.0;
        return fine > 1.0 ? side * (float(i / 2) + 0.5) : side * float((i + 1) / 2);
    }
    int places(float radius, float fine) { return min(2 * int(ceil((radius + fine * 0.5) / apart(radius))) + 1, 17); }

    """
    /// To look at everything around a pixel takes far too long in a large window. This looks only to the left and right, and keeps
    /// what is nearest to the viewer and has a line that reaches here: how wide that is, how far back, and where.
    public static let spreadFragment = around + """
    void main() {
        float fine = u[\(Uniforms.eye)].w, radius = wide(), step = apart(radius), nearest = 1e9;
        vec2 middle = vec2(gl_FragCoord.x * fine, gl_FragCoord.y);
        int count = places(radius, fine), last = textureSize(edgeDepth, 0).x - 1;
        result = vec4(0.0);
        for (int i = 0; i < count; i++) {
            ivec2 there = ivec2(clamp(int(floor(middle.x + place(i, fine) * step)), 0, last), int(middle.y));
            float z = texelFetch(edgeDepth, there, 0).r;
            if (z >= 1.0) continue;
            // Of one thing, the closest place counts.
            float far = away(z);
            if (far > nearest - 2.5) continue;
            vec2 kind = texelFetch(edgeKind, there, 0).rg;
            if (abs(float(there.x) + 0.5 - middle.x) > kind.r * radius + fine * 0.5 + 0.5) continue;
            nearest = far;
            result = vec4(kind, (float(there.x) - floor(middle.x) + 128.0) / 255.0, 1.0);
        }
    }
    """
    /// Looks up and down through what that found. The depth of the line is tested against what has been drawn, and there every pixel
    /// has several depths, so the inner edge of a line is smooth. The outer one fades.
    public static let linesFragment = around + """
    uniform sampler2D edgeSpread;
    void main() {
        float fine = u[\(Uniforms.eye)].w, radius = wide(), step = apart(radius);
        vec2 middle = gl_FragCoord.xy * fine;
        ivec2 here = ivec2(middle), last = textureSize(edgeDepth, 0) - 1;
        float own = texelFetch(edgeDepth, here, 0).r, front = 1e9, most = 0.0, depth = 1.0, nearest = own;
        vec2 kind = texelFetch(edgeKind, here, 0).rg;
        if (own < 1.0) front = away(own) - kind.g * \(deepest);
        int count = places(radius, fine);
        for (int i = 0; i < count; i++) {
            int row = clamp(int(floor(middle.y + place(i, fine) * step)), 0, last.y);
            vec4 found = texelFetch(edgeSpread, ivec2(int(gl_FragCoord.x), row), 0);
            if (found.a < 0.5) continue;
            ivec2 there = ivec2(clamp(here.x + int(floor(found.b * 255.0 + 0.5)) - 128, 0, last.x), row);
            float cover = clamp((found.r * radius - length(vec2(there) + 0.5 - middle) + 0.5) / fine + 0.5, 0.0, 1.0);
            if (cover <= 0.0) continue;
            float z = texelFetch(edgeDepth, there, 0).r;
            if (cover >= 0.5) nearest = min(nearest, z);
            if (cover > most && away(z) < front) { most = cover; depth = z; }
        }
        if (most >= 0.5) depth = nearest;
        else if (own < 1.0) {
            // Where a thing covers only part of this pixel, its own line fills the rest.
            bool rim = false;
            for (int i = 0; i < 4; i++) {
                ivec2 off = (i < 2 ? ivec2(1, 0) : ivec2(0, 1)) * ((i & 1) == 0 ? 1 : -1) * int(fine);
                ivec2 there = clamp(here + off, ivec2(0), last);
                float z = texelFetch(edgeDepth, there, 0).r;
                if (z >= 1.0 || away(z) - texelFetch(edgeKind, there, 0).g * \(deepest) > front + 0.8) rim = true;
            }
            if (rim) { most = clamp(kind.r * radius / fine + 0.5, 0.0, 1.0); depth = nearest; }
        }
        if (most <= 0.0) discard;
        gl_FragDepth = depth;
        result = vec4(vec3(0.02, 0.02, 0.03) * u[\(Uniforms.filter)].rgb, 1.0) * most;
    }
    """

    /// For the pixel art, the interface, and everything else that is a picture.
    public static let pictureVertex = """
    uniform vec4 place;
    out vec2 uv;
    void main() {
        vec2 p = vec2(gl_VertexID & 1, gl_VertexID >> 1);
        uv = p;
        gl_Position = vec4(mix(place.xy, place.zw, p), 0.0, 1.0);
    }
    """
    public static let pictureFragment = """
    uniform sampler2D picture;
    // Nothing is drawn to the right of x + y * (rows from the bottom).
    uniform vec2 seam;
    in vec2 uv;
    out vec4 result;
    void main() {
        if (gl_FragCoord.x > seam.x + seam.y * gl_FragCoord.y) discard;
        vec4 c = texture(picture, uv); result = vec4(c.rgb * c.a, c.a);
    }
    """
}

/// Where things are in `u`.
enum Uniforms {
    static let matrix = 0, origin = 4, eye = 5
    /// Daylight, and how strong the shadows are.
    static let ambient = 6
    /// How far the shadow of something one pixel tall reaches; clouds and mist.
    static let sun = 7
    static let shadowArea = 8
    /// The last number is how many lamps there are.
    static let filter = 9
    static let player = 10, glint = 11, ring = 12, ringColor = 13
    /// Who must not be hidden, and how far around them everything in front turns to glass.
    /// The two colors of the land at this hour. With them, how strong lamps are on things (`shade`) and in the air (`light`).
    static let shade = 14, light = 15
    static let windows = 16, windowLimit = 2
    static let lamps = windows + windowLimit, lampLimit = 32
    static let count = lamps + lampLimit * 2
}
