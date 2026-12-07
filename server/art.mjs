// Game art from Steam's CDN, fetched once and kept here, so pages get it from the Pi (Steam's CDN may be
// blocked where Veil is used). Only a few known image names, for numeric app ids.
import { createReadStream, existsSync, mkdirSync, writeFileSync, statSync, rmSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { DATA_DIR } from './store.mjs';

const DIR = join(DATA_DIR, 'art');
mkdirSync(DIR, { recursive: true });
// A deploy retries art that failed before. A cached miss is only meant to stop a hot loop, not to hide a
// game's cover forever (Terraria's was stuck this way).
for (const f of readdirSync(DIR)) if (f.endsWith('.missing')) rmSync(join(DIR, f), { force: true });
const FILES = new Set(['library_600x900_2x.jpg', 'library_600x900.jpg', 'library_hero.jpg', 'logo.png', 'header.jpg', 'capsule_616x353.jpg']);
const HOSTS = ['https://shared.cloudflare.steamstatic.com/store_item_assets/steam/apps', 'https://cdn.cloudflare.steamstatic.com/steam/apps'];
const inflight = new Map();

async function fetchArt(appid, file, path) {
  for (const host of HOSTS) {
    try {
      const r = await fetch(`${host}/${appid}/${file}`, { signal: AbortSignal.timeout(15_000) });
      if (!r.ok) continue;
      if (!/^image\//i.test(r.headers.get('content-type') || '')) continue;
      const buf = Buffer.from(await r.arrayBuffer());
      if (buf.length < 200) continue;
      writeFileSync(path, buf);
      return true;
    } catch {}
  }
  writeFileSync(path + '.missing', '');
  return false;
}

// A miss is cached, but not forever: a temporary Steam or network failure must not leave a game without art
// for good (Terraria's cover was stuck that way).
const MISS_TTL = 60 * 60 * 1000;

export async function serveArt(appid, file, req, res) {
  const cors = { 'access-control-allow-origin': '*', 'cross-origin-resource-policy': 'cross-origin' };
  if (!/^\d{1,9}$/.test(appid) || !FILES.has(file)) {
    res.writeHead(404, cors);
    return res.end();
  }
  const path = join(DIR, `${appid}-${file}`);
  if (existsSync(path + '.missing') && Date.now() - statSync(path + '.missing').mtimeMs > MISS_TTL) rmSync(path + '.missing', { force: true });
  if (!existsSync(path) && !existsSync(path + '.missing')) {
    if (!inflight.has(path)) inflight.set(path, fetchArt(appid, file, path).finally(() => inflight.delete(path)));
    await inflight.get(path);
  }
  if (!existsSync(path)) {
    res.writeHead(404, cors);
    return res.end();
  }
  res.writeHead(200, { ...cors, 'content-type': file.endsWith('.png') ? 'image/png' : 'image/jpeg', 'content-length': statSync(path).size, 'cache-control': 'public, max-age=2592000' });
  createReadStream(path).pipe(res);
}
