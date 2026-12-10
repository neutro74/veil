// Loaded by the service worker (from the app folder) and inside proxied pages (from {{dir}}/), so the
// app folder is worked out from wherever this file runs. A proxied page's worker runs at <app>/{{uvPrefix}}<encoded>,
// so its folder is cut back to the app's: taken as is, the prefix became {{uvPrefix}}{{uvPrefix}} and every URL in
// the worker decoded to nothing (PolyTrack's physics worker on kodub.com: "Failed to construct 'URL'").
(() => {
  const here = new URL('./', self.location.href).pathname;
  const base = self.document && document.currentScript
    ? new URL('../', document.currentScript.src).pathname
    : here.includes('/{{uvPrefix}}') ? here.slice(0, here.indexOf('/{{uvPrefix}}') + 1) : here;
  self.__uv$config = {
    prefix: base + '{{uvPrefix}}',
    encodeUrl: {{codecEncode}},
    decodeUrl: {{codecDecode}},
    handler: base + '{{uvHandler}}',
    client: base + '{{uvClient}}',
    bundle: base + '{{uvBundle}}',
    config: base + '{{uvConfig}}',
    sw: base + '{{uvSw}}',
  };
})();
