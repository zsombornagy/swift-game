/// What the graphics card runs. The same text works in OpenGL 3.3 and in WebGL 2, apart from the first line, which the
/// platform adds. Whoever draws has to set only `u`, `pass` and `shadowMap`.
///
/// As in the pixel art, light, mist, clouds and waves are computed at fixed places in the world.
public enum Shaders {
    /// How many groups of four numbers `u` holds.
    public static let uniformCount = Uniforms.count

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
        } else if (sway > 0.0) {
            // Gusts travel over the land.
            float gust = sin(time * 0.035 - p.x * 0.03 - p.z * 0.016) + 0.35 * sin(time * 0.083 + p.x * 0.11 + p.y * 0.1);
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
    void main() {
        at = moved();
        face = normal;
        paint = color;
        kind = extra;
        vec3 p = at - u[\(Uniforms.origin)].xyz;
        mat4 view = mat4(u[0], u[1], u[2], u[3]);
        gl_Position = view * vec4(p, 1.0);
        if (pass == 2.0) {
            vec3 back = normalize(u[\(Uniforms.eye)].xyz), up = vec3(0.0, back.z, -back.y);
            float turn = float(gl_InstanceID) * 2.0 * PI / \(Float(LowPolyRenderer.outlineCopies));
            p += (vec3(cos(turn), 0.0, 0.0) + up * sin(turn)) * extra.w * 0.55;
            gl_Position = view * vec4(p, 1.0);
            // Only its depth moves away. Moving all of it would also pull it toward the middle of the view.
            vec4 behind = view * vec4(p - back * 2.5, 1.0);
            gl_Position.z = behind.z / behind.w * gl_Position.w;
        }
    }
    """

    public static let fragment = shared + """
    uniform highp sampler2DShadow shadowMap;
    in vec3 at;
    in vec3 face;
    in vec4 paint;
    in vec4 kind;
    out vec4 result;

    float clear(vec3 p, vec4 kind) {
        if (kind.w < 0.5 || kind.z > 0.001) return 0.0;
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
        for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) sum += texture(shadowMap, vec3(s.xy + vec2(x, y) * t * 1.3, s.z));
        return sum / 9.0;
    }

    void main() {
        vec3 filterColor = u[\(Uniforms.filter)].rgb;
        float time = u[\(Uniforms.origin)].w, glow = kind.y, material = floor(kind.z * 255.0 + 0.5);
        vec3 toEye = normalize(u[\(Uniforms.eye)].xyz + u[\(Uniforms.origin)].xyz - at);
        if (material == 3.0) { result = vec4(paint.rgb * paint.a * filterColor, 0.0); return; }
        // What hides the player turns to glass around them, the more the nearer to the middle. `cut` leaves out that part,
        // `veil` finds out which of its faces are in front, and `glass` draws those.
        float glass = pass >= 3.0 && pass <= 5.0 ? clear(at, kind) : 0.0;
        if (pass == 3.0 && glass > 0.0) discard;
        if (pass == 4.0 || pass == 5.0) { if (glass <= 0.0) discard; }
        if (pass == 4.0) { result = vec4(0.0); return; }

        vec3 n = normalize(face), albedo = paint.rgb;
        if (pass == 2.0) albedo = mix(albedo * 0.30, vec3(0.11, 0.07, 0.17), 0.4);
        float alpha = paint.a * (1.0 - glass * 0.70), shine = 0.0;
        vec3 ambient = u[\(Uniforms.ambient)].rgb;
        vec2 slope = u[\(Uniforms.sun)].xy;
        vec3 sun = normalize(vec3(-slope.x, 1.0, -slope.y));
        if (material == 2.0) {
            n = normalize(cross(dFdx(at), dFdy(at)));
            if (n.y < 0.0) n = -n;
            // Foam rolls in toward the shore, in broken lines.
            float shore = kind.w, broken = noise(at.xz * 0.09 + time * 0.004);
            float line = 0.5 + 0.5 * sin(shore * 13.0 - time * 0.03 + broken * 5.0);
            float foam = smoothstep(0.86, 0.95, line * 0.45 + shore * 0.62 + (broken - 0.5) * 0.3) ;
            float facet = clamp(0.5 + (n.x * 0.9 - n.z * 1.3) * 2.2, 0.0, 1.0);
            albedo = mix(albedo * 0.86, albedo * 1.16 + 0.02, facet);
            albedo = mix(albedo, vec3(0.92, 0.97, 0.98), foam * 0.8);
            alpha = mix(alpha, 0.95, foam);
            shine = pow(max(dot(reflect(-toEye, n), normalize(sun + vec3(0.0, 0.0, -0.9))), 0.0), 110.0);
        } else if (dot(n, toEye) < 0.0) n = -n;

        // Level ground in the sun has exactly the color of the palette, as in the pixel art.
        float strength = u[\(Uniforms.ambient)].w * 0.50;
        float direct = strength > 0.01 ? min(max(dot(n, sun), 0.0) / sun.y, 1.35) * sunlight(at, n) : 0.0;
        float open = 0.76 + 0.26 * dot(n, normalize(vec3(-0.45, 0.85, 0.40)));
        float shade = strength * 2.0 * (1.0 - min(direct, 1.0));
        vec3 k = ambient * (open * (1.0 - strength) * mix(vec3(1.0), vec3(0.92, 0.96, 1.25), shade) + direct * strength);
        // The blue of the sky lies over whatever is in the shade. Multiplying alone cannot do that: there is hardly any blue in grass.
        vec3 skylight = ambient * vec3(0.035, 0.040, 0.115) * shade;

        // Clouds drift over the land.
        float clouds = u[\(Uniforms.sun)].z;
        vec2 c = vec2(at.x * 0.0052 - time * 0.0011, at.z * 0.0075 + time * 0.0004);
        if (clouds > 0.0) k *= 1.0 - clouds * smoothstep(0.50, 0.68, noise(c) * 0.67 + noise(c * 2.0 + 17.3) * 0.33);

        vec3 lamps = vec3(0.0);
        int count = int(u[\(Uniforms.filter)].w);
        for (int i = 0; i < count; i++) {
            vec4 place = u[\(Uniforms.lamps) + i * 2];
            vec3 to = place.xyz - at;
            float far = dot(to, to) / (place.w * place.w);
            if (far >= 1.0) continue;
            float fall = (1.0 - far) * (1.0 - far), facing = dot(n, normalize(to + vec3(0.0, 4.0, 0.0)));
            lamps += u[\(Uniforms.lamps) + 1 + i * 2].rgb * fall * (0.35 + 0.65 * max(facing, 0.0));
        }
        // The wave of light in the ending.
        vec4 ring = u[\(Uniforms.ring)];
        if (ring.w > 0.0) {
            float off = (length(at.xz - ring.xy) - ring.z) / ring.w;
            lamps += u[\(Uniforms.ringColor)].rgb * exp(-off * off * 3.0);
        }
        lamps /= 1.0 + 0.42 * max(lamps.r, lamps.g);
        // Lamps fill in what daylight leaves dark, so they fade by day.
        k += lamps * clamp(1.0 - k * 0.92, 0.0, 1.0);
        k = mix(k, max(k, vec3(1.08)), glow);
        vec3 lit = albedo * k + skylight * (1.0 - glow) + u[\(Uniforms.glint)].rgb * shine * 0.3 * (ambient.g * 0.7 + 0.3);

        // Mist lies low and drifts. Far away, everything pales a little.
        float wisps = noise(vec2(at.x * 0.014 - time * 0.0035, at.z * 0.022)) * 0.62 + noise(vec2(at.x * 0.031 + time * 0.0028, at.z * 0.045)) * 0.38;
        float mist = u[\(Uniforms.sun)].w * smoothstep(0.20, 0.85, wisps) * (1.0 - smoothstep(2.0, 34.0, at.y)) * 0.62;
        float away = distance(u[\(Uniforms.eye)].xyz, at - u[\(Uniforms.origin)].xyz) / length(u[\(Uniforms.eye)].xyz);
        float haze = min(0.75, mist + smoothstep(1.12, 2.1, away) * 0.42) * (1.0 - glow * 0.65);
        vec3 air = vec3(0.80, 0.84, 0.87) * (ambient * 0.92 + lamps * 0.6);
        lit = mix(lit, air, haze);
        result = vec4(lit * filterColor * alpha, alpha);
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
    static let windows = 14, windowLimit = 2
    static let lamps = windows + windowLimit, lampLimit = 32
    static let count = lamps + lampLimit * 2
}
