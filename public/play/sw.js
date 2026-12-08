// Makes Veil's game player cross-origin isolated (the engines use threads, which need SharedArrayBuffer).
// StaticDelivr can't send COOP/COEP, so this worker adds them to the player's own responses. Games play in a
// frame inside Veil, where COOP/COEP can't isolate (the top page isn't isolated): Document-Isolation-Policy
// isolates the player's frame on its own, as it does for Veilblox and Veil's virtual machines.

// StaticDelivr will not serve binary files itself: it answers with a 301 it never completes. On a published
// copy, a non-text file is fetched from raw.githubusercontent.com instead (the games' data, wasm and assets).
const GH = /^\/gh\/([^/]+)\/([^/]+)\/([^/]+)\//.exec(location.pathname);
const ROOT = GH ? `/gh/${GH[1]}/${GH[2]}/${GH[3]}/` : null;
const RAW = location.hostname === 'cdn.staticdelivr.com' && ROOT ? `https://raw.githubusercontent.com/${GH[1]}/${GH[2]}/${GH[3]}/` : null;

async function fetchWithRaw(request) {
  const res = await fetch(request);
  if (!RAW || res.status !== 301) return res;
  const url = new URL(request.url);
  if (url.origin !== location.origin || !url.pathname.startsWith(ROOT)) return res;
  const r = await fetch(RAW + url.pathname.slice(ROOT.length) + url.search, { headers: request.headers, credentials: 'omit', redirect: 'follow' });
  if (!r.ok) return r;
  const type = /\.wasm(\.|$)/i.test(url.pathname) ? 'application/wasm' : r.headers.get('content-type') || 'application/octet-stream';
  return new Response(r.body, { status: r.status, statusText: r.statusText, headers: { 'content-type': type, 'cache-control': 'public, max-age=86400' } });
}

self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => event.waitUntil(self.clients.claim()));
self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.cache === 'only-if-cached' && request.mode !== 'same-origin') return;
  if (new URL(request.url).origin !== self.location.origin) return;
  event.respondWith(
    fetchWithRaw(request).then((response) => {
      if (response.status === 0) return response;
      const headers = new Headers(response.headers);
      headers.set('Cross-Origin-Opener-Policy', 'same-origin');
      headers.set('Cross-Origin-Embedder-Policy', 'credentialless');
      headers.set('Cross-Origin-Resource-Policy', 'cross-origin');
      if (request.mode === 'navigate') headers.set('Document-Isolation-Policy', 'isolate-and-credentialless');
      return new Response(response.body, { status: response.status, statusText: response.statusText, headers });
    }),
  );
});
