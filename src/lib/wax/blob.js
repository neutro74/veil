// Veil WaX's encoder: raw Luau bytecode (from wax_compile) -> the exact Source blob the client's
// loadstring envelope accepts. The blob is the 8-byte magic, the bytecode with each instruction's
// opcode byte multiplied by 227, and the engine's 24-byte trailer. The envelope prepends the job
// header; the in-client bootstrap hands the whole thing to loadstring().
export const MAGIC = Uint8Array.from([0x52, 0x7a, 0x10, 0x4a, 0x5b, 0x32, 0x09, 0xe0]);
export const TRAILER = Uint8Array.from([
  0xb3, 0x0d, 0x33, 0xd2, 0x46, 0xfb, 0xd6, 0x29, 0x86, 0x6f, 0x91, 0x72, 0x29, 0xde, 0x79, 0x5c,
  0xc3, 0x15, 0x24, 0xa6, 0x81, 0xc9, 0x59, 0xd3,
]);
// Engine wire magic: the tagged loader only recognizes envelopes with these exact bytes.
// (This is the engine's opaque protocol string, not a WaX identifier.)
export const JOB_MAGIC = '--WAX_CLIENT_NATIVE_JOB_SOURCEV1\n';
export const HEADER = JOB_MAGIC;

// Opcodes that carry a second (AUX) word.
const OPLEN2 = new Set([7, 8, 12, 15, 16, 20, 27, 28, 29, 30, 31, 32, 53, 55, 58, 60, 66, 74, 75, 77, 78, 79, 80, 83, 84, 85, 86, 87, 88, 90, 91, 93, 94]);

// raw Luau bytecode (Uint8Array) -> Roblox Source blob (Uint8Array).
export function encode(luac) {
  const out = Uint8Array.from(luac);
  let p = 0;
  const u8 = () => out[p++];
  const varint = () => {
    let v = 0;
    let s = 0;
    for (;;) {
      const x = out[p++];
      v |= (x & 0x7f) << s;
      if (!(x & 0x80)) return v;
      s += 7;
      if (s > 35) throw new Error('bad varint');
    }
  };
  const ver = u8();
  const tv = u8();
  if (ver !== 14 || tv !== 3) throw new Error(`unexpected bytecode version ${ver}.${tv}`);
  const nstr = varint();
  for (let i = 0; i < nstr; i++) {
    const l = varint();
    p += l;
  }
  for (;;) {
    if (u8() === 0) break;
    varint();
  }
  const nproto = varint();
  for (let pi = 0; pi < nproto; pi++) {
    const nbytes = varint();
    const end = p + nbytes;
    u8();
    u8();
    u8();
    u8();
    u8(); // maxstacksize, numparams, numupvalues, isvararg, flags
    const ti = varint();
    p += ti; // type info
    const ncode = varint();
    const codeOff = p;
    let pos = codeOff;
    let words = 0;
    while (words < ncode) {
      const op = out[pos];
      if (op > 94) throw new Error(`invalid opcode ${op} (proto ${pi})`);
      out[pos] = (op * 227) & 0xff;
      pos += 4;
      words += 1;
      if (OPLEN2.has(op)) {
        pos += 4;
        words += 1;
      }
    }
    if (pos - codeOff !== ncode * 4) throw new Error(`code length mismatch (proto ${pi})`);
    p = end;
  }
  const blob = new Uint8Array(MAGIC.length + out.length + TRAILER.length);
  blob.set(MAGIC, 0);
  blob.set(out, MAGIC.length);
  blob.set(TRAILER, MAGIC.length + out.length);
  return blob;
}

export function toHex(bytes) {
  let s = '';
  for (const b of bytes) s += b.toString(16).padStart(2, '0');
  return s;
}

export function fromHex(hex) {
  const out = new Uint8Array(hex.length >> 1);
  for (let i = 0; i < out.length; i++) out[i] = parseInt(hex.substr(i * 2, 2), 16);
  return out;
}

// raw Luau bytecode -> full envelope as hex (header + blob).
export function envelopeHex(raw) {
  const blob = encode(raw);
  const head = new TextEncoder().encode(JOB_MAGIC);
  const all = new Uint8Array(head.length + blob.length);
  all.set(head, 0);
  all.set(blob, head.length);
  return toHex(all);
}
