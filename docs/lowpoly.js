// Draws the low-poly version of the game with WebGL 2. The counterpart to Graphics.swift.
//
// The game says what to draw, in LowPolyRenderer.swift, and brings its own shaders. This only passes it on.

// The others are in LowPolyRenderer.Pass.
const SHADOW = 0, EDGES = 1, CUT = 3, LINES = 4, VEIL = 5, GLASS = 6, SIGN = 8;
const STRIDE = 32;

/**
 * @returns something with `draw`, which returns a canvas, and `works`, which says whether it still can.
 * @throws {Error} with the reason, in words for the player, if this browser cannot do it
 */
export function openScene(game) {
  const canvas = document.createElement("canvas");
  const gl = canvas.getContext("webgl2", { alpha: false, antialias: true, powerPreference: "high-performance" });
  if (!gl) throw new Error("it needs WebGL 2, which this browser does not have or has switched off. Turning on hardware acceleration in its settings may help");
  let lost = false;
  canvas.addEventListener("webglcontextlost", () => { lost = true; });

  const text = (i) => {
    const pointer = game.shaderText(i);
    return new TextDecoder().decode(new Uint8Array(game.memory.buffer, pointer, game.textLength()).slice());
  };
  const program = (...texts) => {
    const p = gl.createProgram();
    for (const [k, kind] of [gl.VERTEX_SHADER, gl.FRAGMENT_SHADER].entries()) {
      const s = gl.createShader(kind);
      gl.shaderSource(s, `#version 300 es\nprecision highp float;\nprecision highp int;\n${text(texts[k])}`);
      gl.compileShader(s);
      if (!gl.getShaderParameter(s, gl.COMPILE_STATUS) && !gl.isContextLost()) throw new Error(`A shader does not compile: ${gl.getShaderInfoLog(s)}`);
      gl.attachShader(p, s);
    }
    gl.linkProgram(p);
    if (!gl.getProgramParameter(p, gl.LINK_STATUS) && !gl.isContextLost()) throw new Error(`The shaders do not fit together: ${gl.getProgramInfoLog(p)}`);
    return { program: p, uniforms: gl.getUniformLocation(p, "u"), pass: gl.getUniformLocation(p, "pass") };
  };
  const shadows = program(0, 1), solid = program(2, 3), glassy = program(2, 4), lines = program(5, 6), spread = program(5, 7);

  const size = game.shadowSize(), shadowMap = gl.createTexture(), shadowBuffer = gl.createFramebuffer();
  gl.bindTexture(gl.TEXTURE_2D, shadowMap);
  gl.texStorage2D(gl.TEXTURE_2D, 1, gl.DEPTH_COMPONENT24, size, size);
  for (const [what, value] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE],
    [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE], [gl.TEXTURE_COMPARE_MODE, gl.COMPARE_REF_TO_TEXTURE], [gl.TEXTURE_COMPARE_FUNC, gl.LEQUAL]]) {
    gl.texParameteri(gl.TEXTURE_2D, what, value);
  }
  gl.bindFramebuffer(gl.FRAMEBUFFER, shadowBuffer);
  gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.TEXTURE_2D, shadowMap, 0);
  gl.drawBuffers([gl.NONE]);

  // What has a line around it: how deep, and how wide. As large as the view, or twice that.
  const edgeBuffer = gl.createFramebuffer(), edges = { depth: null, kind: null, spread: null, width: 0, height: 0 };
  // What the shader for that found in it. Only as wide as the view.
  const spreadBuffer = gl.createFramebuffer();
  for (const p of [lines.program, spread.program]) {
    gl.useProgram(p);
    gl.uniform1i(gl.getUniformLocation(p, "edgeDepth"), 1);
    gl.uniform1i(gl.getUniformLocation(p, "edgeKind"), 2);
  }
  gl.useProgram(lines.program);
  gl.uniform1i(gl.getUniformLocation(lines.program, "edgeSpread"), 3);
  const nothing = gl.createVertexArray();
  function fitEdges(view, width, height) {
    if (edges.width === width && edges.height === height) return;
    Object.assign(edges, { width, height });
    for (const [k, [name, format, place]] of [["depth", gl.DEPTH_COMPONENT24, gl.DEPTH_ATTACHMENT], ["kind", gl.RGBA8, gl.COLOR_ATTACHMENT0],
      ["spread", gl.RGBA8, gl.COLOR_ATTACHMENT0]].entries()) {
      gl.bindFramebuffer(gl.FRAMEBUFFER, name === "spread" ? spreadBuffer : edgeBuffer);
      gl.deleteTexture(edges[name]);
      edges[name] = gl.createTexture();
      gl.activeTexture(gl.TEXTURE1 + k);
      gl.bindTexture(gl.TEXTURE_2D, edges[name]);
      gl.texStorage2D(gl.TEXTURE_2D, 1, format, name === "spread" ? view : width, height);
      for (const [what, value] of [[gl.TEXTURE_MIN_FILTER, gl.NEAREST], [gl.TEXTURE_MAG_FILTER, gl.NEAREST], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE],
        [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, what, value);
      gl.framebufferTexture2D(gl.FRAMEBUFFER, place, gl.TEXTURE_2D, edges[name], 0);
    }
    gl.activeTexture(gl.TEXTURE0);
  }

  /** Vertex arrays and their buffers, by the number the game gave them. */
  const slots = new Map();
  const forget = (slot) => {
    const old = slots.get(slot);
    if (!old) return;
    gl.deleteVertexArray(old.array);
    gl.deleteBuffer(old.buffer);
    slots.delete(slot);
  };

  function take() {
    for (let i = 0; i < game.uploadCount(); i++) {
      const slot = game.uploadSlot(i), bytes = game.uploadBytes(i);
      if (!bytes) {
        if (slot) forget(slot);
        continue;
      }
      if (!slots.has(slot)) {
        const made = { array: gl.createVertexArray(), buffer: gl.createBuffer() };
        gl.bindVertexArray(made.array);
        gl.bindBuffer(gl.ARRAY_BUFFER, made.buffer);
        for (const [k, [count, type, offset]] of [[3, gl.FLOAT, 0], [3, gl.FLOAT, 12], [4, gl.UNSIGNED_BYTE, 24], [4, gl.UNSIGNED_BYTE, 28]].entries()) {
          gl.enableVertexAttribArray(k);
          gl.vertexAttribPointer(k, count, type, type !== gl.FLOAT, STRIDE, offset);
        }
        slots.set(slot, made);
      }
      gl.bindBuffer(gl.ARRAY_BUFFER, slots.get(slot).buffer);
      gl.bufferData(gl.ARRAY_BUFFER, new Uint8Array(game.memory.buffer, game.uploadData(i), bytes), slot ? gl.STATIC_DRAW : gl.STREAM_DRAW);
    }
  }

  return {
    works: () => !lost,
    /** The picture may be smaller than the view. */
    draw(blend, viewWidth, viewHeight, zoom) {
      // A new game starts with an empty world.
      if (game.openScene()) for (const slot of [...slots.keys()]) forget(slot);
      game.sceneFrame(blend, viewWidth, viewHeight, zoom);
      const width = game.sceneWidth(), height = game.sceneHeight();
      if (canvas.width !== width || canvas.height !== height) {
        canvas.width = width;
        canvas.height = height;
      }
      take();
      const fine = game.edgeScale();
      fitEdges(width, width * fine, height * fine);
      const uniforms = new Float32Array(game.memory.buffer, game.uniformData(), game.uniformCount());
      const draws = new Int32Array(game.memory.buffer, game.drawData(), game.drawCount() * 4);

      gl.enable(gl.DEPTH_TEST);
      gl.disable(gl.BLEND);
      gl.depthMask(true);
      gl.depthFunc(gl.LEQUAL);
      gl.bindTexture(gl.TEXTURE_2D, null);
      gl.bindFramebuffer(gl.FRAMEBUFFER, shadowBuffer);
      gl.viewport(0, 0, size, size);
      gl.clear(gl.DEPTH_BUFFER_BIT);
      gl.useProgram(shadows.program);
      gl.uniform4fv(shadows.uniforms, uniforms);
      let pass = SHADOW;
      for (let i = 0; i < draws.length; i += 4) {
        if (draws[i] !== pass) {
          const next = draws[i];
          if (pass === SHADOW) {
            for (const scene of [solid, glassy, lines, spread]) {
              gl.useProgram(scene.program);
              gl.uniform4fv(scene.uniforms, uniforms);
            }
            gl.bindTexture(gl.TEXTURE_2D, shadowMap);
            gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
          }
          if (pass === EDGES) {
            gl.bindFramebuffer(gl.FRAMEBUFFER, spreadBuffer);
            gl.viewport(0, 0, width, height * fine);
            gl.disable(gl.DEPTH_TEST);
            gl.useProgram(spread.program);
            gl.bindVertexArray(nothing);
            gl.drawArrays(gl.TRIANGLES, 0, 3);
            gl.enable(gl.DEPTH_TEST);
          }
          // First the edges, and then everything that is seen.
          if (pass === SHADOW || pass === EDGES) {
            gl.bindFramebuffer(gl.FRAMEBUFFER, next === EDGES ? edgeBuffer : null);
            const scale = next === EDGES ? fine : 1;
            gl.viewport(0, 0, width * scale, height * scale);
            if (next === EDGES) gl.clearColor(0, 0, 0, 0); else gl.clearColor(0.1, 0.12, 0.2, 1);
            gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
          }
          pass = next;
          gl.depthMask(pass <= CUT || pass === VEIL);
          if (pass >= LINES) gl.enable(gl.BLEND); else gl.disable(gl.BLEND);
          if (pass === SIGN) gl.disable(gl.DEPTH_TEST);
          if (pass === LINES) {
            gl.useProgram(lines.program);
            gl.bindVertexArray(nothing);
            gl.drawArrays(gl.TRIANGLES, draws[i + 2], draws[i + 3]);
            continue;
          }
          const scene = pass === EDGES || pass === CUT || pass === VEIL || pass === GLASS ? glassy : solid;
          gl.useProgram(scene.program);
          gl.uniform1f(scene.pass, pass);
        }
        const slot = slots.get(draws[i + 1]);
        if (!slot) continue;
        gl.bindVertexArray(slot.array);
        gl.drawArrays(gl.TRIANGLES, draws[i + 2], draws[i + 3]);
      }
      return canvas;
    },
  };
}
