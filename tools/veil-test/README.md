# Veil local test launcher

`launch.mjs` starts everything needed for a local Veil test session and opens it as one app window.

What it does, in order:

1. Reuses the local Veil server on `http://127.0.0.1:8802` if `/health` answers; otherwise starts
   `server/index.mjs` (port 8802), which serves both the app and the Wisp relay at `/wisp/`.
2. Reuses a valid Veil session for the local `waxtest` account, or makes one and stores the token in
   `~/.cache/veil-test/veil.token` (mode 600).
3. Reads the `.ROBLOSECURITY` cookie for the Roblox alt `A5_O1` from Chromium's cookie jar
   (decrypted with the login keyring), verifies it with Roblox, and falls back to
   `~/wax/.alt-session` only if needed.
4. Starts Chromium with the same RTX 3050 flags as the Chromium (RTX 3050) desktop entry, in
   `--app` mode (no tab bar), on its own profile at `~/.cache/veil-test/chromium`.
5. Injects the Veil session, the Roblox cookie and `wax: true` / `renderer: auto` into the page.

Logs: `~/.cache/veil-test/launch.log`, `server.log`, `chromium.log`.

Run it directly for debugging:

```sh
node --disable-warning=ExperimentalWarning tools/veil-test/launch.mjs
```

The installed desktop entry is `~/.local/share/applications/veil-local.desktop`.
