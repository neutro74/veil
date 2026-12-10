// YouTube for Veil's YouTube app: search, videos, channels and playlists through YouTube's own API (youtubei.js),
// and the video, audio and pictures streamed through the Pi so the page never talks to YouTube itself.
// Streams come from the iOS client (the only one whose stream addresses work without a proof-of-origin token).
import { Innertube, Log } from 'youtubei.js';
import { spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import { mkdirSync, existsSync, createReadStream, writeFileSync, statSync, renameSync, openSync, readSync, closeSync } from 'node:fs';
import { join } from 'node:path';
import { DATA_DIR } from './store.mjs';
import { HttpError } from './accounts.mjs';

Log.setLevel(Log.Level.NONE);
const fail = (status, message) => {
  throw new HttpError(status, message);
};

let ytP = null;
let ytAt = 0;
export function yt() {
  if (!ytP || Date.now() - ytAt > 6 * 3600e3) {
    ytAt = Date.now();
    ytP = Innertube.create({ generate_session_locally: true, retrieve_player: true }).catch((e) => {
      ytP = null;
      throw e;
    });
  }
  return ytP;
}

/* ---------- turning YouTube's many item shapes into one ---------- */

const txt = (v) => (v == null ? '' : typeof v === 'string' ? v : (v.text ?? v.toString?.() ?? '')).trim();
const firstUC = (o) => JSON.stringify(o).match(/"(UC[\w-]{22})"/)?.[1] ?? null;
const avatarOf = (o) => {
  const m = JSON.stringify(o).match(/"(https:\/\/yt\d\.(?:ggpht|googleusercontent)\.com\/[^"]+)"/);
  return m ? m[1] : null;
};
function lockup(n) {
  const id = n.content_id;
  const kind = String(n.content_type ?? '').toUpperCase();
  const rows = n.metadata?.metadata?.metadata_rows ?? [];
  const parts = rows.flatMap((r) => (r.metadata_parts ?? []).map((p) => txt(p.text))).filter(Boolean);
  const badges = JSON.stringify(n.content_image ?? {}).match(/"text":"([^"]+)"/g)?.map((x) => x.slice(8, -1)) ?? [];
  const duration = badges.find((b) => /^\d+(:\d\d)+$/.test(b)) ?? '';
  const live = badges.some((b) => /live/i.test(b));
  if (kind.includes('PLAYLIST') || kind.includes('PODCAST')) {
    const count = badges.find((b) => /\d/.test(b) && !/^\d+(:\d\d)+$/.test(b)) ?? '';
    return { kind: 'playlist', id, title: txt(n.metadata?.title), channel: { id: firstUC(n.metadata), name: parts[0] ?? '' }, count, thumb: JSON.stringify(n.content_image ?? {}).match(/"url":"(https:\/\/i\.ytimg\.com\/[^"]+)"/)?.[1] ?? null };
  }
  if (kind.includes('CHANNEL')) return { kind: 'channel', id, name: txt(n.metadata?.title), avatar: avatarOf(n), subs: parts[0] ?? '' };
  if (!/^[\w-]{11}$/.test(id ?? '')) return null;
  return { kind: 'video', id, title: txt(n.metadata?.title), channel: { id: firstUC(n.metadata), name: parts[0] ?? '', avatar: avatarOf(n.metadata) }, duration, views: parts[1] ?? '', published: parts[2] ?? '', live };
}
export function norm(n) {
  if (!n || typeof n !== 'object') return [];
  const t = n.type;
  if (t === 'LockupView') return [lockup(n)].filter(Boolean);
  if (['Video', 'CompactVideo', 'GridVideo', 'PlaylistVideo', 'PlaylistPanelVideo', 'VideoCard'].includes(t)) {
    const id = n.id ?? n.video_id;
    if (!/^[\w-]{11}$/.test(id ?? '')) return [];
    return [{ kind: 'video', id, title: txt(n.title), channel: { id: n.author?.id ?? firstUC(n), name: n.author?.name ?? txt(n.short_byline_text), avatar: n.author?.thumbnails?.[0]?.url ?? null }, duration: txt(n.duration?.text ?? n.duration), views: txt(n.short_view_count) || txt(n.view_count), published: txt(n.published), live: !!n.is_live }];
  }
  if (t === 'ShortsLockupView' || t === 'ReelItem') {
    const id = n.on_tap_endpoint?.payload?.videoId ?? n.id ?? JSON.stringify(n).match(/"videoId":"([\w-]{11})"/)?.[1];
    return id ? [{ kind: 'video', id, title: txt(n.overlay_metadata?.primary_text ?? n.title), channel: { id: null, name: '' }, duration: '', views: txt(n.overlay_metadata?.secondary_text ?? n.views), published: '', short: true }] : [];
  }
  if (t === 'Channel' || t === 'GridChannel') return [{ kind: 'channel', id: n.id ?? n.author?.id, name: n.author?.name ?? txt(n.title), avatar: n.author?.thumbnails?.[0]?.url ?? null, subs: txt(n.subscriber_count) || txt(n.video_count) }];
  if (t === 'Playlist' || t === 'GridPlaylist') return [{ kind: 'playlist', id: n.id, title: txt(n.title), channel: { id: n.author?.id ?? null, name: n.author?.name ?? '' }, count: txt(n.video_count), thumb: n.thumbnails?.[0]?.url ?? null }];
  // Shelves and sections: their contents.
  const inner = n.contents ?? n.items ?? n.content?.items ?? n.content?.contents ?? null;
  if (Array.isArray(inner)) return inner.flatMap(norm);
  if (inner && typeof inner === 'object') return norm(inner);
  return [];
}
const normAll = (arr) => {
  const seen = new Set();
  return (arr ?? []).flatMap(norm).filter((x) => x && !seen.has(x.kind + x.id) && seen.add(x.kind + x.id));
};

/* ---------- continuations (more results), kept briefly per token ---------- */

const conts = new Map();
function keep(obj) {
  if (!obj?.has_continuation) return null;
  const token = createHash('sha1').update(String(Math.random()) + Date.now()).digest('hex').slice(0, 16);
  conts.set(token, { obj, at: Date.now() });
  for (const [k, v] of conts) if (Date.now() - v.at > 30 * 60e3) conts.delete(k);
  return token;
}
async function more(token) {
  const c = conts.get(String(token));
  if (!c) fail(410, 'That list has expired; search again.');
  const next = await c.obj.getContinuation();
  conts.delete(String(token));
  return next;
}
const itemsOf = (r) => r.videos ?? r.results ?? r.contents ?? r.items ?? [];

/* ---------- video details and stream choices, cached ---------- */

const infos = new Map();
async function streams(id) {
  const hit = infos.get(id);
  if (hit && Date.now() - hit.at < 3 * 3600e3) return hit;
  const y = await yt();
  const info = await y.getBasicInfo(id, { client: 'IOS' });
  const fmts = info.streaming_data?.adaptive_formats ?? [];
  const audio = fmts
    .filter((f) => f.has_audio && !f.has_video && f.mime_type.includes('mp4'))
    .sort((a, b) => (b.audio_track?.audio_is_default ? 1 : 0) - (a.audio_track?.audio_is_default ? 1 : 0) || b.bitrate - a.bitrate)[0];
  // Per size, an H.264 stream and a VP9 one (browsers without H.264, and sizes above 1080p, use VP9).
  const pickBest = (list) => {
    const by = new Map();
    for (const f of list) {
      const cur = by.get(f.height);
      if (!cur || (f.fps ?? 30) > (cur.fps ?? 30)) by.set(f.height, f);
    }
    return [...by.values()];
  };
  const avc = pickBest(fmts.filter((f) => f.has_video && /avc1/.test(f.mime_type))).map((f) => Object.assign(f, { codec: 'avc' }));
  const vp9 = pickBest(fmts.filter((f) => f.has_video && /vp0?9/.test(f.mime_type))).map((f) => Object.assign(f, { codec: 'vp9' }));
  const video = [...avc, ...vp9].sort((a, b) => b.height - a.height || (a.codec === 'avc' ? -1 : 1));
  const entry = { at: Date.now(), info, audio, video, urls: new Map() };
  infos.set(id, entry);
  if (infos.size > 300) infos.delete(infos.keys().next().value);
  return entry;
}
async function urlFor(id, itag, fresh = false) {
  if (fresh) infos.delete(id);
  const e = await streams(id);
  if (e.urls.has(itag)) return e.urls.get(itag);
  const f = e.audio?.itag === itag ? e.audio : e.video.find((v) => v.itag === itag);
  if (!f) fail(404, 'No such stream.');
  const out = { url: await f.decipher((await yt()).session.player), mime: f.mime_type.split(';')[0], size: Number(f.content_length) || 0 };
  e.urls.set(itag, out);
  return out;
}

// YouTube refuses open-ended ranges ("bytes=0-"), which is what players and ffmpeg ask for, so streams are
// fetched in bounded pieces and passed along one after another.
// Pieces of 1 MB: YouTube refuses larger ranges for some streams (audio, at least).
const PIECE = 1024 * 1024;
async function sizeOf(id, itag) {
  const s = await urlFor(id, itag);
  if (s.size) return s.size;
  const r = await fetch(s.url, { headers: { range: 'bytes=0-0' } });
  r.body?.cancel();
  s.size = Number(r.headers.get('content-range')?.split('/')[1]) || 0;
  return s.size;
}
// A piece that fails (YouTube resets the transfer now and then, or its signed URL expires) is fetched again from
// the byte it reached, with a fresh URL after the first failure. It used to end the stream early instead: the
// browser, promised the full length, stalled or skipped the song.
const PIECE_TRIES = 4;
async function* pieces(id, itag, start, end, signal) {
  let fresh = false;
  let tries = 0;
  for (let pos = start; pos <= end; ) {
    const to = Math.min(pos + PIECE - 1, end);
    try {
      const s = await urlFor(id, itag, fresh);
      const r = await fetch(s.url, { headers: { range: `bytes=${pos}-${to}` }, signal });
      if (r.status !== 206 && r.status !== 200) {
        r.body?.cancel();
        throw new HttpError(502, `YouTube answered ${r.status}`);
      }
      for await (const chunk of r.body) {
        // A 200 sends the whole file from the start; only the bytes from pos to `to` are wanted.
        const want = to - pos + 1;
        const part = chunk.length > want ? chunk.subarray(0, want) : chunk;
        pos += part.length;
        tries = 0;
        yield part;
        if (pos > to) break;
      }
      if (pos <= to) throw new HttpError(502, 'YouTube ended a piece early');
      fresh = false;
    } catch (e) {
      if (signal.aborted || ++tries >= PIECE_TRIES) throw e;
      fresh = tries > 1 || e.message?.includes('403') || e.message?.includes('410');
      await new Promise((r) => setTimeout(r, 300 * tries));
    }
  }
}
async function pump(gen, out, signal) {
  for await (const chunk of gen) {
    if (signal.aborted) break;
    if (!out.write(chunk)) await new Promise((r) => out.once('drain', r));
  }
}
function streamUrlInfo(id, itag) {
  return urlFor(id, itag).then((s) => s.mime);
}

// GET /wisp/yt/<id>/<itag>: one stream, with Range.
export async function serveStream(id, itag, req, res) {
  if (!/^[\w-]{11}$/.test(id) || !/^(\d+|audio)$/.test(itag)) return void res.writeHead(400).end();
  const ctrl = new AbortController();
  res.on('close', () => ctrl.abort());
  try {
    // "audio": the song's sound alone, whichever stream that is (the Music app).
    const n = itag === 'audio' ? (await streams(id)).audio?.itag : Number(itag);
    if (!n) throw new HttpError(404, 'No sound for that.');
    const size = await sizeOf(id, n);
    const mime = await streamUrlInfo(id, n);
    const m = /^bytes=(\d*)-(\d*)$/.exec(req.headers.range ?? '');
    let start = m && m[1] ? Number(m[1]) : m && m[2] ? size - Number(m[2]) : 0;
    let end = m && m[1] && m[2] ? Math.min(Number(m[2]), size - 1) : size - 1;
    const head = { 'content-type': mime, 'accept-ranges': 'bytes', 'cache-control': 'private, max-age=3600', 'access-control-allow-origin': '*', 'cross-origin-resource-policy': 'cross-origin' };
    if (start >= size || start > end) {
      res.writeHead(416, { ...head, 'content-range': `bytes */${size}` });
      return void res.end();
    }
    res.writeHead(m ? 206 : 200, { ...head, 'content-length': end - start + 1, ...(m ? { 'content-range': `bytes ${start}-${end}/${size}` } : {}) });
    if (req.method === 'HEAD') return void res.end();
    await pump(pieces(id, n, start, end, ctrl.signal), res, ctrl.signal);
    res.end();
  } catch (e) {
    // Partway through, the length is already promised: ending normally would leave the browser waiting for
    // bytes that never come. Dropping the connection makes it ask again from where it stopped.
    if (res.headersSent) return void res.destroy();
    res.writeHead(e.status ?? 502, { 'content-type': 'text/plain', 'access-control-allow-origin': '*' });
    res.end(ctrl.signal.aborted ? undefined : e.message);
  }
}

// GET /wisp/yt/<id>/download?q=<height>|audio: a file to keep. Video and sound are joined by ffmpeg as they arrive.
export async function serveDownload(id, q, req, res) {
  if (!/^[\w-]{11}$/.test(id)) return void res.writeHead(400).end();
  const ctrl = new AbortController();
  res.on('close', () => ctrl.abort());
  try {
    const e = await streams(id);
    const name = (e.info.basic_info.title ?? id).replace(/[\\/:*?"<>|\u0000-\u001f]/g, '').slice(0, 120) || id;
    const aSize = await sizeOf(id, e.audio.itag);
    if (q === 'audio') {
      res.writeHead(200, { 'content-type': 'audio/mp4', 'content-length': aSize, 'content-disposition': `attachment; filename*=UTF-8''${encodeURIComponent(name)}.m4a`, 'access-control-allow-origin': '*' });
      await pump(pieces(id, e.audio.itag, 0, aSize - 1, ctrl.signal), res, ctrl.signal);
      return void res.end();
    }
    const want = Number(q) || 720;
    const mp4 = e.video.filter((f) => f.codec === 'avc');
    const v = mp4.find((f) => f.height <= want) ?? mp4[mp4.length - 1];
    const vSize = await sizeOf(id, v.itag);
    res.writeHead(200, { 'content-type': 'video/mp4', 'content-disposition': `attachment; filename*=UTF-8''${encodeURIComponent(name)}.mp4`, 'access-control-allow-origin': '*' });
    const ff = spawn('ffmpeg', ['-loglevel', 'error', '-i', 'pipe:0', '-i', 'pipe:3', '-map', '0:v:0', '-map', '1:a:0', '-c', 'copy', '-movflags', 'frag_keyframe+empty_moov', '-f', 'mp4', 'pipe:1'], { stdio: ['pipe', 'pipe', 'ignore', 'pipe'] });
    ff.stdout.pipe(res);
    ctrl.signal.addEventListener('abort', () => ff.kill('SIGKILL'));
    ff.stdin.on('error', () => {});
    ff.stdio[3].on('error', () => {});
    await Promise.all([
      pump(pieces(id, v.itag, 0, vSize - 1, ctrl.signal), ff.stdin, ctrl.signal).finally(() => ff.stdin.end()),
      pump(pieces(id, e.audio.itag, 0, aSize - 1, ctrl.signal), ff.stdio[3], ctrl.signal).finally(() => ff.stdio[3].end()),
    ]);
  } catch (e) {
    if (!res.headersSent) res.writeHead(502, { 'content-type': 'text/plain' });
    res.end();
  }
}

/* ---------- pictures (thumbnails, avatars, banners), cached on disk ---------- */

const PICS = join(DATA_DIR, 'ytimg');
mkdirSync(PICS, { recursive: true });
// YouTube's pictures, and Chat's stickers (Google's animated emoji) and GIFs (Tenor or Klipy).
const PIC_HOSTS = /^https:\/\/(i\d?\.ytimg\.com\/|yt\d\.ggpht\.com\/|yt\d\.googleusercontent\.com\/|lh\d\.googleusercontent\.com\/|fonts\.gstatic\.com\/s\/e\/notoemoji\/|media\d*\.tenor\.com\/|static\d*\.klipy\.com\/)/;
// GET /wisp/yti/<video id>/<file> or /wisp/yti/u?<address>
const picLoads = new Map();
const kindOf = (b) => (b[0] === 0x89 ? 'image/png' : b.slice(8, 12).toString() === 'WEBP' ? 'image/webp' : b[0] === 0x47 ? 'image/gif' : b[0] === 0x3c ? 'image/svg+xml' : 'image/jpeg');
// One fetch per picture however many people ask at once; a failure isn't kept, so the next try asks again.
async function loadPic(url, file) {
  if (existsSync(file)) return true;
  if (!picLoads.has(url)) {
    const p = fetch(url, { signal: AbortSignal.timeout(12000) })
      .then(async (r) => {
        if (!r.ok) return false;
        writeFileSync(file + '.part', Buffer.from(await r.arrayBuffer()));
        renameSync(file + '.part', file);
        return true;
      })
      .catch(() => null)
      .finally(() => picLoads.delete(url));
    picLoads.set(url, p);
  }
  return picLoads.get(url);
}
export async function servePic(path, query, res) {
  let url;
  const m = path.match(/^([\w-]{11})\/(mqdefault|hqdefault|sddefault|maxresdefault|hq720)\.jpg$/);
  if (m) url = `https://i.ytimg.com/vi/${m[1]}/${m[2]}.jpg`;
  else if (/^u(\/\d+)?$/.test(path) && PIC_HOSTS.test(query)) url = query;
  else return void res.writeHead(404).end();
  const file = join(PICS, createHash('sha1').update(url).digest('hex'));
  const cors = { 'access-control-allow-origin': '*', 'cross-origin-resource-policy': 'cross-origin' };
  const ok = await loadPic(url, file);
  // A video without a large thumbnail: its smaller one.
  if (ok === false && m && m[2] !== 'mqdefault') return servePic(`${m[1]}/mqdefault.jpg`, '', res);
  if (!ok) return void res.writeHead(ok === false ? 404 : 502, { ...cors, 'cache-control': 'no-store' }).end();
  try {
    const fd = openSync(file, 'r');
    const sniff = Buffer.alloc(12);
    readSync(fd, sniff, 0, 12, 0);
    closeSync(fd);
    res.writeHead(200, { ...cors, 'cache-control': 'public, max-age=604800, immutable', 'content-type': kindOf(sniff), 'content-length': statSync(file).size });
    createReadStream(file).pipe(res);
  } catch {
    res.writeHead(502, { ...cors, 'cache-control': 'no-store' }).end();
  }
}

/* ---------- the API ---------- */

const TOPICS = { music: 'music', gaming: 'gaming', sports: 'sports highlights', science: 'science explained', news: 'news today', comedy: 'comedy sketch', movies: 'movie trailer', learning: 'how to learn' };
const feedCache = new Map();

export const youtubeRoutes = {
  'GET /yt/search': async ({ query }) => {
    if (query.more) {
      const r = await more(query.more);
      return { items: normAll(itemsOf(r)), more: keep(r) };
    }
    const q = String(query.q ?? '').trim().slice(0, 200);
    if (!q) fail(400, 'Search for something.');
    const type = ['video', 'channel', 'playlist'].includes(query.type) ? query.type : 'all';
    const r = await (await yt()).search(q, type === 'all' ? {} : { type });
    return { items: normAll(r.results), more: keep(r) };
  },

  // Popular this week in a topic: what Home shows when there's nothing more personal.
  'GET /yt/feed': async ({ query }) => {
    const topic = TOPICS[query.topic] ? query.topic : 'music';
    const hit = feedCache.get(topic);
    if (hit && Date.now() - hit.at < 30 * 60e3) return { items: hit.items };
    const r = await (await yt()).search(TOPICS[topic], { upload_date: 'week', sort_by: 'view_count', type: 'video' });
    const items = normAll(r.results).filter((x) => x.kind === 'video');
    feedCache.set(topic, { at: Date.now(), items });
    return { items };
  },

  'GET /yt/video': async ({ query }) => {
    const id = String(query.id ?? '');
    if (!/^[\w-]{11}$/.test(id)) fail(400, 'Not a video.');
    const y = await yt();
    const [info, s] = await Promise.all([y.getInfo(id), streams(id).catch(() => null)]);
    const b = info.basic_info;
    const owner = info.secondary_info?.owner;
    const desc = txt(info.secondary_info?.description) || b.short_description || '';
    return {
      video: {
        id,
        title: b.title ?? '',
        description: desc,
        views: b.view_count ?? null,
        likes: b.like_count ?? null,
        published: txt(info.primary_info?.published) || '',
        ago: txt(info.primary_info?.relative_date) || '',
        duration: b.duration ?? 0,
        live: !!b.is_live,
        channel: { id: b.channel_id, name: owner?.author?.name ?? b.author ?? '', avatar: owner?.author?.thumbnails?.[0]?.url ?? null, subs: txt(owner?.subscriber_count) },
        audio: s?.audio?.itag ?? null,
        qualities: (s?.video ?? []).map((f) => ({ itag: f.itag, height: f.height, fps: f.fps ?? 30, label: f.quality_label ?? `${f.height}p`, codec: f.codec })),
      },
      related: normAll(info.watch_next_feed).filter((x) => x.kind === 'video' || x.kind === 'playlist'),
    };
  },

  'GET /yt/channel': async ({ query }) => {
    const id = String(query.id ?? '');
    if (query.more) {
      const r = await more(query.more);
      return { items: normAll(itemsOf(r)), more: keep(r) };
    }
    if (!/^UC[\w-]{22}$/.test(id)) fail(400, 'Not a channel.');
    const ch = await (await yt()).getChannel(id);
    const tab = query.tab === 'playlists' ? 'playlists' : query.tab === 'shorts' ? 'shorts' : 'videos';
    let list = null;
    try {
      list = tab === 'playlists' ? await ch.getPlaylists() : tab === 'shorts' ? await ch.getShorts() : await ch.getVideos();
    } catch {}
    const header = JSON.stringify(ch.header ?? {});
    const banner = header.match(/"(https:\/\/yt\d\.googleusercontent\.com\/[^"]*=w\d+[^"]*)"/)?.[1] ?? null;
    const subs = header.match(/"text":"([\d.,]+[KMB]? subscribers)"/)?.[1] ?? '';
    const count = header.match(/"text":"([\d.,]+[KMB]? videos)"/)?.[1] ?? '';
    return {
      channel: { id, name: ch.metadata?.title ?? '', avatar: ch.metadata?.avatar?.[0]?.url ?? avatarOf(ch.header), banner, subs, count, description: ch.metadata?.description ?? '' },
      items: list ? normAll(itemsOf(list)) : [],
      more: list ? keep(list) : null,
    };
  },

  'GET /yt/playlist': async ({ query }) => {
    if (query.more) {
      const r = await more(query.more);
      return { items: normAll(itemsOf(r)), more: keep(r) };
    }
    const id = String(query.id ?? '');
    if (!/^[\w-]{10,64}$/.test(id)) fail(400, 'Not a playlist.');
    const pl = await (await yt()).getPlaylist(id);
    return {
      playlist: { id, title: txt(pl.info?.title), channel: { id: pl.info?.author?.id ?? null, name: pl.info?.author?.name ?? '' }, count: txt(pl.info?.total_items), views: txt(pl.info?.views) },
      items: normAll(pl.videos),
      more: keep(pl),
    };
  },
};
