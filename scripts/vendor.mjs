// Copies the proxy engines' browser files into public/a under content-hash names, generates the service
// worker, Ultraviolet's config and the bare-mux adapter to point at them, and writes src/lib/assets.gen.js
// for the app. School filters block well-known engine paths (uv.bundle.js and friends), so nothing ships
// under its usual name.
import { cpSync, mkdirSync, rmSync, existsSync, readFileSync, writeFileSync, readdirSync } from 'node:fs';
import { createHash, randomBytes } from 'node:crypto';
import { dirname, join, extname } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const nm = join(root, 'node_modules');
const DIR = 'a';
const out = join(root, 'public', DIR);

// Proxied pages live under these, below the app folder.
const PREFIX = { scramjet: '~/q/', uv: '~/p/' };

const sources = {
  scramjet: '@mercuryworkshop/scramjet/dist/scramjet.js',
  scramjetWasm: '@mercuryworkshop/scramjet/dist/scramjet.wasm',
  controllerApi: '@mercuryworkshop/scramjet-controller/dist/controller.api.js',
  controllerInject: '@mercuryworkshop/scramjet-controller/dist/controller.inject.js',
  controllerSw: '@mercuryworkshop/scramjet-controller/dist/controller.sw.js',
  uvBundle: '@titaniumnetwork-dev/ultraviolet/dist/uv.bundle.js',
  uvClient: '@titaniumnetwork-dev/ultraviolet/dist/uv.client.js',
  uvHandler: '@titaniumnetwork-dev/ultraviolet/dist/uv.handler.js',
  uvSw: '@titaniumnetwork-dev/ultraviolet/dist/uv.sw.js',
  // ES module builds get a .js name: StaticDelivr refuses to serve .mjs files.
  baremux: '@mercuryworkshop/bare-mux/dist/index.mjs',
  baremuxWorker: '@mercuryworkshop/bare-mux/dist/worker.js',
  epoxy: '@mercuryworkshop/epoxy-transport/dist/index.mjs',
  libcurl: '@mercuryworkshop/libcurl-transport/dist/index.mjs',
  chobitsu: 'chobitsu/dist/chobitsu.js',
};

const hash = (buf) => createHash('sha256').update(buf).digest('hex').slice(0, 10);

// Proxied addresses are XOR'd with a key made for this build and base64url-encoded. Ultraviolet's stock
// XOR codec is public, so filters decode it to find the real site; this one they cannot. Both engines
// stringify these into pages and workers, so they are self-contained function expressions.
const KEY = randomBytes(12).toString('base64url');
const codec = {
  encode: `function (str) {
    if (!str) return str;
    var k = '${KEY}';
    var b = new TextEncoder().encode(String(str));
    var o = '';
    for (var i = 0; i < b.length; i++) o += String.fromCharCode(b[i] ^ k.charCodeAt(i % k.length));
    return btoa(o).split('+').join('-').split('/').join('_').split('=').join('');
  }`,
  decode: `function (str) {
    if (!str) return str;
    var k = '${KEY}';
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
  }`,
};
const names = {};

rmSync(out, { recursive: true, force: true });
rmSync(join(root, 'public', 'vendor'), { recursive: true, force: true });
mkdirSync(out, { recursive: true });

function emit(key, buf, ext) {
  const name = `${DIR}/${hash(buf)}${ext}`;
  writeFileSync(join(root, 'public', name), buf);
  names[key] = name;
}

// Fixes to the engines' own files, applied as they are copied. Each must match exactly once, so an engine update
// that changes the code fails the build instead of quietly dropping the fix.
const PATCHES = {
  // Scramjet's rewriter inserts its helpers ($scramjet$wrappostmessage(...), $scramjet$wrap(...)) at the start of an
  // expression without a space, so minified `return(0,a.b)(c).postMessage(m)` became
  // `return$scramjet$wrappostmessage(...)`: one undefined identifier, and the return was lost (PolyTrack on
  // kodub.com crashed with "return$scramjet$wrappostmessage is not defined"). Put the space back after a keyword.
  scramjet: [
    [
      'let{js:u,map:g,scramtag:d,errors:p}=n;',
      'let{js:u,map:g,scramtag:d,errors:p}=n;u=(x=>{let R=/(?<![\\w$.])(return|typeof|void|delete|throw|case|new|yield|await|else|do|in|of|instanceof)(?=\\$scramjet(?:\\$|__))/g;if("string"==typeof x)return x.includes("$scramjet")?x.replace(R,"$1 "):x;let t=new TextDecoder().decode(x);return R.test(t)?(R.lastIndex=0,new TextEncoder().encode(t.replace(R,"$1 "))):x})(u);',
    ],
  ],
};

for (const [key, rel] of Object.entries(sources)) {
  const src = join(nm, rel);
  if (!existsSync(src)) throw new Error(`missing ${src}`);
  let buf = readFileSync(src);
  if (PATCHES[key]) {
    let text = buf.toString('utf8');
    for (const [from, to] of PATCHES[key]) {
      if (text.split(from).length !== 2) throw new Error(`vendor: the ${key} patch no longer matches ${rel}; check it against the new version`);
      text = text.replace(from, () => to);
    }
    buf = Buffer.from(text);
  }
  emit(key, buf, extname(rel) === '.wasm' ? '.wasm' : '.js');
}

const fill = (text, extra = {}) => text.replace(/\{\{(\w+)\}\}/g, (_, k) => {
  const v = { ...names, ...extra, dir: DIR, uvPrefix: PREFIX.uv, sjPrefix: PREFIX.scramjet, codecEncode: codec.encode, codecDecode: codec.decode }[k];
  if (v === undefined) throw new Error(`template key ${k} has no value`);
  return v;
});
const template = (f) => readFileSync(join(root, 'scripts', 'templates', f), 'utf8');

// The config names itself, so its hash is taken over the text before its own name goes in.
const uvConfigText = template('uv-config.js');
names.uvConfig = `${DIR}/${hash(fill(uvConfigText, { uvConfig: '' }))}.js`;
writeFileSync(join(root, 'public', names.uvConfig), fill(uvConfigText));

emit('httpTransport', Buffer.from(fill(template('http-transport.js'))), '.js');
emit('cacheTransport', Buffer.from(template('cache-transport.js')), '.js');
emit('baremuxAdapter', Buffer.from(fill(template('baremux-adapter.js'))), '.js');
writeFileSync(join(root, 'public', 'sw.js'), fill(template('sw.js')));

// Chrome DevTools frontend (from Chii): a whole tree of modules, kept together under a neutral folder.
cpSync(join(nm, 'chii/public/front_end'), join(out, 'dt'), {
  recursive: true,
  filter: (src) => !/[\\/](Tests\.js|legacy_test_runner|integration_test_runner\.html)$/.test(src),
});
names.devtools = `${DIR}/dt/chii_app.html`;

writeFileSync(
  join(root, 'src', 'lib', 'assets.gen.js'),
  `// Generated by scripts/vendor.mjs. Engine files by content-hash name, relative to the app folder.\nexport const ASSETS = ${JSON.stringify(names, null, 2)};\nexport const PREFIX = ${JSON.stringify(PREFIX)};\nexport const codec = {\n  encode: ${codec.encode},\n  decode: ${codec.decode},\n};\n`,
);
console.log(`vendor: ${Object.keys(names).length} engine files in public/${DIR}`);

// Virtual machines: VeilOS's page from an unkernel build (VEIL_VM_BUILD, default ../unkernel/web/.output/public),
// with only the files it loads, into public/vm/. Its disk images stay on the relay (/wisp/vm/). No build: no VMs.
const vmBuild = process.env.VEIL_VM_BUILD || join(root, '..', 'unkernel', 'web', '.output', 'public');
const vmOut = join(root, 'public', 'vm');
rmSync(vmOut, { recursive: true, force: true });
if (existsSync(join(vmBuild, 'desktop.html'))) {
  if (/(?:src|href)="\/assets\//.test(readFileSync(join(vmBuild, 'desktop.html'), 'utf8')))
    throw new Error(`vendor: ${vmBuild} was built for the site's root; build it with: pnpm exec vite build --base ./`);
  const want = new Set(['desktop.html']);
  const queue = ['desktop.html'];
  while (queue.length) {
    const file = queue.pop();
    if (!/\.(html|m?js|css)$/.test(file)) continue;
    const text = readFileSync(join(vmBuild, file), 'utf8');
    for (const m of text.matchAll(/(?:assets\/)?([\w.-]+-[\w-]{6,}(?:\/[\w.-]+)?\.(?:m?js|css|wasm|woff2?|png|svg|json|webp))(?![\w])/g)) {
      const rel = m[0].startsWith('assets/') ? m[0] : 'assets/' + m[1];
      if (!want.has(rel) && existsSync(join(vmBuild, rel))) want.add(rel), queue.push(rel);
    }
  }
  // A folder of its own (the GPU renderer's module and wasm) goes whole.
  for (const rel of [...want]) {
    const sub = rel.split('/');
    if (sub.length > 2) for (const f of readdirSync(join(vmBuild, dirname(rel)))) if (!/\.(br|gz|zst)$/.test(f)) want.add(`${dirname(rel)}/${f}`);
  }
  for (const rel of want) {
    mkdirSync(dirname(join(vmOut, rel)), { recursive: true });
    cpSync(join(vmBuild, rel), join(vmOut, rel));
  }
  console.log(`vendor: VeilOS's page, ${want.size} files in public/vm`);
}
