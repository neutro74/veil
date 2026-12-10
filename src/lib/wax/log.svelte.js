// The Console's two channels: 'wax' for the panel's own messages (Run, for one) and 'roblox' for game output.
// Both start empty; the Console's sample buttons fill them from mock.js on demand.
import { WAX_CONSOLE, ROBLOX_CONSOLE } from './mock.js';

const MAX = 2000;
const SAMPLES = { wax: WAX_CONSOLE, roblox: ROBLOX_CONSOLE, spy: [] };
let seq = 0;
const line = (l) => ({ id: ++seq, ...l });

export const waxLog = $state({ wax: [], roblox: [], spy: [] });

const clock = () => new Date().toTimeString().slice(0, 8);

// level: 'print' | 'info' | 'warn' | 'error' | 'input' (an echoed command)
export function push(text, level = 'info', channel = 'wax') {
  const lines = waxLog[channel];
  lines.push(line({ time: clock(), level, text: String(text ?? '') }));
  if (lines.length > MAX) lines.splice(0, lines.length - MAX);
}

export function clear(channel) {
  waxLog[channel].length = 0;
}

export function sample(channel) {
  waxLog[channel] = (SAMPLES[channel] || []).map(line);
}

export const asText = (channel) => waxLog[channel].map((l) => `[${l.time}] ${l.text}`).join('\n');
