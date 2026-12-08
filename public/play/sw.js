// Makes Veil's game player cross-origin isolated (the engines use threads, which need SharedArrayBuffer).
// StaticDelivr can't send COOP/COEP, so this worker adds them to the player's own responses. Games play in a
// frame inside Veil, where COOP/COEP can't isolate (the top page isn't isolated): Document-Isolation-Policy
// isolates the player's frame on its own, as it does for Veilblox and Veil's virtual machines.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => event.waitUntil(self.clients.claim()));
self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.cache === 'only-if-cached' && request.mode !== 'same-origin') return;
  if (new URL(request.url).origin !== self.location.origin) return;
  event.respondWith(
    fetch(request).then((response) => {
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
