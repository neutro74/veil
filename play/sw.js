// Makes Veil's game player cross-origin isolated (the engines use threads, which need SharedArrayBuffer).
// StaticDelivr can't send COOP/COEP, so this worker adds them to the player's own responses. Games play in a
// frame inside Veil, where COOP/COEP can't isolate (the top page isn't isolated): Document-Isolation-Policy
// isolates the player's frame on its own, as it does for Veilblox and Veil's virtual machines.

// StaticDelivr will not serve binary files itself: it answers with a 301 it never completes. On a published
// copy, a non-text file is fetched from raw.githubusercontent.com instead (the games' data, wasm and assets).
const GH = /^\/gh\/([^/]+)\/([^/]+)\/([^/]+)\//.exec(location.pathname);
const ROOT = GH ? `/gh/${GH[1]}/${GH[2]}/${GH[3]}/` : null;
const RAW = location.hostname === 'cdn.staticdelivr.com' && ROOT ? `https://raw.githubusercontent.com/${GH[1]}/${GH[2]}/${GH[3]}/` : null;

// raw.githubusercontent.com now and then resets a transfer (about 1 in 40 files when measured), and one lost
// file used to end a game's load. A file is read in full here, so a reset partway through is retried too:
// twice from GitHub, then from jsDelivr's copy of the same tag. Files too big to hold stream instead.
const JSD = RAW ? `https://cdn.jsdelivr.net/gh/${GH[1]}/${GH[2]}@${GH[3]}/` : null;
const HOLD = 48 * 1024 * 1024;
async function mirrored(path, init = {}) {
  const from = [RAW, RAW, JSD];
  let last = null;
  for (let i = 0; i < from.length; i++) {
    if (i) await new Promise((r) => setTimeout(r, 400 * i));
    try {
      const r = await fetch(from[i] + path, { ...init, credentials: 'omit', redirect: 'follow' });
      if (!r.ok) {
        last = r;
        continue;
      }
      if (Number(r.headers.get('content-length')) > HOLD) return r;
      const body = await r.arrayBuffer();
      return new Response(body, { status: r.status, statusText: r.statusText, headers: r.headers });
    } catch (e) {
      last = e;
    }
  }
  if (last instanceof Response) return last;
  throw last;
}

async function fetchWithRaw(request) {
  const res = await fetch(request);
  if (!RAW || res.status !== 301) return res;
  const url = new URL(request.url);
  if (url.origin !== location.origin || !url.pathname.startsWith(ROOT)) return res;
  const r = await mirrored(url.pathname.slice(ROOT.length) + url.search, { headers: request.headers });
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
  // A web port's player page (play/?frame=…) is a plain page around a same-origin frame from games/, which this
  // worker doesn't serve. With COEP here, Chrome refuses that frame ("refused to connect",
  // coep-frame-resource-needs-coep-header), so only a port that asks for threads (coi=1) is isolated.
  const url = new URL(request.url);
  const plain = request.mode === 'navigate' && url.searchParams.has('frame') && url.searchParams.get('coi') !== '1';
  event.respondWith(
    fetchWithRaw(request).then((response) => {
      if (response.status === 0 || plain) return response;
      const headers = new Headers(response.headers);
      headers.set('Cross-Origin-Opener-Policy', 'same-origin');
      headers.set('Cross-Origin-Embedder-Policy', 'credentialless');
      headers.set('Cross-Origin-Resource-Policy', 'cross-origin');
      if (request.mode === 'navigate') headers.set('Document-Isolation-Policy', 'isolate-and-credentialless');
      return new Response(response.body, { status: response.status, statusText: response.statusText, headers });
    }),
  );
});
