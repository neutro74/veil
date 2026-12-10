// Music: the player (one audio element for all of Veil, so songs keep playing in every Shard), the queue with its
// radio (when the queue runs out, songs like the last one follow), and your library, kept with your account.
// Songs and covers come through the Pi (server/music.mjs); the keyboard's and the system's media keys work too.
import { syncedDoc } from './account.svelte.js';
import { get, pic, audioOf } from './youtube.svelte.js';
import { toast } from './state.svelte.js';

export const mlib = syncedDoc('music', { liked: [], lists: [], recent: [] });

const vol = Number(localStorage.getItem('shroud:music-vol') ?? 0.8);
export const mus = $state({
  view: { name: 'home' },
  back: [],
  queue: [],
  index: -1,
  playing: false,
  buffering: false,
  time: 0,
  duration: 0,
  volume: Number.isFinite(vol) ? vol : 0.8,
  muted: false,
  shuffle: false,
  repeat: 'off',
  radio: true,
  panel: null,
  full: false,
});
export const current = () => mus.queue[mus.index] ?? null;

/* ---------- where you are in the app ---------- */
export function go(view) {
  mus.back = [...mus.back.slice(-30), mus.view];
  mus.view = view;
  document.querySelector('.mu-main')?.scrollTo({ top: 0 });
}
export function goBack() {
  mus.view = mus.back.pop() ?? { name: 'home' };
}

/* ---------- the player ---------- */
const audio = new Audio();
audio.preload = 'auto';
audio.volume = mus.volume;
let loadedId = null;
let resumes = 0;

export const slim = (s) => ({ kind: 'song', id: s.id, title: s.title, artists: (s.artists ?? []).map((a) => ({ id: a.id ?? null, name: a.name })), album: s.album ? { id: s.album.id ?? null, name: s.album.name ?? '' } : null, duration: s.duration ?? 0, art: s.art ?? null });
export const byline = (s) => (s?.artists ?? []).map((a) => a.name).join(', ');
export const cover = (s, size = 400) => (s?.art ? pic(s.art.replace(/=w\d+-h\d+/, `=w${size}-h${size}`).replace(/=s\d+/, `=s${size}`)) : null);

function load(play = true) {
  const s = current();
  if (!s) return;
  if (loadedId !== s.id) {
    loadedId = s.id;
    resumes = 0;
    audio.src = audioOf(s.id);
    mus.time = 0;
    mus.duration = s.duration || 0;
    mlib.data.recent = [slim(s), ...mlib.data.recent.filter((x) => x.id !== s.id)].slice(0, 40);
    meta(s);
  }
  if (play) audio.play().catch(() => {});
  topUp();
}

// Play a list from one of its songs (the list becomes the queue).
export function playList(list, i = 0, { shuffle = false } = {}) {
  let q = list.filter((s) => s?.id).map(slim);
  if (!q.length) return;
  let start = Math.max(0, Math.min(i, q.length - 1));
  if (shuffle) {
    const first = q[start];
    q = [first, ...shuffled(q.filter((_, k) => k !== start))];
    start = 0;
  }
  mus.shuffle = shuffle;
  mus.queue = q;
  mus.index = start;
  load();
}
export function playOne(s) {
  playList([s], 0);
}
export function playNext(s) {
  if (mus.index < 0) return playOne(s);
  mus.queue.splice(mus.index + 1, 0, slim(s));
  toast(`Playing next: ${s.title}`, { icon: 'check', duration: 2200 });
}
export function addToQueue(s) {
  if (mus.index < 0) return playOne(s);
  mus.queue.push(slim(s));
  toast(`Added to the queue: ${s.title}`, { icon: 'check', duration: 2200 });
}
export function jump(i) {
  mus.index = i;
  load();
}
export function removeAt(i) {
  if (i === mus.index) return;
  mus.queue.splice(i, 1);
  if (i < mus.index) mus.index--;
}
export function toggle() {
  if (mus.index < 0) return;
  if (audio.paused) audio.play().catch(() => {});
  else audio.pause();
}
export function next(auto = false) {
  if (auto && mus.repeat === 'one') {
    audio.currentTime = 0;
    return void audio.play().catch(() => {});
  }
  if (mus.index + 1 < mus.queue.length) {
    mus.index++;
    return load();
  }
  if (mus.repeat === 'all' && mus.queue.length) {
    mus.index = 0;
    return load();
  }
  if (auto) mus.playing = false;
}
export function prev() {
  if (audio.currentTime > 3 || mus.index <= 0) {
    audio.currentTime = 0;
    return;
  }
  mus.index--;
  load();
}
export function seek(t) {
  if (!Number.isFinite(t)) return;
  audio.currentTime = Math.max(0, Math.min(t, mus.duration || t));
  mus.time = audio.currentTime;
}
export function setVolume(v) {
  mus.volume = Math.max(0, Math.min(1, v));
  mus.muted = mus.volume === 0;
  audio.volume = mus.volume;
  audio.muted = false;
  localStorage.setItem('shroud:music-vol', String(mus.volume));
}
export function toggleMute() {
  mus.muted = !mus.muted;
  audio.muted = mus.muted;
}
export function toggleShuffle() {
  mus.shuffle = !mus.shuffle;
  if (mus.shuffle && mus.index >= 0) {
    const rest = mus.queue.slice(mus.index + 1);
    mus.queue = [...mus.queue.slice(0, mus.index + 1), ...shuffled(rest)];
  }
}
export function cycleRepeat() {
  mus.repeat = mus.repeat === 'off' ? 'all' : mus.repeat === 'all' ? 'one' : 'off';
}
function shuffled(a) {
  const b = [...a];
  for (let i = b.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [b[i], b[j]] = [b[j], b[i]];
  }
  return b;
}

// Radio: a few songs before the end, more like the last one join the queue.
let topping = false;
async function topUp() {
  if (!mus.radio || topping || mus.repeat !== 'off' || mus.queue.length - mus.index > 3) return;
  const seed = mus.queue[mus.queue.length - 1];
  if (!seed) return;
  topping = true;
  try {
    const r = await get(`/music/next?id=${seed.id}`);
    const have = new Set(mus.queue.map((s) => s.id));
    mus.queue.push(...r.tracks.filter((s) => !have.has(s.id)).slice(0, 20).map(slim));
  } catch {
  } finally {
    topping = false;
  }
}

audio.addEventListener('play', () => (mus.playing = true));
audio.addEventListener('pause', () => (mus.playing = false));
audio.addEventListener('waiting', () => (mus.buffering = true));
audio.addEventListener('playing', () => (mus.buffering = false));
audio.addEventListener('canplay', () => (mus.buffering = false));
audio.addEventListener('timeupdate', () => (mus.time = audio.currentTime));
audio.addEventListener('durationchange', () => Number.isFinite(audio.duration) && (mus.duration = audio.duration));
audio.addEventListener('ended', () => next(true));
let failures = 0;
audio.addEventListener('error', () => {
  if (!audio.src || loadedId == null) return;
  mus.buffering = false;
  // The connection dropped partway through the song (the Pi lost YouTube for a moment, or the school's network
  // cut a long download): pick it up where it stopped rather than skip it.
  const at = audio.currentTime || mus.time;
  if (audio.error?.code === MediaError.MEDIA_ERR_NETWORK && at > 0 && resumes < 3) {
    const id = loadedId;
    resumes++;
    setTimeout(() => {
      if (loadedId !== id) return;
      audio.addEventListener('loadedmetadata', () => (audio.currentTime = at), { once: true });
      audio.src = audioOf(id);
      audio.play().catch(() => {});
    }, 600 * resumes);
    return;
  }
  if (++failures > 3) return toast('Music couldn’t play that. Try another song.', { icon: 'alert' });
  toast(`Couldn’t play ${current()?.title ?? 'that'}, skipping it`, { icon: 'alert', duration: 2500 });
  next();
});
audio.addEventListener('playing', () => (failures = 0));

// The system's media controls (keyboard keys, the lock screen, ChromeOS's shelf).
function meta(s) {
  if (!('mediaSession' in navigator)) return;
  const art = cover(s, 512);
  navigator.mediaSession.metadata = new MediaMetadata({ title: s.title, artist: byline(s), album: s.album?.name ?? '', artwork: art ? [{ src: art, sizes: '512x512', type: 'image/jpeg' }] : [] });
}
if ('mediaSession' in navigator) {
  const ms = navigator.mediaSession;
  ms.setActionHandler('play', () => audio.play().catch(() => {}));
  ms.setActionHandler('pause', () => audio.pause());
  ms.setActionHandler('nexttrack', () => next());
  ms.setActionHandler('previoustrack', () => prev());
  ms.setActionHandler('seekto', (d) => seek(d.seekTime));
}

/* ---------- your library ---------- */
export const isLiked = (id) => mlib.data.liked.some((s) => s.id === id);
export function toggleLike(s) {
  if (!s) return;
  if (isLiked(s.id)) mlib.data.liked = mlib.data.liked.filter((x) => x.id !== s.id);
  else mlib.data.liked = [slim(s), ...mlib.data.liked];
}
export function newList(name, s = null) {
  const l = { id: 'l' + Math.random().toString(36).slice(2, 9), name: name.trim().slice(0, 80) || 'My playlist', tracks: s ? [slim(s)] : [], at: Date.now() };
  mlib.data.lists = [...mlib.data.lists, l];
  return l;
}
export function addToList(l, s) {
  if (l.tracks.some((x) => x.id === s.id)) return toast(`Already in ${l.name}`, { duration: 2000 });
  l.tracks.push(slim(s));
  toast(`Added to ${l.name}`, { icon: 'check', duration: 2000 });
}
export function removeFromList(l, id) {
  l.tracks = l.tracks.filter((x) => x.id !== id);
}
export function deleteList(id) {
  mlib.data.lists = mlib.data.lists.filter((l) => l.id !== id);
}

export function fmt(s) {
  s = Math.max(0, Math.floor(s || 0));
  return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;
}
