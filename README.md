# FluentDeck

**FluentDeck is a touch controller for your Windows PC that runs on your iPad.** Think of it as Windows 11 crossed with a Stream Deck.

- **On the iPad:** a native SwiftUI app styled after Windows 11 (in the manner of DeskBox): acrylic glass widgets over a wallpaper (or the colours of what's playing), each with a small coloured mark, a title and a ⋯ menu in its header. Deck keys are tiles with an icon, a name and what they do ("Win+Shift+S", "Open app", "Desktop 2"); sliders, tabs, switches and dialogs follow Fluent.
- **On the PC:** a small tray app (native on Arm64, so it runs natively on your Snapdragon). It exposes media, audio, system stats and a configurable button deck over your LAN.

```
 iPad (SwiftUI)                                   Windows PC (.NET 10 tray app)
┌──────────────────────────┐   ws://pc:47610/ws  ┌──────────────────────────────────┐
│ Boards ▸ widget grid     │◀──── state ────────│ Hub ─ topics ─┬─ media  (SMTC)   │
│  Now Playing  Mixer      │───── invoke ──────▶│               ├─ audio  (CoreAudio)
│  Deck keys    System     │   GET /assets/…    │               ├─ system (Win32)  │
│  Clock  …your panels     │◀─ art & app icons ─│               ├─ theme  (accent) │
└──────────────────────────┘   Bonjour discovery └───────────────┴─ deck   (deck.json)
```

## What's in the box

| Widget | Sizes | What it does |
|---|---|---|
| **Now Playing** | M ▴ / L / Tall / Wide | Album art, title, artist and album (centred in the large and tall sizes), a scrubber, and for podcast players (Apple Podcasts, including the web app, Pocket Casts…) skip back 15 / ahead 30 and playback speed in place of previous / next. Podcasts that give Windows no artwork get the show's art from Apple's podcast directory (only the show's name is sent), shuffle/repeat, and a picker when several apps are playing. It reads Windows' media transport controls (the same source as the Quick Settings media flyout), so it works with Spotify, Apple Music, browsers, VLC and others without per-app code. |
| **Volume Mixer** | S ▴ / M ▴ / L / Banner / Wide | Output and mic volume at a glance; its drawer has a slider for each app with its real Windows icon. The output device's name opens the device switcher. |
| **Deck** | S / M / L / Wide / XL | Stream Deck–style keys, each a module on the board's own grid (twelve keys in an XL deck sit one per cell). They can launch apps and URIs, send hotkeys, type text, switch virtual desktops, call any host action, or run multi-step sequences. Keys can light up from live state (for example, when the mic is muted). Edit them on the iPad or in `deck.json`. |
| **System** | S ▴ / M ▴ / L | CPU ring, memory, battery and uptime, plus Lock / Sleep / Screen off. Its drawer adds disks and the busiest apps, measured only while it is open. |
| **Calendar** | S ▴ / M ▴ / L ▴ | What's next on the calendars set up on the iPad (all of them, or the ones you choose in its ⋯ menu). Its drawer shows the week ahead. Works without the PC. |
| **Reminders** | S ▴ / M ▴ / L ▴ | Open reminders from the iPad (all lists, or the ones you choose in its ⋯ menu), with a tap to tick one off. Its drawer has the full list. Works without the PC. |
| **Clock** | S / M / L | Large, light numerals, 12- or 24-hour. Runs on the iPad only. It's also the smallest example panel. |
| **Timer** | S / M / L | A countdown with quick lengths and a Pomodoro mode (25 minutes of focus, then a 5-minute break). Chimes when time's up. Runs on the iPad. |
| **Weather** | S / M / L / Wide | Conditions now, today's high and low, and the days ahead, for a place you search for or where the iPad is. Forecasts from [Open-Meteo](https://open-meteo.com) (free, no account); the place is sent to it. Runs on the iPad. |
| **Network & Disks** | S / M / L / Wide | The PC's download and upload speed with the last minute as a graph, and free space on its disks. |
| **Clipboard** | S / M / L | Send text copied on the iPad to the PC, paste it straight into the app in front, or copy the PC's clipboard to the iPad. iOS asks "Allow Paste" when the iPad's clipboard is read, unless you allow it in Settings › FluentDeck. |
| **Spark** | S ▴ / M ▴ / L / Wide | Health of your AI server (vLLM): online or not, the model it serves, tokens per second, requests running and queued, time to first token, KV cache, and with a GPU exporter the GPU's load, memory, temperature and power. The iPad reads it directly (a Tailscale address works); set it in Settings › AI Server. |
| **Desktops** | S / M / Banner | Windows' virtual desktops by name, the one on screen lit; tap one to go there. Works even when a full-screen remote desktop (Omnissa Horizon, RDP) has the keyboard. |

**▴ Drawers.** Sizes marked ▴ are compact: they show the essentials and carry a small handle. Tap it or flick it up and a card slides up from the bottom of the screen with the rest of the widget's controls. Drag it down, tap outside or tap ✕ to put it away.

Calendar and Reminders read the iPad's own accounts through EventKit, so iOS asks for access the first time each is shown.

You can set up any number of **boards** (like Stream Deck profiles). Swipe sideways to move between them, as between Home Screen pages, or tap one in the switcher at the top. A board fills the screen: 6 × 4 cells in landscape, 4 × 6 in portrait (4 × 7 if you add a seventh row), and it scrolls only if you add more than that. The toolbar holds **Add widgets** (+), **Customize** (pencil) and a **⋯** menu for renaming, reordering, adding and deleting boards, and **Settings**. The PC's name on the left opens its connection menu, where you can rename it, switch PCs or forget it.

**Boards that follow the PC.** In a board's **⋯ → Show for Apps…**, pick apps from those open on the PC. When one of them comes to the front, the iPad shows that board; leave the app and it goes back to the board you were on. Choosing a tab yourself stays put. Turn it off in Settings › Boards. While customizing, modules jiggle as on the Home Screen: tap **−** to remove one, **⋯** for its size and options (e.g. which deck page to show), or drag to reorder.

## Quick start

### 1. Run the host on the PC

You need the .NET 10 SDK to build it. The published exe is self-contained.

```powershell
cd host
dotnet publish FluentDeck.Host -c Release -r win-arm64 -p:PublishSingleFile=true -p:SelfContained=true -o publish
.\publish\FluentDeck.Host.exe          # add --console to watch logs live
```

- The first time it runs, the pairing window opens. Later, click the tray icon (or use **Pair new device…** in its menu).
- If Windows Firewall prompts you, allow **Private networks**. You can also use the tray menu: **Allow through Windows Firewall…**.
- The tray menu also has **Start with Windows**, **Allow editing keys from the iPad**, **Edit deck buttons (deck.json)** and **Paired devices** (where you can revoke access).
- Data lives in `%LOCALAPPDATA%\FluentDeck`: `deck.json`, `host.json` (port, display name, `allowDeckEditing`), `devices.json` (token hashes), `icons\` (key images sent from the iPad), and `host.log`.

### 2. Build the iPad app

You need Xcode 16+ (it's written against the iOS 18+ SDK and deploys to iPadOS 17+) and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
cd ipad
xcodegen generate
open FluentDeck.xcodeproj      # set your Team and bundle id, then run on the iPad
```

The PC should show up under **PCs on this network** via Bonjour. Tap it and enter the 6-digit code. After that the iPad reconnects to that PC on its own, including after sleep or a network change. Allow **Local Network** access when iOS asks.

### 3. Developing without the PC: the DevHost

`host/FluentDeck.DevHost` is a cross-platform host with simulated media, audio and system panels and the real deck. Run it on your Mac (or anywhere with .NET 10), then point the Simulator at `127.0.0.1`. That gives your screenshot and Maestro pipeline a stable, deterministic backend.

```bash
FLUENTDECK_HOME=/tmp/fd FLUENTDECK_PAIR_CODE=123456 dotnet run --project host/FluentDeck.DevHost
python3 host/tools/smoke_test.py --code 123456 --deck-file /tmp/fd/deck.json   # protocol test (pip install websockets)
```

## Installing with Feather

**Build unsigned IPA** (`.github/workflows/build-ipa.yml`) is a manual workflow (Actions → Build unsigned IPA → Run workflow). It builds the app for Release with signing disabled and publishes a GitHub Release `v1.0.N` with:

- `FluentDeck-v1.0.N-unsigned.ipa`: open it in Feather on the iPad and re-sign it with your certificate.
- `FluentDeck-Host-v1.0.N-win-arm64.zip` / `-win-x64.zip`: the PC tray host as a single self-contained exe.

**CI** (`.github/workflows/ci.yml`) runs on every push. It runs the protocol smoke test against the DevHost, cross-compiles the Windows host, then starts the DevHost on a Mac runner and runs `FluentDeckUITests` on an iPad simulator against it. The screenshots are uploaded as the `fluentdeck-screenshots-N` artifact.

The UI tests drive the app with launch arguments (`ipad/FluentDeck/App/LaunchOptions.swift`):

| Argument | Effect |
|---|---|
| `-FluentDeckReset YES` | start with no saved PCs, tokens, layout or preferences |
| `-FluentDeckConnect host[:port]` | connect to this PC at launch |
| `-FluentDeckPairCode 123456` | answer the pairing prompt with this code |
| `-FluentDeckBoard N` | open board N (0-based) |
| `-FluentDeckDemoPlanner YES` | stand-in calendar events and reminders; iOS isn't asked for access |

## Settings

**⋯ → Settings…** (or the gear in the top bar) opens a two-pane settings window:

- **This PC**: the name this iPad uses for the PC (the PC keeps its own), its address, Switch PC, and keep the screen awake while connected.
- **Appearance**: the background (a built-in wallpaper or a photo of your own, the colours of whatever is playing, or one colour), acrylic or mica glass, the accent colour, corner roundness, density, how lit keys look (accent glow, solid accent or white), the key detail line, and widget headers.
- **Deck**: show or hide key names, haptic feedback on key presses.
- **Boards**: switch boards with the app in front on the PC.
- **Remote desktop**: the keys that take the keyboard back from a full-screen Horizon or Remote Desktop.
- **AI server**: the vLLM address for the Spark widget, its API key if it has one, and an optional GPU metrics exporter.
- **Clock & calendar**: automatic, 12-hour or 24-hour.

## Editing the deck

### On the iPad

1. On the PC, turn on **Allow editing keys from the iPad** in the FluentDeck tray menu. It is off by default because a key can launch any program.
2. On the iPad, tap the pencil (**Customize**), then tap a key. To add one, open the deck's **⋯** menu and choose **Add key…**.

For each key you set:

- **Label**: the name under the key.
- **When pressed**: open an app (picked from the PC's Start menu shortcuts, or a path or command you type), send a hotkey (modifier toggles plus a key, or several steps), open a link or app URI, type text, use a built-in PC control such as play/pause, mute, lock or sleep, or switch to a virtual desktop (by name, or next/previous), or switch to an app: bring an app that's open on the PC to the front, on whichever desktop it's on, and start it if it isn't running. A switch-to-app key lights up while its app is in front.
- **Icon**: an SF Symbol, the app's own Windows icon, or a photo from the iPad that fills the key.
- **Always lit**: keep the key lit (white, or the accent colour if Settings says so).

A desktop key lights up while its desktop is showing. Windows has no public way to switch desktops, so the PC first presses the remote desktop's **release keys** if Omnissa Horizon or Remote Desktop is full screen in front (Ctrl+Alt by default; change it in Settings › Remote Desktop), then brings forward a window that's on the target desktop, which takes Windows there without any keystrokes. Only for an empty desktop does it fall back to Ctrl+Win+Left/Right. Switch-to-app keys press the release keys too.

The editor also moves and deletes keys. The **⋯** menu adds, renames and deletes pages. Multi-step keys keep their steps and can only be re-labelled and re-iconed here; change their steps in `deck.json`. Store apps have no Start menu shortcut file, so they are not in the app list: use a **Link** such as `spotify:` or type a command such as `wt.exe`.

### In deck.json

Open `deck.json` from the tray menu. **Save it and the iPad updates instantly.** If the JSON is invalid, the iPad keeps your last good buttons and shows an InfoBar with the parse error.

```jsonc
{ "id": "mic", "label": "Mic", "symbol": "mic", "symbolOn": "mic.slash",
  "state":  { "topic": "audio", "path": "input.muted", "equals": true },   // lights up while muted
  "action": { "type": "builtin", "panel": "audio", "action": "toggleMicMute" } }

{ "id": "code", "label": "VS Code", "icon": "%LOCALAPPDATA%\\Programs\\Microsoft VS Code\\Code.exe",
  "action": { "type": "launch", "target": "code", "hidden": true } }

{ "id": "standup", "label": "Stand-up", "symbol": "person.3",
  "action": { "type": "sequence", "steps": [
    { "type": "url", "target": "msteams:" },
    { "type": "delay", "ms": 1500 },
    { "type": "keys", "keys": "Ctrl+Shift+M" } ] } }
```

Action types: `launch`, `url`, `keys` (`Win+Shift+S`; separate chords with spaces, as in `Ctrl+K Ctrl+S`), `text`, `builtin` (any host panel action), `sequence`, `delay`.
`symbol` takes any SF Symbol name. `icon` takes any .exe/.lnk path and shows that program's real Windows icon, or a .png/.jpg image that fills the key (photos chosen on the iPad are saved under `icons\` in the data folder). Edits made on the iPad rewrite this file, so comments you add to it are replaced by a short header.

## Adding a widget panel

Each widget is two small pieces that plug into registries. Everything else comes for free: sizing, the ⋯ menu, persistence, boards, reordering, theming and the picker.

**PC side: a `PanelProvider`** (state in, actions out):

```csharp
internal sealed class AgentsPanel : PanelProvider
{
    public override PanelDescriptor Descriptor { get; } = new("agents", "Agents", "sparkles", 1, ["stop"]);

    public override Task StartAsync(CancellationToken ct)
    {
        // poll or subscribe to something, then:
        Publish(new { running = 2, jobs = new[] { new { id = "a1", title = "Refactor auth", progress = 0.4 } } });
        return Task.CompletedTask;
    }

    public override Task<object?> InvokeAsync(string action, JsonObject args, CancellationToken ct) => action switch
    {
        "stop" => StopJob(args.String("id")),
        _ => throw UnknownAction(action),
    };
}
// Program.cs:  builder.Services.AddPanel<AgentsPanel>();
```

`Publish` drops duplicate states and the hub caps updates at ~30/s per topic, so it's fine to publish from a tight poll. Deck buttons can call the new actions right away with `{ "type": "builtin", "panel": "agents", "action": "stop" }`.

**iPad side: a view and a spec:**

```swift
struct AgentsPanel: View {
    let ctx: PanelContext
    static let spec = PanelSpec(kind: "agents", title: "Agents", summary: "Running agent jobs.",
                                symbol: "sparkles", requires: "agents",
                                sizes: [.medium, .large], defaultSize: .large,
                                view: { AnyView(AgentsPanel(ctx: $0)) })

    struct State: Decodable { var running: Int; var jobs: [Job] }
    struct Job: Decodable, Identifiable { var id: String; var title: String; var progress: Double }

    var body: some View {
        if let s = ctx.state("agents", as: State.self) {
            ForEach(s.jobs) { job in
                HStack { Text(job.title); LevelBar(value: job.progress)
                         Button("Stop") { ctx.run("agents", "stop", ["id": .string(job.id)]) }
                            .buttonStyle(PillButtonStyle()) }
            }
        }
    }
}
// PanelCatalog.all: add AgentsPanel.spec
```

To give a widget a drawer, add `drawer: { AnyView(AgentsDrawer(ctx: $0)) }` to its spec (and `drawerSizes:` if only its compact sizes need one). A widget that needs no PC, like Calendar, leaves out `requires:` and reads its data on the iPad.

If a PC doesn't provide a topic yet, the picker shows that widget as unavailable, so older hosts degrade gracefully.

Shared pieces live in `ipad/FluentDeck/Design/`: `PillButtonStyle`, `IconButton`, `PillSlider` / `RemoteSlider` (optimistic and throttled), `LevelBar`, `Spinner`, `RingGauge`, `Banner`, `StatusDot`, `TextBox`, `SegmentedBar`, `ActionMenu` (a system menu from a list of `ActionItem`s), `DialogSheet`, and the `Theme` tokens.

## Design notes

- **Look:** Windows 11 Fluent, after DeskBox. Each widget sits on dark acrylic glass (a neutral tint that lets the wallpaper's colour through, blurred over photos, with a hairline light edge; Mica makes it near-opaque) with 10 pt corners, over a wallpaper of soft blue, teal and amber blooms, a photo, or the current cover art. The palette avoids purple and pink; the accent is blue unless changed. Now Playing always shows the square album or podcast art. A widget's header carries a coloured mark, its title, a short status ("· Spotify") and its tabs or ⋯ menu. Deck keys are tiles inside the deck's card: icon, name, and a quieter line on what the key does, published by the PC. Lit keys glow in the accent colour by default. Sliders are Windows sliders (a thin track and a ringed thumb); tabs are pivots with an accent underline. Tokens live in `Design/Theme.swift`: corners, density and glass follow Settings.
- **Components:** boards are pages of a pager (`BoardPager`) with a switcher centred in the top bar; a sideways swipe moves between them, but not while a slider is being dragged, and a swipe that starts on a deck key doesn't press it. Widget menus are the system's own; the top bar's PC and More menus are flyouts that drop below their buttons, so picking a row always takes its own tap. Dialogs follow Windows' layout: the title on the left, Cancel and the accent action on the right. Drawers are cards that rise from the bottom edge, as tall as their content.
- **Sizing for touch:** every control is at least 44 pt, sliders swell while you hold them, and deck keys respond to presses with scale and haptics.
- **Grid:** `DashboardGrid` is a custom `Layout` that packs 1×1 to 4×3 tiles first-fit. `DashboardGrid.fit` sizes the cells so 6 × 4 of them fill the screen exactly in landscape, and 4 × 6 in portrait (4 × 7 once a board has a seventh row).

## Security model

- The PC only accepts paired devices. Pairing uses a 6-digit code shown on the PC that expires after 3 minutes and allows 5 attempts. Paired iPads hold a 256-bit token in their Keychain, and the PC stores only its SHA-256 hash. You can revoke a device from the tray.
- **By default the iPad can't run arbitrary commands.** It can press deck buttons and call named panel actions; what a button does is defined only in `deck.json` on the PC. If you turn on **Allow editing keys from the iPad**, paired devices can change `deck.json`, which means they can make the PC launch any program. Leave it off unless you trust every paired device.
- Traffic is plain `ws://` on your LAN, which is fine for a home network. Don't expose port 47610 to the internet.

## Status and verification

- **Host core and DevHost:** built and tested end to end with `tools/smoke_test.py`. That covers pairing, auth rejection, snapshots, invokes, errors, coalescing, asset auth, deck hot-reload and broken-JSON recovery, and reconnecting with a token.
- **Windows host:** written against the real APIs (WinRT SMTC/UISettings, NAudio 2.2.1 Core Audio, Win32 SendInput/DNS-SD) and compile-checked against those signatures. It hasn't run on a PC yet, so do the first run with `--console` and check `host.log`.
- **iPad app:** built by CI on every push and driven through its screens on an iPad simulator against the DevHost (`FluentDeckUITests`). It hasn't run on a physical iPad yet, so Bonjour discovery and the Local Network prompt are unverified.

Known limits: Windows won't let a non-elevated app send keystrokes to an elevated (admin) window. Switching the default audio device uses the undocumented `IPolicyConfig` interface, the same one EarTrumpet and SoundSwitch use.
