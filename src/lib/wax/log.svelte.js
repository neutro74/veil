// The Console's two channels: 'wax' for the panel's own messages (Run, for one) and 'roblox' for game output.
// Both start empty; the Console's sample buttons fill them from mock.js on demand.
import { WAX_CONSOLE, ROBLOX_CONSOLE } from './mock.js';

const MAX = 2000;
const SAMPLES = { wax: WAX_CONSOLE, roblox: ROBLOX_CONSOLE, spy: [] };
let seq = 0;
const line = (l) => ({ id: ++seq, ...l });

// The game relays every engine log line here, many per frame in games that log an error each frame, whether
// or not the Console is open. Lines are kept in plain arrays (folding and trimming them is cheap there) and
// the Console sees a fresh snapshot at most every FLUSH_MS: one reactive write per batch. Keeping them in a deep
// $state array cost a proxy write for every entry a fold or trim shifted (up to 2000 per line), on the same
// main thread the game's input and frames go through.
const FLUSH_MS = 150;
class Channels {
  wax = $state.raw([]);
  roblox = $state.raw([]);
  spy = $state.raw([]);
}
export const waxLog = new Channels();
const bufs = { wax: [], roblox: [], spy: [] };

const clock = () => new Date().toTimeString().slice(0, 8);

// Running error/warning totals per channel (every occurrence since the last Clear, repeats included), so the
// Console's badges never re-scan the whole log.
const zero = () => ({ error: 0, warn: 0 });
export const tally = $state({ wax: zero(), roblox: zero(), spy: zero() });
const counts = { wax: zero(), roblox: zero(), spy: zero() };

const dirty = new Set();
let timer = null;
function publish() {
  timer = null;
  for (const ch of dirty) {
    waxLog[ch] = bufs[ch].slice();
    tally[ch] = { ...counts[ch] };
  }
  dirty.clear();
}
function touch(channel, now = false) {
  dirty.add(channel);
  if (now) {
    clearTimeout(timer);
    publish();
  } else timer ??= setTimeout(publish, FLUSH_MS);
}

// Games often log the same errors every frame. A line whose level and text match one already in the channel is
// folded into it: its repeat count goes up, its time moves on and it moves to the bottom, instead of a new line
// being added (in the WaX channel only when it repeats the line just before it). `folds` maps each channel's
// level+text to the line; a folded line is a new object, so the Console's keyed list redraws it.
const folds = { wax: new Map(), roblox: new Map(), spy: new Map() };
const foldKey = (level, text) => level + '\u0000' + text;

// level: 'print' | 'info' | 'warn' | 'error' | 'input' (an echoed command)
export function push(text, level = 'info', channel = 'wax') {
  const lines = bufs[channel];
  if (!lines) return;
  text = String(text ?? '');
  if (level === 'error' || level === 'warn') counts[channel][level]++;
  const key = level === 'input' ? null : foldKey(level, text);
  const last = lines[lines.length - 1];
  const prev = key && (channel === 'wax' ? (last && last.level === level && last.text === text ? last : null) : folds[channel].get(key));
  const i = prev ? lines.lastIndexOf(prev) : -1;
  if (i >= 0) {
    const l = { ...prev, repeat: (prev.repeat || 1) + 1, time: clock() };
    if (i === lines.length - 1) lines[i] = l;
    else {
      lines.splice(i, 1);
      lines.push(l);
    }
    folds[channel].set(key, l);
  } else {
    const l = line({ time: clock(), level, text });
    lines.push(l);
    if (key) folds[channel].set(key, l);
    if (lines.length > MAX) {
      for (const old of lines.splice(0, lines.length - MAX)) {
        const k = foldKey(old.level, old.text);
        if (old.level !== 'input' && folds[channel].get(k) === old) folds[channel].delete(k);
      }
    }
  }
  touch(channel, level === 'input');
}

export function clear(channel) {
  bufs[channel].length = 0;
  folds[channel].clear();
  counts[channel] = zero();
  touch(channel, true);
}

export function sample(channel) {
  bufs[channel] = (SAMPLES[channel] || []).map(line);
  folds[channel].clear();
  counts[channel] = zero();
  for (const l of bufs[channel]) if (l.level === 'error' || l.level === 'warn') counts[channel][l.level]++;
  touch(channel, true);
}

// Badge text that stays narrow however large the number gets: 999, 1.2k, 12k, 99k+.
export function compact(n) {
  if (n < 1000) return String(n);
  if (n < 10000) return (Math.floor(n / 100) / 10).toFixed(1).replace(/\.0$/, '') + 'k';
  if (n < 100000) return Math.floor(n / 1000) + 'k';
  return '99k+';
}

export const asText = (channel) => bufs[channel].map((l) => `[${l.time}] ${l.text}${l.repeat > 1 ? ` (x${l.repeat})` : ''}`).join('\n');
