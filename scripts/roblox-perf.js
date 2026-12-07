// A small overlay for the Roblox Web Play player: ?perf=1. It measures the page/compositor frame
// rate and reports the same hardware Roblox sees. The player is top-level, so this stays in scope.
(() => {
  if (!new URLSearchParams(location.search).has('perf')) return;
  const el = document.createElement('div');
  el.id = 'veil-roblox-perf';
  el.style.cssText = 'position:fixed;top:10px;right:10px;z-index:2147483647;pointer-events:none;padding:8px 10px;border-radius:8px;background:rgba(8,10,16,.82);color:#e9e9f1;font:11.5px/1.5 ui-monospace,SFMono-Regular,Menlo,monospace;white-space:pre;box-shadow:0 4px 18px rgba(0,0,0,.4);text-shadow:0 1px 1px #000';
  document.documentElement.append(el);
  const renderer = (() => {
    const gl = document.createElement('canvas').getContext('webgl2');
    if (!gl) return 'no WebGL 2';
    const dbg = gl.getExtension('WEBGL_debug_renderer_info');
    return dbg ? gl.getParameter(dbg.UNMASKED_RENDERER_WEBGL) : 'WebGL 2';
  })();
  let frames = 0, last = performance.now(), fps = 0, worst = 0, gpu = '…';
  if (navigator.gpu) navigator.gpu.requestAdapter({ powerPreference: 'high-performance' }).then((a) => {
    const i = a?.info || {};
    gpu = a ? ([i.vendor, i.architecture, i.device, i.description].filter(Boolean).join(' / ') || 'adapter') : 'no adapter';
  }).catch((e) => (gpu = 'error: ' + e.message));
  else gpu = 'no navigator.gpu';
  const heap = () => performance.memory ? (performance.memory.usedJSHeapSize / 1048576).toFixed(0) + ' MB' : 'n/a';
  function draw() {
    el.textContent =
      `FPS ${fps.toFixed(1)}  worst ${worst.toFixed(1)}  ${fps ? (1000 / fps).toFixed(1) : '—'} ms\n` +
      `heap ${heap()}  RAM ${navigator.deviceMemory ? navigator.deviceMemory + ' GB' : '?'}  cores ${navigator.hardwareConcurrency || '?'}\n` +
      `WebGPU ${gpu}\n` +
      `WebGL ${renderer}`;
  }
  function tick(t) {
    frames++;
    if (t - last >= 500) {
      const next = frames * 1000 / (t - last);
      if (fps && next < worst || !worst) worst = next;
      fps = next; frames = 0; last = t; draw();
    }
    requestAnimationFrame(tick);
  }
  draw();
  requestAnimationFrame(tick);
})();
