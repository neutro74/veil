// The page's side of Veil WaX's analyser worker: each call resolves with the worker's answer.
import { asset } from '../engines.js';

let worker = null;
let seq = 0;
const waiting = new Map();
let failed = null;

function call(op, args = {}) {
  if (failed) return Promise.reject(failed);
  if (!worker) {
    worker = new Worker(new URL('./luau.worker.js', import.meta.url), { type: 'module', name: 'Veil WaX analyser' });
    worker.onmessage = ({ data }) => {
      const w = waiting.get(data.id);
      if (!w) return;
      waiting.delete(data.id);
      if ('error' in data) w.reject(new Error(data.error));
      else w.resolve(data.result);
    };
    worker.onerror = (e) => {
      failed = new Error(e.message || 'The analyser stopped');
      for (const w of waiting.values()) w.reject(failed);
      waiting.clear();
    };
    const base = asset('');
    ready = new Promise((resolve, reject) => {
      const id = ++seq;
      waiting.set(id, { resolve, reject });
      worker.postMessage({ id, op: 'init', base });
    }).catch((e) => {
      failed = e;
      throw e;
    });
  }
  const id = ++seq;
  return new Promise((resolve, reject) => {
    waiting.set(id, { resolve, reject });
    worker.postMessage({ id, op, ...args });
  });
}

let ready = null;
// Resolves once Roblox's definitions are loaded (about two seconds the first time).
export const start = () => call('ready');

// project: lib/wax/bundle.js projectData(), so requires of project files get their real types.
export const check = (code, strict, project) => call('check', { code, strict, project });
export const checkProject = (project, paths, strict) => call('checkProject', { project, paths, strict });
export const complete = (code, line, column) => call('complete', { code, line, column });
export const hover = (code, line, column) => call('hover', { code, line, column });
export const format = (code, opts = {}) => call('format', { code, ...opts });
// The loadstring envelope (hex) the client runs for this source.
export const compile = (code) => call('compile', { code });
