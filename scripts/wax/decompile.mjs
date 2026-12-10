// The WaX decompiler service: turn Roblox / Luau bytecode into source.
//
// The engine is the offline Rust luau-decompiler (vendor/luau-decompiler). Roblox's client
// compiles to bytecode version 14 with a per-build opcode permutation; this module rewrites
// that permutation to the decompiler's canonical numbering before handing it over. The
// canonical table is the one the client's own compiler emits (tools/bcencode.py: encoded =
// op * 227, decoded = raw * 203).
import { execFileSync, spawnSync } from 'node:child_process';
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const ROOT = resolve(HERE, '..', '..');
const VENDOR = join(ROOT, 'vendor', 'luau-decompiler');
const ARCH = process.arch === 'arm64' ? 'arm64' : 'x64';
const PREBUILT = join(VENDOR, 'bin', `luau-decompiler-linux-${ARCH}`);
const BIN = process.env.WAX_DECOMPILER || (existsSync(PREBUILT) ? PREBUILT : join(VENDOR, 'target', 'release', 'luau-decompiler'));
const GROUND_TRUTH = join(VENDOR, 'opmaps', 'wax-v14-canonical.json');
const MAGIC = Buffer.from('527a104a5b3209e0', 'hex');
const TRAILER = Buffer.from('b30d33d246fbd629866f917229de795cc31524a681c959d3', 'hex');

// Opcodes that carry a second (AUX) word in the client's numbering.
const OPLEN2 = new Set([7, 8, 12, 15, 16, 20, 27, 28, 29, 30, 31, 32, 53, 55, 58, 66, 74, 75, 60, 77, 78, 79, 80, 83, 84, 85, 86, 87, 88, 90, 91, 93, 94]);
const DROP_AUX = new Set([88, 91, 92]);

// client canonical -> decompiler canonical. Identity where the numbering agrees.
const MAP = new Map();
for (let i = 0; i < 58; i++) MAP.set(i, i);
MAP.set(58, 59); // FORGLOOP
MAP.set(59, 60); // FORGPREP_INEXT
MAP.set(60, 83); // FASTCALL3
MAP.set(61, 62); // FORGPREP_NEXT
MAP.set(62, 63); // NATIVECALL
MAP.set(63, 64); // GETVARARGS
MAP.set(64, 82); // DUPCLOSURE
for (let i = 65; i <= 75; i++) MAP.set(i, i);
MAP.set(76, 58); // FORGPREP
MAP.set(77, 78); MAP.set(78, 79); MAP.set(79, 80); MAP.set(80, 81); // JUMPXEQ*
MAP.set(81, 76); // IDIV
MAP.set(82, 77); // IDIVK
MAP.set(83, 15); // GETUDATAKS -> GETTABLEKS
MAP.set(84, 16); // SETUDATAKS -> SETTABLEKS
MAP.set(85, 20); // NAMECALLUDATA -> NAMECALL
MAP.set(86, 16); // NEWCLASSMEMBER -> SETTABLEKS
MAP.set(87, 106); // CALLFB
MAP.set(88, 0); // CMPPROTO -> NOP (AUX dropped)
MAP.set(89, 0); // FASTPCALL -> NOP; the fallback CALL is the real call
MAP.set(90, 53); // NEWCLASS -> NEWTABLE
MAP.set(91, 21); // CONSTRUCT -> CALL (AUX dropped)
MAP.set(92, 0); // FINCONSTRUCT -> NOP
MAP.set(93, 15); // GETPRIVATEFIELD -> GETTABLEKS
MAP.set(94, 16); // SETPRIVATEFIELD -> SETTABLEKS
MAP.set(255, 255);

class Reader {
  constructor(buf, pos = 0) { this.b = buf; this.p = pos; }
  u8() { if (this.p >= this.b.length) throw new Error('truncated bytecode'); return this.b[this.p++]; }
  u32() { const v = this.b.readUInt32LE(this.p); this.p += 4; return v; }
  take(n) { if (this.p + n > this.b.length) throw new Error('truncated bytecode'); const v = this.b.subarray(this.p, this.p + n); this.p += n; return v; }
  varint() {
    let v = 0, s = 0;
    for (;;) {
      const x = this.u8();
      v |= (x & 0x7f) << s;
      if (!(x & 0x80)) return v >>> 0;
      s += 7;
      if (s > 35) throw new Error('bad varint');
    }
  }
}

// Rewrite a client v14 code stream (encoded or canonical opcodes) to decompiler canonical.
function remapV14(input, { encoded = true } = {}) {
  let body = input;
  if (body.length >= 8 && body.subarray(0, 8).equals(MAGIC)) body = body.subarray(8);
  if (body.length >= TRAILER.length && body.subarray(body.length - TRAILER.length).equals(TRAILER)) body = body.subarray(0, body.length - TRAILER.length);
  const out = Buffer.from(body);
  const r = new Reader(out);
  const ver = r.u8(), tv = r.u8();
  if (ver !== 14 || tv !== 3) return out;
  const nstr = r.varint();
  for (let i = 0; i < nstr; i++) r.take(r.varint());
  for (;;) { if (r.u8() === 0) break; r.varint(); }
  const nproto = r.varint();
  for (let pi = 0; pi < nproto; pi++) {
    const nbytes = r.varint();
    const end = r.p + nbytes;
    r.u8(); r.u8(); r.u8(); r.u8(); r.u8(); // maxstacksize, params, upvalues, isvararg, flags
    r.take(r.varint()); // type info
    const ncode = r.varint();
    const code = r.p;
    let pos = code, words = 0;
    while (words < ncode) {
      const w = out.readUInt32LE(pos);
      const raw = w & 0xff;
      const op = encoded ? (raw * 203) & 0xff : raw;
      const to = MAP.get(op);
      if (to === undefined) throw new Error(`unsupported client opcode ${op} (proto ${pi}, word ${words})`);
      out.writeUInt32LE(((w & 0xffffff00) | to) >>> 0, pos);
      pos += 4; words += 1;
      if (OPLEN2.has(op)) {
        if (DROP_AUX.has(op)) out.writeUInt32LE(0, pos);
        pos += 4; words += 1;
      }
    }
    if (pos - code !== ncode * 4) throw new Error('code length mismatch');
    r.p = end;
  }
  return out;
}

function ensureBinary() {
  if (existsSync(BIN)) return BIN;
  const cargo = spawnSync('cargo', ['build', '--release'], { cwd: VENDOR, stdio: 'inherit' });
  if (cargo.status !== 0) throw new Error('the decompiler is not built (run npm run build:decompiler)');
  return BIN;
}

function run(args, data) {
  const dir = mkdtempSync(join(tmpdir(), 'wax-dec-'));
  const input = join(dir, 'in.bc');
  const output = join(dir, 'out.lua');
  try {
    writeFileSync(input, data);
    const cmd = args[0] === 'disassemble' ? [args[0], input, ...args.slice(1)] : [input, ...args];
    const r = spawnSync(ensureBinary(), [...cmd, '-o', output], {
      env: { ...process.env, LUAU_ALLOW_V10PLUS: '1', LUAU_GROUND_TRUTH: GROUND_TRUTH, RUST_LOG: 'error' },
      maxBuffer: 64 << 20,
      timeout: 120_000,
    });
    if (r.status !== 0) {
      const err = (r.stderr || r.stdout || '').toString().trim();
      throw new Error(err.split('\n').filter(Boolean).slice(-3).join(' ') || `decompiler exited ${r.status}`);
    }
    return readFileSync(output, 'utf8');
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

function runText(args, data) {
  const dir = mkdtempSync(join(tmpdir(), 'wax-diag-'));
  const input = join(dir, 'in.bc');
  try {
    writeFileSync(input, data);
    const cmd = args[0] === 'diagnose' ? [args[0], input, ...args.slice(1)] : [input, ...args];
    const r = spawnSync(ensureBinary(), cmd, {
      env: { ...process.env, LUAU_ALLOW_V10PLUS: '1', LUAU_GROUND_TRUTH: GROUND_TRUTH, RUST_LOG: 'error' },
      maxBuffer: 64 << 20,
      timeout: 120_000,
    });
    const out = (r.stdout || '').toString();
    const err = (r.stderr || '').toString();
    if (r.status !== 0 && !out) throw new Error(err.trim() || `decompiler exited ${r.status}`);
    return out + (err ? '\n' + err : '');
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

// Public API. `data` is a Buffer/Uint8Array of source-blob, client bytecode, or raw Luau.
export function decompile(data, { format = 'auto' } = {}) {
  const buf = Buffer.from(data);
  const isBlob = buf.length >= 8 && buf.subarray(0, 8).equals(MAGIC);
  const isV14 = buf.length >= 2 && buf[0] === 14 && buf[1] === 3;
  const prepared = isBlob || (isV14 && format !== 'canonical') ? remapV14(buf, { encoded: isBlob || format === 'encoded' }) : buf;
  return run([], prepared);
}

export function disassemble(data, { format = 'auto', opmap = false } = {}) {
  const buf = Buffer.from(data);
  const isBlob = buf.length >= 8 && buf.subarray(0, 8).equals(MAGIC);
  const isV14 = buf.length >= 2 && buf[0] === 14 && buf[1] === 3;
  const prepared = isBlob || (isV14 && format !== 'canonical') ? remapV14(buf, { encoded: isBlob || format === 'encoded' }) : buf;
  return run(['disassemble', ...(opmap ? ['--opmap'] : [])], prepared);
}

export function info(data, { format = 'auto' } = {}) {
  const text = disassemble(data, { format });
  return text.split('\n').slice(0, 40).join('\n');
}

export function diagnose(data, { format = 'auto' } = {}) {
  const buf = Buffer.from(data);
  const isBlob = buf.length >= 8 && buf.subarray(0, 8).equals(MAGIC);
  const isV14 = buf.length >= 2 && buf[0] === 14 && buf[1] === 3;
  const prepared = isBlob || (isV14 && format !== 'canonical') ? remapV14(buf, { encoded: isBlob || format === 'encoded' }) : buf;
  return runText(['diagnose', '--source'], prepared);
}

export const decompilerPath = () => BIN;
export { remapV14, MAGIC, TRAILER };
