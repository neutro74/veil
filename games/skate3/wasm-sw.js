const PARTS = 8;
// StaticDelivr will not serve binary files itself (it 301s them without a Location); on a published copy the
// wasm parts come from raw.githubusercontent.com instead.
const GH = /^\/gh\/([^/]+)\/([^/]+)\/([^/]+)\//.exec(location.pathname);
const ROOT = GH ? '/gh/' + GH[1] + '/' + GH[2] + '/' + GH[3] + '/' : null;
const RAW = location.hostname === 'cdn.staticdelivr.com' && ROOT ? 'https://raw.githubusercontent.com/' + GH[1] + '/' + GH[2] + '/' + GH[3] + '/' : null;
async function part(i) {
  const url = new URL('pkg/wasm.part-' + String(i).padStart(3, '0'), location.href);
  let r = await fetch(url, { cache: 'force-cache' });
  if (RAW && r.status === 301) {
    const u = new URL(url);
    r = await fetch(RAW + u.pathname.slice(ROOT.length) + u.search, { credentials: 'omit' });
  }
  return r;
}
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (e) => e.waitUntil(self.clients.claim()));
self.addEventListener('fetch', (e) => {
  const u = new URL(e.request.url);
  if (!u.pathname.endsWith('/pkg/skate3rust_bg.wasm')) return;
  e.respondWith((async () => {
    const chunks = [];
    for (let i = 0; i < PARTS; i++) {
      const r = await part(i);
      if (!r.ok) return new Response('wasm part ' + i + ': HTTP ' + r.status, { status: 502 });
      chunks.push(await r.blob());
    }
    return new Response(new Blob(chunks, { type: 'application/wasm' }), {
      headers: { 'content-type': 'application/wasm', 'cache-control': 'public, max-age=31536000, immutable' },
    });
  })());
});
