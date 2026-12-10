# WaX Explorer protocol (DEX-style backend)

The explorer backend runs as a bootstrap injected at `DevConsole.Signal` in the patched a18
`InExperience.rbxm`. It does not need the native loader: it uses `game`, `Instance`, and
`ReflectionService` from the RobloxScript environment.

## Transport

**Host → Lua**: set the engine TextBox via
`Module.pendingBytes = new TextEncoder().encode("WX:" + JSON.stringify(req))` then
`Module.cwrap("on_virtual_text_changed", ...)(len, len, len)`. Send the same request 3–4 times
~250 ms apart: the engine only routes virtual text to the focused TextBox, and the bootstrap
re-focuses on its own loop. The bootstrap dedupes by `id`, so repeats are harmless.

**Lua → host**: the bootstrap calls `warn("WAXR", id, chunkIndex, chunkCount, chunk)`.
The WaX engine glue's `WAXCAP` copies every log line into the shared-memory ring:

- base `0x60000000`
- `+0`: `u32 seq` (incremented with `Atomics.add`)
- `+4`: `u32 writeIndex` (mod 256, incremented with `Atomics.add`)
- `+16 + slot*2048`: `u32 len` (written last with `Atomics.store`) followed by the bytes.

Read 256 slots, `idx = (writeIndex - i + 256) % 256`, `n = Atomics.load(u32, o>>2)`, copy
`new Uint8Array(HEAPU8.buffer, o+4, n)` and decode. Reassemble:

```
const m = /WAXR (\d+) (\d+) (\d+) (.*)$/.exec(line);
parts[id][+m[2]] = m[4]; total = +m[3];
json = parts[id][1..total].join("");
```

Chunks are **700 characters** (the engine's FLog line limit is ~1024 bytes, including the FLog
prefix; larger chunks get truncated).

## Requests

`path` is an array of child indices from `game`: `game:GetChildren()[path[0]]:GetChildren()[path[1]]...`.

| op | request | response |
|---|---|---|
| `children` | `{ id, path }` | `{ ok, path, class, children:[{i, name, class, kids}] }` |
| `props` | `{ id, path }` | `{ ok, path, class, props:[{name, ok, type, value, editable}] }` |
| `set` | `{ id, path, prop, value, vtype }` | `{ ok, err? }` |
| `script` | `{ id, path }` | `{ ok, source?, err? }` |
| `setscript` | `{ id, path, source }` | `{ ok, err? }` |
| `refl` | `{ id, class }` | raw ReflectionService descriptors (debug) |
| `ping` | `{ id }` | `{ ok, pong:true }` |

`vtype` for `set`: `"number"`, `"boolean"`, `"string"`, `"Vector3"`, `"Vector2"`, `"Color3"`.
Vector/Color values are `"x,y,z"` / `"r,g,b"` strings from the property value.

## What works (verified)

- `children` of `game` → 137 services; deep navigation (e.g. `StarterPlayer` → `StarterPlayerScripts` →
  `TeleportToChinaVersionScript:LocalScript`).
- `props` on `Players` → `BubbleChat`, `CharacterAutoLoads`, `MaxPlayers`, `NumPlayers`, `LocalPlayer`,
  `Name`, `Parent`, … with `editable` flags.
- `set` `Players.RespawnTime = 6` → read-back confirms `6`.
- `ping` round-trips in ~1 s.

## Limitation: client script source

`script.Source` is **empty** for client LocalScripts/ModuleScripts (the client ships compiled bytecode,
not source). The fallback bootstrap can list scripts and edit their properties, but cannot show or
replace their source. Full DEX script viewing/editing needs the native loader's
`getscriptbytecode`/`decompile`/`script.bytecode` bindings (the a18 loader port in progress).

## UI notes

- Poll the ring at ~100 ms with `Atomics.load`; dedupe lines.
- A response can be many chunks; keep a per-id map until `chunkCount` parts arrive.
- Instance paths are index-based; refresh the parent's `children` after reparenting/removal.
- ReflectionService returns lowercase aliases (`localPlayer`, `numPlayers`) alongside the real names;
  filter them or show both.
- Changes are client-side only and do not replicate to the server.
