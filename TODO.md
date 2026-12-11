# WaX — canonical goals and TODO

This is the single source of truth for the WaX work inside `~/shroud`. Read this first after a
context compaction.

## Mission

Finish WaX as a serious Roblox Web Play executor in `~/shroud`:

- Volt-class decompiler and scripting libraries.
- Live client-script bytecode access, decompilation, and a DEX-style explorer.
- AI that can run Luau, type-check, decompile, read game data, and work on multi-file projects.
- Clean multi-file project/folder workflow.
- Private engine artifact; the public repo references a patched artifact/patcher, not a vendored engine.

## Hard constraints

- Our API surface is WaX naming: `wax_*`, `WaXSignal`, `remotespy`, etc.
- No Z4 names in our code. Z4 material is reference only.
- `~/shroud` is the integration source of truth.
- No Electron/Chromium-heavy app; one heavy process.
- Large downloads/build caches stay in `/tmp/opencode`; clean archives.
- All changes are currently uncommitted. Do not commit without user approval.
- Prefer external instrumentation; ask before launching a game/harness.
- The engine artifact stays private; do not add the 103 MB WASM or the engine tree to the public repo.

## Priority order

1. Core / decompiler
2. WaX (Volt) scripting libraries
3. Type checking
4. AI / projects / explorer

---

# 1. Core / decompiler

## Done

- [x] Vendored Rust decompiler: `vendor/luau-decompiler/` (PumbaaDev/luau-decompiler).
- [x] Prebuilt binary: `vendor/luau-decompiler/bin/luau-decompiler-linux-x64`.
- [x] Roblox v14 opcode remap: `scripts/wax/decompile.mjs`.
  - `op * 227` encoded -> canonical; client opcode map -> decompiler opcode map.
- [x] Service endpoints in `scripts/wax/service.mjs`:
  - `POST /wax/decompile`
  - `POST /wax/disassemble`
  - `POST /wax/info`
  - `POST /wax/diagnose`
  - `POST /wax/typecheck`
  - `POST /wax/hash`
  - `POST /wax/asset`
  - `POST /wax/crypt`
  - `POST /wax/properties`
- [x] Decompiler post-processing: `scripts/wax/postprocess.mjs`.
  - Conservative variable/function renaming.
  - `local f = function` -> `local function`.
  - StyLua formatting with `IndentWidth` / `ColumnLimit`.
- [x] Lua-facing `DecompilerOptions` and `DecompilerFormatter`.
- [x] In-game:
  - `getscriptbytecode(script)` / `dumpstring`
  - `getscriptsource(script)`
  - `getscriptclosure` / `getscriptfunction`
  - `getscripthash`
  - `decompile(scriptOrBytecode, options?)`
  - `diagnose(scriptOrBytecode)`
  - `getscripts`, `getrunningscripts`, `getloadedmodules`, `getmodules`, `getsenv`,
    `getcallingscript`, `isexecutorthread`
- [x] Native raw-script reader: `pk[8]` (`N.rawscriptbytes`). This is the same binding the Z4 client
  calls `__Z4_RAW_SCRIPTBYTES`; our code does not use that name.
- [x] AI tools: `decompile_script`, `disassemble_script`, `diagnose_script`, `decompile_bytecode`.
- [x] Explorer action: “Decompile to source” for live scripts.

## Remaining

- [x] `getscriptbytecode(script)` for a **Script instance** — solved natively.
  - a18 stores the script's v14 **body** (no magic) reachable from the Instance userdata.
    `tools/native/wax_sb5.c` (repointed at pk[8]/163548) scans the reachable object graph
    (BFS, depth 5) for a `0e 03` buffer, parses it, and returns MAGIC + body + trailer.
  - Live-verified: 4 scripts returned blobs (3184 / 10063 / 2089 / 288 B, magic
    `527a104a5b3209e0`); `getscriptclosure(script)` loads and returns a function.
  - `getscriptclosure`, `getscriptsource`, `getsenv`, `getscripthash`, `decompile(script)` now
    use it.
- [x] `getfunctionbytecode(func)` for a script's main closure (matches the script's Source blob).
- [x] **Full arbitrary-closure `getfunctionbytecode`** — solved natively.
  - a18 keeps the **original Luau chunk** alive behind each Proto. The native extractor
    (`tools/native/wax_chunk.c`, repointed at pk[28] via `tools/add_serializer.py`) rebuilds
    that chunk with `main = Proto.bytecodeid`, preserving all protos/children/string table.
  - Verified live: `getfunctionbytecode(function(a,b) return a+b+7 end)` → 983-byte blob;
    `loadstring(prefix .. blob)` returns a function; calling it with 1,2 gives **10**.
  - Nested closure `outer` (contains an inner function) round-trips and returns **13**.
  - ABI (a18 0.750): `L+20` = arg base; TValue tt at `+12`; Closure `isC` at `+3`,
    `Proto*` at `+16`; Proto `maxstack` +3, `numparams` +4, `nups` +5, `isvararg` +6,
    `flags` +7, **`bytecodeid` +80**, **chunk descriptor +152**; chunk `data` +0
    (bytecode magic at data−8), `size` +4.
  - `getfunctionhash` now hashes the extracted bytes (host SHA-384, FNV fallback).
  - `decompile(f)` accepts a function directly.
- [x] Decompiler readability beyond the post-pass: `postprocess.mjs` now names generated locals from `GetService`/`Instance.new`/`FindFirstChild`/`WaitForChild`/`require` (string-aware collision check) and rewrites `t["Key"]` → `t.Key`. Live `/wax/decompile`: `v1→Players`, `v3→Bob`, `t1.Name`.
  - Current output is structurally useful but still uses `fnN` / `vN` names.
  - Consider more name recovery from API assignments and service/class creation patterns.
- [x] Dedicated Decompiler pane (`wax/Decompiler.svelte`): paste a hex blob or pick a live script; Decompiled / Disassembly / Info tabs; Copy / Save to project / Recheck (typechecks into the WaX console).
  - Currently the Explorer action and AI tools cover this.

---

# 2. WaX (Volt) scripting libraries

Status: broad coverage, ~234 installed keys. Everything below is renamed for WaX.

## Closures

- [x] `checkcaller`
- [x] `clonefunction`
- [x] `getfunctionhash` — hashes the extracted chunk (host SHA-384, FNV fallback).
- [x] `hookfunction`: native Closure Proto swap (`wax_proto` ops 6/7) + native clone (op 8). Live: `h=105 o=6 r=6 c=6 oth=15/10` (hook, original, restore, clone, `oth.hook`).
- [x] `hookmetamethod`
- [x] `hookproto` / `restoreproto` / `isprotohooked`: native ops 9/10 copy the hook's `code`/`k`/`p` into fresh arrays, keep the old constants alive in Lua, and save/restore the exec field (+20). The hook must be materialized (call it once). Live: `okh=true r1=true:500 is=true r2=true:15`.
- [x] `iscclosure`, `islclosure`
- [x] `isexecutorclosure`
- [x] `isfunctionhooked`
- [x] `isnewcclosure`
- [x] `newcclosure` (tagged Lua wrapper)
- [x] `newlclosure`
- [x] `restorefunction`
- [x] `setstackhidden` (no-op)
- [x] `trampoline_call` (returns `true, ...` / `false, err`; fake frames not yet implemented)

## Debug

- [x] `debug.getcallstack`
- [x] `debug.getconstant(s)` / `debug.setconstant`: native `wax_proto` reads/writes `Proto.k` (+52, sizek +96). Live: `cs=2 before=OLDVAL after=NEWVAL r2=6 r3=NEWVAL`; lazy stubs fall back to the retained v14 chunk (`stub=STUBVAL,7.5`).
- [x] `debug.getinfo` / `debug.setinfo` (setinfo is a no-op)
- [x] `debug.getproto(s)`: native `Proto.p` (+76) / `sizep` (+80); returns `{__wax_proto_ptr}` handles. Live: `kids=1 h=ptr`.
- [x] `debug.getupvalue(s)`
- [x] `debug.setupvalue`
- [x] `debug.getstack` / `debug.setstack`
  - Current thread only; thread overloads not implemented.
- [x] `debug.validlevel` / `isvalidlevel`

## Reflection

- [x] `gethiddenproperty` / `gethiddenproperties` (best effort)
- [x] `sethiddenproperty` (best effort)
- [x] `getproperties` (host docs)
- [x] `getthreadidentity` / `setthreadidentity` (native globals where available)
- [x] `isnetworkowner`
- [x] `isscriptable` / `setscriptable` (compat)
- [x] `setsimulationradius` (no-op)

## Metatable

- [x] `getrawmetatable` / `setrawmetatable`
- [x] `setreadonly`
- [x] `isreadonly` / `iswritable`
- [x] `makereadonly` / `makewritable`
- [x] `getnamecallmethod`
- [x] `setnamecallmethod` (safe stub)

## Environment

- [x] `getgenv`, `getrenv`, `gettenv`
- [x] `getreg`
- [x] `getgc`, `getallthreads`, `filtergc` (fail-closed on a18: the transplanted GC walker
  targets the older GC layout and traps; these return empty instead of crashing)
- [x] `getinstances`, `getnilinstances`
- [x] `getloadedmodules`, `getrunningscripts` (best effort)

## Bit

- [x] `badd`, `bsub`, `bmul`, `bdiv`
- [x] `band`, `bor`, `bxor`, `bnot`, `bswap`
- [x] `ror`, `rol`, `lshift`, `rshift`, `arshift`
- [x] `tohex`, `tobit`

## Scripts

- [x] `getscriptbytecode` / `dumpstring`
- [x] `getscriptclosure` / `getscriptfunction` (via the native reader)
- [x] `getscripthash`
- [x] `decompile`
- [x] `diagnose`
- [x] `getscripts`
- [x] `getrunningscripts`
- [x] `getloadedmodules`
- [x] `getmodules`
- [x] `getsenv`
- [x] `getcallingscript`
- [x] `isexecutorthread`
- [x] `loadstring` (native)
- [x] `getfunctionbytecode` (script main closures)
- [x] Full arbitrary-closure serialization (`getfunctionbytecode` via the retained chunk; native `wax_chunk.c`)
- [~] `getscriptthread` / `getscriptfromthread` — `getscriptfromthread(thread)` works via `debug.info(thread,0,'s')`; `getscriptthread()` needs thread enumeration (GC walker unavailable).

## LuaStateProxy / Actors

- [x] `LuaStateProxy.new`
- [x] `Id`, `IsActorState`, `Event`
- [x] `Execute`
- [x] `GetActors`
- [x] `getgamestate`, `getactorstates`, `getluastate`
- [x] `getactors`, `get_current_actor`, `isparallel`
- [x] `create_comm_channel`, `get_comm_channel`
- [x] `run_on_actor` (scheduled in the WaX env; no true parallel actor VM control)
- [x] Real multi-state / parallel actor control: **accepted single-VM scheduling** (user decision 2026-12-10). `getactors`/`run_on_actor` are serialized in the WaX env; the a18 WebClient exposes one Lua VM and no exported per-actor `lua_State` handle.

## oth

- [x] `hookfunction`: replaced the hanging `N.swap`/`N.hookmap` with the native Proto swap; verified live (same `h=105 o=6 r=6` test).
- [x] `oth.hook`, `oth.unhook` (same hookfunction limits)
- [x] `oth.get_root_callback`
- [x] `oth.is_hook_thread` (stub)
- [x] `get_original_thread`

## Instances / cache / signals

- [x] `cloneref`, `compareinstances`
- [x] `gethui`, `getinstancecache`
- [x] `getrendersteppedlist`
- [x] `fireclickdetector`, `firetouchinterest`, `fireproximityprompt`
- [x] `getcallbackmember` / `getcallbackvalue` (stubs)
- [x] `cache.replace`, `cache.invalidate`, `cache.iscached`
- [x] `getconnections`, `firesignal`
- [x] `replicatesignal`, `cansignalreplicate`
- [x] `getsignalarguments` / `getsignalargumentsinfo` / `getsignalwhitelist` (stubs)
- [x] `WaXSignal` (`new`, `Connect`, `Once`, `Wait`, `Fire`), `Signal` alias

## Filesystem

- [x] Real folder tree with path normalization and parent creation.
- [x] `readfile`, `writefile`, `appendfile`, `delfile`, `delfolder`
- [x] `isfile`, `isfolder`, `makefolder`, `listfiles(dir?)`
- [x] `loadfile`, `dofile`
- [x] `getcustomasset` via host data URL
- [x] `getcustomasset`: asset URLs pass through (`rbxassetid://`, `rbxasset://`, `http(s)://`, `data:`), local files return a per-path-cached `data:` URL (the browser has no content folder). Live: `ok=true` + `a=data:…`, `b=rbxassetid://123`, `c=rbxasset://models/…`.

## Input

- [x] `keypress`, `keyrelease`, `keyclick`
- [x] `mouse1click`, `mouse1press`, `mouse1release`
- [x] `mouse2click`, `mouse2press`, `mouse2release`
- [x] `mousemoveabs`, `mousemoverel`, `mousescroll`
- [x] `iswindowactive`

## Console

- [x] `rconsoleshow`, `rconsolehide`, `rconsoletoggle`, `rconsolehidden`
- [x] `rconsoletop`, `rconsoleclear`, `rconsolename`
- [x] `rconsoleprint`, `rconsoleinfo`, `rconsolewarn`, `rconsoleerr`
- [x] `rconsoleinput`
- [x] `console*` aliases

## Crypt / encoding

- [x] Base64 encode/decode + aliases
- [x] LZ4 compress/decompress (literal-only compressor, real decompressor)
- [x] Host `crypt.hash`, `crypt.hmac`, `crypt.random`, `crypt.generatebytes`,
      `crypt.generatekey`
- [x] AES `crypt.encrypt` / `crypt.decrypt` (CBC, ECB, CTR, CFB, OFB, GCM)
- [x] Volt edge cases: Base64 (empty, unpadded `QQ`/`QUI`, whitespace, binary) and LZ4 (0/1/2/14/15/16/17/254/255/256/257/1000 bytes, manual match block). Live: `lz4=13/13 b64=8/8+5`.

## Miscellaneous

- [x] `request` / `http_request` / `httpget` / `httppost`
- [x] `setclipboard` / `toclipboard` / `setrbxclipboard`
- [x] `gethwid`, `get_process_identifier`
- [x] `getfflag`, `setfflag`
- [x] `getfpscap`, `setfpscap`
- [x] `messagebox`
- [x] `queue_on_teleport`, `clear_teleport_queue`
- [x] `saveinstance`, `saveplace` (`.rbxmx` / `.rbxlx` XML; not binary)
- [x] `identifyexecutor`, `getexecutorname`

## Drawing

- [x] `Drawing.new` for Line/Square/Circle/Triangle/Quad/Text/Image
- [x] `Remove`, `Destroy`
- [x] `Visible`, `ZIndex`, `Transparency`, `Color`
- [x] `getrenderproperty`, `setrenderproperty`, `cleardrawcache`, `isrenderobj`
- [x] `DrawingImmediate.GetPaint` and the Line/Circle/Rectangle/Triangle/Quad/Text primitives
- [x] `DrawFont.Register` + `GetTextBounds` (TextService-backed)
- [x] `Drawing.Fonts`
- [x] Proper Triangle/Quad rendering: filled polygons as 1px scanline strips, outlines as rotated edge frames (live-verified: 150 strips / 4 edges).
- [x] Custom font atlas/rasterization: `DrawFont.Register` parses `WAXFONT1` glyph bitmaps and `Drawing.new('Text')` rasterizes them as merged pixel runs. Live: `w=8 h=5 runs=16` for `AA` (3x5 glyph).

## WebSocket

- [x] `WebSocket.connect` (host page bridge)
- [x] `OnMessage`, `OnClose`, `IsClosed`
- [x] `:Send`, `:Close`
- [x] `websocket` alias
- [x] Live end-to-end test: local echo server 127.0.0.1:8799 — `WebSocket.connect` (`conn`), `:Send` (`msg bin`), `OnMessage` received **ping-123**, `:Close` clean (`closed=true`). Fixed `WSRegistry` scope (it was local to `init`, invisible to the poll loop) and the WAXCAP ring reader off-by-one.
- [x] Backend `remotespy`:
  - incoming `OnClientEvent` connections (verified live: 26 entries)
  - incoming `OnClientInvoke` callback assignments (hook installed, not yet exercised)
- [x] Outgoing `RemoteEvent:FireServer` / `RemoteFunction:InvokeServer`: game remotes are captured by raw namecall (elem slot 17723); remotes created in the WaX env via `Instance.new` return a proxy whose `FireServer`/`InvokeServer` logs first. Live: `log=1 found=true` for `Instance.new('RemoteEvent'):FireServer('hello',42)`. Original note: **Verified live 2026-12-10:**
  repointing elem slot **17723** to `wax_tramp` (original moved to 163575) and using a mutable wasm
  global ring **does** capture raw namecall FireServer — CoreGui `FireServer("AbsoluteSize")` calls
  appear as `WAXREMOTE out …`. Safe before `remotespy.start()` (ring=0 → calls the original);
  engine boots and validates. **Still open:** a user `Instance.new('RemoteEvent'):FireServer(...)` in
  the WaX env is not captured; the closure passed to the pack hook probes `isC=0`, `cl+12/16/20=0`,
  so it is not the raw C method closure (env-wrapped method / different slot). Restored the original
  engine after the experiment. Next: inspect the WaX env's Instance method wrapping, or hook the
  engine's namecall resolver. Incoming `OnClientEvent` is verified working meanwhile.
- [x] `remotespy.start/stop/clear/get/dump/is_running`
- [x] `WAXREMOTE` log lines feed the WaXSpy console tab.
- [x] WaXSpy is the third Console tab (`wax`, `roblox`, `spy`).
- [x] AI tool `remote_spy` (start/stop/get/clear).
- [x] Live incoming test on the new bootstrap.
- [x] Existing `OnClientEvent` connections: RemoteSpy now starts during bootstrap `init` (before any job code), so no connection can predate it. Live: `running=true conn=true` at job start.
- [x] Args are cycle-safe, depth 6, 48 entries per table.

---

# 3. Type checking

## Done

- [x] In-browser Luau checker with Roblox definitions and WaX docs.
  - `src/lib/wax/luau.worker.js`
  - `public/wax/luau.wasm`
  - `scripts/wax/luau.cpp`
- [x] Editor inline diagnostics, Problems panel, hover types, completions.
- [x] Strict mode (`Settings > Strict type checking`).
- [x] “Check before Run” (`Settings > Check before Run`).
- [x] AI `typecheck_luau`.
- [x] AI `typecheck_project`.
- [x] In-game `typecheck(source)`, `checkluau`, `typecheckfile(path)`.
- [x] Server `/wax/typecheck` fallback (`luau-analyze` if installed).
- [x] Docs section in `public/wax/wax-api.md`.

## Remaining

- [x] Batch typecheck UI (Files › Check project; decompiled `(decompiled)` tabs are project scripts, so included).
- [x] Typecheck decompiled output before opening it in the editor (report goes to the WaX console).

---

# 4. AI / projects / explorer

## Done

- [x] AI uses Veil's backend (`aiStream` -> `server/ai.mjs`).
- [x] AI context includes Luau primer, Roblox API, WaX API, live DataModel, game files.
- [x] AI tools:
  - `run_luau`, `run_project_file`
  - `typecheck_luau`, `typecheck_project`
  - `decompile_script`, `disassemble_script`, `diagnose_script`, `decompile_bytecode`
  - `remote_spy`
  - `game_tree`, `read_instance`, `read_game_file`, `search_instances`, `game_info`,
    `list_game_files`, `search_scripts`, `get_script_bytecode`
  - `list_project_files`, `read_project_file`, `write_project_file`
- [x] Multi-file project store with folders (`lib` in `src/lib/wax/store.svelte.js`).
- [x] Explorer “Decompile to source”.
- [x] WaXSpy Console tab.

## Remaining

- [x] Files-pane tree for **project folders + live files** (Live/Project toggle; folders + scripts).
- [x] Project-wide decompile/export: Files › Decompile live scripts (adds a `Decompiled` folder) and Export project as Markdown.
- [x] Better AI project context (`context.js` `projectSummary()`: folders, open tabs, script index, `require()` dependencies).
- [x] RemoteSpy UI polish (filter, click-to-copy line, pause).

---

# Native bridge (hard blocker)

- [x] Stage 1: append/export a native wasm32 function to the a18 engine.
  - `tools/add_native.py`, `tools/native/wax_test.c` (in the private wax tree).
  - `wasm-validate --enable-all` passes; `wax_test() == 42` in Node.
- [x] Stage 2: capture `lua_State*` from the **a18-mapped** loader entry `162764`.
  - `tools/add_state.py` + `wax_state()` export; validates; live value **151,919,224** / **371,363,328**.
- [x] Stage 3: native bytecode recovery (`Proto* -> v14 Source blob`).
  - `tools/native/wax_chunk.c` + `tools/add_serializer.py` (pk[28] = elem slot **163571**).
  - Uses the retained chunk descriptor rather than re-serializing `code`/`k` from the in-memory
    structs (a18's in-memory representation is not the public layout).
  - Live round-trips verified (10 / 13); `loadstring` accepts the result.
- [x] Stage 4: C-method trampoline for outgoing RemoteSpy — **built and validated**.
  - `tools/native/wax_hook.c` + `tools/build_hook.py` + `call_slot.wat`: hook saves
    `*(cl+20)`, stores the trampoline elem slot **163568**, logs TValues to a ring
    (TString len +16/data +20), and calls the original through a hand-written
    `call_indirect (i32)->i32` helper. instance-id at slot **163569**, hook at **163572**.
  - Combined engine `build/wax_full.wasm` (`wax-validate` passes).
  - Bootstrap `RemoteSpy.startOutgoing` + `outLoop` polls the rings via `peek`.
  - Live verification is blocked by the client's cold core-script patch cache; see below.
  - `__namecall` and `__index` hooks do **not** intercept these calls (verified).
- [x] Stage 5: wire into the native env/pack; round-trip test (verified live).

# Current build / verification

## Last verified

- `npx vite build`: passes (project-tree Files pane included).
- Bootstrap compiled: `85,841` bytes; served `InExperience.rbxm`: `16,665,750` bytes.
- Engine: a18 + native chunk extractor at pk[28] (elem 163571); `wasmSize` set to the
  patched file; `WAXBOOT` / `WAXINIT keys=241` / join OK.
- **`getfunctionbytecode` live**: `f(1,2)` → blob (403 B) whose disassembly is v14, 3 protos,
  main 0 = `a+b+7`; `loadstring(prefix..blob)` returns a function; call = **10**.
  Nested `outer` (inner function) round-trips = **13**.
- `getscripts()` live: **41,982**; `getinstances()`: **49,688** (DataModel-based).
- Player loads with the current bootstrap:
  - `WAXBOOT` seen.
  - `WAXINIT keys=234`.
  - `HELLO_PK8` query returns.
- Decompiler service tested on real Roblox v14 source blobs (the WaX bootstrap and Z4 client module).
- RemoteSpy backend compiled; live test pending a rejoin with the new bootstrap.

## Important environment state

- Dev player: `http://127.0.0.1:8791/games/roblox/player/` (`~/wax/server.js`).
- App server: `http://127.0.0.1:8790` (`~/shroud/server/index.mjs`).
- Wisp: `127.0.0.1:6001`.
- Roblox session cookie: `/tmp/opencode/.rbxsession`.
- Served engine overlay: `~/wax/overrides/player/engine/a18wax/`.
- `~/shroud/public/games/roblox/player/engine/a18wax` symlinks to the private engine tree and is gitignored.

## Environment note (2026-12-10, resolved)

- **The boot failure was not a cryptographic signature.** `No verified patch could be loaded`
  came from the engine finding no `InExperiencePatchConfig` at all (`assetId=0`), not from a
  bad signature. The OTA check is `md5(rbxm) == LocalAssetHash` plus a `blake2b-512` digest in
  `ExtraContent/models/InExperience/InExperience_checksum` (128 ASCII hex chars).
  - `content/configs/InExperiencePatchConfig/InExperiencePatchConfig.json` (252 B) must exist
    and carry the *current* `md5` of the served rbxm; the checksum file must be
    `blake2b-512(rbxm).hexdigest()`.
  - After a rebuild with `tools/build-bootstrap.sh`, regenerate both; the `HASH` chunk itself
    is already updated by `rbxmpatch.py` (blake2b-128 per module).
  - Verified live: `deserializeAndVerifyPatch with blake3` succeeds and `WAXBOOT` fires.
- **The `[404] .../ExtraContent/models/InExperience/InExperience.rbxm` read failure** was the
  on-demand asset fetcher (`Zn` in WebClient.js) hitting the version dir instead of cdnBase.
  The app's `sw.js` remaps `engine/version-…/*` → `engine/a18wax/*`; the bare `:8791` server
  does not, so it 404s there. Test on `:8790` (app) or add the same remap.
- **Renderer:** the engine ignores the frontend's renderer choice; it reads
  `FFlagWasmPreferWebGPU` from `applicationSettings`. The pinned flags URL
  (`engine/version-…/flags/WebClientApp.json`) was an `AccessDenied` XML, so
  `pinnedFlags()` returned null and the engine fell through to live Roblox flags
  (`FFlagWasmPreferWebGPU=True`) → `Mode 4 failed: WebGPU browser device was not initialized`
  → `RenderView is NULL` → black canvas. Serve a valid `WebClientApp.json` (live flags) with
  `FFlagWasmPreferWebGPU="False"` to force WebGL.
- **Assets:** the a18wax overlay only carried the wasm/fsindex/InExperience. The fsindex is the
  full manifest (2,916 files, ~146 MB: `ExtraContent/`, `content/`, `shaders/`). Without it the
  BuilderIcons icon font 404s and the UI renders glyph *names* as text (`three-dots-horizontal`,
  `align-center`, `twitch-bubble`, …). All files are public at
  `https://setup.rbxcdn.com/webclient/<version>/<path>` (only the JS loader/flags are signed).
  `content/fonts`, `PlatformContent/pc/fonts` are fixed-path (not indexed); fetch the a18
  versions, not the v0.749 ones.

## Veil app player bridge (2026-12-10)

- The player is embedded with `Document-Isolation-Policy: isolate-and-credentialless` so its workers get
  `SharedArrayBuffer` inside Veil (the app page itself is not isolated). That makes the player frame
  cross-origin: the app cannot read `contentWindow.Module` (`Blocked a frame ... cross-origin`), which
  broke the WaX panel's Run.
- Fixed by moving the transport to `postMessage`: `public/games/roblox/player/index.html` now relays its
  0x60000000 log ring to `parent` as `{__wax:'lines'}` and accepts `{__wax:'push', text}` (feeds
  `on_virtual_text_changed`). `src/components/games/Veilblox.svelte` posts jobs via `sendText()` and
  feeds `processRingLine()` from `onmessage`. Verified: **137 lines** relayed from an embedded player.
- `npx vite build` passes; the dist player keeps the header and the bridge.
- Keyboard: the isolated game frame must have focus; `game-ready` focuses it, and the player page now
  focuses `#canvas` on pointerdown.

## Build commands

```sh
# Rebuild the in-client bootstrap + served rbxm
cd ~/wax && tools/build-bootstrap.sh

# Build the app / overlay
cd ~/shroud && npx vite build

# Run the app
cd ~/shroud && npm start
```

## Useful live test harness

```sh
# one query on a fresh join
cd /tmp/opencode && node live_query.js /tmp/opencode/hello.hex 1 150000 20000

# send another query to the current page
cd /tmp/opencode && node send_existing.js /tmp/opencode/hello.hex 2 10000
```

The TextBox loop now waits for `game:IsLoaded()` and clears the box after each job, so multiple
queries per join are possible.

---

# Known limitations / honest gaps

- Client scripts are bytecode; `Source` is empty for compiled scripts. The decompiler is the way to
  read them.
- `getfunctionbytecode` works for script main closures; arbitrary in-memory closures are blocked on a native Proto serializer (the pack helpers wedge the Lua state).
- `hookproto`/`hookfunction`/`debug.getproto(s)`/`debug.getconstant(s)`/`getfunctionhash` are
  fail-closed: the native pack's swap/Proto calls hang the client. A native bridge is required.
- `debug.getstack`/`setstack` are current-thread only.
- `LuaStateProxy` / Actors are single-state shims; no true parallel actor VM.
- Drawing is Instance-backed and approximate; `DrawingImmediate`/`DrawFont` are missing.
- `saveinstance`/`saveplace` write XML `.rbxmx`/`.rbxlx`, not binary `.rbxm`/`.rbxl`.
- RemoteSpy misses `OnClientEvent` connections made before `remotespy.start()`.
- RemoteSpy outgoing is captured by the engine method-slot trampolines (FireServer 17723, InvokeServer 17722); env-created remotes log FireServer through the WaX proxy and InvokeServer natively.
- `hookfunction` (and C↔Lua hooking) is unavailable: `N.swap`/`N.hookmap` hang the client.
- RakNet has been removed entirely.
- AI requires `DEEPSEEK_API_KEY` on the app server; not set in the shell.
- All changes are uncommitted.

---

# Next immediate actions

0. [x] Outgoing RemoteSpy: native C-method trampoline (layout in `~/wax/NOTES.md`). Live 2026-12-11.
0. `getscriptbytecode(script)`: needs the Script-instance bytecode field (a18 Instance layout);
   script Proto chunks are released after loading, so the retained-chunk trick does not apply.
1. Rejoin the player with the new bootstrap and verify `remotespy`:
   - `remotespy.start()`
   - trigger a remote
   - `remotespy.dump()`
   - Confirm the WaXSpy console tab fills from `WAXREMOTE`.
2. Live-verify `getscriptbytecode` / `decompile` on a real client script.
3. Implement the Files-pane folder tree for project + live files.
4. Full arbitrary `getfunctionbytecode` is blocked on the native Proto ABI/writer; script closures work.
5. Continue with the remaining library/UI gaps (DrawingImmediate, Files-pane tree, outgoing RemoteSpy native hook).
6. Consider a dedicated Decompiler pane and batch typecheck/project export.
