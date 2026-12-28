/* Live picture of the game for the Camera app. startGameView(canvas, onState) draws the game into the canvas until the canvas
   leaves the page or the returned function is called. onState gets 'game', 'black' (nothing in the picture) or 'no_view'
   (this FiveM version gives no game picture). rsg-screenshot takes the photo itself; this is only the viewfinder. */
function startGameView(canvas, onState) {
  const options = { alpha: false, antialias: false, depth: false, stencil: false }
  // Newer FiveM browsers bind the game with their own constant (WebGL 2); older ones with three wrap modes in a row.
  const probe = document.createElement('canvas').getContext('webgl2')
  const modern = !!probe && probe.CFX_BIND_GAME_VIEW !== undefined
  if (probe) probe.getExtension('WEBGL_lose_context')?.loseContext()
  const gl = canvas.getContext(modern ? 'webgl2' : 'webgl', options)
  if (!gl) { onState('no_view'); return () => {} }

  const T = gl.TEXTURE_2D
  gl.bindTexture(T, gl.createTexture())
  // One blue pixel: still blue later means the game was never bound.
  gl.texImage2D(T, 0, gl.RGBA, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array([0, 0, 255, 255]))
  gl.texParameterf(T, gl.TEXTURE_MAG_FILTER, gl.NEAREST)
  gl.texParameterf(T, gl.TEXTURE_MIN_FILTER, gl.NEAREST)
  gl.texParameterf(T, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE)
  for (const mode of modern ? [gl.CFX_BIND_GAME_VIEW, gl.CLAMP_TO_EDGE] : [gl.CLAMP_TO_EDGE, gl.MIRRORED_REPEAT, gl.REPEAT]) gl.texParameterf(T, gl.TEXTURE_WRAP_T, mode)

  // GTA V Enhanced pads the rows of the picture to 256 bytes, but they are read as if they were not. "stride" is the real row
  // length in pixels: every point is looked up where it lies in memory. With stride equal to the width nothing changes.
  const program = gl.createProgram()
  const add = (type, source) => {
    const shader = gl.createShader(type)
    gl.shaderSource(shader, source)
    gl.compileShader(shader)
    gl.attachShader(program, shader)
  }
  add(gl.VERTEX_SHADER, 'attribute vec2 p; varying highp vec2 at; void main() { at = vec2(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5); gl_Position = vec4(p, 0.0, 1.0); }')
  add(gl.FRAGMENT_SHADER, `precision highp float;
    varying highp vec2 at; uniform sampler2D t; uniform vec2 size; uniform vec2 cell; uniform float stride;
    vec3 look(vec2 q) {
      float i = floor(clamp(q.y, 0.0, 0.9999) * floor(size.x * size.y / stride)) * stride + floor(clamp(q.x, 0.0, 0.9999) * size.x);
      float y = floor((i + 0.5) / size.x);
      vec2 uv = (vec2(i - y * size.x, y) + 0.5) / size;
      return texture2D(t, vec2(uv.x, ${modern ? 'uv.y' : '1.0 - uv.y'})).rgb;
    }
    void main() {
      vec2 d = cell * 0.25;
      gl_FragColor = vec4((look(at + d) + look(at - d) + look(at + vec2(d.x, -d.y)) + look(at + vec2(-d.x, d.y))) * 0.25, 1.0);
    }`)
  gl.linkProgram(program)
  gl.useProgram(program)
  gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer())
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]), gl.STATIC_DRAW)
  const at = gl.getAttribLocation(program, 'p')
  gl.enableVertexAttribArray(at)
  gl.vertexAttribPointer(at, 2, gl.FLOAT, false, 0, 0)

  const place = name => gl.getUniformLocation(program, name)
  const w = canvas.width, h = canvas.height
  const ratio = window.devicePixelRatio || 1
  const width = Math.round(window.innerWidth * ratio), height = Math.round(window.innerHeight * ratio)
  const padded = Math.ceil(width * 4 / 256) * 64
  gl.viewport(0, 0, w, h)
  gl.uniform2f(place('size'), width, height)
  gl.uniform2f(place('cell'), 1 / w, 1 / h)
  const strideAt = place('stride')
  const px = new Uint8Array(w * h * 4)
  const draw = stride => {
    gl.uniform1f(strideAt, stride)
    gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4)
  }
  const read = () => gl.readPixels(0, 0, w, h, gl.RGBA, gl.UNSIGNED_BYTE, px)
  // Difference between neighbouring rows: far higher in a picture torn into stripes.
  const roughness = () => {
    let sum = 0
    for (let i = 1; i < px.length - w * 4; i += 4) sum += Math.abs(px[i] - px[i + w * 4])
    return sum
  }
  const contents = () => {
    let blue = true, black = true
    for (let i = 0; i < px.length && (blue || black); i += 148) {
      if (px[i] > 8 || px[i + 1] > 8 || px[i + 2] < 247) blue = false
      if (px[i] > 2 || px[i + 1] > 2 || px[i + 2] > 2) black = false
    }
    return blue ? 'no_view' : black ? 'black' : 'game'
  }

  let stride = width, state = null, last = 0, running = true
  const started = performance.now()
  const stop = () => {
    if (!running) return
    running = false
    gl.getExtension('WEBGL_lose_context')?.loseContext()
  }
  const step = now => {
    if (!running) return
    if (!canvas.isConnected) return stop()
    requestAnimationFrame(step)
    if (now - last < 32) return // about 30 pictures a second is plenty for a small box
    last = now
    draw(stride)
    if (state === 'game') return
    read()
    const seen = contents()
    if (seen !== 'game' && performance.now() - started < 1500) return // it can take a moment to arrive
    if (seen === 'game' && padded !== width) {
      const plain = roughness()
      draw(padded)
      read()
      if (roughness() < plain * 0.8) stride = padded
      else draw(stride)
    }
    if (seen !== state) onState(state = seen)
  }
  requestAnimationFrame(step)
  return stop
}
