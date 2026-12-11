// The Console's two channels: 'wax' for the panel's own messages (Run, for one) and 'roblox' for game output.
// Both start empty; the Console's sample buttons fill them from mock.js on demand.
import { WAX_CONSOLE, ROBLOX_CONSOLE } from './mock.js';

const MAX = 2000;
const SAMPLES = { wax: WAX_CONSOLE, roblox: ROBLOX_CONSOLE, spy: [] };
let seq = 0;
const line = (l) => ({ id: ++seq, ...l });

export const waxLog = $state({ wax: [], roblox: [], spy: [] });

const clock = () => new Date().toTimeString().slice(0, 8);

// Running error/warning totals per channel (every occurrence since the last Clear, repeats included), so the
// Console's badges never re-scan the whole log.
const zero = () => ({ error: 0, warn: 0 });
export const tally = $state({ wax: zero(), roblox: zero(), spy: zero() });

// Games often log the same errors every frame. A line whose level and text match one already in the channel is
// folded into it: its repeat count goes up, its time moves on and it moves to the bottom, instead of a new line
// being added (in the WaX channel only when it repeats the line just before it). `folds` maps each channel's level+text to the line's id.
const folds = { wax: new Map(), roblox: new Map(), spy: new Map() };
const foldKey = (level, text) => level + '\u0000' + text;

// level: 'print' | 'info' | 'warn' | 'error' | 'input' (an echoed command)
export function push(text, level = 'info', channel = 'wax') {
  const lines = waxLog[channel];
  text = String(text ?? '');
  if (level === 'error' || level === 'warn') tally[channel][level]++;
  const key = level === 'input' ? null : foldKey(level, text);
  // WaX's own console is a record of runs, in order: only back-to-back repeats fold there.
  const last = lines[lines.length - 1];
  const id = key && (channel === 'wax' ? (last && last.level === level && last.text === text ? last.id : null) : folds[channel].get(key));
  if (id) {
    let i = lines.length - 1;
    while (i >= 0 && lines[i].id !== id) i--;
    if (i >= 0) {
      const l = lines[i];
      l.repeat = (l.repeat || 1) + 1;
      l.time = clock();
      if (i !== lines.length - 1) lines.push(lines.splice(i, 1)[0]);
      return;
    }
  }
  const l = line({ time: clock(), level, text });
  lines.push(l);
  if (key) folds[channel].set(key, l.id);
  if (lines.length > MAX) {
    for (const old of lines.splice(0, lines.length - MAX)) if (old.level !== 'input') folds[channel].delete(foldKey(old.level, old.text));
  }
}

export function clear(channel) {
  waxLog[channel].length = 0;
  folds[channel].clear();
  tally[channel] = zero();
}

export function sample(channel) {
  waxLog[channel] = (SAMPLES[channel] || []).map(line);
  folds[channel].clear();
  tally[channel] = zero();
  for (const l of waxLog[channel]) if (l.level === 'error' || l.level === 'warn') tally[channel][l.level]++;
}

// Badge text that stays narrow however large the number gets: 999, 1.2k, 12k, 99k+.
export function compact(n) {
  if (n < 1000) return String(n);
  if (n < 10000) return (Math.floor(n / 100) / 10).toFixed(1).replace(/\.0$/, '') + 'k';
  if (n < 100000) return Math.floor(n / 1000) + 'k';
  return '99k+';
}

export const asText = (channel) => waxLog[channel].map((l) => `[${l.time}] ${l.text}${l.repeat > 1 ? ` (x${l.repeat})` : ''}`).join('\n');
