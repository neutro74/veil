// HTTP-facing WaX tool service: decompile, disassemble, info, typecheck.
// The dev server (vite.config.js) and the production server (server/index.mjs) both call this.
import { execFileSync } from 'node:child_process';
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..', '..');
import { decompile, disassemble, info, diagnose } from './decompile.mjs';
import { postprocess } from './postprocess.mjs';
import { createCipheriv, createDecipheriv, createHash, createHmac, randomBytes } from 'node:crypto';

const MAX_BODY = 32 << 20;

export function readJsonBody(req, limit = MAX_BODY) {
  return new Promise((resolve, reject) => {
    let size = 0;
    const chunks = [];
    req.on('data', (c) => {
      size += c.length;
      if (size > limit) { reject(Object.assign(new Error('body too large'), { status: 413 })); req.destroy(); return; }
      chunks.push(c);
    });
    req.on('end', () => {
      try { resolve(JSON.parse(Buffer.concat(chunks).toString('utf8') || '{}')); }
      catch (e) { reject(Object.assign(new Error('bad json'), { status: 400 })); }
    });
    req.on('error', reject);
  });
}

export function decodeData(v) {
  if (typeof v !== 'string' || !v) throw Object.assign(new Error('missing bytecode'), { status: 400 });
  if (/^[0-9a-fA-F\s]+$/.test(v) && v.replace(/\s+/g, '').length % 2 === 0) return Buffer.from(v.replace(/\s+/g, ''), 'hex');
  return Buffer.from(v, 'base64');
}

function typecheck(source, strict = true) {
  const candidates = [
    process.env.WAX_LUAU_ANALYZE,
    join(ROOT, 'vendor', 'luau', 'luau-analyze'),
    '/home/davidc/wax/toolchain/luau-src/build/luau-analyze',
  ].filter(Boolean);
  const bin = candidates.find((p) => existsSync(p));
  if (!bin) return { ok: false, unavailable: true, problems: [], error: 'luau-analyze is not installed on the server; the editor uses its in-browser analyser instead.' };
  const dir = mkdtempSync(join(tmpdir(), 'wax-check-'));
  const file = join(dir, 'input.luau');
  try {
    writeFileSync(file, String(source ?? ''));
    const args = strict ? ['--mode=strict', file] : [file];
    const r = execFileSync(bin, args, { encoding: 'utf8', maxBuffer: 8 << 20, stdio: ['ignore', 'pipe', 'pipe'] });
    return { ok: true, problems: parseAnalyze(r) };
  } catch (e) {
    const out = String(e.stdout || '') + String(e.stderr || '');
    return { ok: false, problems: parseAnalyze(out), error: out.slice(0, 4000) };
  } finally { rmSync(dir, { recursive: true, force: true }); }
}

// luau-analyze prints "file(line,col): Error: ..."; keep it structured for the UI/AI.
function parseAnalyze(text) {
  const out = [];
  for (const line of String(text || '').split('\n')) {
    const m = /^(.*?)\((\d+),(\d+)\):\s*(Error|Warning|Information)?:?\s*(.*)$/.exec(line.trim());
    if (m) out.push({ file: m[1], line: +m[2], col: +m[3], type: (m[4] || 'Error').toLowerCase(), message: m[5] });
  }
  return out;
}

export async function waxService(path, body) {
  switch (path) {
    case '/wax/decompile': {
      const raw = String(body.data || '');
      const cut = raw.indexOf('|');
      const hex = cut >= 0 ? raw.slice(0, cut) : raw;
      let options = body.options || {};
      if (cut >= 0) {
        try { options = JSON.parse(raw.slice(cut + 1)); } catch {}
      }
      const source = decompile(decodeData(hex), { format: body.format || 'auto' });
      return { ok: true, source: await postprocess(source, options) };
    }
    case '/wax/diagnose':
      return { ok: true, text: diagnose(decodeData(body.data), { format: body.format || 'auto' }) };
    case '/wax/disassemble':
      return { ok: true, text: disassemble(decodeData(body.data), { format: body.format || 'auto', opmap: !!body.opmap }) };
    case '/wax/info':
      return { ok: true, text: info(decodeData(body.data), { format: body.format || 'auto' }) };
    case '/wax/typecheck':
      return { ok: true, ...typecheck(body.source, body.strict !== false) };
    case '/wax/hash':
      return { ok: true, body: createHash(String(body.algorithm || 'sha384')).update(decodeData(body.data)).digest('hex') };
    case '/wax/crypt': {
      const [op, algoRaw, keyHex = '', dataHex = '', ivHex = '', modeRaw = 'CBC', sizeRaw = '0'] = String(body.data || '').split('|');
      const algo = String(algoRaw || '').toUpperCase();
      const data = dataHex ? Buffer.from(dataHex, 'hex') : Buffer.alloc(0);
      if (op === 'hash') return { ok: true, body: createHash(algo.toLowerCase().replace('-', '')).update(data).digest('hex') };
      if (op === 'hmac') return { ok: true, body: createHmac(algo.toLowerCase().replace('-', ''), Buffer.from(keyHex, 'hex')).update(data).digest('base64') };
      if (op === 'random') return { ok: true, body: randomBytes(Math.max(0, Math.min(512, Number(sizeRaw) || 0))).toString('hex') };
      const mode = String(modeRaw || 'CBC').toUpperCase();
      const key = Buffer.from(keyHex, 'hex');
      let iv = ivHex ? Buffer.from(ivHex, 'hex') : randomBytes(mode === 'ECB' ? 0 : 16);
      const mk = mode === 'GCM' ? 'aes-256-gcm' : `aes-256-${mode.toLowerCase()}`;
      if (op === 'encrypt') {
        const c = createCipheriv(mk, key, mode === 'ECB' ? null : iv);
        const out = Buffer.concat([c.update(data), c.final()]);
        const tag = mode === 'GCM' ? c.getAuthTag() : null;
        return { ok: true, body: (tag ? Buffer.concat([out, tag]) : out).toString('base64'), iv: iv.toString('base64') };
      }
      if (op === 'decrypt') {
        const buf = Buffer.from(dataHex, 'hex');
        const c = createDecipheriv(mk, key, mode === 'ECB' ? null : iv);
        let payload = buf;
        if (mode === 'GCM' && buf.length >= 16) { c.setAuthTag(buf.subarray(buf.length - 16)); payload = buf.subarray(0, buf.length - 16); }
        return { ok: true, body: Buffer.concat([c.update(payload), c.final()]).toString('hex') };
      }
      return { ok: false, error: 'unknown crypt op ' + op };
    }
    case '/wax/properties': {
      const docsPath = [process.env.WAX_DOCS, join(ROOT, 'dist', 'wax', 'docs.json'), join(ROOT, 'public', 'wax', 'docs.json')].filter(Boolean).find((p) => existsSync(p));
      if (!docsPath) throw Object.assign(new Error('docs.json not installed'), { status: 503 });
      const docs = JSON.parse(readFileSync(docsPath, 'utf8'));
      const cls = String(body.class || '');
      const prefix = `@roblox/globaltype/${cls}.`;
      const names = new Set();
      for (const k of Object.keys(docs)) {
        if (!k.startsWith(prefix) || k.includes('/param/') || k.includes('/return/')) continue;
        const rest = k.slice(prefix.length);
        if (!rest || rest.includes('.')) continue;
        names.add(rest);
      }
      return { ok: true, properties: [...names].sort() };
    }
    case '/wax/asset': {
      const buf = decodeData(body.data);
      const mime = buf.subarray(0, 8).equals(Buffer.from('89504e470d0a1a0a', 'hex')) ? 'image/png'
        : buf.subarray(0, 3).equals(Buffer.from('ffd8ff', 'hex')) ? 'image/jpeg'
        : buf.subarray(0, 4).toString() === 'GIF8' ? 'image/gif'
        : 'application/octet-stream';
      return { ok: true, url: `data:${mime};base64,${buf.toString('base64')}` };
    }
    default:
      throw Object.assign(new Error('unknown wax service'), { status: 404 });
  }
}

// Express/Vite-style middleware.
export async function waxMiddleware(req, res, next) {
  const path = (req.url || '').split('?')[0];
  if (!path.startsWith('/wax/') || path === '/wax/run' || req.method !== 'POST') return next();
  // The CDN build calls these cross-origin; the response (not just the request) must allow it.
  res.setHeader('access-control-allow-origin', '*');
  res.setHeader('access-control-allow-headers', 'content-type');
  res.setHeader('access-control-allow-methods', 'POST, OPTIONS');
  try {
    const body = await readJsonBody(req);
    const out = await waxService(path, body);
    res.statusCode = 200;
    res.setHeader('content-type', 'application/json');
    res.setHeader('cache-control', 'no-store');
    res.end(JSON.stringify(out));
  } catch (e) {
    res.statusCode = e?.status || 500;
    res.setHeader('content-type', 'application/json');
    res.end(JSON.stringify({ ok: false, error: String(e?.message || e) }));
  }
}
