# ZCode RTL Fix — Persian/Farsi RTL for the ZCode Desktop chat UI

[English](#english) | [فارسی](README.fa.md)

<a id="english"></a>

**ZCode Desktop** (the free AI coding app from Z.ai) renders Persian chat text left-aligned with broken word order. The app has no RTL option, and its plugin system officially cannot restyle the host UI — so this plugin takes the reliable route: it injects a battle-tested direction fix into the running app through Chromium's standard DevTools Protocol (CDP). **No ZCode file is ever modified**, which is why the fix keeps working across app updates.

**Design goals (v0.4.0):**

- **Privacy by default** — the debug server is **off**. Your normal ZCode shortcut stays untouched; no permanent flags, no background processes, no launcher icons.
- **Live toggle** — while the port is open, `/rtl-fix off` and `/rtl-fix on` switch the RTL layer instantly. No app restart.
- **One honest limitation** — Chromium only reads `--remote-debugging-port` at process start, so going from *port closed* to *port open* costs exactly one app restart (handled automatically for you by `/rtl-fix on`).

> Why not like the DSH Arabic/Rastin plugins, which need none of this? Those target DeepSeek Harness, whose plugin API exposes official UI-injection hooks (`webserver/index-inject`, style seats). ZCode (as of 3.16.x) exposes no such extension point — its plugin system is agent-only — so a CDP bridge is the only reliable vector. If ZCode ever adds an official injection hook, this plugin can drop the port entirely.

## What you get

| Element | Behavior |
|---|---|
| Persian text in chat | RTL, right-aligned (ratio-based, so mostly-English "thinking" blocks stay LTR) |
| Font | Persian-dominant text, lists, tables and input fields render in **Vazirmatn** (graceful fallback to "Vazir"/sans-serif when not installed); code and Latin-only text keep the app font |
| Headings | Markdown headings scale up (h1 1.6em → h6 1em) instead of all rendering at body size; chat scope only, app chrome untouched |
| Arrows | Directional arrows (→ ← ⇒ ⇐) laid out right-to-left are mirrored so they point the way the sentence reads; code blocks, Latin text and Latin runs inside a Persian sentence (`npm install → build`) keep their arrows as typed |
| Code blocks, terminal commands | LTR, untouched |
| Tool blocks (terminal / thinking / edit) | Block chrome and layout stay LTR; Persian prose inside the body is RTL |
| Tables | Fully RTL (first column at the right), values wrap instead of overflowing |
| User bubble | Pinned right; assistant bubble left |
| App sidebar | Completely untouched |

The payload self-heals while the model is streaming: only the paragraph whose text changed is re-decided (~60 ms later), so text that appears mid-answer is corrected immediately. All styling lives in one stylesheet, so the fix adds no measurable main-thread work while streaming and stays within a few percent of the unpatched app while scrolling long chats.

### Performance (v0.6.11)

Up to v0.6.10 the payload re-ran a full-document pass 200 ms after every DOM change and read layout after each style it wrote, which made ZCode feel slow while the plugin was active: scrolling long chats, switching between chats and streaming answers all stuttered. v0.6.11 keeps the same rules but applies them through one stylesheet and re-decides only what changed.

Measured on ZCode 4.2.0, main-thread time blocked (long tasks):

| Scenario | v0.6.10 | v0.6.11 | Plugin off |
|---|---|---|---|
| One full pass over the open chat | 185 to 250 ms | 5 ms | n/a |
| 3 s of streaming answer | 1705 ms | 0 ms | 0 ms |
| 4 s of scrolling a long chat | 2900 to 3200 ms | 1580 to 1740 ms | 1545 ms |

So a pass is about 40x cheaper, streaming costs nothing extra, and scrolling is back to the speed of ZCode without the plugin (the remaining ~1.5 s in the last row is the app's own virtualization).

Compatible with ZCode 3.17+ (v0.7.1 fixed the update that wrapped the transcript in `data-zcode-chat-loading-slot` rows — the "code" substring inside "zcode" used to make the code detector lock the whole assistant chat LTR; v0.8.0 restored the tool-block LTR lock on 3.17.1, whose removed marker rows had left Persian prose in tool/agent result blocks left-aligned).

In ZCode 4.2 a daemon started from inside the app is killed together with it, which used to reset the restart backoff and could restart the app every ~20 s whenever it came up without the debug port. Since v0.10.0 the backoff is remembered in `~/.zcode/rtl-heartbeat.restart.json` and automatic restarts stop after three attempts (at once, after 5 min, after 15 min) until the layer is healthy again or the plugin is toggled. `/rtl-fix on` is never limited. The restart itself is fixed for 4.2 as well: everything started from inside the app, the restart script included, used to be killed with it, so the app was closed and never reopened with the port. The restart now hands itself to a copy that the WMI service starts outside the app's job, and completes.

## Requirements

- **ZCode Desktop** (Windows instructions below; the injector itself also works on macOS/Linux — see [Manual setup](#manual-setup))
- **Node.js ≥ 22** (`node --version` to check)
- **Vazirmatn font** (optional) — if you want Persian text in [Vazirmatn](https://github.com/rastikerdar/vazirmatn), install it for your user (no admin needed); without it everything still works, just with the default font.

## Installation (2 steps)

### 1. Add this repo as a plugin marketplace

In ZCode: **Plugin Marketplace → Add → Add Plugin Marketplace**, then paste:

```
https://github.com/nimaone/zcode-rtl-plugin
```

### 2. Install the plugin

Open the marketplace you just added (**Personal** tab), find **ZCode RTL Fix**, press **Install**. You should see it under **Settings → Plugin Management → Installed**.

Done. Nothing listens, nothing runs — you installed a switch, and it's off.

## Turning RTL on and off

Type `/rtl-fix` in the ZCode chat (the plugin ships this slash command):

| Command | What happens |
|---|---|
| `/rtl-fix on` | Enables the RTL layer **live**. If the debug port is still closed (your first time), it restarts ZCode once with the port via the bundled `restart-zcode.ps1` — your session is restored — then enables it. |
| `/rtl-fix off` | Disables the RTL layer **instantly**: every style it set is removed, no reload. The port stays open. |
| `/rtl-fix off hard` | Also closes the debug server — back to the full privacy default (one restart). |
| `/rtl-fix status` | Reports: port open/closed, page targets, payload state, and whether ZCode actually loads the plugin for this workspace. |
| `/rtl-fix autostart on` / `off` | Starts the heartbeat at every logon, or removes that entry again. See below. |

Under the hood the toggle is `localStorage["zcodeRtl:enabled"]` plus an in-page switch (`window.__zcodeRtlSetEnabled(true|false)`), so it survives page reloads and needs no app restart — except the single restart that opens the port the first time.

When `/rtl-fix on` restarts ZCode with the debug port, the restart script also adds `--remote-debugging-port=9222` to your ZCode shortcuts (Start Menu, taskbar pin, desktop), so the port — and with it the RTL layer — survive manual app restarts too. `/rtl-fix off hard` strips the flag back out and restores the default shortcuts. (Without this, reopening ZCode from a pinned shortcut after enabling would silently lose the port and the RTL layer with it.)

The heartbeat is normally started by that hook, so after an app restart RTL comes back with the first message you send in a new session. `/rtl-fix autostart on` starts it at logon instead, so RTL is already on when ZCode opens. That adds one shortcut to your Startup folder and a small launcher in `~/.zcode`; `/rtl-fix autostart off` removes both.

## Manual setup

Any platform:

```bash
# quit ZCode, then start it with the port
zcode --remote-debugging-port=9222 &        # or the full path to the binary

# live toggle
node <plugin-folder>/scripts/inject-rtl.mjs --set on
node <plugin-folder>/scripts/inject-rtl.mjs --set off

# diagnostics
node <plugin-folder>/scripts/inject-rtl.mjs --status
node <plugin-folder>/scripts/inject-rtl.mjs --eval "window.__zcodeRtlProcess ? 'ACTIVE' : 'ABSENT'"
```

## How it works (in one paragraph)

`scripts/inject-rtl.mjs` is a zero-dependency Node CDP client. It finds every renderer page via `http://127.0.0.1:9222/json/list`, connects over WebSocket and evaluates `assets/zcode-rtl-fix.js` in the page. The payload assigns per-element direction: Persian-dominant leaves get `direction: rtl; unicode-bidi: embed`, Latin runs and code stay LTR, the sidebar and tool-block chrome are explicitly excluded, and a `MutationObserver` re-processes streamed nodes. Because it only touches live style, it never modifies the app on disk.

**Privacy/security note:** the debug port binds to `127.0.0.1` only and is reachable from your machine only. Don't forward it. It is closed unless you explicitly turn RTL on. This is a user-side style injection, not an app modification.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `/rtl-fix on` says `PORT_CLOSED` | Expected on first enable — the command itself runs `restart-zcode.ps1` (one restart), then re-run `/rtl-fix on` |
| Persian still LTR right after enabling | The page may still be restoring — run `/rtl-fix on` once more or start a new message |
| Layout broke after a ZCode update | `/rtl-fix on`; if still broken, the DOM changed — update the payload selectors (see the bundled skill) |
| The plugin is enabled but nothing happens, and `/rtl-fix` is not even available in this project | ZCode is not loading the plugin for this workspace. Run `node <plugin-folder>/scripts/inject-rtl.mjs --status`: it reports whether ZCode rejects `~/.zcode/cli/config.json` (it then ignores every plugin switch in that file) and whether the plugin is enabled here. Fix what it reports, then start a new session. |
| Want it gone completely | `/rtl-fix off hard` |

## License

MIT — see [LICENSE](LICENSE).
