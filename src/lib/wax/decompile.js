// Page side of the WaX decompiler service (scripts/wax/service.mjs). Bytecode crosses the wire as
// hex so Luau strings with NUL bytes survive unchanged.
import { toHex } from './blob.js';

// Built-in dev/Pi hosts call /wax/* same-origin; the CDN build sets VITE_WAX_HOST to the Pi origin.
const WAX_HOST = String(import.meta.env.VITE_WAX_HOST || '').replace(/\/$/, '');

async function post(path, body) {
  const r = await fetch(WAX_HOST + path, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body) });
  let out = {};
  try { out = await r.json(); } catch {}
  if (!r.ok || !out.ok) throw new Error(out.error || `decompiler service failed (${r.status})`);
  return out;
}

const bytesOf = (b) => (b instanceof Uint8Array ? b : new Uint8Array(b));

export async function decompileBytes(bytes, { format = 'auto' } = {}) {
  return (await post('/wax/decompile', { data: toHex(bytesOf(bytes)), format })).source;
}

export async function disassembleBytes(bytes, { format = 'auto', opmap = false } = {}) {
  return (await post('/wax/disassemble', { data: toHex(bytesOf(bytes)), format, opmap })).text;
}

export async function diagnoseBytes(bytes, { format = 'auto' } = {}) {
  return (await post('/wax/diagnose', { data: toHex(bytesOf(bytes)), format })).text;
}

export async function diagnoseHex(hex, opts) {
  return (await post('/wax/diagnose', { data: hex, ...opts })).text;
}

export async function infoBytes(bytes, { format = 'auto' } = {}) {
  return (await post('/wax/info', { data: toHex(bytesOf(bytes)), format })).text;
}

export async function decompileHex(hex, opts) {
  return (await post('/wax/decompile', { data: hex, ...opts })).source;
}

export async function disassembleHex(hex, opts) {
  return (await post('/wax/disassemble', { data: hex, ...opts })).text;
}

export async function infoHex(hex, opts) {
  return (await post('/wax/info', { data: hex, ...opts })).text;
}
