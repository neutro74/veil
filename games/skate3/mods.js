// Browser mods: one worker per running mod (web/mods-worker.js).
//
// The engine calls these synchronously each frame, but a worker answers
// later, so a call hands over this frame's event and returns the commands of
// the calls the worker has finished since (a frame behind, which suits the
// things mods do). A mod that falls far behind skips frames rather than
// building a queue, and one whose callback runs for seconds is stopped.

/** A callback still running after this long stops the mod. */
const STUCK_MS = 3000;
/** Frame events waiting for a mod beyond this are dropped (other events still go). */
const BACKLOG = 4;

const running = new Map();

function finish(mod, data) {
  mod.waiting.delete(data.seq);
  if (Array.isArray(data.commands)) mod.commands.push(...data.commands);
  if (data.error && !mod.error) mod.error = data.error;
}

function send(mod, message) {
  mod.seq += 1;
  mod.waiting.set(mod.seq, performance.now());
  mod.worker.postMessage({ ...message, seq: mod.seq });
}

/** Start a mod; '' or why it cannot run. */
export function load(id, entry, source, settings, snapshot) {
  unload(id);
  let worker;
  try {
    worker = new Worker(new URL('./mods-worker.js', import.meta.url));
  } catch (e) {
    return `This browser cannot run mods: ${e.message || e}`;
  }
  const mod = { worker, seq: 0, waiting: new Map(), commands: [], error: '' };
  worker.onmessage = (event) => finish(mod, event.data || {});
  worker.onerror = (event) => { mod.error ||= event.message || 'The mod stopped'; event.preventDefault(); };
  running.set(id, mod);
  send(mod, { type: 'load', id, entry, source, settings: JSON.parse(settings || '{}'), snapshot: JSON.parse(snapshot || '{}') });
  return '';
}

/**
 * One callback. Returns JSON: the commands finished since the last call and
 * the mod's error, if it failed or stopped.
 */
export function call(id, name, payload, snapshot, physics) {
  const mod = running.get(id);
  if (!mod) return JSON.stringify({ commands: [], error: 'The mod is not running' });
  const oldest = Math.min(...mod.waiting.values());
  if (mod.waiting.size && performance.now() - oldest > STUCK_MS) {
    mod.error ||= `A callback ran for over ${STUCK_MS / 1000} seconds, so the mod was stopped`;
  } else if (!(mod.waiting.size > BACKLOG && (name === 'on_update' || name === 'on_fixed_update' || name === 'on_ui_update'))) {
    const message = { type: 'call', name, payload: JSON.parse(payload || 'null') };
    if (snapshot) message.snapshot = JSON.parse(snapshot);
    if (physics) message.physics = JSON.parse(physics);
    send(mod, message);
  }
  const out = JSON.stringify({ commands: mod.commands, error: mod.error });
  mod.commands = [];
  if (mod.error) unload(id);
  return out;
}

export function settings(id, values) {
  const mod = running.get(id);
  if (mod) send(mod, { type: 'settings', settings: JSON.parse(values || '{}') });
}

export function unload(id) {
  const mod = running.get(id);
  if (!mod) return;
  running.delete(id);
  mod.worker.terminate();
}
