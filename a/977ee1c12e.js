// Loaded by the service worker (from the app folder) and inside proxied pages (from a/), so the
// app folder is worked out from wherever this file runs. A proxied page's worker runs at <app>/~/p/<encoded>,
// so its folder is cut back to the app's: taken as is, the prefix became ~/p/~/p/ and every URL in
// the worker decoded to nothing (PolyTrack's physics worker on kodub.com: "Failed to construct 'URL'").
(() => {
  const here = new URL('./', self.location.href).pathname;
  const base = self.document && document.currentScript
    ? new URL('../', document.currentScript.src).pathname
    : here.includes('/~/p/') ? here.slice(0, here.indexOf('/~/p/') + 1) : here;
  self.__uv$config = {
    prefix: base + '~/p/',
    encodeUrl: function (str) {
    if (!str) return str;
    var k = 'GR8mqD0wkvh2KJaT';
    var b = new TextEncoder().encode(String(str));
    var o = '';
    for (var i = 0; i < b.length; i++) o += String.fromCharCode(b[i] ^ k.charCodeAt(i % k.length));
    return btoa(o).split('+').join('-').split('/').join('_').split('=').join('');
  },
    decodeUrl: function (str) {
    if (!str) return str;
    var k = 'GR8mqD0wkvh2KJaT';
    var parts = String(str).split('?');
    var s = decodeURIComponent(parts[0]).split('-').join('+').split('_').join('/');
    while (s.length % 4) s += '=';
    var bin;
    try {
      bin = atob(s);
    } catch (e) {
      return str;
    }
    var b = new Uint8Array(bin.length);
    for (var i = 0; i < bin.length; i++) b[i] = bin.charCodeAt(i) ^ k.charCodeAt(i % k.length);
    return new TextDecoder().decode(b) + (parts.length > 1 ? '?' + parts.slice(1).join('?') : '');
  },
    handler: base + 'a/cf2c1f15dd.js',
    client: base + 'a/9dcde7d796.js',
    bundle: base + 'a/24c817c4fe.js',
    config: base + 'a/977ee1c12e.js',
    sw: base + 'a/bdaf47b5db.js',
  };
})();
