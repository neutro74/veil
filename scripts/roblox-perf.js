// A small overlay for the Roblox Web Play player: ?perf=1. It counts the frames the engine actually
// draws (WebGPU getCurrentTexture / WebGL draws, at most one per display frame), not the page's own
// animation frames, which keep ticking at 60 while the game stalls, and the longest gap between two of
// them (a lag spike). It reports the same hardware Roblox sees. The player is top-level, so this stays in scope.
// When the server runs with ROBLOX_PERF_LOG=1, it also posts a sample every 10 s to /roblox-perf,
// so a test on a real device (a Chromebook) can be followed from the server.
(() => {
  const query = new URLSearchParams(location.search);
  if (!query.has('perf')) return;
  const el = document.createElement('div');
  el.id = 'veil-roblox-perf';
  el.style.cssText = 'position:fixed;top:10px;right:10px;z-index:2147483647;pointer-events:none;padding:8px 10px;border-radius:8px;background:rgba(8,8,10,.8);color:#ececef;font:11.5px/1.5 ui-monospace,SFMono-Regular,Menlo,monospace;white-space:pre;box-shadow:0 4px 18px rgba(0,0,0,.4)';
  document.documentElement.append(el);
  const session = Math.random().toString(36).slice(2, 8);
  const renderer = (() => {
    const gl = document.createElement('canvas').getContext('webgl2');
    if (!gl) return 'no WebGL 2';
    const dbg = gl.getExtension('WEBGL_debug_renderer_info');
    return dbg ? gl.getParameter(dbg.UNMASKED_RENDERER_WEBGL) : 'WebGL 2';
  })();
  let frames = 0, last = performance.now(), fps = 0, worst = 0, gpu = '…', engine = '?';
  let window10 = [], long = 0;
  // Frames the engine drew: marked from its own drawing calls, once per display frame.
  let windowFrames = 0;
  let tickId = 0, markedTick = -1, prevFrameAt = 0, gap = 0, gapWindow = 0;
  const mark = () => {
    if (markedTick === tickId) return;
    markedTick = tickId;
    frames++; windowFrames++;
    const now = performance.now();
    if (prevFrameAt) { gap = Math.max(gap, now - prevFrameAt); gapWindow = Math.max(gapWindow, now - prevFrameAt); }
    prevFrameAt = now;
  };
  const hook = (proto, names) => {
    for (const n of names) {
      const orig = proto?.[n];
      if (typeof orig !== 'function') continue;
      proto[n] = function (...a) { mark(); return orig.apply(this, a); };
    }
  };
  if (typeof GPUCanvasContext !== 'undefined') hook(GPUCanvasContext.prototype, ['getCurrentTexture']);
  // Work per frame: draw calls (both APIs), WebGPU submits. Tells a GPU-bound game from a CPU-bound one.
  let draws = 0, submits = 0;
  const count = (proto, names, bump) => {
    for (const n of names) {
      const orig = proto?.[n];
      if (typeof orig !== 'function') continue;
      proto[n] = function (...a) { bump(); return orig.apply(this, a); };
    }
  };
  if (typeof GPURenderPassEncoder !== 'undefined') count(GPURenderPassEncoder.prototype, ['draw', 'drawIndexed', 'drawIndirect', 'drawIndexedIndirect'], () => draws++);
  // GPU time per frame (WebGPU): for one submit in 8, how long until the GPU has finished it. Close to the
  // frame time means the GPU is the limit; far below it means the CPU is.
  let gpuMs = [];
  if (typeof GPUQueue !== 'undefined') {
    const submit = GPUQueue.prototype.submit;
    GPUQueue.prototype.submit = function (...a) {
      submits++;
      const r = submit.apply(this, a);
      if (submits % 8 === 0 && gpuMs.length < 400) {
        const t = performance.now();
        this.onSubmittedWorkDone().then(() => gpuMs.push(performance.now() - t), () => {});
      }
      return r;
    };
  }
  // Chrome's long animation frames: how long the page was blocked, and by which script.
  let loafMs = 0, loafBlockMs = 0, loafN = 0;
  const loafBy = {};
  try {
    new PerformanceObserver((list) => {
      for (const e of list.getEntries()) {
        loafN++; loafMs += e.duration; loafBlockMs += e.blockingDuration || 0;
        for (const sc of e.scripts || []) {
          const k = `${(sc.sourceURL || sc.name || '?').split('/').pop()}:${sc.sourceFunctionName || sc.invoker || ''}`.slice(0, 80);
          loafBy[k] = (loafBy[k] || 0) + sc.duration;
        }
      }
    }).observe({ type: 'long-animation-frame', buffered: false });
  } catch {}
  if (typeof WebGL2RenderingContext !== 'undefined') {
    hook(WebGL2RenderingContext.prototype, ['drawElements', 'drawArrays', 'drawElementsInstanced', 'drawArraysInstanced', 'drawRangeElements']);
    count(WebGL2RenderingContext.prototype, ['drawElements', 'drawArrays', 'drawElementsInstanced', 'drawArraysInstanced', 'drawRangeElements'], () => draws++);
  }
  const routes = [];
  if (navigator.gpu) navigator.gpu.requestAdapter({ powerPreference: 'high-performance' }).then((a) => {
    const i = a?.info || {};
    gpu = a ? ([i.vendor, i.architecture, i.device, i.description].filter(Boolean).join(' / ') || 'adapter') + (i.isFallbackAdapter ? ' (software)' : '') : 'no adapter';
  }).catch((e) => (gpu = 'error: ' + e.message));
  else gpu = 'no navigator.gpu';
  // The engine says which API it picked.
  for (const k of ['info', 'log']) {
    const orig = console[k];
    console[k] = function (...args) {
      const m = typeof args[0] === 'string' && args[0].match(/\[WasmPlayer\] Selected (WebGPU|WebGL)/);
      if (m) engine = m[1];
      return orig.apply(this, args);
    };
  }
  try {
    new BroadcastChannel('webblox:diag').onmessage = (e) => {
      const d = e.data || {};
      if (/^(wt-route|wt-fallback|wt-closed|tunnel-closed|engine-failure)$/.test(d.kind)) routes.push({ kind: d.kind, via: d.via, ms: d.ms, rtt: d.rtt, error: d.error ? String(d.error).slice(0, 160) : undefined, message: d.message });
    };
  } catch {}
  const heap = () => performance.memory ? (performance.memory.usedJSHeapSize / 1048576).toFixed(0) + ' MB' : 'n/a';
  const canvas = () => {
    const c = document.getElementById('canvas');
    return c ? `${c.width}x${c.height}` : '?';
  };
  function draw() {
    el.textContent =
      `game FPS ${fps.toFixed(1)}  worst ${worst.toFixed(1)}  spike ${Math.round(gap)} ms\n` +
      `heap ${heap()}  RAM ${navigator.deviceMemory ? navigator.deviceMemory + ' GB' : '?'}  cores ${navigator.hardwareConcurrency || '?'}\n` +
      `engine ${engine}  canvas ${canvas()}  scale ${new URLSearchParams(location.search).get('renderScale') || '1'}\n` +
      `WebGPU ${gpu}\n` +
      `WebGL ${renderer}`;
  }
  function tick(t) {
    tickId++;
    if (t - last >= 500) {
      const next = frames * 1000 / (t - last);
      if (fps && next < worst || !worst) worst = next;
      fps = next; frames = 0; last = t; window10.push(next); draw();
      gap = 0;
    }
    requestAnimationFrame(tick);
  }
  try {
    new PerformanceObserver((list) => { for (const e of list.getEntries()) long += e.duration; }).observe({ type: 'longtask', buffered: false });
  } catch {}
  // The quality level Roblox's frame-rate manager has saved for this place (frm.cfg, see boot.js).
  let frmHandle = null, frmNow = null;
  async function readFrm() {
    try {
      if (!frmHandle) {
        const root = await navigator.storage.getDirectory();
        for await (const [name, dir] of root.entries()) {
          if (!name.startsWith('rbx-storage-') || dir.kind !== 'directory' || frmHandle) continue;
          for await (const [, fh] of dir.entries()) {
            if (fh.kind !== 'file') continue;
            const f = await fh.getFile();
            if (f.size < 64 * 1024 && (await f.slice(0, 12).text()) === '# frm config') { frmHandle = fh; break; }
          }
        }
      }
      if (!frmHandle) return;
      const place = new URLSearchParams(location.search).get('placeId');
      const m = new RegExp('^' + place + ' (\\d+)$', 'm').exec(await (await frmHandle.getFile()).text());
      frmNow = m ? Number(m[1]) : null;
    } catch {}
  }
  function send() {
    readFrm();
    if (!window10.length) return;
    const sorted = [...window10].sort((a, b) => a - b);
    const sample = {
      session, place: new URLSearchParams(location.search).get('placeId'), engine, gpu, webgl: renderer,
      fpsAvg: +(window10.reduce((a, b) => a + b, 0) / window10.length).toFixed(1), fpsLow: +sorted[Math.floor(sorted.length * 0.1)].toFixed(1),
      spikeMs: Math.round(gapWindow), longTaskMs: Math.round(long),
      gpuMs: gpuMs.length ? (() => { const g = [...gpuMs].sort((x, y) => x - y); return { p50: +g[g.length >> 1].toFixed(1), p90: +g[Math.floor(g.length * 0.9)].toFixed(1), n: g.length }; })() : null,
      gameFrames: windowFrames, drawsPerFrame: windowFrames ? Math.round(draws / windowFrames) : 0, submitsPerFrame: windowFrames ? +(submits / windowFrames).toFixed(1) : 0,
      longFrames: loafN, longFrameMs: Math.round(loafMs), blockedMs: Math.round(loafBlockMs),
      blockedBy: Object.entries(loafBy).sort((a, b) => b[1] - a[1]).slice(0, 5).map(([k, v]) => `${k} ${Math.round(v)}ms`), heap: heap(), canvas: canvas(), dpr: devicePixelRatio, screen: `${screen.width}x${screen.height}`,
      renderScale: new URLSearchParams(location.search).get('renderScale') || '1', cores: navigator.hardwareConcurrency, memory: navigator.deviceMemory,
      quality: { ...(globalThis.__veilQuality || {}), saved: frmNow },
      visible: document.visibilityState, routes: routes.splice(0), ua: navigator.userAgent.slice(0, 160),
      settings: (() => { try { return JSON.parse(localStorage.getItem('webblox:settings') || '{}'); } catch { return {}; } })(),
    };
    delete sample.settings.wispUrl;
    window10 = []; long = 0; gapWindow = 0; gpuMs = []; draws = 0; submits = 0; windowFrames = 0; loafMs = 0; loafBlockMs = 0; loafN = 0;
    for (const k in loafBy) delete loafBy[k];
    fetch(new URL('/wisp/roblox-perf', location.origin), { method: 'POST', body: JSON.stringify(sample), keepalive: true }).catch(() => {});
  }
  setInterval(send, 10000);
  draw();
  requestAnimationFrame(tick);
})();
