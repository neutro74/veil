# WaX API

Functions a script can call in the WaX executor. They are installed by the in-client bootstrap into the
engine's native job environment and are available to every script run from the panel.

Runtime: the client gets a native Lua environment from the WaX engine's tagged loader
(`loadstring(envelope, "WaXNativeBindings", true)`). That environment has the real `game`, `task`,
`Instance`, `Instance.new`, signals, `debug`, `warn`/`print`, etc. The bootstrap adds the API below.
`warn`/`print` output is captured by the host through the shared-memory log ring.

## Environment
- `getgenv()` — the executor's environment table.
- `getrenv()` — the game's global environment.
- `getfenv(f)`, `setfenv(f, env)` — standard Luau.
- `checkcaller()` — always `true` for executor code.
- `getinfo(f)` — `{ source, line, name }` from `debug.info`.
- `iscclosure(f)`, `islclosure(f)` — C-closure / Lua-closure test.
- `getmemorycategory()`, `setmemorycategory(tag)`.
- `identifyexecutor()` → `"WaX", "0.1"`; `getexecutorname()` → `"WaX"`.
- `loadmodule(name)`.
- `getthreadidentity()`, `setthreadidentity(n)` (aliases `getidentity`/`setidentity`).

## Filesystem (in-session)
- `readfile(path)`, `writefile(path, data)`, `appendfile(path, data)`.
- `isfile(path)`, `isfolder(path)`, `listfiles()`, `makefolder(path)`, `delfile(path)`, `delfolder(path)`.

## Metatables, registry, GC
- `getrawmetatable(o)` / `setrawmetatable(o, mt)` — bypasses `__metatable`.
- `setreadonly(o, bool)` — freeze/thaw a table.
- `getreg()` — the Lua registry (includes the game's Instance/cache tables).
- `getgc(includeTables?)` — the live GC object list.
- `getinstances()` — every `Instance` reachable from the GC.
- `getnilinstances()` — instances with no parent (excluding `game`).
- `getloadedmodules()`, `getrunningscripts()` — best-effort instance scans.
- `getcallingscript()` — the caller's source name, if known.
- `getnamecallmethod()` — the active `__namecall` method name.

## Hooking
- `hookfunction(target, hook)` → the original function. `target` keeps its identity but now runs `hook`.
- `restorefunction(target)` → the replacement; restores the original body.
- `isfunctionhooked(f)`.
- `hookmetamethod(obj, name, hook)` → the original metamethod.
- `newcclosure(f)` — Lua-level C-closure stand-in (calls `f`; not a native C closure).

Implementation: native closure swapping is not safe from the Lua pack on this Web client.
`hookfunction` fails closed until the native bridge is added; the same applies to `hookproto`,
`debug.getconstant(s)`, `debug.getproto(s)` and `getfunctionhash`.

## Signals
- `getconnections(signal)` → list of connection records with `Connection`, `Function`, `Signal`,
  `Enabled`, `Once`, `Connected`, `Disconnect`, `Disable`, `Enable`, `Fire`, `Defer`.
- `firesignal(signal, ...)` — invokes the recorded handlers (respects `Enabled`/`Once`).
- `fireclickdetector(cd)`, `firetouchinterest(part, other)`, `fireproximityprompt(prompt)`.

The bootstrap hooks the shared `RBXScriptSignal` metatable's `__index` for `Connect`/`Once` and records
connections. Signals are new userdata on each property access, so records are matched with the signal
`__eq` metamethod. **Connections made before the executor initialises are not captured.**

## GUI and input
- `gethui()` — a `ScreenGui` under `CoreGui`.
- `keypress(key)`, `keyrelease(key)`, `keyclick(key)`.
- `mousemoveabs(x, y)`, `mousemoverel(dx, dy)`, `mouseclick()`, `mouse1click()`, `mouse2click()`.
- `fireproximityprompt(prompt)`.

## Drawing
- `Drawing.new(kind)` with `Line`, `Square`, `Circle`, `Triangle`, `Quad`, `Image`, `Text`.
- Properties: `Visible`, `ZIndex`, `Transparency`, `Color`, `Thickness`, `Filled`, `Position`, `Size`,
  `From`, `To`, `Center`, `Radius`, `Outline`, `OutlineColor`, `Text`, `Image`.
- `Remove()`.
This is a `ScreenGui`-backed emulation, not native engine drawing.

## HTTP
- `request({ Url, Method, Headers, Body, Timeout })` → `{ StatusCode, Body, Headers }` or `nil` on timeout.
- `http_request`, `httpget(url, headers)`, `httppost(url, body, headers)`, `HttpGet`, `HttpPost`.

`request` emits `WAXHTTP <id> <json>` through the log ring; the host performs the fetch and replies
`R<id>:<hex-json>` through the same TextBox channel the jobs use. Because the fetch runs in the host
page, cross-origin URLs must be CORS-enabled (same-origin Veil endpoints always work).

## The `wax` table
- `wax.name` = `"WaX"`; `wax.version` = `"0.1"`; `wax.getgame()` = `game`.
- `wax.log(...)` — writes `WAXOUT ...` to the Output dock.

## Not available yet
- `getcustomasset(url)` — unsupported on the web client.

## Scripts, bytecode and decompilation
- `getscriptbytecode(script)` / `dumpstring(script)` — the script's raw client bytecode (a Roblox
  Source blob: 8-byte magic, `op*227`-encoded code, 24-byte trailer). Raises if the client did not
  receive bytecode for that script. Works on `LocalScript`, `ModuleScript` and client `Script`.
- `getscriptsource(script)` — `Source` when the client exposes it, otherwise the decompiled source.
- `getscriptclosure(script)` / `getscriptfunction(script)` — the script's main closure.
- `getscripthash(script)` — SHA-384 of the raw bytecode through the host bridge (FNV-1a fallback).
- `decompile(scriptOrBytecode, options?)` — decompile a script or raw bytecode to Luau source. This
  yields while the host decompiler works; the result is returned as a string.
- `getscripts()` — every client-visible `LuaSourceContainer` under `game`.
- `getrunningscripts()` — alias of `getscripts` (the client cannot tell which scripts are suspended).
- `getloadedmodules()` / `getmodules()` — every `ModuleScript` under `game`.
- `getsenv(script)` — the script closure's environment, or `nil`.
- `getcallingscript()` — the caller's `script`, when the calling environment has one.
- `isexecutorthread(thread)` — `true` for executor code.
- `getfunctionbytecode(f)` — the script's raw bytecode when `f` is a script's main closure. Full arbitrary-closure serialization is blocked on the native Proto ABI; this client does not expose a Proto writer.
- `queue_on_teleport` (accepted, no-op), `getclipboard`/`setclipboard` (no-op on web).
- `setfpscap`/`getfpscap` (best-effort via `settings().Rendering.FramerateCap`).

## Type checking
- `typecheck(source, options?)` — run the page's Luau analyser (Roblox API definitions plus this WaX API) and
  return a list of `{ line, severity, message }` problems. Yields through the host bridge while it checks.
- `checkluau(source)` — alias.
- `typecheckfile(path)` — read a workspace file and type-check it.
- The editor's diagnostics, Problems panel, AI `typecheck_luau` and `typecheck_project` tools use the same
  analyser. `Settings > Strict type checking` enables strict mode, and `Settings > Check before Run` stops
  `Run` when the script has type errors.

## WebSocket
- `WebSocket.connect(url)` — yields until the host page's WebSocket handshake completes. Returns an object with
  `OnMessage`, `OnClose`, `IsClosed`, `:Send(data)`, `:Close()`.
- `websocket` is the same table. `OnMessage` receives `(message, isBinary)`; binary data is a string of bytes.

## RemoteSpy / WaXSpy
- `remotespy.start()` — log incoming `OnClientEvent` connections and future `OnClientInvoke` callback
  assignments.
- `remotespy.stop()`, `remotespy.clear()`, `remotespy.get()`, `remotespy.dump()`, `remotespy.is_running()`.
- The WaXSpy Console tab shows live `WAXREMOTE` lines.

Incoming `OnClientEvent` is verified on the Web client. Outgoing `RemoteEvent:FireServer` and
`RemoteFunction:InvokeServer` are **not captured yet**: this client's `NAMECALL` path bypasses the Luau
`__index`/`__namecall` tables, so a native method/trampoline hook is required. Do not expect outgoing
rows in WaXSpy yet.

## Drawing extras
- `Drawing.Fonts` — `UI`, `System`, `Plex`, `Monospace`.
- `getrenderproperty(obj, prop)`, `setrenderproperty(obj, prop, value)`, `cleardrawcache()`, `isrenderobj(o)`.
- `DrawFont.Register(data, { PixelSize, Glyphs })` → font with `:GetTextBounds(size, text)`.
- `DrawingImmediate.GetPaint(zIndex)` → WaXSignal fired from `RenderStepped`; `Line`, `Circle`,
  `FilledCircle`, `Rectangle`, `FilledRectangle`, `Triangle`, `FilledTriangle`, `Quad`, `FilledQuad`,
  `Text`, `OutlinedText`.
