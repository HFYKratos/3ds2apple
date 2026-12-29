# iOS app

> **Status:** internal development documentation for the `main` branch — the latest public release is **0.6.6** (2026-12-23); `main` carries the **unreleased 0.7.0 gyroscope-default-on** development changes (motion always on with the fixed 0.6.7 default configuration / CoreMotion raw three-axis; Settings → Motion category and page removed; the two-axis touch-pad source retired from the UI with dormant internals; legacy `UI.motion*` keys ignored and removed on load; **0.7.0 PC-free portable package import** (`Documents/Import Here/` + Files open-in for signed `.32a` schema v3 packages; imported GamePacks in `Documents/GamePacks/<TITLEID>/`; **0.7.0 A verification pending — no 0.7.0 A PASS claimed**) and the **unreleased fix-only 0.6.7** development changes (4 O-* fixes; no public release, shell, asset or public-doc change; **0.6.7 A verification (2026-12-29, suffix bundle id) executed on diag #2 — see `verification-0.6.7/README.md §19`; 4 fixes and executed regression PASS, Import picker 4/7 and Reset/edit-reg/diag/final UNTESTED (A DVT fault); no full-matrix or release PASS claimed**; evidence under `verification-0.6.7/`). Version/build identifiers are set in `ios/app/project.yml` by the build and version gate; this file is not public release, website or Release-notes copy. Only 0.6.6 is kept as a local release copy; 0.6.5 and earlier live on GitHub Releases/tags, and 0.6.6 release evidence is under `verification-0.6.6/` (local, untracked).
> This revision documents the current app behaviour on `main`: the **unreleased 0.7.0** changes make motion always on with the fixed 0.6.7 default configuration (CoreMotion raw three-axis: sensitivity 1.0 / tilt limit 45° / deadzone 3° / no invert; the raw 3-axis path does not use shaping), remove the Settings → Motion category/page and its rows, retire the two-axis touch pad from the UI (dormant internals/tests only, no `motion-pad` node), ignore and remove the legacy `UI.motion*` prefs on load, and keep the 0.6.7 stop-window strictness and diagnostics/log fields (`motion_enabled=1`, `motion_source=coreMotion`, `motion_mode=3axis`; export while paused/no game reports `motion_status=waiting`). The **unreleased 0.7.0 PC-free** addition imports signed `.32a` portable packages (manifest schema v3) from `Documents/Import Here/` or the Files app, validates ZIP/manifest/hashes/Mach-O/CMS/team in a staging folder, installs the signed GamePack to `Documents/GamePacks/<TITLEID>/` and optional game data to `Documents/Games/<TITLEID>/`, and merges imported titles into the library without reinstalling or re-signing the app; see `PC-free portable game packages`. The **unreleased fix-only 0.6.7** changes are stale-CoreMotion-callback guards for motion logging (O-MOTION-STATE-FLAP), independent cheat row/pencil/switch accessibility identifiers and labels (O-CHEAT-IDS), a pinned Add/Import action card above the cheat list (O-CHEAT-SCROLL), and a pinned validation-error banner in the cheat editor (O-EDITOR-KEYBOARD); O-EDITOR-UNDERLYING-A11Y is documented as a WDA snapshot characteristic, not an app change. The **0.6.6** additions are raw three-axis Device motion (CoreMotion gravity + rotation rate including yaw; shaping only on the two-axis touch pad; the Recenter row removed), the in-game cheat editor with Azahar-aligned cheat-engine/import behaviour (canonical write-back + runtime reload; 50M-tick player-cheat cadence), the Settings → Debug diagnostics export, and the `motion-pad` accessibility identifier fix. It also covers the cumulative 0.6.3–0.6.5 base (whole-skin full-window rendering, Azahar screen layouts, GPU skin filters, Hybrid + global Swap, Amiibo user-supplied NFC keys, two-axis tilt pad, Local Play local writeback). Real-device verification for 0.6.6 (A-only) is recorded in the internal release evidence; 0.6.7 A verification (suffix bundle id, 2026-12-29) is recorded in `verification-0.6.7/README.md §19` (executed matrix PASS; Import picker 4/7 and Reset/edit-reg/diag/final UNTESTED; no full-matrix PASS); **0.7.0 A verification is pending and no 0.7.0 A PASS is claimed** — see Known limitations.

The SwiftUI shell for 3ds2apple. It is an AOT-only app and ships **no game
data**. A game reaches the phone in two steps, both driven by the 3ds2apple
desktop launcher: (1) the launcher builds a version of this app that contains
the game's AOT pack (`Frameworks/GamePack-<TITLEID>.dylib` + a
`GameCatalog.json` entry) and installs it — executable code has to be signed as
part of the IPA; (2) it pushes the user's own game data (the decrypted ROM +
`GameInfo.json`) into this app's `Documents/Games/<TITLEID>/`, where it stays
across app updates. The shell reads the catalog as its game list, validates and
launches the game data — pushed into Documents for a multi-game shell, embedded
in the app bundle for a self-contained single-game export — and never downloads
or imports anything itself. A self-contained single-game IPA exported by the
launcher is the exception to the two-step flow: the launcher embeds the one
game's data in the signed app and names the app after the game, so installing it
is enough — the app has no library or home page and opens straight into that game
(a dedicated single-game launch/error screen stands in while it loads or when the
data cannot be used).

It displays the two 3DS screens, drives the Zakuro runtime and exposes input,
audio, fast-forward, save data, internal logs/diagnostics and settings. The app is
organised as a home page, the running game, a settings page and a few supporting
pages; a single-game IPA replaces the home page with the single-game launch screen.

The UI follows the system language: Simplified Chinese gets Chinese, every other
language gets English. Static text lives in `Resources/<lang>.lproj/
Localizable.strings`; run-time text goes through the small `L10n` helper, so the
views do not carry duplicated strings.

## App structure

| Page | Contents |
|---|---|
| **Single-game launch** | Only in a single-game IPA (`autoLaunch`): this screen replaces Home. It runs the launch scan and starts its one game automatically; on a data problem it shows the error with **Try again**. There is no library and no import. |
| **Home** | The library from the build's `GameCatalog.json`, joined with the game data pushed into `Documents/Games` (or the ROM embedded in a self-contained single-game IPA). Each card has a square art area at the icon's native 1:1 aspect: the game's own SMDH cover art (launcher-pushed `cover.png`, else the build's bundled cover, else the gradient placeholder) fills the square edge to edge with no inset frame, and a corner badge appears only when a game needs attention (**Checking** / **Data missing** / **Error**; a ready game has no AOT badge, since the app only runs AOT code and the AOT state stays in the internal log and diagnostics report). Under the art the card shows the title for the app language (up to two lines, truncated), the publisher, then the pushed game size · last-played state. There is **no explanatory paragraph under the grid**. iPhone shows two columns, iPad three. Tapping a game starts it; a game without pushed data explains that the launcher must push it, a broken push lists the exact validation error. Pull-to-refresh rescans Documents, and the library also rescans at launch and when the app returns to the foreground; there is no refresh button. Long-pressing a card opens its context menu; **Delete Game** asks a second confirmation and then deletes the game. The empty state explains the desktop launcher. No on-phone import. Settings entry. |
| **Game** | The two screens on a `CAMetalLayer` (or the screen-readback fallback) arranged by the landscape / portrait screen layout choices. **Stage:** without a skin (stock) the picture, app vector controls, HUD and layout editors live in the safe-area content box (`GameViewContentStage`), and only the black window background is edge-to-edge. With a skin active the stage is the **whole window**: the skin background art, item art, hit frames, outputFrames/holes, screens, touch mapping, app vector controls, Settings gear, HUD and control editor all share full-window coordinates, so the skin fills the display including notch / Dynamic Island / home-indicator areas and nothing drifts against it. The app-only Quick save/load margin anchors stay in the safe-area page margins in both modes. The on-screen Settings button is always visible and is the only in-game menu entry; with **Show virtual controls** off only that button stays on screen at its HOME-slot place, drawn above the skin layer (also while the controls are auto-hidden; if the skin declares Home, the app button sits at the same slot). The game view hides the system status bar. There is no title bar or reserved control pad. When a title starts the 3DS software keyboard, a full-screen keyboard overlay collects the text and the applet's buttons while the frame loop is stopped; answering resumes the game. |
| **Settings** | A system-Settings-app style page: a large title, one inset-grouped card of eleven category rows with coloured rounded-square SF Symbol tiles (General, System, Camera, Gamepad, Local Play (Experimental), Skin management, Graphics, Layout, Sound, Debug and Other; the Motion category was removed in 0.7.0 — motion is always on with fixed defaults) and a separate card with a real **Reset All Settings** action. Each category is a large-titled page of inset-grouped cards with regular-weight row titles, secondary explanations and a trailing switch, slider, value or disclosure chevron; choice rows push a radio selection page. It opens from the home page (multi-game shell) and, while a game runs, from the in-game menu's Global Settings row (the on-screen Settings button opens that menu); in a single-game build only the in-game route exists. See "Settings screens" below. |
| **Save Manager** | A game picker over the whole library (the selection is remembered; opened from the in-game menu it starts on the running game): the selected game's battery save files (size, date, export as ZIP, import, delete), its three instant save-state slots (delete without the game, save/load only while that game runs) and the container usage. The page re-reads the selected game's files when it opens, when the library changes and after every action; there is no refresh button. |
| **About** | Product page: app icon, name, version and build, one-line positioning, project and licence links (Repository, Releases, Issues, README, Licence, GPL compliance, Third-party notices, Project notices and Apache-2.0 (0.6.0 and earlier)), acknowledgements (including Azahar/Citra-derived NWM_UDS code under GPL-3.0-or-later) and the legal notice (GPL-3.0-or-later from 0.6.1; 0.6.0 and earlier Apache-2.0). A compact runtime card with the AOT state, the presentation path and the performance overlay appears only while a game is loaded; everything else stays in the internal log (`Documents/logs`) and internal diagnostics report. |
| **In-game menu** | Opened from the on-screen **Settings** button (the skins' HOME slot; it is the only app-menu button and can never be hidden, so there is no floating pause fallback). It uses the same iOS-native grouped language as the Settings app: inset-grouped cards with a 29 pt coloured rounded-square SF Symbol tile per row, regular-weight titles, footnote secondary explanations and the system Toggle / segmented control instead of hand-drawn rows; light/dark follow the system. The presentation is one slide-up: the whole menu moves up from the bottom edge and fades in as a single container animation, and the runtime pause is deferred until that animation has started, so opening the menu does not hitch. The header keeps the running game's name (no cover art) with only the power (exit), restart (reset) and **X** (resume) buttons. Rows: **Save state**, **Virtual control options**, **Amiibo**, **Landscape screen layout**, **Portrait screen layout**, **Swap screens** (toggle), **Rotate screen clockwise** (toggle), **Game data** (only when the game has DLC), **Cheats**, **Global Settings**, **Per-Application Settings** (per-game overrides stored by title ID) and **Close game**; a single-game build (`autoLaunch`) drops Per-Application Settings and Close game because there is no second game to override and no library to return to. Sub-pages open inside the sheet through a native `NavigationStack(path:)` push/pop: content slides in from the right and the back button slides it out to the left while the card header stays put. Save Manager / Fast-forward / Sound are intentionally not in this menu (they stay in Settings/Debug). Tapping the dimmed area above (portrait) or outside (landscape) the card resumes the game. |

Opening the in-game menu pauses emulation: the frame loop and the audio engine
are stopped, the runtime handle and the last frame stay, and Resume continues the
same session (no reload). The pause is deferred until the slide-up presentation has
started, so it cannot delay the animated frame; a Resume that arrives first is
guarded, so the runtime is never left paused behind a closed menu. The overlay dims
the paused frame and covers the on-screen controls, so no input or audio advances
behind it.

## Features

- Games are installed by the 3ds2apple desktop launcher in two steps: the AOT
  pack (`Frameworks/GamePack-<TITLEID>.dylib`) and its `GameCatalog.json` entry
  are part of the signed app build (adding a game = rebuild + reinstall), while
  the user's game data is pushed separately into `Documents/Games/<TITLEID>/`
  and persists across app updates. The shell never imports game data itself and
  ships none; a base shell with an empty catalog shows the launcher empty state.
- iOS file sharing is enabled (`UIFileSharingEnabled`,
  `LSSupportsOpeningDocumentsInPlace`), so the same `Documents` folder is
  visible in the Files app and through Finder/iTunes file sharing.
- Screen layout: upper screen 400×240 and lower screen 320×240, arranged by the
  landscape choice (Large screen / Single screen / Side by side / Hybrid /
  Original / Custom layout) and a separate portrait choice (Default / Original /
  Custom layout), optionally turned a quarter turn; the lower screen acts as the
  3DS touchscreen. Layouts follow Azahar's Android defaults: Large has a **Large
  Screen Proportion** (1–5, default 2.25, step 0.05), eight small-screen positions
  (default top right) and a corresponding geometry when **Swap screens** is on;
  Single/Side/Original/Portrait Default/Original also adopt Azahar's swapped-screen
  arrangements; landscape arrangements are centred in the stage and portrait ones
  top-aligned; **Cycle Layout** follows Large → Single → Side by side → Hybrid →
  Original → Custom in landscape and Default → Original → Custom in portrait. Hybrid normal is
  578×240 centred with its sidebar swap; **Hybrid + global Swap** uses Azahar's
  centred 497.78×240 three-slot geometry (498×240 drawable).
  All presets, including Large/Custom and skin placements, are drawn by the GPU
  presenter's viewport layout (readback only when no presenter can be made).
- On-screen controls: the full New 3DS set (D-pad, A/B/X/Y, L/R, ZL/ZR,
  Start/Select, Circle Pad, C-stick) plus app-only **Settings**, Fast-forward,
  Quick save, Quick load and Swap screens buttons, with configurable visibility,
  size and opacity, haptic feedback and a UIKit touch-capture layer. The shipped
  default follows Azahar's Android N3DS touch overlay (A/B/X/Y, L/R, Start/Select,
  D-pad, Circle Pad visible; ZL/ZR, C-stick, Fast-forward and Swap hidden) with app-only
  Settings in the HOME slot and Quick save/load anchored in the safe-area margins
  outside the picture; the pre-Azahar Delta ModernFS/ModernHybrid default migrates
  once for untouched profiles. A customised profile can be edited in-game.
- Stock vs skin stage: stock controls/picture/HUD/editors use the safe-area
  content box; while a skin owns the look the whole window is the stage for the
  skin and the app's controls/gear/HUD/editor, while the margin-anchored Quick
  save/load stay in the safe-area margins.
- Controller skins (ManicSkin/DeltaSkin): the skin's own background art, screen
  rectangles (outputFrame, picture stretched to them), PDF/PNG item artwork at
  the skin's frames with normal/selected pressed states and movable thumbstick
  knobs are rendered full-window in the skin's coordinate space; normal skins
  punch the two outputFrame screens out of the background, ManicEMU translucent
  overlays keep their alpha, switch buttons play their spring/animation and sound
  behaviour, `info.json` `debug=true` outlines hit frames, and iPad Split View /
  Slide Over / Stage Manager prefer the skin's `splitView` representation. The
  Built-in gallery card is drawn from the same screen geometry as the running
  game. Skin management is a top-level Settings page; a selected skin always
  draws its artwork/screens/sounds, with no toggle to disable any of it.
- Skin auto-hide: selecting a skin, entering the game with one, or rotating into
  a direction that has a skin auto-hides the app's vector controls and persists
  the automatic flag (`UI.controlsAutoHiddenForSkin`); selecting **Built-in**,
  rotating back to a Built-in direction or launching without the skin restores
  controls that were hidden only automatically. A manual off choice is never
  overridden; manually turning controls on clears the automatic flag. The
  Settings-only gear overlay remains visible and hit-testable above the skin at
  the HOME slot while controls are hidden.
- Editable layouts: **Edit layout** opens a full-window editor over the frozen
  paused picture; controls are drawn at their real runtime positions in the
  runtime container (stock content box / skin whole window), and anchored Quick
  save/load buttons appear at their true safe-area margin anchors. Undragged
  Quick buttons keep their anchor; dragging detaches the anchor and clamps the
  drop to the runtime container. Done saves the direction as Custom; drag preview,
  saved placement and the position after re-entering the game are identical; the
  D-pad moves as one group; editing locks the orientation; Reset restores the
  shipped layout, Quick anchors, hidden set, sizes and Show virtual controls.
- Controller support: MFi, Xbox and DualSense pads through GameController;
  Auto/Nintendo/Xbox face-button layouts, per-button mapping, Auto-Map,
  recordable hotkeys, Combo Button, 0–35% radial deadzone, Cycle Layout, Reset
  controller mapping, input release on background/disconnect and disabled system
  gestures while a controller is active. Per-app Gamepad profiles override the
  global deadzone/appearance/mapping.
- Instant save states: three slots per game under `Documents/states/<title id>/`;
  the in-game Save state page uses slot 1, the Save Manager handles all slots.
  Battery saves live in `Documents/data/<save namespace>/` and can be exported as
  ZIP, imported or deleted; a background recovery snapshot lets a jettisoned
  session resume after a cold launch.
- Free-running frame loop capped at 60 or 30 Hz, fast-forward at 1× / 2× / 3× /
  4× with silent audio and automatic slowdown when a scene falls below 20 fps, and
  unlimited modes when the speed limit or Turbo limit is off.
- Presentation on a real `CAMetalLayer`: Zakuro shows both screens through
  MoltenVK over Metal; the launcher's shell template embeds
  `Frameworks/MoltenVK.framework`. When no presenter can be made the app falls
  back to `zk_read_screen` + `CGImage` and logs a performance warning.
- Graphics: internal resolution Auto / Native / 2×–8× (max 8×; 9×/10× stored
  values migrate to 8×), integer scaling, texture sampling override, disable
  right-eye rendering, custom texture packs per game, pipeline cache controls,
  GPU vertex shading and precise shading, and six renderer-optimisation switches.
- Performance: optional in-game performance overlay (off by default; frame-rate
  line only until others are enabled), system Metal Performance HUD (off by
  default), CPU profiler, AOT verification rows, internal logs and **Settings →
  Debug → Export diagnostics** (saves a report plus the app log under
  `Documents/Diagnostics` and opens the share sheet; nothing is uploaded).
- System/console emulation settings: New 3DS mode; region, country, console
  language, console user name, MAC, read-only device ID, play coins, steps per
  hour, birthday, device/simulated clock; optional 3DS shared-font file import.
- Camera page: for the inner and two outer emulated cameras, choose Blank, a
  photo from the library or this device's live camera, with an image flip and a
  front/back choice for live capture; nothing is uploaded.
- Amiibo page (in-game), local Play (experimental, local network only), DLC/game
  data page when the launcher pushed DLC, cheats (an in-game Add/Edit/Delete/Save
  editor plus import of the user's Citra/Azahar text files; nothing bundled or
  downloaded), and a single-game auto-launch IPA mode.
- Internal logs under `Documents/logs` for QA and troubleshooting; **Settings →
  Debug → Export diagnostics** saves a diagnostics report with the app log to
  `Documents/Diagnostics` and opens the share sheet (local only; nothing is uploaded).

## Game library: AOT packs in the app, game data in Documents

A game on the phone has two halves:

| Half | Lives in | How it gets there |
|---|---|---|
| AOT pack + catalog entry (`GamePack-<TITLEID>.dylib`, `GameCatalog.json`) | the signed app bundle (`Frameworks/`, `Resources/`) | the desktop launcher builds the app with the pack and installs it — adding a game rebuilds/reinstalls the shell |
| Game data (the user's decrypted ROM + `GameInfo.json` + optional `cover.png`) | `Documents/Games/<TITLEID>/` in the app container | the launcher pushes it through the device bridge over USB/Wi-Fi; it survives app reinstalls and updates. A self-contained single-game IPA embeds the ROM in the signed app instead |

The split is deliberate: iOS refuses to `dlopen` unsigned code copied into
Documents, so the AOT pack must be part of the signed IPA, while the large
per-user game data stays in Documents and can be pushed or replaced without
rebuilding the app.

A self-contained single-game IPA exported from the launcher's Library **Export**
action is the exception to the two-halves flow: the signed app carries exactly one
GamePack, the additive root flag `autoLaunch: true` and the game's `romFile` in
`GameCatalog.json`, and the user's own game data (the ROM) at `Roms/<TITLEID>.<ext>`
in the bundle. The launcher also rewrites the app display name to the game's own
localized SMDH name. There is no home page or library in this build: the shell
validates that bundle-relative path, opens the bundled file in place and starts the
one game automatically — at most once per process — from a dedicated single-game
launch screen; there is no separate Documents push. A game whose bundled data is
missing or unsafe stops on that launch screen with the error (and the internal
diagnostics report records why) rather than a library. The multi-game flow keeps the
pushed-data flow described above.

```text
App bundle (signed)
  Frameworks/GamePack-<TITLEID>.dylib   per-game AOT code
  GameCatalog.json                      the game list + packFile/ABI per game;
                                        a single-game export also names romFile
  Roms/<TITLEID>.<cci|3ds|ncch|cxi>     self-contained single-game export: the
                                        user's own game data (romFile), never in git

Documents/
  Games/<TITLEID>/            16 upper-case hex digits, e.g. <TITLEID>
    GameInfo.json             launcher manifest (written last)
    GameRom.cci               user's decrypted game data
    cover.png                 launcher-pushed SMDH icon (optional; local user data)
  GamePacks/<TITLEID>/        0.7.0 imported GamePack (Documents; never in the app bundle)
    GamePack-<TITLEID>.dylib  signed arm64 GamePack (same team as the app)
    pack.json                 app-normalized pack/signature/payload metadata
  Import Here/                0.7.0 PC-free package inbox (.32a; scanned in the foreground only)
    README.txt                instructions written by the app at launch
    failed/                   rejected packages + <name>.error.txt
  Library/playHistory.json    last-played times (written by the shell)
  Library/removedGames.json   titles deleted on this device (hidden until re-pushed)
  data/<save namespace>/      battery saves (written by the runtime)
  states/<save namespace>/    instant save-state slots
  states/<save namespace>/background.bin   background recovery snapshot
  states/background.json      the game that snapshot belongs to
  Cheats/<TITLEID>.txt        user-supplied cheat file (optional)
  Skin Imports/               launcher inbox for .deltaskin / .manicskin packages
  logs/latest.log, previous.log  internal logs
```

`GameInfo.json` is schemaVersion 1 and is authoritative for the pushed game
data: `titleID`, `displayName`, optional `productCode`/`saveNamespace` (defaults
to the title ID), a `rom` object with `file` + optional `size`/`sha256`, plus
optional `cover`, `launcherVersion`, `pushedAt` and `notes`. The `pack` object is
informational metadata about the pack the launcher embedded in the IPA (the shell
never loads a pack from Documents). Unknown fields are ignored; the game data
defaults to `GameRom.cci` / `GameRom.3ds`.

Base library metadata comes from the launcher too — the phone never parses the
ROM: the launcher already read the SMDH icon/titles/publisher/region at import
time and pushes them in the same manifest. `displayName` is the title for the
launcher's UI language; the additive `displayNames` object keeps every original
localized title and the app re-picks for its own language (`zh-Hans`/`en`) before
falling back to `displayName`, then the catalog name, then the title ID.
`publisher` and `region` (SMDH region lockout: `EU`, `US`, `EU+AU`,
`region-free`) are optional and simply omitted when unknown; `cover` is
`"cover.png"` when the icon was pushed. `rom.size` is cross-checked against the
real file during the scan and the card shows that size (formatted MB/GB). The
card's art area is square (1:1) in every state, matching the 48×48 SMDH icon the
launcher exports: the icon is enlarged to fill it and is never stretched or
cropped. Older launchers that push none of these fields stay compatible: the card
falls back to the catalog `displayName`, hides the publisher row and draws the
square gradient placeholder instead of an icon.

The shell validates the pushed game data in two passes:

1. **Scan** (fast; at launch, when the app returns to the foreground and on
   pull-to-refresh): the folder name is a title ID, `GameInfo.json` parses and
   matches the folder, and the game data exists as a non-empty regular file inside
   the folder with the recorded size.
2. **Hash check** (background): the recorded SHA-256 of the ROM is streamed and
   verified; the card shows **Checking** until it finishes.

Home-page states: **AOT** (pack installed + data verified → playable),
**Data missing** (the catalog lists the game but the launcher has not pushed its
data yet; the tap explains the next step), **Checking**, and **Error** (a broken
push: missing file, unsafe path, size/hash mismatch — the tap lists exactly what
is wrong and how to fix it). The shell never launches a game with missing or
unverified game data, and there is no interpreter fallback. An unknown or partial
push (a folder without a usable `GameInfo.json`) is an error card, never a game.

The launcher writes `GameInfo.json` **last**, so a directory only becomes usable
after all of its files are in place. The shell's scanner also rejects paths that
escape the game folder.

The app enables iOS file sharing (`UIFileSharingEnabled` and
`LSSupportsOpeningDocumentsInPlace`), so the same folder is visible in the Files
app under **On My iPhone → 3ds2apple** and through Finder/iTunes file sharing.
Since 0.7.0, portable game packages (`.32a`) are imported on the phone from
`Documents/Import Here/` or the Files app; see "PC-free portable game packages".

An app updated from an older self-contained build (games + ROM inside the
bundle) keeps those bundle games playable from the bundled ROM; a launcher-exported
single-game IPA deliberately uses the same bundled-data path, while the multi-game
flow remains the launcher-first push flow.

### Deleting a game

Long-press a game's icon on the Home page to open its context menu, then choose
**Delete Game**: it asks a second time and nothing is removed until the dialog's
**Delete** button is pressed. Deleting removes, in one go:

| Data | Where |
|---|---|
| Pushed game data (ROM, `GameInfo.json`, pushed cover) | `Documents/Games/<TITLEID>/` |
| Battery saves | `Documents/data/<save namespace>/` |
| Instant save states | `Documents/states/<save namespace>/` |
| Play history and the per-game settings/cover marker | `Documents/Library/playHistory.json`, the game's persisted settings |

**This cannot be undone** — export the battery saves first (Save Manager →
**Export ZIP…**) if they should be kept. The AOT pack is compiled into the signed
app and cannot be removed at run time, so the title is recorded in
`Documents/Library/removedGames.json` and hidden from the library (the Save
Manager's game picker hides it too). Pushing the game's data again with the
desktop launcher clears that record and the game appears again. The Home page and
the Save Manager update immediately because both observe the same library. The
Home page only offers the action while no game is running; a runtime that is
somehow still active is stopped and released before the files are removed.

### Simulator fixture and debug launch arguments

The shell can be driven headlessly without tapping:

- `-gamesRoot <path>` scans a different folder instead of `Documents/Games`
  (a relative path resolves against Documents, a `Documents/` prefix is
  accepted; an absolute path must stay inside the app container).
- `-openAOTTitleID <TITLEID>` starts that library game 0.5 s after the home
  page appears, through the same path a card tap uses.
- `-openLayoutPage` opens the Layout page (Settings → Layout) straight away, for
  headless screenshots.
- `-openLayoutPicker landscape|portrait` opens that direction's layout radio
  picker straight away (the picker is otherwise hosted by the Settings choice row).
- `-openCustomLayoutPage landscape|portrait` opens the numeric custom layout
  page for that direction.
- `-openLayoutEditor screen|control` opens one of the two full-screen layout
  editors directly; the `screen-landscape` / `control-landscape` variants force the
  landscape direction (the editors otherwise open for the direction the device is in).
- `-previewGameView` shows the running-game view without a ROM or game pack: two
  synthetic screen images (gradient, 1 px grid and a clear TOP / BOTTOM label,
  400×240 and 320×240) are drawn through the real layout geometry, with the
  floating performance overlay/pause controls and the on-screen control overlay.
  The preview path needs no ROM, pack or user data and never changes the normal
  game path.
- `-previewScreenLayout <layout>` applies one screen layout choice for this
  launch only (in memory, never persisted). With `-previewLandscape` the values
  are the landscape choices: `large`, `single`, `side`, `hybrid`, `original`,
  `custom`; without it they are the portrait choices: `default`, `original`,
  `custom`. A value of the other direction is logged and ignored.
- `-previewLandscape` forces the landscape appearance for headless screenshots
  (the app asks its window scene to rotate and the game view uses the landscape
  arrangement even before the rotation lands).
- `-previewPauseMenu` opens the iOS-style in-game menu over the preview picture.
- `-previewControlEdit` enters the in-game control edit mode over the preview
  picture (draggable controls + Done pill).
- `-openControlOptions visibility|size|opacity` opens one virtual-control options
  sheet in that pause menu.
- `-openVirtualControlsPage` pushes the in-game menu's Virtual control options page
  over the preview pause menu (combine with `-previewGameView -previewPauseMenu`).
- `-openSettings` opens the Settings main page, and
  `-openSettingsCategory <rawValue>` (for example `general`) pushes that category;
  both are for headless screenshots.

A full screen-layout tour needs no game data at all:

```sh
# Landscape presets (terminate first: simctl launch ignores new arguments while the app runs)
for layout in large single side hybrid original custom; do
  xcrun simctl terminate <device> com.kratos.3ds2apple 2>/dev/null || true
  xcrun simctl launch <device> com.kratos.3ds2apple \
    -previewGameView -previewScreenLayout "$layout" -previewLandscape
  sleep 2
  xcrun simctl io <device> screenshot "landscape-$layout.png"
done
# Portrait presets
for layout in default original custom; do
  xcrun simctl terminate <device> com.kratos.3ds2apple 2>/dev/null || true
  xcrun simctl launch <device> com.kratos.3ds2apple \
    -previewGameView -previewScreenLayout "$layout"
  sleep 2
  xcrun simctl io <device> screenshot "portrait-$layout.png"
done
# Virtual control options and edit layout (ROM-free preview)
xcrun simctl launch <device> com.kratos.3ds2apple -previewGameView -previewPauseMenu
xcrun simctl launch <device> com.kratos.3ds2apple -previewGameView -previewPauseMenu -openControlOptions visibility
xcrun simctl launch <device> com.kratos.3ds2apple -previewGameView -previewPauseMenu -openControlOptions size
xcrun simctl launch <device> com.kratos.3ds2apple -previewGameView -previewControlEdit
```

The preview arguments are inert in normal launches (a person never passes them).

A Simulator fixture never has to touch the real library: install a Simulator
build of the shell that already contains the game's pack + catalog entry, then
copy only the game data into a separate fixture folder inside the app container
and launch with the arguments above (`xcrun simctl launch ... -gamesRoot
Documents/GamesFixtures -openAOTTitleID <TITLEID>`).

Omit the game-data fixture (or use an empty `-gamesRoot` folder) to see the
**Data missing** state of a catalog game; record a wrong `rom.size`/`sha256` to
exercise the per-game error state. The fixture files are user-owned local test
data: never commit them, and remove the fixture from the container when done.

## PC-free portable game packages (0.7.0)

A 0.7.0 portable package (`.32a`, manifest schema v3) is built once with the desktop launcher and imported on the phone without rebuilding, reinstalling or re-signing the app. It carries a GamePack dylib signed with an Apple development certificate of the same team as the installed app, plus optional game data (the user's own ROM, update, DLC, cover). A package is untrusted input: everything is validated in a staging folder before anything is installed, and a rejected package never changes the library or existing data. A package can contain the user's own game data — keep packages local and import only packages from a trusted source.

### Entry points
- **`Documents/Import Here/`**: created at launch together with a short `README.txt`. The app scans it at launch, when it returns to the foreground and from the home page's **Scan Import Here** button — never in the background. The home page's **Import Game Package** card explains the folder, shows validation, the confirmation summary, progress, results and errors, and has the Scan button. An empty library still shows the card.
- **Files "Open with 3ds2apple"**: `.32a` is declared in `project.yml` (`com.kratos.3ds2apple.package` exported UTI, conforms to `public.data` + `public.archive`, extension `32a`; `CFBundleDocumentTypes` role Viewer, handler rank Alternate, alongside the skin types). The opened file is copied into Import Here and handled by the same pipeline.
- One package at a time: validate → confirm (name, title ID, size, ROM/update/DLC/cover, signed team; replacement notes) → install. The app never auto-starts the game after an import.

### Validation (all before install; staging = `Import Here/.staging-<uuid>/`)
1. **ZIP32 only** (a strict streaming reader separate from the save-data ZIP reader): no encryption, no multi-disk, no ZIP64 sentinels/extra fields, stored (0) or raw-deflate (8) entries; safe relative ASCII entry names (rejects `..`, absolute paths, backslashes, empty components, control characters, duplicates, directory entries, `__MACOSX`, symlinks and special files). Whitelist: `manifest.json` (must be the first entry), `GamePack-<TITLEID>.dylib`, `GameInfo.json`, `cover.png`, `GameRom.<ext>` (`cci|3ds|ncch|cxi|cia`), `update.cia`, `dlc/<DLC_TITLEID>.cia` — the archive entry set must equal the manifest's expected set exactly. Limits: manifest/GameInfo ≤ 1 MiB, pack ≤ 600 MiB, ROM ≤ 4 GiB, cover ≤ 8 MiB, at most 128 entries / 64 DLC entries, total ≤ ZIP32 and free space (64 MiB reserve); a deflate ratio guard rejects zip bombs; payloads are streamed (256 KiB window) to disk with CRC-32, SHA-256 and size checks so memory stays bounded even for a multi-GB ROM.
2. **manifest schema v3**: `format=3ds2apple-build`, `schemaVersion=3` (v1/v2 legacy packages are rejected as "older desktop package; export a PC-free signed package"; schema > 3 is unsupported), canonical base title ID, `pack {file: GamePack-<TID>.dylib, bytes, sha256, format: gamepack-macho, abiVersion: 1}` describing the SIGNED dylib, `signature {format: apple-codesign-cms, kind: apple-development, teamId: [A-Z0-9]{10}, certificateSha256 (64 lower hex), certificateSerial? (1–64 hex), unsignedBytes>0, unsignedSha256}`, `gameInfoSha256`, optional `coverSha256`, `rom {included, file?, bytes?, sha256?}`, optional `update {file: update.cia, titleID 0004000E+low32, version, contentCount, contentZeroBytes, bytes, sha256, aotPackSha256 == pack.sha256}` and optional sorted unique `dlc` entries (`dlc/<TID>.cia`, `0004008C` + low32). `update.aotPackSha256` must equal the signed pack hash; the packaged `GameInfo.pack` must equal the same signed record.
3. **Packaged GameInfo.json** (the builder package manifest inside the `.32a`, its own schema 1): SHA-256 must equal `gameInfoSha256`, titleID must match, its `pack` record must equal the signed `manifest.pack`, and its ROM/cover records must agree with `manifest.rom`/`coverSha256` in both directions. The packaged builder GameInfo is NOT copied into Documents/Games: the importer generates the launcher-pushed schema-1 `GameInfo.json` (below) from the manifest and builder metadata so the library shows names/covers and verifies hashes.
4. **Mach-O + code signature + team (Tier-1)**: thin 64-bit little-endian arm64 `MH_DYLIB` (filetype 6) with `LC_CODE_SIGNATURE`; fat/32-bit/other CPUs/`MH_EXECUTE` and non-system `LC_LOAD_DYLIB` entries (only `/usr/lib/` and `/System/Library/` are allowed) are refused. The app reads its own team at run time from the bundle's `embedded.mobileprovision` (`TeamIdentifier[0]`); nothing is hardcoded and the iOS SDK does not expose the SecTask entitlement APIs. No embedded profile / no team → every signed package is refused (fail-closed; a simulator build has no embedded profile). The `LC_CODE_SIGNATURE` SuperBlob must carry a CMS signature (slot 0x10000) and a CodeDirectory (slot 0): a missing `LC_CODE_SIGNATURE` is unsigned, a CodeDirectory without CMS is ad-hoc. A small DER reader extracts the CMS SignedData certificates (certificate order is not assumed); one certificate's full-DER SHA-256 must equal `signature.certificateSha256`, and when the certificate carries organizational units (OID 2.5.4.11) one must equal the app team and `signature.teamId`. The CodeDirectory team ID (when present, version ≥ 0x20200) must equal the app team too. `manifest.teamId != app team` is rejected as other-team; a parser/certificate/team failure is a rejection (`untrusted-signature`/`other-team`/`adhoc`), never a silent pass. **Signing shape for Documents loading (A PoC, 0.7.0):** iOS 16 AMFI validates a standalone dylib outside the app bundle against the app's provisioning profile, so the signed GamePack must carry **XML entitlements (slot 5) and DER entitlements (slot 7)** with the same minimal set — `application-identifier` = `<app team>.<app bundle id>` and `com.apple.developer.team-identifier` — and a CodeDirectory identifier equal to the app bundle id (the S2Arm-style signer; stock plumesign did not emit the DER slot for MH_DYLIB and A rejected it with AMFI `missing DER entitlements` / 0xe8008029 before dlopen). Entitlements beyond those two (get-task-allow, app groups, keychain groups) are not put on the GamePack. The app-side Tier-1 check does not parse the DER slot; AMFI enforces it at `dlopen` — a package signed without DER still imports (it may pass Tier-1) but fails to load with the graceful `.importedPackageInvalid` notice and can be removed; re-export with the current launcher signer.
5. **Install (atomic, with rollback)**: when everything passes, the validated pack moves into `Documents/GamePacks/<TITLEID>/` (and the data into `Documents/Games/<TITLEID>/` when the package carries a ROM); the previous directories are moved aside as hidden backups and restored on any failure; staging is removed; the source `.32a` is deleted on success.

### Device layout
| Path | Contents |
|---|---|
| `Documents/GamePacks/<TITLEID>/GamePack-<TITLEID>.dylib` | the signed GamePack (imported packs only) |
| `Documents/GamePacks/<TITLEID>/pack.json` | app-normalized metadata: `schemaVersion(1)`, `titleID`, `displayName`, `aotVersion`, `pack{file,bytes,sha256,abiVersion}`, `signature` (verbatim), `gameInfoSha256`, `rom`, `update`, `dlc`, `origin{fileName, importedAt}` — relative names only; no absolute path, profile, key or Apple ID |
| `Documents/Games/<TITLEID>/GameInfo.json` | app-generated pushed-format manifest (schema 1) when the package carries game data |
| `Documents/Games/<TITLEID>/GameRom.<ext>`, `update.cia`, `dlc/<TID>.cia`, `cover.png` | game data from the package (only when the package carries it and the import is confirmed) |

- **Same title as a bundle pack**: the imported Documents pack takes precedence in the library and the loader. The loader never silently falls back: a corrupt/invalid imported pack is an explicit "cannot be started" error whose notice has a **Remove Imported GamePack** button (the card's long-press menu has the same action). Removing the imported pack deletes `Documents/GamePacks/<TITLEID>/` only; when the catalog lists the title, the library naturally falls back to the bundle pack.
- **Pack-only (no ROM) packages**: accepted only when valid existing game data is already in `Documents/Games/<TITLEID>/`; they update only `Documents/GamePacks/<TITLEID>/` and never modify `Documents/Games/`. Update/DLC entries carried by a pack-only package are validated but not installed (logged; export with the ROM included to add/update data). A pack-only package for a title without existing data is rejected as `missing-rom`.
- **Packages with a ROM**: on a new title the data is written to `Documents/Games/<TITLEID>/`; when that folder already exists, the confirmation card says the existing data will be replaced (saves, Cheats, Diagnostics and Library records are kept) and Cancel changes nothing. The generated GameInfo records `rom {file, size, sha256}`, `update`, `dlc`, `cover: "cover.png"` and the informational `pack` pointing at `GamePacks/<TITLEID>/GamePack-<TITLEID>.dylib`; `rom.sha256` is recorded for ROMs < 1 GiB and omitted at/above 1 GiB (the launcher convention; `pack.json` keeps the verified hash and the import already streamed/verified it).
- **Never touched**: `Documents/data/` (battery saves/extdata), `Documents/states/`, `Documents/Cheats/`, `Documents/Diagnostics/`, `Documents/Library/`, other games and the app bundle. No p12, Apple ID, profile or signing key is stored; there is no device-side re-signing and no network access.

### Library, removal and idempotency
- Imported titles — the bundle catalog plus `GamePacks/<TITLEID>/pack.json` — enter the library immediately, including titles the app bundle's catalog does not list. The card shows the GameInfo name (SMDH map for the app's language), publisher, size, cover and an **Imported GamePack** caption; tapping starts the game through the same AOT gate. In `AOTPackageLoader.resolve()` an imported pack is re-validated right before `dlopen(absPath, RTLD_NOW|RTLD_LOCAL)` (pack.json/app team/dylib SHA-256/Mach-O/CMS certificate), then `zk_gamepack_title_id`, `zk_gamepack_abi_version == 1` and the registration hook are checked; failures map to `.importedPackageInvalid`, are not cached and `dlclose`d.
- Long-press an imported game → **Remove Imported GamePack** (confirmation): deletes `Documents/GamePacks/<TITLEID>/` and unloads the cached pack; the game data in `Documents/Games/`, saves, save states, Cheats, Diagnostics and Library records stay. A catalog title falls back to its bundle pack; an imported-only title leaves the library until its pack is imported again. To delete the game data itself, remove it in the Files app (initial 0.7.0 scope: no in-app "delete imported data" action). Catalog-only games keep the existing **Delete Game** action (game data, saves, save states, history).
- Replacing/removing an imported pack is refused while a game is running (`in-use` / the confirmation button is disabled; quit the game first). A cached pack is unloaded (`zk_unregister_gamepack` + `dlclose`) before its files are replaced/removed; a running dylib is never unloaded.
- **Idempotency**: a package whose signed pack hash/bytes and payload match what is installed is not imported again — the source is removed and the card says "is already imported". The source `.32a` is deleted from Import Here after a successful import; a rejected package is moved to `Documents/Import Here/failed/<name>` with `<name>.error.txt` (token, short localized message, relative file name). Cancelling a confirmation leaves the source in Import Here but does not prompt again for that file in the same app run. A failed validation or install leaves no new `GamePacks/` or `Games/` title folder and restores any previous files.
- Logs (`[3ds2apple] pcfree: ...`) carry only the title ID, relative file/pack name, byte counts, signed SHA-256, team ID, certificate hash prefix and result token — no absolute paths, certificate subject/email/UID, Apple ID, profile or key material. Error cards never show a raw exception or absolute path; they show the relative `.32a` name and the localized reason.

### Error classes (card, `pcfree:` log token, `.error.txt` token)
| Case | Token | Meaning |
|---|---|---|
| not a ZIP / damaged / encrypted / ZIP64 / unsupported method | `invalid-archive` | invalid archive |
| traversal / absolute path / backslash / duplicate / unknown or `__MACOSX` entry / symlink / size limit / zip bomb | `unsafe-archive` | unsafe archive |
| invalid manifest or packaged GameInfo | `bad-manifest` | invalid manifest |
| schemaVersion 1/2 or newer than 3 | `unsupported-schema` | legacy / unsupported schema |
| missing required entry | `missing-entry` | incomplete package |
| hash/size mismatch, update binding mismatch | `hash-mismatch` | contents do not match the manifest |
| title mismatch (manifest / GameInfo / GamePack) | `title-mismatch` | title mismatch |
| ABI ≠ 1 | `abi-mismatch` | incompatible ABI |
| non-arm64 / fat / non-MH_DYLIB / non-system LC_LOAD_DYLIB | `unsupported-binary` | unsupported binary |
| unsigned / ad-hoc / other team / certificate mismatch / unreadable CMS / app team unavailable | `untrusted-signature`, `adhoc`, `other-team` | untrusted signature |
| pack-only package with no existing game data | `missing-rom` | game data required |
| not enough free space | `no-space` | storage |
| filesystem failure (rolled back) | `io-error` | import failed |
| game running / pack loaded | `in-use` | quit the game first |
| user cancelled | `cancelled` | no change |

### A verification status and residual risk
- **A PoC (2026-12-29, iOS 16.7.16; QA evidence):** a same-team entitlement-signed pack (XML+DER entitlements `application-identifier`/`com.apple.developer.team-identifier`, identifier = app bundle id, S2Arm-style signer) placed in `Documents/GamePacks/<TITLEID>/` dlopens and starts: QA direct-push run reached the game view, with syslog showing `validating slot -7`, `loaded DER blob`, `Accepting Universal/Local Provisioning Profile` and `AMFI: profile validated the code signature`. The earlier stock-plumesign packs (CMS/CodeDirectory valid, entitlements empty, no DER slot) failed `dlopen` with `code signature invalid (errno=1)`; syslog showed `libmis: validation failed because of missing DER entitlements` — not a platform ban on Documents loading. The full import -> launch P0 with the re-signed package is the remaining A check (QA); **no 0.7.0 A PASS / PC-free closure PASS is claimed here**.
- **Tier-1 scope / residual risk**: the Tier-1 checks parse the CMS/CodeDirectory structure, the certificate DER hashes and the team OUs; the CMS signature itself and the DER entitlements/profile match are enforced by the platform (amfid/dyld/AMFI) at `dlopen`, not verified cryptographically in-app. A package that passes the app-side checks but fails the platform load (missing DER entitlements, other team, revoked certificate, ...) reports `.importedPackageInvalid` / "cannot be started" and never silently falls back; the notice offers **Remove Imported GamePack**. Ad-hoc/unsigned dylibs fail at the app checks and the platform gate; a different-team signed dylib cannot be produced with the single available certificate and is covered by the manifest-team/certificate checks plus the platform gate (UNTESTED with a real second-team binary). B (iOS 27.3) is not tested in this round.
- Initial 0.7.0 scope: device-side import only — no device-side export, no device-side compilation/re-signing, no zero-PC first install. `.32a` stays ZIP32 (< 4 GiB): a package that exceeds it, or a ROM ≥ 4 GiB, is rejected with a clear error. macOS launcher PC-free export is a follow-up (Linux/Windows shared core).

## Settings screens

Settings is styled after the system Settings app: the main page has a large
localized **Settings** title, one inset-grouped card of the eleven category rows
(a coloured rounded-square SF Symbol tile plus the category name) and a separate
card with the destructive **Reset All Settings** action. Every category page is a
large-titled inset-grouped stack of topic cards with the system section header and
footer styling. Rows use the system semantic colours at the system's regular body
weight (a row title is not bold; an explanation or sub-option uses the secondary
footnote style) and end in a switch, an inline slider, a secondary value or a
disclosure chevron. Choice rows push the iOS selection page — one row per choice
with the system blue checkmark on the current value. Light/dark follow the system.

The eleven categories are General / System / Camera / Gamepad / Local Play (Experimental) / Skin management / Graphics / Layout / Sound / Debug / Other. (0.7.0 removed the Motion category; gyroscope motion is always on with fixed defaults and has no settings page — see Motion.)

- **General**: **Speed** — **Run speed limit** (on: capped speed; off: uncapped,
  hot, fast drain, muted, with a **High power use** warning), **Default speed**
  (1× / 2× / 3× / 4×), **Turbo limit** (on: Turbo speed, auto-lowered below 20 fps;
  off: uncapped and muted) and **Turbo speed** (2× / 3× / 4×). **Display** —
  **Appearance** (System / Light / Dark, applied at the app root). **Updates** —
  **Check for updates** (on by default; checks GitHub when the page opens and at
  most once per 24 hours in the background), **Update channel** (Stable / Beta) and
  **Update status** (up to date / update available / check failed; an available
  update posts a local notification when permission is granted).
- **System**: **New 3DS mode**; **Font** — **Import font file** / **Uninstall font
  file** for the user's own 3DS `shared_font.bin` (no font is bundled; without one
  the runtime uses its built-in character set); **Profile data** — **Region**,
  **Country / Region** (searchable picker) and console **Language**; **Console
  profile** — console **User name** (up to 10 characters), **MAC address** and the
  read-only **Device ID**; **Play coins & step counter** — Play coins (0–300) and
  steps per hour; **Birthday** — month and day; **Device clock** — follow the device
  clock or a fixed simulated date/time. These console values are read when a game
  loads (a reload applies them; a running game keeps its start values).
- **Camera**: one section for each of the inner, outer-left and outer-right
  emulated cameras: **Camera image source** (Blank / Picture / Camera), **Image
  flip** (none / horizontal / vertical / both), and when the source is Camera, a
  **Camera device** choice (front / back). A Picture source offers **Choose a
  picture** / **Change picture** / **Remove picture** from the photo library, with
  a flipped preview; the runtime gets a copy at the next load. A Camera source
  captures live while a game runs (about 12 fps per camera; starts with the game,
  stops when the game is released or the app backgrounds; camera permission is
  requested when live capture is first used). An iPhone captures from one physical
  camera at a time: when the inner and an outer camera both use Camera, the back
  camera wins and the inner one stays black (use a picture for the inner camera).
  Nothing is uploaded.
- **Gamepad**: **Auto-Map Controller** (on: standard mapping overrides the rows
  below; recording a mapping turns Auto-Map off), **Face button layout** (Auto /
  Nintendo / Xbox; Auto detects Nintendo, Xbox and PlayStation pads and swaps A/B
  and X/Y by position for Xbox/PlayStation Auto-Map while custom bindings keep
  physical labels), the connected **Controller** name and **Detected layout**,
  **Deadzone** (0–35%, shared by the on-screen sticks and physical thumbsticks),
  the per-button mapping rows with a **Bind** sheet, **Hotkeys** (Toggle Turbo,
  Quick save/load, Swap screens, Rotate screen, Open menu, Cycle layout, and
  optionally a Hotkey Enable hold button), **Configure Combo Button**, and **Reset
  controller mapping** (restores Auto-Map, automatic face layout, standard
  bindings and clears hotkeys/Combo Button). The physical controller input mask and
  stick vectors are released on disconnect, background/inactive and stop; system
  gestures are disabled for controller Menu/Options/Home so those inputs reach the
  guest/menu. On-screen control positions/visibility/size are edited in-game (see
  below); per-app Gamepad overrides live under Per-Application Settings.
- **Local Play (Experimental)**: see the Local Play section below.
- **Skin management**: Screen directions (Portrait / Landscape) open the visual
  skin gallery for that direction; Manage holds **Import skin…** and **Delete
  installed skins**. A selected skin always draws its artwork, screen layout,
  sounds and switch animations; there is no separate artwork/behaviour switch.
  `Documents/Skin Imports/` is the launcher inbox (auto-imported on launch and when
  the page appears; a successfully imported source file is removed). No skins are
  bundled or downloaded.
- **Graphics**: **Display** — **Internal resolution** (Auto (screen size) / Native
  (400×240) / 2×–8×; the maximum is 8×, stored 9×/10× choices migrate to 8×; the
  runtime's internal 3D scale is read when a system loads/reloads, and the row's
  description is **Applies while paused** — a change while the in-game menu is open
  applies at that pause boundary; a change while running applies at the next pause)
  and **Integer scaling** (whole-pixel scaling for the picture; off by default;
  the row describes it as presets-only); **3D and textures** — **Texture sampling**
  (override the sampler filter the game asks for), **Disable right eye rendering**
  (applies after reload; the 3D stays off); **Textures** — **Custom textures**
  (installed replacement texture packs per game); **Shader cache** — disk shader
  cache size and **Clear graphics pipeline cache** (available only while no game is
  running; the next load rebuilds it); **Experimental** — **GPU vertex shading**
  (on by default; vertex stage runs on the GPU; restart required) and **Precise
  shading** (off by default; precise fragment math; restart required); **Renderer
  optimisations** — six switches, all off by default and applied after a relaunch:
  Equivalent draw skipping, Duplicate capture skipping, Render pass merging, Fast
  image clears, Opaque draw sorting and Narrow render barriers, with a **Reset**
  button; **Active path** shows the running game's presentation path while a game
  is loaded.
- **Layout**: **Screens** — **Screen direction** (Auto / Portrait / Landscape),
  **Landscape screen layout** (six presets), **Swap top/bottom screens in Hybrid**
  (default off; only affects landscape Hybrid without a skin; the row explains that
  when another layout is selected), **Rotate screen clockwise** (the same switch as
  the in-game menu), **Portrait screen layout** (three presets), **Small screen
  position** (eight places; default **Top right**; only the Large screen layout
  uses it, with a hint when another layout is selected), **Large screen proportion**
  (slider 1–5, step 0.05, default 2.25, shown as `2.25×`; only the Large screen
  layout uses it, with a hint otherwise; persisted as `UI.largeScreenProportion`,
  clamped on read and persist, and returned to 2.25 by Reset All Settings),
  **Landscape custom layout** and **Portrait custom layout**. **Performance
  monitoring** — **Performance overlay** and **System Metal HUD** (with the exact
  reason hint when the HUD cannot appear).
- **Sound**: volume, mute, and the audio buffer size (low latency 5 ms / balanced
  10 ms / stable 20 ms).
- **Debug**: **AOT verification** (localized AOT status, AOT coverage and interpreted
  percentage from the runtime's `AOTDiagnostics` status text, instruction fallback
  count), **Save Manager**, **CPU profiler** (raw guest-PC sampling while a game
  runs; diagnosis only), **Export diagnostics** (`settings-export-diagnostics`;
  writes `Documents/Diagnostics/3ds2apple-diagnostics-<timestamp>.txt` with the
  report and the app log, keeps the five newest reports and opens the share sheet;
  the note under the row shows where it went) and **Flush log after every message**.
- **Other**: **Storage** (installed games, save data, legacy game files, app logs,
  skins), **Device** (device model, system version, app version/build, package
  label, active language) and the **About** launcher row.

**Reset All Settings** (bottom of the main page) asks for confirmation and removes
the app's whole `UserDefaults` domain; it shows a "relaunch to apply" alert because
the live settings object keeps its in-memory values until the next launch. Game data and battery saves are kept: they live in Documents and are not reset; internal logs and the rest of Documents are not touched either.

Settings opens from the home page and, while a game is running, from the in-game
menu's **Global Settings** row (the on-screen Settings button opens that menu
first). The Debug page's CPU profiler and AOT rows are reachable during play (Export
diagnostics works whether or not a game is loaded); the page says when no game
is loaded and the profiler only samples a running game.

## Local Play (Experimental)

`Settings → Local Play (Experimental)` is a top-level page for the local-network
room feature. It uses automatic discovery/relay only — there is no manual IP:port
entry, no port field, no nickname row and no Notes section (the page title keeps
"Experimental"). The first use shows a short purpose explanation before the
local-network permission is requested.

- **Current room** (always at the top): **Status** shows "Not in a room" or the live
  room state; while a room is active it also shows the room name, the **Members**
  rows with `Joined X/8`, the relay role (this device is the relay, or the device it
  is connected through) and **Leave room** / **Close room**. Returning from the
  background closes the previous room with a notice and resumes discovery. The error
  card with Retry sits right below.
- **Create a room**: room name (prefilled `3ds2apple`), optional password and **Start
  Local Play**; the footer says the room starts on this device. This device becomes
  the room's local relay; nearby devices join from their Nearby rooms list. While a
  live room/auto flow is active, the whole Create a room section is hidden; the
  Current room card keeps Close/Leave and the section reappears after leaving.
- **Nearby rooms**: each row shows the room name, the host's user name, `· Joined
  X/8`, a lock when a password is required, `Active` when active and **Join** (or a
  red, disabled **Full** badge for a full room); **Refresh** reloads; tapping a room
  joins it (password-protected rooms ask for a password first).
- **Local network permission**: checking / granted / denied / unknown with the
  system-settings shortcut and **Check again**; the footer notes that iOS asks on the
  first room feature use.
- **User name and capacity**: the nickname is always `Settings → System → User
  name` (empty falls back to `player`); there is no nickname field here. A duplicate
  name gets a short automatic 4-hex suffix (for example `Name-A1B2`); the full-room
  error is "The room is full". Rooms hold up to 8 people including the host
  (`ROOM_MAX_MEMBERS = 8`), advertise `mem`/`cap` in the Bonjour TXT record and
  `maxMembers: 8` in the status JSON; the ninth person is refused.
- **Auto-start, stale rooms and full-room retry**: entering the page ignores and
  hides stale nearby-room candidates from devices that have left, so the app does
  not pick a dead room and fail to connect. With no live room it falls back to
  hosting its own room (Joined 1/8); other devices that open Local Play can then
  join (2/8). Leaving or closing returns to the idle/empty state. Leave
  notifications are sent only to the members they concern, so a device still
  connecting does not treat another guest's leave as its own; a half-open join that
  never completes the handshake is cleaned up after a short timeout so a waiting
  device can retry when a slot opens. A five-minute host-alone soak passed with
  stable memory and no unexpected exits.
- **Privacy and diagnostics**: Local Play uses the local network only (Bonjour
  `_3ds2apple-ldn._tcp` and a TCP room between the user's own devices; no relay
  servers, accounts or internet traffic), and the page has no diagnostics/log export
  of its own; its log lines are part of the app log and the Settings → Debug →
  Export diagnostics report.

### Local-wireless implementation (current)

The NWM_UDS layer in the Zakuro runtime translates/ports Azahar Emulator and Citra
Emulator Project code under GPL-3.0-or-later (attribution, modification record,
corresponding source and build instructions in `NOTICE` and
`THIRD_PARTY_LICENSES.md`). It implements Local Play without a relay server: host
and guest lifecycle, discovery/beacons, handshake/identity, room state and
membership (capacity 8 including the host, ninth-person refusal, directed Logoff),
a plaintext `seq=0` data plane with per-channel Bind and Pull/SendTo, and
Deauth-based leave/eject/reconnect with node-slot reuse. **0.6.3 change:** the
guest writes the post-EAPoL network data (ConnectNetwork2 buffer) back locally in
`finish_azahar_join` — only for the CLIENT role (spectators keep the old behaviour)
— before replying/c2; the old host sync frame and its guest handler were removed,
and host c2 timing and SetAppData semantics are unchanged. Every CLIENT
join/reconnect writes once. Offline UDS tests cover the new path (40/40, including
spectator no-writeback and no-sync-frame-on-wire cases). Local Play remains
experimental, foreground-only and dependent on devices being able to reach each
other; not every game supports it. The 0.6.3 local-writeback path passed the
host-alone baseline and the two-device join/hall checks in both host directions
(13/13 each) plus guest Disconnect → Deauth → reconnect.

## Display settings and screen layouts

The layout presets follow **Azahar's Android defaults** (Azahar master
`9103e90217ea1ca7252dd03e2cc73d366fe0c91f`, 2026-12-17; GPL-3.0-or-later
attribution, modification record and corresponding source in `NOTICE` /
`THIRD_PARTY_LICENSES.md`). "Stage" is the box the game view lays out in: the
safe-area content box in stock mode, the whole window while a skin owns the look.
Azahar uses the full window as its window; the relative geometry is the same, so
stock layouts stay clear of the notch / Dynamic Island / home indicator.
**Landscape arrangements are centred both ways; portrait arrangements are centred
horizontally and top-aligned.** Every preset is drawn by the GPU presenter; Large,
the swapped Side/Original/Portrait forms, Custom and skin placements use the
presenter's **custom viewport layout (ABI 8)**, and the readback fallback mirrors
the same geometry. The old readback-only descriptions of Custom/large presets are
obsolete: the UI does not use them, and the unreferenced legacy `Localizable.strings`
entries were removed from both tables in the 0.6.3 post-release L10n cleanup.

| Setting | Values | Behaviour |
|---|---|---|
| Screen direction | Auto / Portrait / Landscape | Immediately: the app restricts the supported orientations and asks the window scene to rotate. The game view reflows for portrait/landscape; iOS still decides in some situations (for example during a phone call). |
| Landscape screen layout | Large screen (default) / Single screen / Side by side / Hybrid / Original / Custom layout | The landscape choice; the in-game **Landscape screen layout** page shows the same six choices. Large, the swapped Side/Original/Portrait forms and Custom use the custom viewport layout (id 8); Single uses `upperOnly`/`lowerOnly`; unswapped Side/Original/Portrait and normal Hybrid use fixed presenter arrangements. Every choice has a GPU presenter arrangement; readback is only the fallback. See below. |
| Portrait screen layout | Default (default) / Original / Custom layout | The separate portrait choice. **Default** is Azahar's portrait top-full-width layout: unswapped 400×240 above 400×300 (400×540); swapped (lower screen on top) 320×240 above 320×192 (320×432), scale 1.25. **Original** is the native 400×480 stack; swapped, the 320×240 lower screen is the top row and the 400×240 upper screen the bottom row. **Custom** uses the stored rectangles. All portrait arrangements are top-aligned and horizontally centred. |
| Small screen position | Top right (default) / Middle right / Bottom right / Top left / Middle left / Bottom left / Top (Azahar Above) / Bottom (Azahar Below) | Only the landscape **Large screen** layout uses it (the row shows a hint otherwise). The small screen sits right/left of the large screen aligned to its top/middle/bottom, or above/below it centred horizontally; the whole box is centred in the stage. The old lower-right shipped default migrates to top right once; an explicit lower-right choice after the migration is kept. |
| Large screen proportion | 1.0–5.0, step 0.05, default **2.25** (`2.25×`) | Settings → Layout → **Large screen proportion** slider (only the Large screen layout uses it; a hint says so for the other layouts). It is persisted as `UI.largeScreenProportion`, clamped to 1…5 on read and persist (finite out-of-range values are clamped to 1 and 5; a missing, non-numeric or non-finite stored value resolves to 2.25), and Reset All Settings returns it to 2.25. It scales the large/small ratio for both the unswapped and swapped Large geometries (see below). |
| Rotate screen clockwise | off / on | Immediately. Turns the screens inside their area, e.g. the stacked console becomes two columns (480×400) a quarter turn clockwise. Touch is mapped back into the screen's own pixels. The same stored switch appears in the in-game menu. Custom rotations (including Large and swapped presets) are rendered by the GPU presenter (`zk_presenter_set_custom_rotation`); readback fallback mirrors them. |
| Internal resolution | Auto (screen size) / Native (400×240) / 2× … 8× | Graphics → Display. The maximum is 8× (stored 9×/10× values migrate to 8×). The runtime's internal 3D scale is read when a system loads; the drawable/presenter resize and a paused-game `zk_apply_render_scale` are applied at the pause boundary, so the row says **Applies while paused**: while the in-game menu is open a change applies at that pause, while running it waits for the next pause, and a load reads it. Auto fits the largest whole 400×240 multiple that fits the current direction's screen, up to 8×. |
| Integer scaling | off / on | Graphics → Display. Whole-pixel magnification for the picture (off by default; the row describes it as presets-only). The Azahar alignment does not change this switch or add a second one. |
| Custom layouts | Landscape custom layout / Portrait custom layout | Numeric page per direction: Upper screen / Lower screen, each with X, Y, Width and Height as integer percentages of the game view (0–100). The page edits the `CustomScreenLayout` archive (archive version 3; older archives migrate on read) and states that percentages apply from the next game load. A live preview canvas (blue TOP / purple BOTTOM) updates as values change and follows **Swap screens** (the upper/lower placeholders swap); **Edit by dragging** opens the full-screen drag editor for that direction. Opening/editing selects that direction's Custom layout — except while a skin pins the layout; presets that internally use the custom placement path (Large, swapped Side/Original/Portrait) also switch to Custom so the page never edits rectangles the game is not showing. |
| Screen aspect (legacy) | Fit / 4:3 / Stretch (stored) | No longer exposed as a Settings row, and the Azahar alignment does not add an Aspect Ratio row: the app's layouts stay aspect-fit (Azahar's default). Stored values remain readable and are used only by the fallback/per-app override paths. |

### Azahar-aligned landscape layouts

- **Large screen** (default): the large screen is the upper screen 400×240 and
  the small screen is the lower screen scaled to `320/p × 240/p` (at p=2.25:
  142.22×106.67), placed at the chosen **Small screen position**. For right/left
  places the box is `(large_w + small_w) × max(large_h, small_h)`; for Top/Bottom
  (Azahar Above/Below) it is `max(large_w, small_w) × (large_h + small_h)` with the
  small screen horizontally centred on the large one. At p=2.25 with the default
  Top right place the box is 542.22×240 (Azahar's integer `u32` geometry is
  542×240). The box is aspect-fitted into the stage and **centred both ways**. It
  runs through the custom GPU viewport layout so proportion, all eight positions
  and the swapped form share one placement with the readback/touch/preview code.
  With **Swap screens** on, the large screen is the lower 320×240 screen and the
  small screen is the upper `400/p × 240/p` (at p=2.25: 177.78×106.67), the box is
  `(320 + 400/p) × 240` = 497.78×240 (Azahar 497×240), the same eight places are
  relative to that large screen and the box is centred both ways. The swapped form
  is also a custom viewport layout; no presenter change is needed.
- **Single screen**: without Swap, the upper screen 400×240 only, maximised and
  centred (`upperOnly`). With **Swap screens**, the lower screen 320×240 (4:3)
  only, centred (`lowerOnly`) — it is no longer forced into the 5:3 upper slot, and
  the slots are not double-swapped. Touch mapping, readback and preview use the
  same single-screen layout.
- **Side by side**: unswapped, upper 400×240 on the left and lower 320×240 on the
  right (720×240), centred (`sideBySide`). Swapped, lower 320×240 on the left and
  upper 400×240 on the right (still 720×240), centred; the swapped arrangement is
  a custom viewport layout. Touch and preview follow the per-screen rectangles.
- **Hybrid**: normal (no global Swap) is **578×240, centred**: left large upper
  screen 400×240 and a 177.78-wide right column with the upper screen
  (177.78×106.67) in the upper slot and the lower screen (177.78×133.33) in the
  lower slot (box 577.78×240 fractional; presenter layout size 578×240). **Swap top/bottom
  screens in Hybrid** exchanges the right-column slots (heights and screen
  identities: upper screen 5:3 in the lower slot, lower screen 4:3 in the upper
  slot), leaving the left large screen as the upper screen and the column 240 high.
  It is orthogonal to the global **Swap screens** setting, applies only to the
  landscape Hybrid preset while no skin owns the placement, and is followed by the
  presenter and the readback/preview geometry. Touch follows the presenter's
  Hybrid contract: normal → the lower-screen sidebar slot; **Swap top/bottom
  screens in Hybrid** on with global Swap off → the upper-screen sidebar slot;
  with global Swap on → the left large screen (the sidebar copy is not tappable).
  **Hybrid + global Swap** uses Azahar's swapped Hybrid, **497.78×240**
  (drawable 498×240; rotated 240×498): left large lower 320×240, right upper
  177.78×106.67 upper screen (or the lower screen with the sidebar swap), right
  lower 177.78×133.33 lower screen repeated (or the upper screen with the sidebar
  swap), centred. Touch is only on the left large 320×240; the repeated
  lower-screen slot is display-only. The sidebar swap stays orthogonal and only
  exchanges the two right-column slots.
- **Original** (landscape): unswapped, 400×480 centred — upper screen 400×240 on
  top and lower screen 320×240 centred below. Swapped, 400×480 centred — lower
  screen 320×240 on the top row (centred) and upper screen 400×240 on the bottom
  row; the swapped form is a custom viewport layout.
- **Custom layout**: the stored per-direction rectangles; each screen is
  aspect-fitted inside its rectangle at the shown screen's own shape (except a
  skin's own outputFrame, which stretches the picture; see Skins). With Swap
  screens on, the two custom rectangles swap screen identities (the lower 4:3
  screen fits the upper rectangle and the upper 5:3 screen fits the lower
  rectangle), matching Azahar's `CustomFrameLayout` swapped semantics.

### Portrait layouts

- **Default** (Azahar PortraitTopFullFrameLayout): unswapped 400×540 — upper
  screen 400×240 full width above lower screen 400×300 full width; swapped 320×432
  — lower screen 320×240 on top above upper screen 320×192 (scale 1.25). Both are
  top-aligned, horizontally centred. The swapped form uses a custom viewport
  layout.
- **Original** (Azahar PortraitOriginalFrameLayout): unswapped 400×480 — upper
  screen 400×240 on top and lower screen 320×240 centred below; swapped 400×480 —
  lower screen 320×240 on the top row (centred) and upper screen 400×240 on the
  bottom row. Both are top-aligned, horizontally centred; the swapped form uses a
  custom viewport layout.
- **Custom layout**: the stored portrait rectangles, top-aligned and horizontally
  centred; Swap screens swaps the two rectangles' screen identities (equivalent to
  Azahar's swapped Custom canvas).

### Alignment, cycle and deliberate differences

- **Alignment:** every landscape arrangement is centred both ways (Large, Single,
  Side by side, normal Hybrid, Original, swapped forms); every portrait arrangement
  is centred horizontally and top-aligned (Default, Original, swapped forms,
  Custom). This matches Azahar's `MaxRectangle` + `TranslateX/TranslateY` for
  landscape and the `shiftY` top alignment of the portrait layouts. The stage is
  the safe-area content box in stock mode and the whole window while a skin owns
  the look; the same geometry is used by the presenter, readback fallback, touch
  map, Built-in gallery card and the editors' screen reference.
- **Cycle Layout hotkey:** landscape cycles **Large → Single → Side by side → Hybrid → Original → Custom**; portrait cycles **Default → Original → Custom**.
  These are explicit orders (`AzaharScreenLayoutGeometry.landscapeCycleOrder` /
  `portraitCycleOrder`), matching Azahar's landscape cycle values and the portrait
  picker. Azahar's `portraitValues` cycle array lists only Default and Custom
  (skipping Original); that reads as an upstream oversight, so the iOS portrait
  cycle keeps all three choices. The cycle is a no-op while a skin pins the
  placement.
- **No Screen Gap setting:** all formulas use `gap = 0`, equivalent to Azahar's
  default (no gap between the large and small screens). Adding a 0–480 gap slider
  would also require changes to the fixed presenter arrangements; it is not part
  of this revision.
- **Floating point vs integer:** iOS keeps fractional proportions/boxes where
  Azahar's C++ `u32` geometry rounds to whole pixels — e.g. Large p=2.25 is
  542.22×240 here vs 542×240 there; swapped Large 497.78×240 vs 497×240; Hybrid
  577.78/497.78 vs 577/497; small screen 142.22×106.67 vs 142×106. The difference
  is at most about 1 px; the iOS presenter/readback do not truncate the geometry.
- **Aspect Ratio:** Azahar's per-layout Aspect Ratio option (16:9 / 4:3 / 21:9 /
  16:10 / Stretch) is not added; iOS stays at Azahar's default fit, and the legacy
  stored screen-aspect values are not exposed as a row. The existing **Integer
  scaling** switch under Graphics → Display is unchanged by the alignment work.
- **Custom editor:** the Azahar alignment does not redesign the numeric/drag
  custom editor; iOS keeps its normalised-fraction custom layout (see below). The
  runtime semantics (Swap screens swaps the two custom rectangles) are equivalent
  to Azahar's Custom layout.
- **Previews and editors:** the Built-in gallery card and the layout editors'
  screen reference use the same Azahar geometry (`BuiltInScreenPreviewGeometry` →
  `AzaharScreenLayoutGeometry`), including Large proportion/position/Swap, the
  swapped forms and landscape centring / portrait top alignment; they clip to the
  card. Hybrid in the preview mirrors normal 578×240 and swapped 497.78×240
  three-slot geometry.
- **Old readback wording:** previous releases described Custom and the large
  presets as running on the software readback path; that is no longer true — they
  use app-provided GPU viewports (readback is only the fallback). The current UI
  uses the updated strings; the unreferenced legacy `Localizable.strings` entries
  that carried the old wording were removed from both tables in the 0.6.3
  post-release L10n cleanup.

### Custom layout pages and drag editor

- The numeric page edits the existing `CustomScreenLayout` archive (percent ↔
  normalised rectangle; archive version 3, older archives migrate on read). The
  shipped custom defaults are the placements measured from reference screenshots:
  landscape upper `{0, 0, 35, 47}`, lower `{4, 46, 27, 45}`; portrait upper
  `{0, 0, 74, 21}`, lower `{7, 22, 59, 21}` (percent of the game view). Because the
  rectangles are normalised to the stage and screens keep their own aspect inside
  them, a different screen shape can show letterboxing inside a custom rectangle.
  The runtime Swap swaps the two rectangles' screen identities; the numeric
  preview follows that swap.
- Opening or editing this page selects that direction's **Custom** layout, even
  when a skin is not active and the previous choice was Large or a swapped
  Side/Original/Portrait preset (those presets use the custom placement path
  internally, so leaving the picker on them would edit rectangles the game is not
  showing). Only a skin pins the placement and keeps the page from switching.
- The **drag editor** (`ScreenLayoutEditorView`) is a full-screen canvas for one
  direction, opened from **Edit by dragging**. It uses the stage as its canvas
  (stock content box; the app's black background stays edge-to-edge), overlays the
  current control layout for reference, drags screens directly, resizes with a
  ≥44 pt corner handle or pinch, snaps to edges and commits on release (local
  preview while dragging, no per-frame profile writes), and has one centred **Done**
  pill (hint above it, no bottom toolbar). It forces the direction being edited.
- The numeric page states that custom percentages apply from the next game load.
  The game view also re-syncs presentation when the proportion, position, Swap or
  Hybrid-swap settings change; Large/Hybrid/Custom are app-provided GPU viewports.
  A device where no presenter can be made falls back to the readback placement,
  which mirrors every arrangement through `PresetScreenGeometry` /
  `AzaharScreenLayoutGeometry` / `ScreenGeometry`.


## Controls, skins and editable layouts

The in-game overlay draws the full New 3DS set — D-pad, A/B/X/Y, L/R, ZL/ZR,
Start/Select, the Circle Pad and the C-stick — plus the app-only **Settings**,
Fast-forward, Quick save, Quick load and Swap screens buttons. It takes no layout
space, so hiding it never moves the picture. **Settings** is the only in-game menu
entry and can never be hidden; with Show virtual controls off it stays on screen at
its HOME-slot place (and above a skin's layer while auto-hidden).

**Stage:** in stock mode the overlay lives in the safe-area content box
(`GameViewContentStage`). While a skin owns the look, the overlay, the Settings
gear, the HUD and the control editor all live in the **whole-window** stage
together with the skin, so app controls and skin artwork share one coordinate
space (including the notch / Dynamic Island / home-indicator areas). The app-only
Quick save/load margin anchors stay in the safe-area page margins in both modes.

### Default control layout (Azahar-aligned)

The shipped default follows Azahar's Android N3DS touch overlay (input-overlay
positions and sizes; GPL-3.0-or-later source, attribution in `NOTICE`/
`THIRD_PARTY_LICENSES.md`; no Azahar artwork/resources are copied). Default visible
console controls: **A/B/X/Y, L/R, Start/Select, D-pad, Circle Pad**; default hidden:
**ZL/ZR, C-stick, Fast-forward, Swap**. App-only mapping: **Settings** is the only menu entry and
maps to Azahar's HOME slot, visible and unhideable; **Quick save/Quick load** have
no Azahar equivalent and stay visible at the safe-area margin anchors;
**Fast-forward** maps to the Turbo slot and **Swap** to the Swap slot (both hidden).
Opacity defaults to 0.85.

- **Geometry.** Positions are Azahar's per-mille top-left values of the content box
  converted to normalised centres (landscape reference 932×430, portrait 430×932).
  Sizes are square fractions of the content box's shorter side: A/B/X/Y 0.11,
  L/R/ZL/ZR 0.18, Start/Select/Home (Settings) 0.08, Turbo (Fast-forward) 0.10,
  Swap 0.08, C-stick 0.1375, Circle Pad 0.275; the D-pad is one 0.22 cross (the
  four arm placements are 0.11 each). All vector controls are drawn square
  (`widthRatio = 1.0`). Landscape: L/R top corners, D-pad left above the Circle
  Pad, A/B/X/Y right, Start/Select/Settings bottom centre, C-stick right. Portrait:
  L/R mid-sides, D-pad left above the Circle Pad bottom-left, A/B/X/Y bottom-right,
  Start/Select/Settings bottom centre. Portrait A/B/X/Y use Azahar's PR #2468
  diamond (Y moved up 20‰).
- **Sizes and finger targets.** On a 430 pt reference the face buttons are ~47 pt
  and L/R ~77 pt; Start/Select/Settings stay 34 pt (kept for Azahar parity; hit
  areas are the full square). On iPad the button sizes use the content-box short
  side capped at the 430 pt phone reference, so buttons stay phone-sized while
  positions remain per-mille.
- **Known table limits.** On 16:9 content boxes the 4%-wide Start/Select/Settings
  slots let the 0.08 squares touch by ~3 pt, and L can graze the D-pad's top arm by
  a few points on shorter content boxes (properties of Azahar's phone table; Edit
  layout can move them). Modern content boxes keep sub-point/0 pt gaps. Portrait
  face-button square bounding boxes may overlap at the corners while the visible
  circular faces do not touch (centres are more than one diameter apart). Tests
  compare portrait face pairs by centre distance and keep the 0.75 pt rectangle
  limit for every other pair.
- **Hybrid / Large overlap (expected).** Azahar's default puts A/B/X/Y and L/R on
  the right, while the Hybrid sidebar and the Large preset's small screen also
  occupy the right side; those controls therefore float above the small-screen
  slots (Hybrid: face buttons over the lower sidebar slot, R over the upper slot;
  Large: R over the upper-right small screen). This is inherent to the Azahar
  table; the controls stay usable above the picture. Choose Single/Side/Original,
  hide the controls, or use Edit layout to move them. A screen-slot-aware avoidance
  mode is future work and would be an opt-in alternate table, not a change to the
  Azahar-aligned default.
- **Migration.** An untouched pre-Azahar shipped default (the Delta
  ModernFS/ModernHybrid layout, kept as a legacy fingerprint) moves once to the
  Azahar default; older legacy profiles migrate through the existing chain; a
  profile the user moved is kept unchanged. The shipped hidden rows are unchanged
  (`cStick`, `buttonZL`, `buttonZR`, `fastForward`, `swapScreens`). **Reset virtual
  controls** restores the Azahar default and hidden set.

### Vector controls

Vector reimplementation of Azahar's touch components (no Azahar PNG/XML assets):

- **L/R/ZL/ZR:** slot and hit box stay 0.18 square; the visible shape is a 2.04:1
  horizontal pill at 49% of the slot height (~77×38 pt at 430), vertically centred,
  outer end semicircular and inner end flat. Light grey fill with dark label;
  pressed inverts; Standard has no outline, High contrast keeps a 2 pt black/white
  outline.
- **A/B/X/Y (0.11), Start/Select (0.08), Settings/HOME (0.08, gear), Swap (0.08,
  arrows):** light-grey circles with dark glyphs, pressed inverted; face glyphs
  ≈44% of the slot, Start/Select ≈22%. Quick save/load and Fast-forward keep the
  dark app-only chips.
- **D-pad:** one unified cross in the 0.22 square slot; arm thickness 32.3% of the
  span, tips rounded to ≈16% of the arm; square-slot hit (corners do not fall
  through to the touchscreen); per-axis 0.5 dead zone (central ±25%); up to two
  adjacent directions (diagonals), press-and-slide/reverse; normal = light cross +
  four dark short bars, active = dark cross + one light bar (cardinal) or two
  adjacent bars (diagonal); High contrast uses white/black + 2 pt outline. The four
  direction placements still drive layout/edit/visibility and `dpadGroup`
  round-trips unchanged.
- **Circle Pad / C-stick:** full-slot dark translucent range; light-grey caps at
  65% / 77% of the slot, darker while pressed; square-slot hit; analog touch math
  (0.62 knob travel, dead-zone removal, clamp, y inversion); C-stick slot remains
  0.1375.
- **Touch capture:** every in-game hit target — virtual buttons, the D-pad and
  sticks, skin button/D-pad/stick hit frames and both touchscreen paths — is
  captured by a transparent UIKit `TouchCapture` view (`touchesBegan/Moved/Ended/
  Cancelled`) instead of a SwiftUI drag gesture. Press is reported on first
  touch-down with no movement, release is always reported, sliding off holds until
  lift, and one active touch is tracked per target (multi-key across targets).
  App-only actions fire only on a real release; cancellation releases 3DS bits
  without firing an action. The capture layer is hidden from accessibility (SwiftUI
  labels/IDs stay), and gameplay input is disabled while the menu, keyboard, privacy
  cover, confirmation/sheet or control editor is up. Editor canvases still use
  SwiftUI drag gestures.

### Quick save/load margin anchors

Quick save and Quick load stay visible and anchored **outside the content box**, so
they never cover the picture or the sensor housing:

- **Portrait:** in the top safe-area band left/right of the notch or Dynamic Island,
  centred inward at **16% / 84% of the window width** (`topLeading`/`topTrailing`).
  Examples: A's notch at x≈83..292 pt → buttons at about x=47..73 / 302..328 (top
  band y 9..35); B's island at x≈152..278 → x=54..84 / 346..376 (y 14..45).
- **Landscape:** both buttons in the **leading side safe-area strip**
  (`leadingUpper` = Quick load above the sensor, `leadingLower` = Quick save below
  it), at **16% / 84% of the full window height** — A: y≈47..73 / 302..328; B:
  y≈54..83 / 347..376; both in the left strip (x 9..35 for A, 15..44 for B), safe
  in either landscape orientation.
- **Fallbacks:** portrait with no usable top band (old phones, iPad) puts the
  buttons at 16% / 84% inside the content box's top band; landscape with no side
  strip puts the pair at the content box's top centre 40% / 60% (clear of Azahar's
  L/R corners). `ControlMarginLayout` resolves the frames from the live insets.
- **Stock and skin:** the anchors apply in both modes. The skin's own SAVE/LOAD
  chips are suppressed whenever the app owns Quick: an anchored Quick is always
  drawn at its margin anchor in skin mode (Default/standard profiles merge the
  shipped anchors in; an untouched custom Quick keeps its anchor), and with **Show
  virtual controls** on the app draws unanchored Quick buttons in the runtime
  container too. Only an anchorless custom Quick with the controls hidden leaves
  the skin's SAVE/LOAD chips in charge (no duplicate app Quick + skin chip); other
  skin controls keep the skin's geometry. In skin mode the app's margin Quick
  layer is drawn above the skin's item artwork and hit frames (app-only buttons
  stay readable and tappable) and below the app controls, HUD and editor; stock
  keeps the earlier order.
- `ControlLayoutTests` covers the 16%/84% centres, sensor clearance, corner
  margins, no-overlap and A/B/no-notch/iPad fallbacks.

### Skin management and rendering

**Settings → Skin management** is a top-level page with two sections: **Screen
directions** (Portrait / Landscape) and **Manage** (**Import skin…**, **Delete
installed skins**). A direction opens a visual gallery of large preview cards —
**Built-in** plus every installed package that supports the direction — with no
visible names, identifiers or description text (the name is exposed to VoiceOver);
the selected card has an accent border + checkmark, an unsupported package is dimmed
and not selectable. The **Built-in** card is drawn from the same Azahar-aligned
geometry as the running game (`BuiltInScreenPreviewGeometry` →
`AzaharScreenLayoutGeometry`), for the current built-in layout settings: portrait
Default is the real 400×240 + 400×300 top-aligned stack (or the swapped
320×240 + 320×192 stack); landscape Default is the real Large arrangement with the
selected proportion, small-screen position and Swap. All presets, Custom, landscape
centring / portrait top alignment, rotation, aspect/stretch and integer scaling are
honoured, with the arrangement padded and clipped so it never overflows (landscape
  centred, portrait top-aligned). Hybrid in the preview mirrors normal 578×240 and
  swapped 497.78×240 three-slot geometry. No names, identifiers or badges are drawn
on the cards (the name is exposed only to VoiceOver).

`Documents/Skin Imports/` is the launcher's skin inbox: packages dropped there are
auto-imported on launch and whenever the page appears, and a successfully imported
source file is removed (failures are kept and logged). The Files app **Open in
3ds2apple** / AirDrop path also routes `.deltaskin` / `.manicskin` packages into the
import inbox. Packages are validated by `SkinArchiveReader`/the `ControllerSkin`
module before use; skins stay on the device — the app bundles and downloads none.

**Rendering:** a selected skin always draws its artwork and screen layout and plays
its switch animations/sounds; there is no artwork/behaviour toggle. In a direction
where a skin owns the look:

- The **whole window** is the stage (background art, item art, hit frames,
  outputFrames/holes, screens, touch mapping, app controls, gear, HUD and editor).
  The picture is stretched to the skin's outputFrame rectangles (not letterboxed);
  normal skins draw the background above the opaque picture stage with the two
  outputFrame screens punched out, while ManicEMU translucent overlay skins keep
  their own alpha above the picture. Background, holes, screens and item frames
  share one `SkinLayout` so background art and foreground never drift; this same
  layout removes the old content-box/whole-screen split that produced a doubled
  image in landscape.
- Skin item artwork: PDF/PNG item art at the skin's frames with normal/selected
  pressed states and movable thumbstick knobs; ManicEMU switch controls play their
  spring begin/end animation, `selfRetracting` switches rebound, selected artwork
  follows the latched state and a package-root `sound.caf` plays on button presses;
  `info.json` `debug=true` outlines hit frames. A skin item declared without artwork
  draws nothing (the background owns the look) and its hit area still works.
- `screens[].filters`: the GPU presenter applies the eight supported colour
  filters (`CIColorControls`, `CIExposureAdjust`, `CIGammaAdjust`, `CIHueAdjust`,
  `CIColorMatrix`, `CIColorInvert`, `CIColorClamp`, `CIColorPolynomial`), at most
  12 per screen, through `zk_presenter_set_screen_filters`; filters follow screen
  identity and are not exchanged by Swap. Unsupported names (or entries past 12)
  are reported by import/validation as `ignoredFilters` warnings and skipped by
  the GPU path; they never block import. The readback fallback keeps the full
  Core Image chain for every decoded filter. No shipped skin uses filters.
- iPad Split View / Slide Over / Stage Manager prefer the skin's `splitView`
  representation.
- While a skin pins the screen placement, the in-game menu's screen-layout and
  rotation rows are disabled with a notice (`menu-skin-screen-lock`); the skin's
  rectangles and rotation apply. **Show virtual controls** / auto-hide still work;
  when the user turns controls on over a skin they appear as one centred cluster
  that can be moved/resized in Edit layout. Skin controls' own hit frames do not
  swallow touches outside their declared frames; the app's vector controls are
  hidden while a skin owns the look (unless manually re-enabled).
- ManicEMU's advertised free scaling/screen flipping have no fields in the public
  DeltaSkin/ManicSkin `info.json` schema and are not imported.

**Auto-hide (current rules).** `ControlsAutoHidePolicy` drives a persisted
`UI.controlsAutoHiddenForSkin` flag:

- Skin becomes active (selecting a skin, entering a game with one, or **rotating
  into a direction that has a skin**) while controls are shown → auto-hide and set
  the automatic flag. `ControlsAutoHidePolicy.afterDirectionChange` (device rotation /
  interface-direction change) and `afterSkinArtworkChange` (skin selection/launch)
  share the same transition.
- Skin is gone (selecting **Built-in**, **rotating back to a Built-in direction**,
  or launching without the skin) and the flag is set → restore controls and clear
  the flag.
- A manual off choice is never overridden; manually turning controls on clears the
  automatic flag; entering a skin direction again auto-hides them again.
- The Settings-only overlay (`showsOnlySettings`) stays visible and hit-testable
  above the skin layer at the HOME slot while controls are hidden, so the in-game
  menu, Save states, Virtual control options and Reset remain reachable. If the
  skin declares a Home item, the app button sits at the same slot on top of it
  (visual dedupe is future work).
- Old installs that were auto-hidden before the flag existed need one manual enable.

### In-game Virtual control options

The in-game menu's **Virtual control options** page (opened from the first card)
collects:

- **Show virtual controls** (master switch; turning it off leaves only the Settings
  gear on screen; manual toggles follow the auto-hide rules above).
- **Toggle controls** — a sheet with a checkbox for A, B, X, Y, L, R, ZL, ZR,
  Start, Select, the D-pad (all four directions as one group), the Circle Pad, the
  C-stick and the app-only Fast-forward, Quick save, Quick load and Swap screens
  rows. ZL, ZR, the C-stick, Fast-forward and Swap ship hidden; when enabled they
  appear at their Azahar slots (ZL/ZR below L/R, C-stick right, Swap/Fast-forward
  near Start/Select) and can be dragged anywhere. The Settings button is not
  listed and can never be hidden; a stored hidden set is cleaned of it. Visibility
  is per orientation, persists, and a hidden control is neither drawn nor
  hit-testable (and is not drawn in the editor either — re-enable it first).
- **Overlay opacity** (15%–100% slider).
- **Haptics**, **Deadzone** (0–35%, shared with the physical controller sticks) and
  **Control appearance** (Standard / High contrast; built-in styles only).
- **Edit layout** and **Reset virtual controls** (with confirmation). Reset restores
  the shipped positions for both orientations, every row to 100%, the shipped
  hidden set, **Show virtual controls** on, and the Quick save/load margin anchors;
  it sets the control layout mode back to standard (clears the custom control
  profile) and clears the auto-hidden-for-skin flag. It does not change the
  small-screen position or the Hybrid sidebar swap.

The performance overlay's own settings live under **Settings → Layout → Performance
monitoring → Performance overlay** (not in the Virtual control options page). The
legacy `ControlLayoutSettingsView` / `ControlLayoutEditorView` pages stay unlinked
(kept only for the old screenshot hooks); all control editing happens in-game.

### Edit layout (in-game control editor)

**Edit layout** closes the in-game menu, keeps the runtime paused, hides the HUD
and returns to the frozen picture with the on-screen controls editable:

- The editor canvas is the **whole game window**. Each control is drawn and
  hit-tested at its real runtime position via `ControlEditGeometry`: the runtime
  control container is the safe-area content box for stock and the whole window
  while a skin owns the look; a normal control's frame is container origin + its
  normalised placement × container size; the single D-pad cross uses the same
  container. `ControlEditGeometry` and the pure test runners cover stock/skin,
  portrait/landscape, notch/island and iPad fallbacks.
- **Anchored Quick save/load** are drawn at their real **safe-area margin anchors**
  (portrait 16%/84% top band; landscape leading strip upper/lower) in both modes.
  A Quick button that is **not dragged** keeps its `marginAnchor` and stays at that
  anchor after Done. Dragging it **detaches** the anchor, clamps the preview to the
  runtime container and stores a normal container-relative placement; Done, the
  drag preview and re-entering the game draw it at the same position. Reset restores
  the margin anchors.
- **Cancel** (`control-edit-cancel`) discards the draft, leaves edit mode and
  resumes the game directly; the persisted profile/mode, Quick anchors and
  positions stay exactly as they were before entering the editor (no confirmation
  is asked). **Done** (`control-edit-done`) saves the current direction's profile
  as Custom, leaves edit mode and resumes the game directly. **Reset**
  (`control-edit-reset`) asks for confirmation and restores the shipped defaults
  (positions, hidden set, sizes, Quick anchors, Show controls on, auto-hide flag)
  and resumes; the Reset dialog's Cancel keeps editing. The empty canvas area stays
  inert; a light haptic tick fires when a control is picked up; a centred
  Cancel + Reset + Done row sits on the canvas.
- **D-pad** is one draggable cross: dragging moves all four directions together,
  the cross centre is snapped/clamped to the runtime container, and the drop stores
  the group centre (`movingDpadGroupNormalized`). The preview, saved profile and
  re-entry position match, including when dragged to an edge.
- Entering edit mode locks the orientation (`AppOrientation.beginOverride`);
  Done/Reset/onDisappear end the override, so a rotation during editing cannot
  desynchronise the direction.
- The editor uses one stationary full-window drag gesture: hit-test on touch-down,
  local preview from base + drag delta, commit once on release (no moving-view
  feedback loop / jitter). Accessibility identifiers such as `control-edit-overlay`,
  `control-edit-cancel`, `control-edit-done`, `control-edit-reset`,
  `control-edit-<element>`, `control-edit-dpad`, `control-edit-quickSave` and
  `control-edit-quickLoad` are kept (16 `control-edit-*` elements: 8 face/shoulder
  buttons, Circle Pad, D-pad, Quick save/load, Settings, Cancel, Reset and Done).

**Cross-mode profile semantics (known limitation):** a saved Custom profile is
interpreted in the runtime container of the current mode (stock content box vs skin
whole window). Default/unedited profiles are unaffected; a profile edited in one
mode and then used in the other is re-interpreted against that mode's container
(≈ notch inset/scale difference). Within one mode, preview == Done == re-entry.

### Analog sticks and controller mapping

- The Circle Pad is a real analog stick: dragging inside it reports -1…1 on both
  axes (a 14% dead zone is removed, so a resting finger is 0) into
  `InputState.circleX/circleY` and `zk_set_input`; it is not a second D-pad. The
  C-stick works the same way and reaches the runtime through the additive
  `zk_set_cstick` C ABI. A hardware controller's left stick feeds the Circle Pad and
  its right stick the C-stick; on-screen and controller vectors add up and clamp to
  1.0.
- Controller mapping: D-pad → D-pad, A/B/X/Y → A/B/X/Y, L1/R1 → L/R, L2/R2 → ZL/ZR,
  Menu → Start, Options → Select, left stick → Circle Pad, right stick → C-stick.
  Auto-Map can normalise face buttons by position (Auto/Nintendo/Xbox):
  Xbox/PlayStation pads swap A↔B and X↔Y while Nintendo and unknown/MFi pads keep
  identity; custom bindings use the physical label. The Gamepad page shows the
  connected controller and detected layout; per-app Gamepad profiles override
  deadzone, appearance and a copied button mapping.
- Control profiles are versioned Codable archives (`UI.controlLayoutPortrait` /
  `UI.controlLayoutLandscape`); per-row size scales are global and visibility is per
  orientation; hidden rows live in `ControlOptionItem`; Settings can never be hidden.
  `ControlLayout` keeps the pre-Azahar Delta ModernFS/ModernHybrid layout only as a
  migration fingerprint; `clearingMarginAnchors()` is retained for legacy profile
  cleanup/downgrade and is no longer used when entering the editor.

## Performance and fast-forward

| Setting | Values | Behaviour |
|---|---|---|
| Frame cap | 60 / 30 fps | Immediately; the free-run loop paces frames on a 1/60 s (or 1/30 s) timeline (`FreeRunPacer.swift`). A frame that overruns its slot is paid back by the following frames starting back-to-back, so catch-up frames can start closer together than 1/60 s: the cap bounds the timeline, not every start-to-start interval. When the next frame is more than 4 periods late, the timeline restarts instead of fast-forwarding. It is a cap, not a target. |
| Default speed / Fast-forward | 1× / 2× / 3× / 4× | Immediately (also from the in-game menu); the next presented frame uses the new value. 1× is normal; higher values advance extra console frames per presented frame (see below). |
| Turbo | 2× / 3× / 4× when limited; uncapped when Turbo limit is off | The on-screen Turbo/Fast-forward button toggles Turbo speed (limited, auto-lowered below 20 fps) or unlimited frames (off: hot, fast drain, muted). |
| System Metal HUD | On / off, **default off** | Immediately on the presented `CAMetalLayer`; remembered across launches and written as `MTL_HUD_ENABLED` / `MetalHUDForceEnabled` for the next Metal device. A one-time migration turns it off for existing installs; after that the stored switch wins. |
| Performance overlay | On / off, **default off (opt-in)** | The in-game overlay: FPS, frame time, speed, app memory and available memory, each line switchable, drawn at the top edge of the picture in one of six places (top left by default) with an optional background. A fresh install has only the frame-rate line on; an install on the old default combination is migrated once and custom combinations are kept. No other performance text is drawn over the game; the rest stays in the internal log and diagnostics report. |

### Fast-forward

At 2×, 3× or 4× the frame loop runs the extra console frames with `zk_run_frame`
before the frame that is presented: only the last frame of the group is presented
and published, the extra frames do not read or present, and audio is muted while
fast-forwarding (samples for every frame are drained and dropped; returning to 1×
drops buffered audio and starts feeding again). If the presented frame rate stays
below 20 fps for two consecutive half-second windows, the effective speed lowers
one step (4× → 3× → 2× → 1×) for the rest of the session and the status/report show
`(auto)`; choosing a speed again clears the fallback. The fallback is disabled while
unlimited speed is active.

With **Run speed limit** off, or **Turbo limit** off while Turbo is held, the frame
loop runs `zk_run_frame` until one 60 Hz presentation interval is used instead of
stopping at the 4× clamp; only the final frame is presented, audio is muted, and a
4096-frame guard prevents a faulty runtime from spinning. Pause, Save/Load State,
Reset, Unload and backgrounding stop the frame loop before touching the runtime, so
a fast-forward group cannot straddle a state change.

### In-game performance overlay

Settings → Layout → Performance monitoring → **Performance overlay** is the only
performance readout the game view draws. It sits at the very top edge of the
picture (or the whole-window stage while a skin is active) in one of six places: in
portrait it hugs the top safe-area edge; in landscape it sits a little below the
stage's top edge. It can draw a translucent background behind the text, and bottom
placements keep clear of the home indicator. The frame rate is presented frames per
second over the last 0.5 s window (`FPS: 59`, or `FPS: 0` before the first frame);
frame time is the last presented frame's render time. The rest of the status — AOT
state, renderer path, Metal HUD state and CPU/present/read timing breakdown — is
recorded only in the internal device log and diagnostics report.

### System Metal HUD

The system Metal Performance HUD (FPS, GPU time, memory) attaches to the
`CAMetalLayer` the presented screens draw into. Settings → Layout → Performance
monitoring → **System Metal HUD** sets
`CAMetalLayer.developerHUDProperties["mode"]` to `"default"` or `"disabled"` at run
time (iOS 16 API) and re-applies it whenever the layer is reused. `App.init` applies
the choice before the first Metal device (`MTL_HUD_ENABLED`, `MetalHUDForceEnabled`)
and the layer gets it before `zk_create_presented`, so the first frame already has
it. The app keeps the system HUD's device logging off; the app log and diagnostics
report carry frame timings instead.

**Off by default.** New installs start off and a one-time migration turns it off for
existing installs (`UI.systemMetalHUDDefaultOffMigrated`); after that the switch is
the stored value. The HUD can only appear when the build enables it
(`MetalHudEnabled` in `Info.plist`, or the device's Settings → Developer → Graphics
HUD), the screens go through the presented `CAMetalLayer` (GPU path with
`MoltenVK.framework`), and the preference is on. The Settings row explains the exact
reason when the HUD cannot appear; the diagnostics report records the state.

## Presentation

The app has one presentation path and one fallback:

| Path | What happens | Frame timing |
|---|---|---|
| **CAMetalLayer** | The app owns a `MetalScreenView` (`UIView` + `CAMetalLayer`), makes a Zakuro Vulkan presenter for it (`zk_presenter_create`) and loads the ROM with `zk_create_presented`. The presenter lays out the chosen screen arrangement in the layer's drawable; after every `zk_run_frame` the app calls `zk_present` and the screens go straight from the renderer's GPU images to the swapchain. | `present` phase; no screen reads, no `CGImage` |
| **CGImage readback (fallback)** | `zk_create` + `zk_read_screen` for each screen, converted to `CGImage` and shown by SwiftUI in the same layout/rotation. Only when no presenter can be made or a presented load fails. | `read top` / `read bottom` / `CGImage` phases |

- Both screens are in the one layer: the presenter arranges them itself, so no 2D
  composition in Swift is needed. The on-screen touch surface maps a normalised
  touch to lower-screen pixels with the presenter's touch helper using the same
  layout, custom viewports and rotation (a rotated screen is mapped back into its
  own upright pixels).
- Presenter layouts: the fixed arrangements use ids 0–7 (`stacked`, `sideBySide`,
  `largeTop`, `upperOnly`, `lowerOnly`, `largeTopRight` 5, `hybrid` 6,
  `topFullWidth` 7); the **custom viewport layout** (id 8) takes two normalised
  screen rectangles plus the custom rotation and is used by the **Custom** layouts,
  the **Large screen** layout (proportion, eight positions and its swapped form),
  the **swapped Side/Original/Portrait Default/Portrait Original** arrangements,
  and **skin** placements. **Single** uses `upperOnly` (or `lowerOnly` when Swap
  screens is on, so the layout itself encodes the swap and the slots are not double-
  swapped); unswapped Side/Original/Portrait use their fixed layouts; **Hybrid**
  normal uses `hybrid` (6) with the optional sidebar swap. `zk_presenter_set_screen_swap`
  applies Swap screens to layouts that swap screen identities in their slots;
  `zk_presenter_set_hybrid_swap` applies the Hybrid sidebar swap. Hybrid + global
  Swap keeps layout `hybrid` and the swap flags, and the drawable is recomputed with
  `zk_present_layout_size_swaps` (498×240 landscape, 240×498 portrait; the old
  `zk_present_layout_size` still reports 578×240). `zk_presenter_set_screen_filters`
  applies the per-screen filter chains (NULL/NULL clears them back to the
  unfiltered pipeline); `zk_presenter_filter_supported` drives the validation
  warning. Landscape arrangements are centred and portrait ones top-aligned in the
  game view (`alignment: .center` vs `.top`); the same placement drives readback
  and preview.
- The ABI 8 custom viewports fit the screen that is actually shown in each slot:
  with Swap screens on, the top slot shows the lower 4:3 screen and the bottom slot
  the upper 5:3 screen. Azahar's swapped placements already have those exact slot
  shapes, so their viewports fill the slots without a second native-shape fit; a
  swapped **Custom** layout keeps its fit semantics (the lower screen fits the upper
  rectangle and the upper screen the lower rectangle), and a skin's `outputFrame`
  still stretches.
- The stage the presenters and readback use is the same live stage as the game
  view: the safe-area content box for stock layouts, and the whole window while a
  skin owns the look (see Controls and skins). The Metal view's drawable is that
  stage: fixed layouts use the arrangement's own pixels times the render scale; the
  custom layout fills the stage at native device pixels (`setCustomFill`).
- The readback fallback mirrors every arrangement (including Large with its
  proportion/position/swap, swapped Side/Original/Portrait, normal Hybrid with its
  sidebar swap, Custom and skin placements) through `PresetScreenGeometry`,
  `AzaharScreenLayoutGeometry`, `ScreenGeometry` and `CustomScreenGeometry`; touch
  mapping follows the same rectangles and screen identity. A custom layout's
  rotation is supported by the presenter (`zk_presenter_set_custom_rotation`); only
  a device with no presenter uses the readback path.
- The fallback triggers automatically when `zk_presenter_create` returns `NULL`
  (for example no MoltenVK in the app, or a device that cannot make a Vulkan
  device), when `zk_create_presented` fails (the load is retried once with
  `zk_create`), or after about a second of `zk_present` failures. A presented load
  whose renderer stays in software still uses the Metal layer: the presenter uploads
  the CPU pixels, so the app still never builds a `CGImage`.
- The Metal view and presenter are created on the main queue and kept for the app's
  lifetime, so a later load reuses the same layer and Vulkan device. The frame loop
  stops presenting when the runtime stops (Unload, exit/fault) or the app
  backgrounds; the runtime, presenter and Vulkan device are kept and reused on
  return; the presenter is released with the app. A display change (layout,
  rotation, render scale, integer scaling, swap) resizes the layer's drawable and
  the presenter's swapchain on the runtime queue, so the next frame uses it (one
  out-of-date present).
- The presented path needs `Frameworks/MoltenVK.framework` in the app bundle (loaded
  at run time, never linked into the static library); the launcher's shell template
  embeds it. A plain build without it still runs on the CPU readback path, logs a
  `PERFORMANCE WARNING`, and reports `display=CGImage readback` /
  `renderer_software=1`.

## Input

- Touch input: every in-game hit target — virtual buttons, the D-pad and sticks,
  skin button/D-pad/stick hit frames and both touchscreen paths — uses the UIKit
  `TouchCapture` layer described under Vector controls; one active touch per target,
  multi-key across targets, guaranteed release, app actions on real release only,
  and gameplay input disabled while a menu/keyboard/privacy/confirmation/editor is
  up.
- Stage and touch mapping: in stock mode the picture, overlay, HUD and touchscreen
  mapping use the safe-area content box; while a skin owns the look, the skin's
  background art, items, hit frames, outputFrames/holes, screens, touch mapping, app
  controls, gear, HUD and editor use the whole window. Only the black window
  background is edge-to-edge in stock mode. This fixes the top screen sitting under
  a notch in portrait and the screens under the notch / Dynamic Island in
  landscape; no-notch devices and iPad (including Split View's window size) fall
  back to the full window / window-minus-insets box. Existing saved control and
  custom-screen normalised fractions stay valid; they resolve against the runtime
  container (stock content box / skin whole window) and margin Quick anchors against
  the safe-area content box.
- Touchscreen: dragging on the active touchscreen sends touchscreen coordinates in
  that screen's pixels. On the presented layer the runtime maps touches through the
  current layout/custom viewports and rotation to the touch rectangle(s): for the
  normal presets that is the lower-screen rectangle; swapped presets follow the
  lower/upper screen's new rectangle; Hybrid uses the presenter's Hybrid touch
  contract described above. Touches outside the mapped touch rectangle(s) are
  ignored.
- On-screen controls and a connected hardware controller are merged by
  `InputState`; the session reads one snapshot on the runtime queue immediately
  before `zk_run_frame` and calls `zk_set_cstick` then `zk_set_input` there.
- The C-stick has no parameter in `zk_set_input` (that signature predates the New
  3DS). `zk_set_cstick(system, x, y)` stores the vector in a thread-local slot and
  the next `zk_set_input` on the same thread merges it; it starts at (0, 0), is
  clamped to -1…1, and is additive (existing FFI/ABI and callers unchanged).
- Input is cleared on pause, unload, background and reset, so a held button cannot
  survive a state change.

## Software keyboard (3DS text input)

A 3DS title that needs a name, a message or a password starts the console's
software-keyboard library applet and waits for the answer; without an answer the
game looks frozen on its last frame. The app answers it:

- **Detection.** After every completed `zk_run_frame`, the session asks
  `zk_keyboard_pending()` — a cheap flag check. When it turns 1, the session reads
  the request with `zk_keyboard_request_json()` (schema 1: hint, initial text,
  `maxLength` in UTF-16 units, button labels left to right, and the confirming
  button's rule), publishes it to the main queue and **stops the frame loop**.
  Input is cleared and the audio engine is stopped like the in-game menu does. The
  wait is recorded as a pause, so resumed performance numbers exclude it.
- **Overlay.** `GameView` shows `KeyboardOverlayView` over the paused picture: a
  full-screen dim layer (controls and menu cannot be reached while the applet is
  open) with a glass card that shows the applet's hint, a `TextField` pre-filled
  with the initial text, an `n/maxLength` UTF-16 counter, the applet's buttons left
  to right, and — while the confirming rule rejects the text — a localized line
  saying why the last button is disabled. The card scrolls above the system
  keyboard, so portrait and landscape both work; the keyboard comes up
  automatically. On China-region iPhones the first focus can make iOS show a
  one-time wireless-data permission alert; see the known-issue section below.
- **Validation.** The confirming button is enabled only when the text passes the
  applet's rule, mirrored exactly (`Request::accepts` in Zakuro's keyboard
  service): `anything`, `notEmpty`, `notEmptyNotBlank`, `notBlank`, `fixedLength`
  (exactly `maxLength` UTF-16 units). The other buttons — typically Cancel — are
  always enabled and close the applet with their index. A rule from a newer runtime
  is treated as `anything` so the player cannot get stuck; a one-button request
  whose rule rejects the text has nothing to cancel with, like the console.
- **Length.** The field enforces `maxLength` in UTF-16 units (an emoji counts as
  two and is kept or dropped whole); the runtime truncates the answer to the same
  limit and to the shared block the title reads it from, so an overlong answer
  cannot corrupt the console.
- **Answer and resume.** A button calls `ROMSession.answerKeyboard(text:button:)`.
  The applet call (`zk_answer_keyboard`) runs on the runtime serial queue; the
  session then resumes the loop from the frame the title waited in and restarts the
  audio engine. The overlay disappears immediately; a refused answer (for example
  the title closed the applet itself) is logged and the game continues.
- **Edges.** Backgrounding, unload and reset release the runtime and clear the
  overlay with it; a request is published once, not on every polled frame; an
  unreadable JSON document is closed with the leftmost button instead of freezing
  the title; the typed text is never written to the log, only its length.

## Known issue: China-region iOS asks to allow wireless data on the first text input

On a China-region (国行) iPhone, the first time the app puts a system text input on
screen — the 3DS software-keyboard overlay's text field becoming first responder is
the only place this app does it — iOS may show the one-time 「允许 3ds2apple 使用无线数据？」
alert (关闭 / 无线局域网 / 无线局域网与蜂窝数据). This is a known iOS permission
prompt from UIKit's own text-input path rather than a request the app makes at that
moment:

- **The app's only internet request is the update check.** `UpdateChecker.swift`
  makes one anonymous HTTPS request to GitHub's public Releases API
  (`api.github.com/repos/HFYKratos/3ds2apple/releases`) when the General page
  opens and, when **Check for updates** is on (it is on by default), at most once
  per 24 hours from the background. The request carries no account, token, cookies,
  device identifier or usage data, and nothing about the library, saves or
  diagnostics is ever uploaded. With **Check for updates** off the app makes no
  internet requests. Game loading, game data, skins, textures, cheats, amiibo,
  cameras and diagnostics are local only.
- **Local Play uses the local network only.** When the user opens
  **Settings → Local Play (Experimental)**, the app uses the local-network
  permission to publish and browse its Bonjour service (`_3ds2apple-ldn._tcp`) and
  to open or join a plain TCP room between the user's own devices; nothing is sent
  to a relay server, an account service or the internet, and the room name, user
  name and password stay on the local network (the password is an entry code, not
  encryption — the internet cannot reach a room). The iOS build starts this room
  code only while a Local Play room is active or being discovered; with Local Play
  unused the app makes no local-network requests, and the update check remains its
  only internet request.
- **The alert comes from UIKit's own text-input setup.** On China-region devices,
  making the text field the first responder starts `com.apple.assistant.dictation`
  and a `nw_path_evaluator_start` from SystemConfiguration; CommCenter attributes
  that path check to the app's PID and shows the first-network-use prompt. It is
  not a game or diagnostics upload.
- **It is a reported system issue.** Apple Developer Forums thread 822198 lists it
  as a known issue, and other developers reproduce it on iOS 26.5/27 with an empty
  project containing a single `UITextField` (<https://www.v2ex.com/t/1230881>). The
  only complete workaround is to leave the system text-input path entirely (a
  self-drawn keyboard), which this product does not do because it would lose the
  system IME.

**What to do:** choose **不允许** (Don't Allow) or **仅限无线局域网** (WLAN only) — the
game, the 3DS keyboard overlay and every other feature keep working. Denying
cellular data only keeps the update check from using the connection you deny: choose
WLAN only and checks continue on Wi-Fi, or Don't Allow and the update check fails
silently while everything else stays local. Local Play is not affected by this
cellular prompt: it uses the separate local-network permission and never leaves the
local network. iOS may show the prompt again after reinstalling the app; it is a
per-installation system permission, not an app setting.

## Build

Requires macOS, Xcode, Rust with `aarch64-apple-ios`, and `xcodegen`.
See [scripts/README.md](../../scripts/README.md).

```bash
scripts/build-zakuro-ios.sh      # libzakuro_ios.a
scripts/build-ios-app.sh         # xcodegen + xcodebuild
scripts/package-ipa.sh ios/app/build/Release-iphoneos/3ds2apple.app 3ds2apple
```

The project is generated by XcodeGen; new source files and the `Resources` folder
are picked up when `xcodegen generate` runs. Do not edit the generated
`.xcodeproj`: it is ignored by git.

The shell this builds contains **no games**: it is the base app the desktop
launcher installs, and it shows the launcher empty state until a build with AOT
games is installed and its data is either pushed into Documents (multi-game) or
embedded in the app bundle (self-contained single-game export). The build writes
an empty schema-2 `GameCatalog.json`; the launcher injects per-game GamePack dylibs
and a populated catalog into the shell template before signing.

`Info.plist` is generated by XcodeGen from the target's `info:` block in
`project.yml` into the gitignored `ios/app/build/Info.plist`; iOS file sharing
needs both `UIFileSharingEnabled` and `LSSupportsOpeningDocumentsInPlace` there (the
`INFOPLIST_KEY_*` synthesis silently dropped `UIFileSharingEnabled`). Verify after a
build:

```bash
plutil -p ios/app/build/Release-iphoneos/3ds2apple.app/Info.plist \
  | grep -E "UIFileSharing|LSSupportsOpening"
```

Version and build identifiers come from `ios/app/project.yml`: `MARKETING_VERSION`
and `CURRENT_PROJECT_VERSION` feed `CFBundleShortVersionString` / `CFBundleVersion`,
and `ThreeDS2ApplePackageVersion` carries the package label (for example a beta
label) shown on the About page and in diagnostics. The build/version gate sets these
values for a beta or release (`0.6.6` release; the latest public release is
0.6.6).

Localization resources: `Resources/en.lproj/Localizable.strings` and
`Resources/zh-Hans.lproj/Localizable.strings` are listed in `project.yml`
(`developmentLanguage: en`). XcodeGen turns the two `.lproj` folders into one
localized resource; Xcode compiles the tables into the app bundle. After a build
the bundle should contain `en.lproj/Localizable.strings` and
`zh-Hans.lproj/Localizable.strings`:

```bash
ls ios/app/build/Release-iphoneos/3ds2apple.app/*.lproj
plutil -p ios/app/build/Release-iphoneos/3ds2apple.app/zh-Hans.lproj/Localizable.strings | head
```

If the bundle has no `.lproj` folders, the app still builds and runs in English,
but no language switch happens; check that `xcodegen generate` picked up
`Resources` and that the `.strings` files are valid UTF-8. The diagnostics report's
`app_language=` field shows which table iOS selected.

The app is built unsigned (`CODE_SIGNING_ALLOWED=NO`); the user signs it on their
machine with the desktop launcher / Sideloadly / AltStore; the launcher's shell
template embeds `MoltenVK.framework` for the launcher path. A plain build without
MoltenVK runs on the readback path. The presented path needs
`MoltenVK.framework` inside the app (loaded at run time, not linked; the binary is
never committed):

```bash
# 1) download the iOS release (build/ is gitignored; the binary is never committed)
curl -L -o build/third_party/MoltenVK-ios.tar \
  https://github.com/KhronosGroup/MoltenVK/releases/download/v1.4.2/MoltenVK-ios.tar
tar -C build/third_party -xf build/third_party/MoltenVK-ios.tar
MVK="$(pwd)/build/third_party/MoltenVK/MoltenVK/dynamic/MoltenVK.xcframework/ios-arm64"
# 2) build the shell app, then embed MoltenVK while packaging the template IPA
scripts/build-ios-app.sh --keep-project
MOLTENVK_FRAMEWORK="$MVK/MoltenVK.framework" scripts/package-ipa.sh \
  ios/app/build/Release-iphoneos/3ds2apple.app 3ds2apple-shell --require-moltenvk
```

`--require-moltenvk` turns a missing framework into a packaging error (the launcher
shell-template build uses it). The framework is the only piece that makes the
`CAMetalLayer`/presented path and the Metal HUD possible. `scripts/build-ios-app.sh`
also accepts `--configuration Debug`, `--game-catalog <path>` for a pre-generated
catalog, and `--clean/--verbose/--keep-project`; `scripts/build-gpu-diagnostic-ipa.sh`
packages one diagnostic IPA per GPU profile (see Diagnostics).

## Tests and checks

Host build machines do not have `swiftc`; the pure Swift test suites compile and
run on the macOS build VM with `swiftc` (no simulator or app target needed):

```bash
bash ios/app/Tests/SettingsModelTests/run.sh
bash ios/app/Tests/ControlLayoutTests/run.sh
bash ios/app/Tests/LocalPlayTests/run.sh
bash ios/app/Tests/ControllerMappingTests/run.sh
bash ios/app/Tests/ControllerSkinArtworkTests/run.sh
bash ios/app/Tests/PortablePackageTests/run.sh
```

Expected counts for the current 0.6.6 tree: **SettingsModelTests 114**,
**ControlLayoutTests 22**, **LocalPlayTests 112**, **ControllerMappingTests 8**,
**ControllerSkinArtworkTests 45** (301 checks; the Skin suite gained 17 CoreImage
readback-filter tests for `SkinScreenFilters.applied`/`mappedValue` on top of the
0.6.3 support-list/JSON test, and ControlLayoutTests gained 2 skin Quick-chip
suppression tests for the custom+skin dedupe; SettingsModelTests carries the 11
Azahar alignment tests, 2 Hybrid + global Swap tests and 2 Azahar presenter Swap
tests), plus **MotionTiltTests 17**, **CheatTests 14** and **AmiiboTests 16** (348
checks across the pure suites run on the build VM). **MotionTiltTests 17** covers
the 0.6.5 two-axis tilt math (pipeline, deadzone/sensitivity/clamp/invert,
touch-pad geometry, the old 2-axis CoreMotion mapping/recenter vectors kept for
compatibility, hard clamp, fixed 0.7.0 defaults (enabled=true / coreMotion / 1.0 / 45 / 3 / no invert; sanitising ranges kept), and `InputState` tilt/clear paths) and
the 0.6.6 three-axis mapping (20 contract v2.1 device→S vectors for portrait /
home-right / home-left including yaw, roll, pitch and the corrected home-left
yaw row; sanitize/clamp/NaN; snapshot helpers; `InputState` 3-axis/clear/fallback
selector paths). **CheatTests 14** covers the app-side cheat model against the
runtime/launcher format: parsing (BOM, NUL, LF-only split, header edges,
notes/enabled, invalid lines, `//`/`#`), canonical text and round-trip,
`isCodeLine`, limits (128/1024/256 KiB), editor validation (required name/code,
reserved `citra_enabled` note, safe leading-space note, invalid line numbers,
notes/code normalization), Add/Edit/Delete/enable/limit handling, `CheatManager`
write/snapshot/read-error/diagnostics/refused-write and the delete-last 0-byte
file, plus the 13 shared C-15 fixtures under `ios/app/Tests/CheatTests/Fixtures`
(raw input bytes preserved by a `.gitattributes` `-text` rule) checked for
canonical bytes, rows/counts and idempotence. The runners compile the pure source
files listed in each `run.sh`; when a source file is added or a symbol moves
between pure/UIKit files, update the relevant runner list (and any stubs) so the
host suites stay buildable. `ControllerSkinArtworkTests` now also compiles
`ios/app/Sources/SkinScreenFilters.swift` (CoreImage/CoreGraphics only) and runs
the readback-filter tests in `SkinScreenFilterApplyTests.swift` on the macOS
build VM.
Further pure suites live under `ios/app/Tests`: `ControllerSkinTests`, `DLCTests`,
`FreeRunPacerTests`, `BundledGameDataTests`, `MotionTiltTests` (17 checks: two-axis
tilt math (dormant) + 0.6.6 three-axis mapping/sanitize/InputState + 0.7.0 fixed always-on defaults), `CheatTests` (14
checks: cheat document/editor/file model + C-15 fixtures), `AmiiboTests` (16
checks: file names/list/import, pre-write backups, restore, removal, the runtime
status JSON parser and the user-supplied key store/stage/install/remove) and
`PortablePackageTests` (0.7.0 PC-free: manifest/signature rules, packaged
GameInfo consistency, strict ZIP32 reader on synthetic archives — traversal,
duplicates, symlinks, CRC, encryption, ZIP64, limits — and Mach-O + DER/CMS
certificate/OU checks on synthetic signed dylibs; each with its own `run.sh`).
`PortablePackageTests` compiles `PortablePackage.swift`,
`PortablePackageArchive.swift` and `GamePackInspection.swift` plus the L10n and
AppLog/StorageInspector stubs, and runs first on the host without samples. Its
optional real-sample smoke runs when the environment variables are set:
`PCFREE_SMOKE_PACKAGE` (real schema-v3 `.32a`: strict ZIP reader + manifest +
packaged GameInfo), `PCFREE_SMOKE_DYLIB` (real signed GamePack: Mach-O +
CodeDirectory team + CMS certificate hash/OU), `PCFREE_SMOKE_TEAM`,
`PCFREE_SMOKE_EXPECT_CERT` and `PCFREE_SMOKE_UNSIGNED_DYLIB` (expected
`untrusted-signature`). Samples are never committed to git.
`SettingsModelTests` covers the screen/preview/control geometry
(`AzaharScreenLayoutGeometry` — Large proportion/clamp, eight positions, swapped
forms, cycle order and preview alignment — plus `GameViewGeometry`,
`GameViewContentStage`, `BuiltInScreenPreviewGeometry`, `ControlEditGeometry`,
`ControlMarginLayout`, `ScreenGeometry`, `HybridSidebarSwap`,
`AzaharControlDefaults`/`AzaharControlVisuals`, `ControlsAutoHidePolicy`,
`VirtualControlTouchMath`) and must stay in sync with those sources.

Host self-checks run from the repository root without Xcode or ROMs:

```bash
bash scripts/tests/perf-selfcheck.sh          # performance contract; expected 0 failures
bash scripts/tests/library-selfcheck.sh       # expected 0 failures
bash scripts/tests/aot-selfcheck.sh
bash scripts/tests/game-catalog-selfcheck.sh
bash scripts/tests/desktop-aot-selfcheck.sh
bash scripts/tests/release-selfcheck.sh
```

Keep the pure-test runner source lists and the L10n tables in sync when changing
sources: `en` and `zh-Hans` both carry 1286 keys with matching format specifiers
(the 0.6.3 post-release L10n cleanup removed 199 unreferenced legacy keys from both
tables 1361 -> 1162, the 0.6.4 cleanup removed the 25 evaluated pending legacy keys
1162 -> 1137, the 0.6.4 Amiibo page added 21 symmetric keys 1137 -> 1158, the 0.6.5
motion/amiibo-keys UI added 61 symmetric keys 1158 -> 1219, and 0.6.6 added the
diagnostics export, three-axis Motion page and in-game cheat editor/Import/empty-
state keys while removing replaced two-axis Motion wording and obsolete cheat keys
1219 -> 1253; the Azahar alignment adds three Large-screen-proportion keys, and
the skin/preview/edit changes needed no new keys; 0.6.7 adds the cheat-pencil
label key `Edit cheat, %@` 1253 -> 1254; 0.7.0 removes the Motion settings page
and its 35 now-unreferenced keys (1254 -> 1219, keeping the two dormant pad-view
keys `Motion pad` / `Drag to tilt; release to recenter.`), and the 0.7.0 PC-free
import adds 67 net symmetric keys (69 new literals, 2 already present:
`Import failed` and `“%@”: %@`) 1219 -> 1286). `perf-selfcheck` and `library-selfcheck` are expected
to stay at 0 failures. Simulator screenshot
workflows use the `-preview*` launch hooks described under Simulator fixture and
debug launch args; terminate the app before relaunching with different arguments,
and shut down Simulators when done.

## AOT proof

The in-game overlay only shows the performance metrics; every load still writes the
AOT proof to the internal device log (`Documents/logs`) and the internal diagnostics
report — never just "assume it is AOT":

```text
AOT: linked_code=1 linked_program=<TITLEID> recompiled=1 registered_pack=<TITLEID> pack=Frameworks/GamePack-...dylib status=<runtime text>
```

`zk_linked_code()` / `zk_linked_program_id()` describe the build,
`zk_recompiled(handle)` says what the loaded system actually runs, and
`zk_recompiled_status(handle)` carries the runtime's own fallback/interpretation
text. The app reaches the runtime only through the C FFI in `ios/ZakuroBridge.h`
(no Swift-to-C++ bridging). When `zk_recompiled()` is 0 the runtime handle is destroyed, nothing is
presented, and the home page shows a red error naming the runtime's own status —
there is no silent interpreter fallback.

## Localization

The UI follows the system language:

- Simplified Chinese (`zh-Hans`, `zh-CN`, `zh-SG`) shows Simplified Chinese;
- every other language, including Traditional Chinese, shows English (the
  development language).

All user-facing text comes from `Resources/en.lproj/Localizable.strings` and
`Resources/zh-Hans.lproj/Localizable.strings`. Static SwiftUI literals are
localizable keys by themselves; text built at run time (status lines, errors, enum
labels, formatted numbers) goes through `L10n.tr()`/`L10n.format()`, which read the
same tables. A missing translation falls back to the English key.

New keys are added to both tables together; the English and Chinese tables must
keep the same key set and the same format specifiers, and a key whose UI was
removed is deleted from both. The current tables carry 1286 keys each: the 0.6.3
post-release cleanup removed 199 unreferenced legacy keys (1361 -> 1162), the
0.6.4 cleanup evaluated the 25 remaining pending legacy keys (each unused by the
app; old Save Manager labels and the old diagnostics labels were dropped from the
tables and the README was aligned with the actual labels/fields) and removed them
(1162 -> 1137), the 0.6.4 Amiibo page added 21 symmetric keys (1137 -> 1158), the
0.6.5 motion page and user-supplied amiibo keys card added 61 symmetric keys
(1158 -> 1219), and 0.6.6 added the diagnostics export, three-axis Motion page and
in-game cheat editor/Import/empty-state keys while removing the replaced two-axis
Motion strings and obsolete cheat keys (1219 -> 1253), and 0.6.7 added the
cheat-pencil label key `Edit cheat, %@` (1253 -> 1254); 0.7.0 removed the 35
Motion settings-page keys (1254 -> 1219; the two dormant pad-view keys stay) and
added 67 net keys for the PC-free import UI/errors (1219 -> 1286).
Seven legacy entries are kept on purpose because
`perf-selfcheck`/`library-selfcheck` assert them in the tables (`Show FPS counter`,
`Frames per second: %@`, `Game actions`, `Frame limiter`, `Virtual controls` and the
Large-preset upper-right-corner line) or because SwiftUI string interpolation looks
them up (`Updated %@`). `L10n` resolves the language from
`Bundle.preferredLocalizations`; adding a language means adding
`Resources/<language>.lproj/Localizable.strings` (same keys and format specifiers).
`LocalizationStore` watches for a locale change while the app runs and rebuilds the
UI; the diagnostics report includes `app_language=` / `system_language=`. Internal
log/diagnostic keys and values stay in English where they are meant for tooling;
the UI text around them is localized.

## Screen layout and pause behaviour

- The frame loop runs on the session's serial runtime queue. Pausing stops it
  (generation-guarded, so a frame already queued becomes a no-op) and stops the
  audio engine; the runtime handle is kept. Resuming starts a new loop and restarts
  the audio engine.
- The always-visible on-screen **Settings** button opens the in-game menu (it stays
  in place when Show virtual controls is off, and there is no floating pause
  fallback). The in-game menu keeps the same z-order above the picture, the controls
  and the HUD.
- Stage: stock mode lays the picture, controls, HUD and screen layouts out in the
  safe-area content box with the black background edge-to-edge; a skin's whole
  window stage (background, items, holes, screens, controls, gear, HUD, editor)
  fills the display. Landscape arrangements are centred both ways; portrait
  arrangements are centred horizontally and top-aligned (the portrait console stack
  starts at the top). The picture keeps the arrangement's aspect.
- The system status bar (clock, battery, signal) is hidden while a game is
  displayed.
- Paused wall time is excluded from frame statistics: the in-game menu, save-state
  operations, the software keyboard, scene transitions and backgrounding record
  when the pause starts and ends; the first frame after a resume rebases the
  start-to-start interval and restarts the 0.5 s FPS window instead of measuring
  the pause. The diagnostics header reports `frame_pause_count=`,
  `frame_pause_ms_total=` and `frame_pause_ms_last=`. The system Metal HUD's own
  first sample after a pause still includes the pause (MoltenVK measures
  present-to-present); that is outside the app's statistics.
- Reset releases the runtime and loads the same ROM again with the same per-ROM
  save-data directory; battery saves are kept.
- Exit releases the runtime and returns to the home page. The ROM file and save
  data stay in the app container.
- Losing scene activity without backgrounding (Control Center, the app switcher, an
  incoming call, a system alert) only pauses: the loop and the audio engine stop,
  and returning resumes the same session with its statistics preserved and the
  inactive time excluded. Backgrounding is handled by the background lifecycle
  below (the session is kept; it is not released).
- Fast-forward is a property of the frame loop, so pause, save states, reset and
  unload suspend it together with the loop; resuming continues at the setting's
  speed. The in-game menu's speed control applies on resume.
- A title that starts the 3DS software keyboard stops the game the same way: its
  request is published, the frame loop is stopped and the audio engine is shut down
  while the overlay is up. Answering resumes the loop and engine from the frame the
  title waited in; the overlay's text, limit, buttons and confirming rule all come
  from the applet request.

## Background lifecycle (0.1.4)

- A move to the background keeps the session. `scenePhase` drives it: `.inactive`
  pauses the frame loop (Control Center, the app switcher, an incoming call, a
  system alert), `.background` additionally clears input and takes the recovery
  snapshot, and `.active` resumes the same console with frame statistics preserved
  and paused time excluded. The home page is not shown; the runtime handle is not
  released on the way out.
- The audio engine stops with the loop and starts again on return. The in-game menu
  and software keyboard keep their own pause: a game backgrounded while the menu is
  open stays paused until Resume; a save-state operation that finishes while
  backgrounded leaves the loop to the return to the active scene.
- A load still running when the app backgrounds finishes in the background; its
  frame loop starts on the return to the foreground instead of running while the
  process is suspended.
- **Recovery snapshot.** iOS may jettison a backgrounded process under memory
  pressure. `ROMSession.suspendForBackground()` asks
  `SaveStateSupport.captureBackgroundSnapshot` to serialize the console into
  `Documents/states/<save namespace>/background.bin` and write
  `Documents/states/background.json` (title id, display name, namespace, timestamp,
  bytes); the write runs inside a UIKit background task. Capture is skipped when the
  process has less than 700 MiB of jetsam headroom, the disk has less than 1 GiB
  free, a save-state operation is running, or no game is loaded. After a cold
  launch the home page shows a "Game paused in the background" card: **Resume**
  starts the game and applies the snapshot once the runtime is loaded; **Discard**
  (or starting the game from its own card) removes the snapshot. The files are
  deleted as soon as the running session comes back to the foreground, so a
  snapshot can never replace newer progress; Unload and Reset delete them too.
- **Privacy cover.** While the scene is not active the game view draws an opaque
  "Paused" cover above the menu and the keyboard overlay, so the app switcher
  snapshot and the lock screen do not show the game.
- **Memory warnings.** `applicationDidReceiveMemoryWarning` is logged
  (`[3ds2apple] memory warning: ...`) and counted as `memory_warnings=` in the
  diagnostics. The runtime owns the large allocations, so the shell reports the
  warning rather than freeing memory; the same headroom rule guards the snapshot.

Device verification for this behaviour:

1. Load a game and let it run, then press Home (or switch to another app) and wait
   10 s; return: the game is still on its picture and keeps running, and the home
   page does not appear. Repeat with a 1-minute stay, a switch to another app, and
   after locking and unlocking the screen.
2. The device log shows `scene background: paused (frame loop and audio stopped,
   runtime kept)` on the way out and `scene active: frame loop resumed` on the way
   back; the diagnostics report `background_suspended=0` after the return and a
   `frame_pause_count=` / `frame_pause_ms_total=` increment for the stay.
3. Background the game, swipe the app away in the app switcher (an explicit kill),
   relaunch: the home page offers "Game paused in the background"; Resume continues
   that scene instead of a fresh boot. After a normal return to the foreground
   `Documents/states/background.json` is gone.
4. Open the app switcher while playing: its snapshot shows the "Paused" cover, not
   the game.

## Licence

3ds2apple, including this iOS shell, is licensed under **GPL-3.0-or-later** from
0.6.1 (the full text is the repository's `LICENSE`); releases 0.6.0 and earlier were
Apache-2.0, whose text is preserved at `licenses/Apache-2.0.txt`. The NWM_UDS layer
in the Zakuro runtime contains code translated/ported from the Azahar Emulator and
Citra Emulator Project under GPL-3.0-or-later; the upstream commit, ported files,
modification record, corresponding source and build instructions are in
`THIRD_PARTY_LICENSES.md` and `NOTICE`. The Azahar touch-overlay defaults and
vector-button components are recorded there too. Other third-party components keep
their own licences (see `THIRD_PARTY.md`, `NOTICE` and `licenses/`). The About page
links to the licence, the GPL compliance record, the third-party notices, the
project notices and the historical Apache-2.0 text.

## ROM handling

- Game data is the user's decrypted ROM. In the multi-game flow the desktop
  launcher pushes it into `Documents/Games/<TITLEID>/GameRom.cci` (or the file name
  declared in `GameInfo.json`); a self-contained single-game IPA from the launcher
  embeds it in the app bundle at `Roms/<TITLEID>.<cci|3ds|ncch|cxi>`, named by the
  catalog's `romFile`. The shell reads either in place and never copies or imports
  it; a catalog `romFile` that escapes the app bundle is rejected.
- The AOT code for each game is part of the signed app (`Frameworks/`), never in
  Documents: iOS will not `dlopen` an unsigned dylib copied there.
- An app updated from a previous self-contained build may still have its ROM inside
  the app bundle and keeps launching that way; an app updated from an older shell
  may still have its old cartridge under `Documents/roms/`, read only by the legacy
  statically linked single-game build.
- A self-contained single-game IPA is user data: it is roughly ROM + code in size,
  and it must never be uploaded or committed.
- The repository ships no ROMs, keys or game data. The app works only with decrypted
  dumps the user obtained from their own console.

## Save data

| Data | Where | Managed by |
|---|---|---|
| Battery saves | `Documents/data/<save namespace>/` | The game's own save menu writes them; the Save Manager lists, exports, imports and deletes them. |
| Instant save states | `Documents/states/<save namespace>/slot1.bin` … `slot3.bin` | Save State / Load State in the in-game menu (slot 1) and the Save Manager (all three slots). |
| Background recovery snapshot | `Documents/states/<save namespace>/background.bin`, named by `Documents/states/background.json` | Written when the app moves to the background and deleted when the session returns to the foreground or is unloaded; after a cold launch the home page offers Resume. |
| Deleted-game record | `Documents/Library/removedGames.json` | The Home page's delete action writes it; pushing the game's data again with the launcher clears it. |

The save namespace is the title ID by default; a launcher may set `saveNamespace`
in `GameInfo.json` (for example to share saves between two regional builds). The
folder is sanitized, so two games can never share a save-data directory unless the
launcher deliberately gives them the same namespace.

**Battery saves:**

- The Save Manager opens with a game picker listing every game in the library
  (including pushed games that were never started). It remembers the last game
  picked and, opened from the in-game menu, starts on the running game; "No game"
  empties the page and Restore default selects the running game or the first one.
  Battery saves can be managed while the game is not running.
- The page re-reads the selected game's files when it opens, whenever the library
  changes (a game deleted on the Home page disappears from the picker) and after
  every action. There is no refresh button: the app also rescans `Documents/Games`
  when it returns to the foreground.
- The Save Manager lists every file under the selected game's data directory with
  its size and modification date.
- **Export ZIP** packs those files into a ZIP archive and opens the share sheet, so
  a backup can go to Files, iCloud Drive or AirDrop; the per-file `…` menu also has
  an **Export** action for one file. Paths inside the archive are relative to the
  game's data directory.
- **Import** opens the Files picker for a ZIP archive or one save file and merges it
  back into the game's data directory. The archive may come from this app, a desktop
  tool, or from compressing the game's folder in the Files app: the folder wrapper
  is dropped, macOS metadata entries are skipped, and both stored and deflated
  entries are read.
- Import and delete are disabled while a game is running, because the runtime may
  keep save files open; the page says so. Files are replaced through a temporary
  file and a rename, so an interrupted import cannot leave a half-written save.

**Instant save states:**

- A slot is a snapshot of the whole console — CPU, kernel objects, services, GPU
  state and the memories — compressed by the runtime into one file of tens of MiB.
  The runtime's saved-state C ABI is a size → copy → load protocol; the app
  serializes on the runtime's serial queue with the frame loop and audio engine
  stopped, copies the blob and writes the file through a temporary file.
- Loading pauses the game, restores the console and drops buffered audio (the DSP
  state jumped back too). The last frame stays on screen until the restored console
  draws the next one, then the same session continues; the in-game menu closes and
  resumes after a successful load.
- The in-game menu's quick buttons use slot 1. The Save Manager page lists the
  selected game's three slots with size and date and offers Save / Load / Delete for
  each: Delete works without the game running, while Save and Load need that exact
  game running because the runtime serializes its live console.
- A save briefly holds the runtime's snapshot and the app's copy of it — about twice
  the compressed state, tens of MiB — and writes the app's copy straight from its
  buffer, so no third copy is made. A load memory-maps the slot file and lets the
  runtime check and unpack it.
- A short copy (the state changed size between the two ABI calls) is retried once
  with the reported length, and a failed write leaves the previous slot intact.
- Save states are device-local and are not exported by the Save Manager. The
  runtime checks the title, format version and console model when loading and
  refuses a state from another game or runtime version without touching the running
  console.

## Motion (three-axis Device motion; always on)

**0.7.0 (unreleased; A verification pending — no 0.7.0 A PASS claimed)** makes
motion **always enabled** with the **fixed 0.6.7 default configuration**
(CoreMotion raw three-axis Device motion: gravity + rotation rate, including
yaw; sensitivity 1.0 / tilt limit 45° / deadzone 3° / invert X/Y off — the raw
3-axis path does not use shaping anyway). The **Settings → Motion category and
page are removed** (no `settings-category-motion`, `motion-enable`,
`motion-source`, `motion-status`, `motion-tilt`, `motion-sensitivity`,
`motion-tilt-clamp`, `motion-deadzone`, `motion-invert-x/y` rows), and the
**two-axis touch-pad source is retired from the UI**: there is no touch-pad
selector and no `motion-pad` node in the game or Edit views (`MotionTiltPadView`,
the pad math, `MotionSource.touchPad`, the `ROMSession` pad methods and the old
0.6.5 pure-test vectors remain dormant; 3-axis logs/behaviour and Edit's 16
`control-edit-*` elements are unchanged). The old `UI.motion*` prefs are never
read again: `AppSettings` removes the seven `UI.motionEnabled`, `UI.motionSource`,
`UI.motionSensitivity`, `UI.motionTiltClamp`, `UI.motionDeadzone`,
`UI.motionInvertX` and `UI.motionInvertY` keys on load (idempotent; no other key
touched), so stale values (`motionEnabled=false`, `touchPad`, old shaping) cannot
affect behaviour and do not linger; Reset All Settings is unchanged. 0.6.6's raw
3-axis mapping, 0.6.7's stale-callback guards and the M-3A-strict stop/resume
window (menu/Edit/keyboard/privacy/background/Control Centre) still apply. **No
game with three-axis motion is verified on this build**, so validation covers
the sensor path (where physical tilting is possible), FFI/runtime host tests,
zeroing paths and logs/diagnostics — not in-game motion aiming.

- **No Settings → Motion page (0.7.0).** The Motion category was removed from
  Settings (the main page has the eleven categories listed under Settings
  screens); motion has no user-facing switch, source selector, sliders, invert
  rows or status/tilt rows. The fixed configuration is `enabled=true`,
  `source=coreMotion`, `sensitivity=1.0`, `tiltClampDegrees=45`,
  `deadzoneDegrees=3`, `invertX=false`, `invertY=false`; the older `UI.motion*`
  keys are ignored and removed on load (above). The 0.6.5/0.6.6 settings-page
  copy and its L10n keys were deleted from both tables.
- **Device motion (raw 3-axis)**: `CMMotionManager` deviceMotion at 60 Hz; each
  sample reads `deviceMotion.gravity` (g) and `deviceMotion.rotationRate`
  (rad/s; converted to °/s). Attitude and quaternion are never read, stored,
  logged or exported. Device → screen/player frame **S** (+X screen right, +Y
  screen up, +Z out of the screen; upright still = gravity `(0,−1,0)`, rate 0;
  yaw = `rate_y`, right-hand about +Y) using the interface orientation
  (face-up/down keeps the last; portrait before the first sample):
  - gravity: portrait `(g.x, g.y, g.z)`; home button on the right
    `(−g.y, g.x, g.z)`; home button on the left `(g.y, −g.x, g.z)`;
  - rotation rate: same rotation (portrait `(rx, ry, rz)`; home-right
    `(−ry, rx, rz)`; home-left `(ry, −rx, rz)`), then rad/s → °/s.
  3-axis is **raw**: sensitivity, tilt limit, deadzone and invert X/Y do **not**
  apply (they only shape the Touch pad's 2-axis pipeline). Non-finite components
  become 0; the app mirrors the FFI limits (±4 g, ±2000 °/s) so the log,
  diagnostics and FFI see the same clamped values. `zk_set_motion(system, gx,
  gy, gz, rx, ry, rz)` carries the S values on the runtime serial queue before
  `zk_set_cstick`/`zk_set_input`; the runtime maps S to the 3DS HID body axes
  (`g_hid = [−gx, gz, gy]`, `r_hid = [−rx, rz, ry]`), so upright `(0,−1,0)` is
  HID accel `(0,0,−512)`, right tilt 30° gives accel `(−256,0,−443)`, flat
  screen-up `(0,0,−1)` gives `(0,−512,0)` (the 0.6.5 tilt-0 pose), and yaw +90
  °/s gives HID gyro `(0,0,+1294)`. Physical directions in S: right tilt →
  `gx>0`, right-roll rate → `rz<0`; left tilt → `gx<0`, left-roll → `rz>0`;
  lean forward (top edge toward the player) → `gz>0, rx>0`; lean back → `gz<0,
  rx<0`; yaw right → `ry>0`, yaw left → `ry<0`; flat screen up → `(0,0,−1)`;
  screen down → `(0,0,+1)`. On the home-left landscape mapping a physical right
  yaw is device `rx=−90 °/s` → S `ry=+90`; home-right is device `rx=+90` → S
  `ry=+90`.
- **When motion runs and what the frame loop pushes**: motion is always enabled
  in 0.7.0 (no switch or pref gates it); it samples only while a game is loaded
  and running, the app is active, and no in-game menu (including the 0.3 s
  before its pause lands), control editor, settings or confirmation sheet, 3DS
  software keyboard, privacy cover or background state holds the screen.
  - Active frames push the raw 3-axis slot `zk_set_motion`; frames that still
    pump `zk_set_input` while sampling is suppressed (menu animation,
    keyboard/editor/privacy/background paths) push the explicit upright
    fail-safe `(0,−1,0, 0,0,0)` (HID accel `(0,0,−512)`), never a stale sample.
    Stopping, pausing, `no-data` and `unavailable` clear the values and queue an
    explicit clear on the runtime queue (`zk_set_motion(0,−1,0,0,0,0)`); the
    retired touch-pad `zk_set_tilt` paths are dormant and not reached in 0.7.0.
    The FFI slot is consume-once and `zk_set_input` consumes it each frame.
  - `NSMotionUsageDescription` (en/zh) says the device's motion sensors are used
    while a game runs to simulate tilting and turning the console (three-axis:
    gravity and rotation rate, including yaw); only derived tilt/gravity/rate
    summaries are logged locally and the raw sensor stream is never recorded or
    uploaded; no location is requested. On iOS 16 `CMMotionManager` deviceMotion
    may not show a system permission prompt; if access is denied or no sample
    arrives within 1.5 s the diagnostics status reports `no-data`
    (`state=no-data` in the log; the old settings-page label is gone), the slot
    stays upright/zero and the source is **not** switched (there is no Touch pad
    fallback in 0.7.0). `isDeviceMotionAvailable == false` (simulator) reports
    `unavailable` in logs/diagnostics. Because raw samples
    resume directly and there is no baseline, pausing, resuming and orientation
    changes do not "recenter" and never inject a jump; the physical direction
    table is a manual A-device QA item, not verified in-game motion.
- **Touch pad (retired from the UI in 0.7.0).** The app-only 96 pt touch tilt
  pad is no longer shown: `GameView` has no `showsMotionPad`/`MotionTiltPadView`
  and there is no `motion-pad` accessibility node in gameplay or Edit (Edit
  keeps its 16 `control-edit-*` elements). `MotionTiltPadView.swift`, the 0.6.5
  pad math/geometry, `MotionSource.touchPad`, the `ROMSession` pad methods and
  the old pure-test vectors remain dormant only; no settings or UI entry can
  select it. The 0.6.6 `motion-pad` accessibility fix and 0.6.5 pad behaviour
  remain in the historical A evidence (verification-0.6.6 QA) but no longer
  describe current UI.
- **Logs and diagnostics** (derived values only; the raw sensor stream —
  attitude, quaternion, per-frame samples — is never logged or exported; nothing
  is uploaded):
  - 0.7.0 is Device motion only: state changes log `[3ds2apple] motion:
    source=coreMotion state=waiting|active|no-data|unavailable` (no sensor
    values; `off` no longer exists because there is no disabled path); while
    active at most one line per second: `[3ds2apple] motion:
    source=coreMotion state=active mode=3axis gx=+0.000 gy=-1.000 gz=+0.000
    rx=+0.0 ry=+0.0 rz=+0.0` (S frame, gravity in g 3 decimals, rate in °/s 1
    decimal, `ry` = yaw rate; signed), and one line on start/orientation change:
    `motion: orientation=portrait|landscapeHomeRight|landscapeHomeLeft (3-axis
    mapping)` (never "auto-recentered"; 3-axis does not recenter). The active
    line stops once sampling stops. **0.6.7 fix (unreleased; A-verified on
    diag #2, 2026-12-29):** `CoreMotionTiltSource` accepts samples only while `waiting`/
    `active`, so a callback already queued on the main queue when sampling stops
    cannot revive the source or forward a stale sample; `ROMSession` also ignores
    an `active` state change while `motionShouldRun` is false and logs the 1/s
    summary only while motion is allowed and the runtime status is active. A
    pause (menu/Edit/keyboard/privacy/background/Control Centre) therefore logs
    `state=waiting` and no `state=active` or `mode=3axis` line, and resume logs
    fresh raw data. The 0.6.6 transient (`state=active` without a data line) had
    a waiting→active switch 24–45 ms after the pause while the line stayed
    active for 177 ms (menu) / 250 ms (Edit) / 760 ms (background) in the QA
    logs; the zero-value data lines on the keyboard/scene-inactive paths were a
    static-analysis finding, not observed on 0.6.6. Both are removed in code;
    judge 0.6.7 with the strict window: no `state=active` and no `mode=3axis`
    between pause and resume. **M-3A-STATE diag #1 finding / diag #2 fix
    (2026-12-29; diag #2 A-verified: strict 48/48 PASS — see verification-0.6.7/):** the first 0.6.7
    suffix build (`0409d4f0…`) could stay at `state=waiting` after
    Home→foreground or Control Centre open/close (no `state=active` or
    `mode=3axis` for ≥7 s) until the in-game menu was opened and closed.
    `GameView` recomputed the motion suppression from the environment
    `scenePhase` inside `.onChange(of: scenePhase)`, which can still read the
    previous phase, so `motionSuppressed` stayed true; and `updateMotionRuntime`
    did not reconcile an already-running source whose `active` transition had
    been ignored. diag #2 passes the new scene phase and the menu/editor/sheet/
    confirmation/loaded values explicitly to the suppression calculation and
    makes `updateMotionRuntime` adopt a live `active` CoreMotion state (restart
    the 1 Hz summary + active status) when motion is allowed again. The stop
    window still logs `waiting` with no `active` or `mode=3axis` line; the
    privacy cover still follows `scenePhase != .active`.
  - `DiagnosticsReport` keeps the same 13 `motion_*` fields and formats
    (`motion_enabled=`, `motion_source=`, `motion_status=`, `motion_active=`,
    `motion_tilt_x_deg=`, `motion_tilt_y_deg=`, `motion_mode=`,
    `motion_gravity_x/y/z=`, `motion_rate_x/y/z_dps=`). 0.7.0 fixes
    `motion_enabled=1`, `motion_source=coreMotion`, `motion_mode=3axis`,
    `motion_tilt_x/y_deg=+0.0` and gravity/rate `0.000`/`0.0` while unsampled.
    The export entry lives in Settings → Debug, and opening Settings pauses
    play (motion sampling stops), so an exported report always carries the
    unsampled/zero values: `motion_enabled=1`, `motion_source=coreMotion`,
    `motion_status=waiting` (or `no-data`/`unavailable` after a sensor failure;
    `off` no longer appears), `motion_active=0`, `motion_mode=3axis`,
    `motion_tilt_x_deg=+0.0`/`motion_tilt_y_deg=+0.0` and
    `motion_gravity_x/y/z=0.000` / `motion_rate_x/y/z_dps=0.0`; it does not
    contain live motion samples. Live active values are the AppLog lines
    (`mode=3axis gx=… gy=… gz=… rx=… ry=… rz=…`). The report never contains raw
    sensor streams, attitude or quaternions.

## Cheats (in-game editor + import)

The in-game **Cheats** page manages the running title's user-supplied cheat file
`Documents/Cheats/<TITLEID>.txt` (the launcher archives it as `cheats/<TITLEID> -
<English>/<TITLEID>.txt`). The app ships no cheats and downloads none; only the
Citra/Azahar Gateway-compatible text format is read, and everything stays local.

- **Format** (matches the runtime parser and the launcher): `[name]` headers,
  optional `*citra_enabled` (enabled; may repeat, written once), `*note` lines,
  and code/invalid lines; a line is code only when it is exactly 17 ASCII
  characters: 8 hex digits, any single separator (written as a single space),
  8 hex digits. Other non-empty lines are kept and written back but not run
  (`invalidLines`); `//` and `#` are not comments. Notes are collected in order
  and written before the code lines. Entries with no kept line are dropped; empty
  files are valid; `[name` without `]` drops its last character and is written
  back with `]`; a leading UTF-8 BOM and NUL bytes are removed; CRLF/CR become
  LF; the canonical write is `[name]`, optional `*citra_enabled`, notes, kept
  lines, then one blank line per entry (LF; no BOM/NUL). Limits: file ≤ 256 KiB
  (262,144 bytes), ≤ 128 cheats, ≤ 1024 non-note lines per cheat (invalid lines
  count); writes/imports past a limit are refused with the counts named.
  `zk_cheats_json` reports `lines` = runnable code lines and `invalidLines` =
  kept non-runnable lines; the page and files show both.
- **Page** (`menu-cheats`, `menu-cheats-status`): title + summary
  `N cheats · M on` and, when present, `· K lines not run`; `menu-cheats-error`
  for read/write errors; empty states for no file / `No cheats yet.` / entries
  with `These entries have no runnable code lines.`. **0.6.7 (unreleased):**
  the `Add cheat` (`menu-cheats-add`) and `Import cheat file`
  (`menu-cheats-import`) action card is pinned above the scrolling list, so both
  stay visible at every scroll position (the 30-entry sample previously put them
  ~1,600 pt below the fold); the summary, error, empty state, rows and the
  no-runnable note scroll underneath. Each row has an enable Toggle, the name
  and an `N lines` / `K lines not run` / `No runnable lines` subtitle; tapping
  the row or its pencil opens the editor. **Accessibility (0.6.7, unreleased;
  A XML re-check pending):** the row container carries no identifier (the 0.6.6
  container ID `menu-cheat-<i>` overrode its children and is retired); the row
  button is `menu-cheat-row-<i>` (label `<name>, <subtitle>`), the pencil is
  `menu-cheat-edit-<i>` (label `Edit cheat, <name>` / `编辑金手指，<name>`), and
  the enable Switch is `menu-cheat-toggle-<i>` (label `<name>`). The menu header
  buttons expose `menu-back`, `menu-exit`, `menu-reset` and `menu-resume` (the
  overlay container ID `in-game-menu-overlay` was removed). If a child ID is
  still overridden on device, the fallback is separate sibling elements or a
  UIKit accessibility wrapper (verify on A). Toggling saves through the runtime
  at once (`zk_cheats_set_enabled`) and takes effect on the next player-cheat
  tick (below). `Add cheat` opens a blank editor; `Import cheat file` picks a
  user file (UTF-8 and within the limits) and asks `Replace the existing cheat
  file for this title?` when a non-empty file is already loaded; the import is
  written in canonical form and the runtime reloads it (invalid lines are kept
  and counted; an empty file is allowed). External/devpush edits to the title's
  file are picked up when the page opens.
- **Editor** (`New cheat` / `Edit cheat`; fields `cheat-editor-name`,
  `cheat-editor-notes`, `cheat-editor-code`; buttons `cheat-editor-save`,
  `cheat-editor-delete`, `cheat-editor-cancel`; pinned `cheat-editor-error`
  banner / inline `cheat-editor-warning`): Name is required (trimmed, non-empty; an imported
  empty-name `[]` entry can be enabled/deleted and must be named before saving);
  code needs at least one non-empty line; notes are optional, one per line (an
  empty line writes `*`); a note line that is exactly `citra_enabled` is refused
  because it would become the enable marker (a leading space is a safe note;
  typing `*citra_enabled` is written `**citra_enabled` and stays a note). Invalid
  code lines are kept and listed with their line numbers plus `expected 8 hex +
  space + 8 hex`; Save asks `N line(s) are not valid and will not run. Save
  anyway?` (`Save anyway` / `Cancel`). Limits block saving with the counts.
  Validation and write errors (required name/code, reserved note, limits)
  appear in a pinned banner between the navigation bar and the form
  (`cheat-editor-error`, the single error element), so a blocked Save is visible
  above the landscape keyboard without scrolling; a new error is announced to
  VoiceOver. The invalid-line warning stays under the Code field (it only
  appears once the code field actually contains a non-empty line). The form
  dismisses the keyboard interactively (`.scrollDismissesKeyboard(.interactively)`);
  a blocked Save writes nothing, opens no alert and keeps the editor dirty. The
  message is recomputed as the draft changes and disappears once the blocking
  problem is fixed (a write/delete error clears on the next draft change).
  (0.6.7, unreleased; pinned error banner verified on A diag #2 (0.94 s ≤ 1 s;
  see verification-0.6.7/) — the 0.6.6 limitation where the inline error sat
  under the keyboard is removed.)
  Delete (`cheat-editor-delete`, edit only) asks `Delete “<name>”?` (`Delete` /
  `Cancel`), writes the remaining entries and reloads the runtime; deleting the
  last entry writes a **0-byte file** (the file is kept, not deleted), so the
  page shows `No cheats yet.`. Leaving with unsaved edits (Cancel; the sheet's
  swipe is disabled while dirty) asks `Save changes to “<name>”?` with **Save /
  Discard / Cancel** (default Cancel): Save runs the same validation/
  confirmations and only closes on success, Discard drops the edits, Cancel
  stays. Because the editor is a modal sheet, switching rows, Add, Import, the
  enable toggle and closing the menu cannot silently overwrite pending edits;
  the app is never auto-saved when backgrounded, so unsaved edits are lost if
  the app is killed. Errors from reading/writing/reloading show in the editor
  or on the page.
- **Saving, reload and cadence**: Add/Edit/Delete/Import write the canonical file
  atomically and then reload the runtime (`zk_cheats_load`), so the list, file,
  JSON counts and running game stay in step and indices follow file order;
  toggling writes back through `zk_cheats_save`. Player cheats run on the
  runtime's **50,000,000-tick cadence** (~5.36 Hz, within about 0.2 s; aligned
  with Azahar's `run_interval_ticks`), while built-in enhancements (e.g. 60 FPS)
  still run every frame; a toggle or saved edit takes effect on the next cheat
  tick (QA waits ≥0.25 s before checking a game effect). Nothing is bundled,
  downloaded or uploaded; save data should be backed up before using codes.

## Amiibo

The in-game menu's **Amiibo** page manages the tag the running title sees: the
runtime's NFC service (the amiibo patch) does the tag work and the app owns the
files.

- **Folder and list.** `Documents/Amiibo` holds the dumps; the page lists every
  top-level `.bin` sorted by name (the Files app shows the same folder under
  On My iPhone → 3ds2apple → Documents/Amiibo). A dump is 540 bytes: a full
  decrypted amiitool -d plaintext, a wumiibo identity-only dump, or an encrypted
  retail dump. Tapping a row loads that dump into the running runtime; the loaded
  row shows a checkmark. Several dumps can stay in the folder and be switched by
  tapping; the runtime keeps one active tag.
- **Load** (`amiibo-load`) opens the Files picker and copies a picked `.bin` into the folder
  (sanitized name; an existing same-name file is replaced). It does not apply the
  tag; the list row does.
- **User-supplied NFC keys (0.6.5).** `Documents/Amiibo/Keys/key_retail.bin` is a
  user-supplied 160-byte amiitool retail key file (two 80-byte blocks). The app
  never bundles, downloads, generates, logs or uploads keys and never reads
  other key files (`keys.bin`, `key_retail_cmd.bin`): the user imports the file
  with the Amiibo page's **Import keys** (`amiibo-keys-import`) picker or drops
  it into `Documents/Amiibo/Keys/` and reopens the page. Import stages the file
  in `Keys/`, lets the runtime validate it (`zk_amiibo_set_keys_path`), and only
  then installs it as `key_retail.bin`; a bad file never replaces a good one and
  leaves the previous keys and tag unchanged. The **Amiibo keys** card
  (`amiibo-keys-status`, with `amiibo-keys-error` for the runtime's last key
  error) shows loaded/none; **Remove keys** (`amiibo-keys-remove`) confirms,
  clears the runtime keys (`zk_amiibo_clear_keys`) and deletes the managed key
  file. A `key_retail.bin` placed through the Files app is loaded when the page
  opens while no keys are loaded; a key file is never reloaded over already
  loaded keys on page open (use **Replace keys**; replacing or removing keys
  reloads the loaded encrypted tag and discards changes that were not written
  back yet).
- **Remove amiibo** (`amiibo-remove`) unloads the active tag from the runtime and forgets the
  selection; the dump and its backup stay on disk (delete files from the Files app
  or with the launcher). The next launch does not auto-apply the unloaded dump
  (`UI.amiiboSelectionCleared`); another dump can be loaded with a tap. A fresh or
  older install with no remembered dump still auto-applies the first 540-byte
  dump until a tag is loaded or unloaded once.
- **Backups and Restore backup.** Before the runtime can write a tag back to its
  dump (on the first load, including an auto-load at launch), the app copies the
  working file to `Documents/Amiibo/Backups/<name>.bin`; an existing backup is
  never overwritten. Re-importing a file with the same name refreshes its backup
  to the new bytes. If the backup cannot be created the tag is not loaded (the
  error is shown), so the original is never modified without a pre-write copy.
  When the loaded dump has a backup the page shows **Restore backup** (`amiibo-restore`): it asks for
  confirmation, replaces the working dump with the backup (atomic) and reloads it
  with `zk_set_amiibo_path`; the backup stays for another restore.
- **Format amiibo** (`amiibo-format`). For a writable tag the page offers **Format** (confirmation
  required): it asks the runtime to clear the tag's application area and
  owner/name settings and write the cleared 540-byte dump back
  (`zk_amiibo_format`). The row is hidden for a read-only tag.
- **Info and write state.** The runtime parses the dump and exposes a status
  snapshot (`zk_amiibo_status()`); the page shows **Name** (`amiibo-info-name`),
  **UID** (`amiibo-info-uid`) and **Writes** (`amiibo-info-writes`) from it. If the
  runtime reports that the last write-back failed, the page shows
  `amiibo-write-error`: `The last write was not saved: …` with the runtime's
  reason; the in-memory tag
  change stays for the session and the game received the NFC failure code. The
  diagnostics report records `amiibo=`, `amiibo_read_only=`, `amiibo_status=`,
  `amiibo_keys=` (loaded key file name or none) and `amiibo_encrypted_rw=`; the
  raw status JSON also carries `keys_loaded`/`encrypted_rw`/`keys_error` (never
  key bytes), including with no tag loaded.
- **Write-back, keys and read-only encrypted dumps.** When a title flushes the
  tag (UpdateStoredAmiiboData / nfc:m writes, including app-area, register info
  and Format), the runtime writes the 540-byte dump atomically back to the loaded
  `.bin` (a plain dump stays plain). A retail encrypted dump with **user-supplied
  keys** that pass the runtime's HMAC check loads as `retail-encrypted`
  (read-only false): the runtime decrypts it in memory and re-encrypts the
  540 bytes on every write-back, so the on-disk file stays encrypted; backups are
  copies of the encrypted bytes and Restore backup replaces the working file then
  reloads it (file-level). A wrong key or corrupted dump fails the load with the
  runtime's `HMAC check failed` error (shown in `amiibo-error`/`amiibo-keys-error`)
  and keeps the previous tag and file — there is no silent read-only fallback for
  a dump the user explicitly selected. **Without keys** (or after Remove keys) the
  same encrypted retail dump uses the 0.6.4 generic read-only fallback
  (`retail-read-only`): the title sees the character, game writes apply in memory
  for the session only and are not saved, the file is unchanged, Format is hidden
  and the page shows the read-only note (`amiibo-read-only`); Restore backup stays
  available as a file-level restore. The app never parses or displays key bytes;
  crypto (AES-128-CTR tag data, HMAC-SHA256 tag/data signatures and key
  derivation) is the runtime's own independent implementation, and key
  validation/status comes from the runtime (`zk_amiibo_status()`).
- **Errors.** Unreadable or wrong-size files, invalid dumps, a missing or
  wrong-size backup, backup/restore failures and runtime refusals are shown in
  `amiibo-error` (the runtime's `zk_last_error()` text is passed through); they
  never replace the previously loaded tag. Key-file problems (unreadable/empty/
  wrong-size or bad-format key, wrong key for a dump) are shown in `amiibo-error`
  and `amiibo-keys-error`; a failed import keeps the old key file and runtime
  keys. `AmiiboTests` covers the backup/restore/import/list/status parser and the
  key store/stage/install/remove on the host; the runtime's NFC/Flush/crypto
  behaviour is covered by its own host tests and QA device runs.
## Known limitations

- **Graphics and presentation.** The 3D can be drawn on the GPU through MoltenVK
  (the launcher's shell template embeds it); otherwise it is Zakuro's software
  PICA200 renderer. A device build that feels slow is almost always missing the
  framework: the log says `PERFORMANCE WARNING ... draws in software`, and the
  diagnostics report records `display=CGImage readback` and `renderer_software=1`.
  3D stereo and frame
  interpolation exist in the presenter but are not exposed by the app UI. The
  readback fallback (no MoltenVK / no Vulkan device) shows every layout and
  rotation but copies both screens to the CPU each frame and is slower; its stretch
  handling is approximate compared with the presenter.
- **AOT-only.** A game runs only when this build has its AOT code — normally
  `Frameworks/GamePack-<TITLEID>.dylib` listed in the bundle `GameCatalog.json` —
  and its game data (pushed, or the bundled ROM of a self-contained single-game
  IPA) has passed validation. An app updated from an older build may still use a
  bundled ROM or a statically linked `libgame.a` from an older shell. There is no
  interpreter fallback.
- **Adding games rebuilds the shell.** The AOT pack must be signed inside the IPA;
  only the (large) game data is pushed afterwards and kept across later updates, so
  adding a second game does not need the first game's data re-pushed. A catalog game
  shows **Data missing** until the launcher's data push finishes; `GameInfo.json` is
  written last, so a half-finished push is never treated as a game.
- **Single-game IPA.** A self-contained single-game IPA carries one game's data
  inside the signed app instead of Documents: roughly ROM + code in size, user data
  that must never be uploaded or committed; changing embedded data means exporting
  and installing a new IPA. It also changes navigation: the launcher names the app
  after the game, there is no home page or library (the single-game launch screen
  starts the game or shows the data error with **Try again**), and the in-game menu
  has no Close game or Per-Application Settings row.
- **Validation cost.** The first scan after a large push reads the game data once to
  verify the SHA-256 the launcher recorded. That check runs in the background and
  the card shows **Checking** until it finishes; a push without recorded hashes
  skips the check. A size or hash mismatch blocks launch with an error card.
- **Renderer switches and resolution.** The six renderer optimisations in
  Settings → Graphics are experimental A/B switches: all off by default, read once
  per launch and GPU path only. A title may draw differently with one enabled; turn
  them off one by one to find the cause. GPU vertex shading defaults on and precise
  shading off, both requiring restart. Internal resolution is Auto/Native/2×–8×
  (8× is the product cap; 9×/10× migrate to 8×); the row says **Applies while
  paused**. Legacy screen-aspect keys have no Settings row.
- **Cheats.** User-supplied Citra/Azahar Gateway-compatible text files in
  `Documents/Cheats/` plus the 0.6.6 in-game Add/Edit/Delete/Save editor and
  import (see Cheats above). The app ships no database, downloads none and
  bundles none; codes that rewrite the game's code can slow an AOT build down or
  need to be turned off, and saves should be backed up before codes are used.
  Invalid lines are kept and written back but not run; limits are 256 KiB / 128
  cheats / 1024 non-note lines per cheat. Player cheats run on the runtime's
  50M-tick cadence (~5.36 Hz) rather than every frame, while built-in
  enhancements stay per frame. Game effects are not guaranteed or verified on
  this build for every title: validation covers format, editor/import, file and
  runtime reload, JSON counts and the shared `CheatTests`/launcher/core fixtures;
  any in-game effect depends on the title and the user's codes (QA records only
  what it measures on a sample; no "all cheats work" claim). The in-game editor
  and a later launcher import/replace write the same title file, so one
  overwrites the other; launcher import/replace covers only the file, per-entry
  editing is in the game. Unsaved edits in the editor are not auto-saved when the
  app is backgrounded/killed.
- **Mapping vs layout.** Physical-controller button mapping, hotkeys and Combo
  Button are available on the Gamepad page; on-screen control positions, visibility
  and size/opacity are editable, but an on-screen button's 3DS identity is fixed.
  Save states are not interchangeable between games or runtime versions, and only
  battery saves are exported and imported; instant states stay in the app container.
- **Screen layouts (Azahar alignment).** Current presets follow Azahar's Android
  defaults with these deliberate differences/limits: no **Screen Gap** setting (all
  formulas use gap 0, the Azahar default; a 0–480 slider would also need presenter
  changes); **floating-point** proportions vs Azahar's integer `u32` geometry (≤1 px:
  Large p=2.25 542.22×240 vs 542×240; swapped Large 497.78×240 vs 497×240; Hybrid
  577.78×240 vs 577×240; small screen 142.22×106.67 vs 142×106); **portrait Cycle**
  keeps all three choices Default → Original → Custom (Azahar's portrait cycle array
  lists only Default and Custom, which reads as an upstream oversight); the
  **custom numeric/drag editor** is unchanged (iOS normalised fractions, not
  Azahar's pixel/% editor) and its percentages are documented as applying from the
  next game load — opening the numeric page switches to Custom for Large and
  swapped presets too, except while a skin pins the layout; **Aspect Ratio** options
  from Azahar are not added (fixed fit; the separate Graphics → Display Integer
  scaling switch is unchanged). **Hybrid + global Swap** uses Azahar's 497.78×240
  three-slot form (left large lower 320×240, right upper/lower slots, 498×240
  drawable), with touch only on the left large 320×240 and the sidebar swap
  orthogonal to the right column. The new swapped geometry for
  Large/Side/Original/Portrait changes how global Swap behaves compared with
  pre-0.6.3 (it now changes the arrangement, not only the pictures in fixed slots);
  per-game Swap overrides follow the same Azahar geometry. Small screen position and
  Large screen proportion apply only to Large; sidebar swap only to landscape
  Hybrid without a skin; a skin pins the preset/proportion/swap. Extreme Above/Below
  combinations (for example p < 1.25 with Swap) are covered by geometry tests and
  remain for device visual checks. The Azahar-derived control table can overlap the
  Hybrid/Large sidebar area (see Default control layout), can make
  Start/Select/Settings touch on old 16:9 content boxes and can graze the D-pad;
  Edit layout can move them. Custom defaults were measured on a 20:9 reference
  screen, so other shapes can show letterboxing inside a custom rectangle. A device
  with no presenter falls back to readback.
- **Skins.** (1) Whole-window skin vs stock content box: a custom control profile
  edited in one mode is reinterpreted in the other mode's runtime container
  (≈ notch inset/scale difference); within one mode preview == Done == re-entry.
  (2) Dragging a Quick button in a skin detaches its anchor. While Show virtual
  controls is on, the app draws its Quick buttons at their custom positions and the
  skin's SAVE/LOAD chips stay suppressed (no duplicate); the skin's chips reappear
  only when the controls are hidden and the Quick button has no margin anchor (an
  undragged Quick keeps its anchor and suppresses them). (3) With the full-window
  skin, the physical
  sensor area is not tappable; only the skin's declared hit frames/touch viewport are
  interactive. (4) On the readback fallback the decoded CoreImage skin filters still
  apply in full. The GPU presenter applies the eight supported colour filters and
  skips unsupported names with an import warning (`ignoredFilters`); long chains
  are capped at 12 per screen. No shipped skin uses filters. (5) The
  Built-in preview reflects the current Azahar-aligned built-in layout settings
  (Large proportion/position/Swap, alignment, etc.); it is not a live game frame.
  (6) `clearingMarginAnchors()` is retained for legacy profiles; the old unlinked
  `ControlLayoutEditorView` still previews in the content box. (7) If a skin
  declares its own Home item, the app Settings gear sits at the same HOME slot on
  top of it; visual dedupe is future work. (8) Old installs already auto-hidden
  before the persisted flag existed need one manual enable. (9) ManicEMU free scaling
  / screen flipping are not part of the public schema and are not imported; the
  skins' volume keys are not implemented. No skins are bundled or downloaded.
- **Local Play.** Experimental, foreground-only and dependent on devices being able
  to reach each other; not every game supports it. Rooms hold up to 8 including the
  host; discovery and the plain-TCP room are local-network only. The 0.6.3
  local-writeback change is covered by offline UDS tests and by real-device checks
  (host-alone baseline, two-device join/hall in both host directions, and guest
  Disconnect → Deauth → reconnect). Local Play has no dedicated diagnostics export;
  its log lines are part of the app log and the Settings → Debug export.
- **Camera.** An iPhone captures from one physical camera at a time: when the inner
  and an outer camera both use the live Camera source, the back camera wins and the
  inner one stays black. Live frames are throttled to about 12 fps and stop when the
  game is released or the app backgrounds. Picture-based cameras apply from the next
  game load. Nothing is uploaded.
- **Amiibo.** The app bundles no NFC keys, tags or crypto; it only manages the
  user's own dumps and the user's own key file (`Documents/Amiibo/Keys/
  key_retail.bin`, 160-byte amiitool format; never downloaded, logged or
  uploaded). With valid user-supplied keys, an encrypted retail dump reads and
  writes in full and write-back keeps it encrypted; without keys it stays in the
  generic read-only fallback (character visible; writes memory-only; file
  unchanged; Format hidden). A wrong key or corrupted dump fails with the
  runtime's error and keeps the previous tag; it is not silently downgraded.
  Retail keys are not bundled and no key source is provided. A wumiibo
  identity-only dump has no stored settings or app data: the runtime generates a
  random UID and leaves appdata/settings empty for a title to set up. One tag is
  active at a time (several dumps can stay in `Documents/Amiibo` and be switched);
  write-back is atomic to the loaded `.bin`, a backup is created on first load,
  and a re-import refreshes it.
- **Motion (three-axis Device motion; always on).** 0.7.0 fixes motion on with
  the 0.6.7 default configuration and removes the Settings → Motion page; the
  two-axis touch pad is retired from the UI (dormant internals/tests only, no
  `motion-pad` node), and the legacy `UI.motion*` prefs are ignored and removed
  on load. Device motion is raw three-axis: gravity + rotation rate including
  yaw, with no app-side sensitivity/clamp/deadzone/invert/recenter shaping (only
  the FFI limits ±4 g / ±2000 °/s and non-finite→0). **No game with three-axis
  motion is verified on this build**, so validation covers the sensor path
  (where physical tilting is possible), FFI/runtime host tests, zeroing paths
  and logs/diagnostics — not in-game motion aiming; there is no yaw integration
  or magnetometer/heading state in the runtime (a title integrates rate itself),
  and Zakuro's 60 Hz motion write cadence is not aligned to Azahar's 104/101 Hz
  scheduling. Physical tilt/yaw directions on the A device are a manual QA item;
  if they cannot be measured they are recorded as not measured rather than PASS.
  CoreMotion device motion may not show a system permission prompt on iOS 16; if
  access is denied or no data arrives within 1.5 s, the slot stays upright/zero
  and the status reports `no-data` (there is no Touch pad fallback in 0.7.0).
  Device motion is unavailable on the Simulator; battery/thermal impact of 60 Hz
  sampling in real titles has not been quantified. 0.6.5's Recenter row and
  auto-recenter were removed with the 2-axis CoreMotion source (raw 3-axis has no
  baseline). The 0.6.6 `motion-pad` accessibility fix and 0.6.5 pad behaviour
  remain in the historical A evidence; the pad is retired from the UI in 0.7.0.
  **0.6.7 fix (A-verified on diag #2, 2026-12-29):** stale CoreMotion callbacks
  and an `active` state while motion should not run are ignored (see Motion
  logs), so a pause logs `state=waiting` without a transient `state=active` or
  zero data line. **0.7.0 A verification is pending (no 0.7.0 A PASS claimed):**
  the always-on/fixed-config/no-Motion-page/motion-pad-removal/legacy-key
  cleanup and the 0.6.7 stop/resume strictness still need A (and VM)
  verification.
- **Localization and platform.** Only English and Simplified Chinese are included;
  Traditional Chinese and other languages use English. iOS 16+ only; the app is not
  distributed through the App Store; a free Apple ID signature expires (about 7
  days) and is renewed by re-deploying / Refresh signing.
- **First-use hitches.** A pipeline first used during play compiles on a worker
  thread and draws through the generic fallback meanwhile, so a title can hitch
  briefly on first use; the pipeline cache (saved every ~5 s and on clean exit) warms
  later loads. Shader AOT is out of scope. Fast-forward mutes game audio while
  active; the automatic fallback gives up extra frames when a scene is too slow and
  cannot make a game that already runs below 20 fps faster.
- **System Metal HUD.** Off by default; only works when the build enables it
  (`MetalHudEnabled`), the screens use the presented `CAMetalLayer` path (not a
  software/readback load), and the preference is on. The Settings row explains the
  exact reason when the switch cannot work; diagnostics record it.
- **Edit layout / accessibility.** Edits are kept in a draft until Done: Done saves
  Custom and resumes, Cancel discards the whole draft and resumes without saving
  (there is no per-drag undo and no confirmation is asked), Reset asks for
  confirmation and restores defaults, and leaving edit mode ends the override.
  While the in-game menu (or another paused surface) is up, the game controls and
  the Settings gear are hidden from accessibility; closing the menu restores them.
  Gamepad compatibility varies by controller; wired-controller coverage is limited
  by available hardware. iPad layout/geometry paths are covered by tests; dedicated
  real-device iPad verification remains limited.
- **0.6.6 verification scope; 0.6.7 fix-only state.** 0.6.6 was verified A-only
  (iPhone10,3 / iOS 16.7.16): motion-pad identifier and pad behaviour (14/14),
  diagnostics export (3/3; exported motion fields are the unsampled/zero state
  because export is reached through Settings, which pauses play — live values are
  the AppLog lines, M-A10), picker (9/9), cheats user-sample load/toggle/persistence,
  Import canonical write-back + runtime reload (7/7), in-game editor Add/Delete/
  Save/invalid-lines/reserved-note block/dirty prompts/delete-last 0-byte file
  (24/24; Edit→save of an existing entry and limits are covered by pure tests and
  the shared canonical fixtures), three-axis settings/raw/shaping-only-pad/
  lifecycle and Reset (PASS), 0.6.4 filter/layout regression and manual
  physical-tilt direction checks (3 rounds; direction signs only — exact degrees
  and rates were not verified). **Not verified on 0.6.6:** a title consuming
  three-axis motion/yaw or in-game motion aiming (no such title tested), in-game
  cheats gameplay effects beyond a bloom-code patch trigger (OBS; no game-effect
  PASS), in-game NFC, a privacy-cover app-switcher card, a software-keyboard re-run,
  Local Play (not retested by instruction) and a full Amiibo regression (partial).
  **0.6.7 (unreleased, fix-only; A verification 2026-12-29 on suffix bundle id
  — diag #2: 4 fixes, gate and executed regression PASS; Import picker 4/7
  and Reset/edit-reg/diag/final UNTESTED due to an A DVT fault; see
  verification-0.6.7/README.md §19) changes:** the four 0.6.6 observations are addressed in code —
  O-MOTION-STATE-FLAP (stale CoreMotion callbacks ignored; the `active` state
  and the 1/s data line require motion to be allowed), O-CHEAT-IDS (row/pencil/
  switch expose `menu-cheat-row-<i>` / `menu-cheat-edit-<i>` /
  `menu-cheat-toggle-<i>`; the switch label is the cheat name and the pencil
  label is `Edit cheat, <name>`; the legacy `menu-cheat-<i>` and
  `in-game-menu-overlay` container IDs are retired so the menu header IDs are
  exposed), O-CHEAT-SCROLL (Add/Import pinned above the cheat list),
  O-EDITOR-KEYBOARD (pinned validation-error banner above the form + interactive
  keyboard dismissal; warning stays under Code). The first 0.6.7 suffix test
  build (diag #1, 2026-12-29) exposed a motion resume stall after
  Home→foreground / Control Centre (M-3A-STATE: `state=waiting` with no data
  until the next menu toggle); diag #2 passes the new scene phase explicitly to
  the motion suppression and reconciles an already-running source (see Motion
  logs). **0.6.7 is unreleased; A verification (2026-12-29, suffix bundle id) covers
  diag #2: 4 fixes and executed regression PASS, no product FAIL; Import picker
  4/7 and Reset/edit-reg/diag/final are UNTESTED (A DVT fault), so no full-matrix
  PASS is claimed**; evidence under `verification-0.6.7/` (README §19).
  **0.7.0 (unreleased, gyroscope default on):** motion is always on with fixed
  defaults; Settings → Motion is removed; the touch pad is retired from the UI
  (dormant); legacy `UI.motion*` keys are ignored/removed; diagnostics/log
  fields are kept (`motion_enabled=1`, `motion_source=coreMotion`,
  `motion_mode=3axis`, `motion_status=waiting` while unsampled). **0.7.0 has not
  been A-verified and no 0.7.0 A PASS is claimed**; VM compile/pure tests and A
  verification are pending.
  **0.7.0 (unreleased, PC-free import):** `Documents/Import Here/` + Files
  open-in for signed `.32a` schema v3 packages; signed GamePacks live in
  `Documents/GamePacks/<TITLEID>/`, game data in `Documents/Games/<TITLEID>/`;
  imports are all-or-nothing in a staging folder with confirmation and rollback;
  rejected packages move to `Import Here/failed/` with `<name>.error.txt`;
  removing an imported GamePack deletes only `GamePacks/<TITLEID>/` (game data,
  saves, save states, Cheats, Diagnostics and Library records stay); pack-only
  packages never modify `Games/` (their update/DLC entries are not installed);
  an invalid imported pack is an explicit error and never silently falls back to
  the bundle pack; a running game blocks replace/remove; the source `.32a` is
  deleted on success. Tier-1 certificate-hash/OU and CodeDirectory-team checks
  run in-app; the CMS signature itself is enforced by the platform at `dlopen`,
  not verified cryptographically in-app (residual risk). **0.7.0 PC-free has not
  been A-verified and no A PASS is claimed**; same-team `dlopen` from
  `Documents/GamePacks/` on A is the pending PoC; B is not tested; a real
  other-team signed dylib is UNTESTED (manifest-team/certificate checks plus the
  platform gate); the GamePack must be signed with XML+DER entitlements
  (application-identifier + team-identifier; identifier = app bundle id) for
  AMFI to accept a standalone dylib from Documents on iOS 16 — stock plumesign
  omitted the DER slot and failed `dlopen` with `missing DER entitlements`
  (A PoC confirmed the S2Arm-style signature loads; the app Tier-1 does not
  pre-check the DER slot, so a no-DER pack imports and fails gracefully at
  launch); no device-side export; ZIP32 (< 4 GiB) only; the macOS launcher's
  PC-free export is a follow-up.
  O-EDITOR-UNDERLYING-A11Y is not an app change: WDA's accessibility snapshot
  includes hidden underlying game-view nodes (`visible=false accessible=false`;
  these are not VoiceOver-focusable) and menu/header nodes behind the editor
  sheet (`visible=false accessible=true`; whether VoiceOver reaches them depends
  on the system modal presentation — the VoiceOver focus trap was not manually
  verified in 0.6.7, pending). `GameView` already applies
  `accessibilityHidden(model.isPaused)` to the touch controls and `.disabled`
  while paused; no user-facing defect is evidenced. QA filters `visible=true`
  (and `accessible=true` for a11y checks); the `GameView` accessibility guards
  are intentionally left unchanged — adding `accessibilityHidden(model.isPaused)`
  to the game stage would hide the Edit mode's 16 `control-edit-*` controls,
  because Edit keeps the runtime paused.
  No game-effect, in-game motion or NFC PASS is claimed.

## Diagnostics

0.6.6 adds an in-app diagnostics export: **Settings → Debug → Export diagnostics**
(`settings-export-diagnostics`). It builds the internal report (`DiagnosticsReport`
plus `AppLog`), writes `Documents/Diagnostics/3ds2apple-diagnostics-<timestamp>.txt`
(keeping the five newest reports) and opens the system share sheet; the row's note
shows `Saved to … and opened the share sheet.` (or `Opened the share sheet.` when the
file already existed), and a failure shows `Could not create the diagnostics
report.`. Export is generated locally and nothing is uploaded; there is no
remote logging, upload button, or "Copy diagnostics path" control. Internal logs
are also written to `Documents/logs` (`latest.log` and `previous.log`) for QA and
troubleshooting. The report is what QA attaches to a bug report; treat it as user
data and share it only with maintainers/QA when asked. Because export is reached
through Settings (which pauses play and stops motion sampling), the motion fields
in an exported report are the unsampled/zero state; live motion values are the
AppLog lines (see Motion). The Debug page's **Flush log
after every message** makes log lines reach disk immediately for QA.

The game view draws only the performance overlay (`FPS: 59` by default); the AOT
source, renderer path and Metal HUD state stay in the internal log and diagnostics
report. The report header names the hardware model identifier and Metal GPU (device
generation), device model and iOS version, app build, and the runtime/settings
state; it never contains a UDID, serial number, Apple ID, signing identity or
personalised device name. Treat logs and reports as user data and share them only
with maintainers/QA when asked.

### Log and report contents

- **Device log** (`Documents/logs`): presenter/display/hardware lines per load; one
  `AOT:` line per load (`linked_code`, `linked_program`, `recompiled`,
  `registered_pack`, `pack`, `status`; an `AOT REFUSED:` line plus home-page error
  when the gate stops a game); `metal backend:` at launch; `PERFORMANCE WARNING`
  when 3D falls back to software; pipeline-cache state at launch/load/after
  `zk_destroy`; `frame cap:` / `render scale:` changes; pause/resume/reset; one
  `frame timing: excluded a <n> s pause ...` per resume after a pause; save-state
  operations; `library:` scans and per-game validation messages; used debug/simulator
  hooks; save-data actions; `perf:` lines every ~2 s with per-phase timings; and a
  `skin renderer:` line per skin/direction selection with stage/size/report errors
  and `skin screens` normalized screen rectangles for diagnosis.
- **Diagnostics report header**: build/device/session/runtime facts; settings that
  affect runtime behaviour — `frame_cap=`, `screen_layout=` (current direction's
  presenter arrangement or `readback-<choice>`), `landscape_layout=`,
  `portrait_layout=`, `screen_layout_readback=`, `custom_screen_layout=`,
  `render_scale=`, `render_scale_applies=`, `orientation=`, `audio_volume=`,
  `audio_muted=`, `audio_buffer_ms=`, `virtual_controls_hidden=`,
  `virtual_controls_hidden_portrait=`/`_landscape=`, `control_size_scales=`,
  `control_layout_mode=`, control-profile versions, `touch_controls=`,
  `controls_opacity=`, `haptics=`, `playback_speed=`, `playback_speed_effective=`,
  `playback_speed_auto_reduced=`, `screen_rotation=`,
  `motion_enabled=`, `motion_source=`, `motion_status=`, `motion_active=`,
  `motion_tilt_x_deg=`, `motion_tilt_y_deg=`, `motion_mode=`, `motion_gravity_x=`,
  `motion_gravity_y=`, `motion_gravity_z=`, `motion_rate_x_dps=`,
  `motion_rate_y_dps=`, `motion_rate_z_dps=` (13 derived motion fields: tilt
  degrees for the pad, mapped S gravity/rate for Device motion; never the raw
  sensor stream, attitude or quaternions), `cheats_file=`, `cheats_runtime=`
  (cheat file/runtime counts and state — never code text), `amiibo=`,
  `amiibo_read_only=`, `amiibo_status=`, `amiibo_keys=`,
  `amiibo_encrypted_rw=` (keys state/names — never key bytes), `system_metal_hud*=`; AOT
  proof (`aot_diagnostics=`, `aot_linked_code=`, `aot_recompiled=`,
  `aot_recompiled_status=`, `aot_pack=`, coverage/interpreted/fallbacks); renderer
  (`metal_moltenvk_embedded=`, `metal_hud_enabled=`, `renderer_software=`,
  `display=`, `hardware=`); `app_language=` / `system_language=`; pipeline-cache
  state (`pipeline_cache_dir_state=`, `pipeline_cache=`, `pipeline_cache_files=`,
  `pipeline_cache_bytes=`, `pipeline_cache_at_load=`, ...); the pause block
  (`frame_pause_count=`, `frame_pause_ms_total=`, `frame_pause_ms_last=`,
  `frame_pause_definition=`); the background block (`background_suspended=`,
  `background_snapshot=`, `memory_warnings=`, `background_definition=`); timing
  shares (`timing_ms_run_gpu=`, `timing_ms_run_cpu=`, `timing_ms_interval=`,
  `timing_share_*=`, audio/other phases); the `stutter_*` block; and the previous +
  current session logs.
- **Performance overlay fields**: `PerformanceOverlayView` builds its lines from
  the overlay settings (FPS, frame time, speed, app/resident memory, available
  memory); `PerformanceMetrics` reads resident memory from Mach task info and
  available memory from `os_proc_available_memory`.

### GPU diagnostic profiles and A/B builds

`scripts/build-gpu-diagnostic-ipa.sh` (on the macOS build VM) packages one IPA per
GPU profile, differing only in an Info.plist key; `App.init` applies the profile's
allow-listed MoltenVK parameters and renderer switches before the first Vulkan
device. Every profile sets `ZAKURO_GPU_TIMES=1` so diagnostics carry the GPU's
real execution time. See `scripts/README.md` for the full table and procedure:
profiles include baseline/control builds, MoltenVK and renderer A/Bs, the
work-reduction candidates (`sort`/`sort2`, `merge`, `capture`, `safe`),
measurement-only profiles (`noblend`, `flat`, `2x3x`, `texonly`), and the fragment
candidates (`fragspec`, `fastmath`, `baseline6`, `combo`, `mvkrenderer`). The
release default is `fastmath` only (`ZAKURO_FRAG_FAST_MATH=1`; kill switch
`THREEDS2APPLE_RENDERER_OPTIONS=ZAKURO_FRAG_FAST_MATH=0`); `fragspec`, `combo` and
`specfast` remain diagnostic-only. The Settings → Graphics six renderer
optimisations map to `ZAKURO_SAFE_SKIPS`, `ZAKURO_DEDUPE_CAPTURE`,
`ZAKURO_MERGE_PASSES`, `ZAKURO_FAST_CLEARS`, `ZAKURO_SORT_OPAQUE` and
`ZAKURO_FAST_BARRIERS` (all off by default, next-launch, GPU path only).

Useful diagnostic fields: `gpu_timing_enabled=`, `gpu_exec_ms_per_frame=` (the
GPU's real execution time per frame, averaged over the last 60-frame `zk_perf`
window — the number to compare before/after), `gpu_times_line=` (per-kind GPU time,
render passes, barriers, draws, host waits, shaded vertices/primitives/fragments,
render targets by GPU time, pass breaks/work counts, sort/merge/capture counters),
`gpu_profile=` / `gpu_profile_definition=`, `moltenvk_env=`/`renderer_env=`, and the
`zk_passes:` per-pass report (the dominant render target's passes in recording order
with each pass's GPU milliseconds, draws, depth/twin and the work that ended it,
plus `pass_breaks` and batch work kinds). A
candidate that lowers `gpu_exec` while the shaded fragment count stays the same
changed GPU scheduling or bandwidth, not emulated shading; a candidate under 5%
real GPU-time gain or with any picture change stays off in the release build. Run
one profile at a time (they share the bundle id), same scene/duration and 3× for
comparison, and capture a Metal HUD screenshot plus the diagnostics report.

### Performance data capture and stutter attribution

The shell records rolling stutter statistics while a game runs, so a hitch on a
device can be reported without a debugger, a Mac or a cable. A stutter is one
presented frame that the measured work item or a scheduling gap held for more than
33.3 ms (two 60 Hz slots); a frame over 100 ms is severe. The counters are
session-wide; the report keeps the 20 most recent spikes with relative time,
start-to-start interval, held-up duration, work item, command-walk share, phase and
presented frame number. Paused wall time is not a stutter: the counters, per-minute
rate and worst frame exclude the in-game menu, save states, software keyboard and
scene transitions (reported separately as `frame_pause_*`), and the first frame after
a resume is rebased so a multi-second pause does not look like one `stutter=` spike.

Phase attribution answers "what costs the frame?":

- `run-gpu` is the software GPU's command-list walk inside `zk_run_frame` (the `gpu`
  column of the periodic `zk_perf` line). A pipeline first used is created during
  the walk and stalls the frame that waits for it, so a large `run-gpu` spike points
  at pipeline compilation.
- `run-cpu` is the rest of `zk_run_frame`: emulated CPU and HLE services. A scene
  whose `timing_ms_run_cpu` average is the largest column is CPU-bound; raising the
  render scale or tuning the Metal layer cannot fix that.
- `present` is `zk_present` (on the Metal path mostly the FIFO wait for the display;
  a long `present` maximum is a swapchain/GPU stall, not a vsync wait).
- `other` is the gap between the previous frame's end and this frame's start (a
  frame block the scheduler ran late), not "interval minus work"; this keeps one
  hitch from being counted twice.
- `stutter_gpu_walk_bound_frames=` counts frames whose command walk alone overran
  the 60 Hz budget; `stutter_pipeline_compile_suspects=` counts severe stutters
  attributed to `run-gpu` (the first-use compile signature).

The header carries `stutter_definition=`, `stutter_count=`, `stutter_per_min=`,
`stutter_severe_count=`, `stutter_worst_ms=`, `stutter_top_phase=`,
`stutter_gpu_walk_bound_frames=`, `stutter_pipeline_compile_suspects=`,
`stutter_phase_share=` (run-gpu/run-cpu/present/read/cgImage/audio/other),
`stutter_events=` and one `stutter_event=t=... interval=... ms=... work=... gpu=...
phase=... frame=...` line per spike; the same numbers are appended to the periodic
`perf:` line as `| stutter=<count> (<n>/min, worst <ms>, <top phase>)`. The frame
path only does a few tick comparisons; nothing is written to disk while the game
runs and the tracker takes no lock (it is read on the runtime queue at the existing
0.5 s stats boundary).

Typical interpretation:

- Severe hitches on a cold cache (hundreds of ms) landing where `draws` jumps and
  `zk_perf`'s `gpu` column covers almost all of the frame time are first-use
  pipeline creation in the command walk, not `present` and not the cache write (that
  runs on the compiler thread, one file per save). A warm cache compiles much less;
  `zk_destroy` (clean Unload/exit) flushes the cache, and the runtime saves it every
  ~5 s while running, so a process jettisoned in the background keeps recent
  compiles while a force-quit can lose the last few seconds.
- A low-frame stretch where `timing_ms_run_cpu=` dominates and `gpu` is a small
  fraction is CPU-bound emulation, not the render scale, present/vsync or the
  drawable. Check the swapchain image count and per-frame layer writes before
  blaming layer tuning.
- A CPU-bound scene: change one variable per capture (render scale, frame cap) or
  use the `THREEDS2APPLE_MVK_CONFIG` A/B in `scripts/README.md`; for a `run-gpu`
  spike compare cold vs warm cache only.

#### A/B a change on device

1. Reinstall (or delete the app's Caches), load the game and let the first scene
   compile: record `pipeline_cache_at_load=`, `timing_ms_run_gpu=` maximum,
   `stutter_pipeline_compile_suspects=` and the worst `stutter_event=`.
2. Play, Unload the game and check the log for `pipeline cache after zk_destroy:`;
   load again. `pipeline_cache_at_load=` must show the cache and the compile numbers
   must drop. A second session that still compiles is a cache-persistence bug, not a
   renderer problem.
3. For a CPU-bound scene (`timing_ms_run_cpu=` dominates) change one variable per
   capture (render scale, frame cap) or use the `THREEDS2APPLE_MVK_CONFIG` A/B in
   `scripts/README.md`; for a `run-gpu` spike compare cold vs warm cache only.

#### Capturing a stutter (QA and developers)

The app exports its diagnostics report and app log from **Settings → Debug →
Export diagnostics**; the frame and stutter counters also live in
`Documents/logs/latest.log` (rotated to `previous.log` at the next launch) and in
that report. The counters reset when a game is unloaded, so the running session's
log matters.

1. Start the game and play the scene that hitches for 2–3 minutes. The first seconds
   after a load are not representative (pipelines still compile on first use); drive
   past them and, if possible, capture a second run as well.
2. When reporting, describe when and where the hitch happens (title + scene/menu),
   whether a second run is better, and the non-default settings (frame cap, render
   scale, fast-forward, Metal HUD, performance overlay).
3. When maintainers/QA ask for logs, attach the exported diagnostics file
   (`Documents/Diagnostics/3ds2apple-diagnostics-<timestamp>.txt`, shared via the
   Export diagnostics share sheet) or collect `Documents/logs/latest.log` and
   `previous.log` with `devpush` or the Files app; the report carries the same
   counters plus the `stutter_*` block and the current/previous session logs.
4. Never send ROMs, keys, BIOS, game art or a UDID. The internal logs/report carry
   no UDID, serial number, Apple ID or signing identity (device model and iOS
   version are included); treat them as user data and share only with
   maintainers/QA when asked.

#### What the internal report and logs contain (reference)

- game name/title ID (`game=`; filled when produced while a game is loaded) and what
  was happening (battle, menu, cutscene, ...);
- device model and iOS version (`device=`) and app build (`app=`);
- AOT proof: `aot=`, `aot_percent=`, `aot_interpreted_percent=`, `aot_fallbacks=`,
  `aot_recompiled=`;
- renderer path: `display=`, `hardware=`, `metal_moltenvk_embedded=`;
- HUD state: `system_metal_hud=`, `system_metal_hud_build_enabled=`,
  `system_metal_hud_plist=`;
- performance overlay state (`fps_counter=` — the legacy field name mirroring the
  overlay master switch) and the `stutter_*` / `pipeline_cache_at_load*` blocks;
- the `perf:` / `zk_perf` lines in the current-session log around the hitch;
- whether the hitch appeared on the first run after install or later runs, and which
  non-default settings were active.

The frame and stutter counters clear when a game is unloaded, so the in-game session
log is the useful source; the report's session-log block keeps the complete session
including periodic `perf:` and `zk_perf`/runtime lines. The report's compact issue
summary (`3ds2apple diagnostics summary` / `summary=`) is for a GitHub issue; the
attached `.txt` carries the full logs and timing tables.

## Source layout

`ios/app/Sources/` is the app target (`ios/app/project.yml` lists it; XcodeGen picks
up new files). Key groups:

| Area | Files and responsibilities |
|---|---|
| App shell / routing | `App.swift` (entry point, cache directory, logging, app delegate), `ApplicationDelegate.swift` (orientation preference), `ContentView.swift` (root router, home vs game, settings applied to session; `autoLaunch` routes to `SingleGameLaunchView`), `AutoLaunch.swift`, `SingleGameLaunchView.swift` (single-game launch/error screen). |
| Home / library UI | `HomeView.swift` (library grid, square cover art, attention badges, per-game error, delete confirmation, pull-to-refresh, Settings entry), `GameView.swift` (running game, stage selection stock/skin, screens, controls, gear, HUD, pause/menu host, edit mode, keyboard overlay, preview path), `InGameMenuView.swift` (in-game menu rows and sub-pages; Pause/save state/cheats/Amiibo/per-app/DLC pages), `SaveManagerView.swift`, `AboutView.swift`, `GameDataView.swift`, `CPUProfilerView.swift`. |
| Settings UI | `SettingsView.swift` (main page, 11 category rows, Reset All Settings, persisted bindings), `SettingsPages.swift` (General, Graphics, Layout, Sound, Debug incl. `settings-export-diagnostics` + ShareSheet, Other pages and shared rows), `SystemSettingsPages.swift` (System, Camera, Country picker), `SkinSettingsView.swift` (skin management/gallery/Built-in preview/delete), `ControllerGamepadSettingsPage.swift`, `VirtualControlsOptionsPage.swift`, `CustomTexturesPage.swift`, `CustomScreenLayoutValuesView.swift`, `ScreenLayoutEditorView.swift`, `LayoutPresetPickerView.swift`, `PerformanceOverlaySettingsView` (in `SettingsPages.swift`). |
| Game data / catalog | `GameInfo.swift` (`GameInfo.json` schema 1), `InstalledGame.swift` (scan/validate pushed game data, cover, background SHA-256), `GameCatalog.swift` (`GameCatalog.json` v2/v1, `romFile`, `autoLaunch`), `GameLibrary.swift` (catalog + Documents join, states, play history, removed games, delete), `AOTPackageLoader.swift` (bundle dylib resolve/validate/load, C ABI), `LegacyGameData.swift` (old cartridge/play-time/save-folder migration), `BundledGameData.swift` (single-game bundle data). |
| Runtime / session | `ROMSession.swift` (runtime handle, AOT launch gate, frame loop, presenter lifecycle, input/audio, 3-axis/pad motion lifecycle and logs, keyboard polling/answer, pause/resume/reset, settings that change runtime behaviour), `MetalScreenView.swift` (`CAMetalLayer`, drawable size, custom fill, render scale/integer scaling), `AudioOutput.swift`, `FreeRunPacer.swift`, `FrameTiming.swift`, `ScreenImage.swift`, `InputState.swift` (2-axis tilt + raw 3-axis S sample/slot selector), `SaveStateSupport.swift`, `SaveDataStore.swift`, `ZipArchive.swift`, `SaveArchivePicker.swift`, `StorageInspector.swift`, `DebugLaunch.swift`, `UpdateChecker.swift`, `AppLog.swift`, `DiagnosticsReport.swift`. |
| Geometry / layout | `GameViewGeometry.swift` (device/safe-area metrics, control frames, snapping, `dpadGroup`, UIKit-guarded live accessors so it compiles in pure tests), `GameViewContentStage.swift` (content box; `stageRect(skinArtworkActive:)`), `AzaharScreenLayoutGeometry.swift` (Azahar-aligned Large proportion/eight positions/swapped arrangements, Side/Original/Portrait geometries, cycle orders, custom placements; GPL-3.0-or-later attribution), `ScreenGeometry.swift` (drawable sizes, content boxes, `layoutViewports`, fixed arrangements), `PresetScreenGeometry.swift` (Azahar-aware preset/readback wrapper), `BuiltInScreenPreviewGeometry.swift` (shared Azahar-aligned built-in gallery/editor preview viewports incl. proportion/swap/centring), `PreviewScreenViewports.swift` (`GameViewPreviewGeometry` wrapper), `CustomScreenLayout.swift` (archive v3, `CustomScreenGeometry`, custom presenter viewports), `HybridSidebarSwap.swift`, `GameViewPreview.swift`, `SettingsScreenMetrics.swift`. |
| Controls / edit | `ControlLayout.swift` (profiles, placements, margins, `dpadGroup`, migration), `AzaharControlDefaults.swift` (Azahar table), `AzaharControlVisuals.swift` (vector metrics/styles), `ControlLayoutSupport.swift`, `ControlMarginLayout.swift` (safe-area Quick anchors), `MarginQuickControlsView.swift` (full-window anchored Quick layer), `VirtualControlsView.swift` (runtime overlay, `showsOnlySettings`), `VirtualControlTouchMath.swift` (D-pad/analog math), `TouchCaptureView.swift` (UIKit touch capture), `ControlsAutoHidePolicy.swift` (auto-hide transitions incl. rotation), `ControlOptionsViews.swift` (visibility/size/opacity sheets), `InGameControlEditOverlay.swift` (full-window editor), `ControlEditGeometry.swift` (runtime-container/Quick-anchor/edit geometry), legacy `ControlLayoutEditorView.swift` / `ControlLayoutSettingsView.swift` (unlinked; old screenshot hooks). |
| Controller input | `GameControllerInput.swift` (GameController bridge, layout detection, mapping, deadzone, hotkeys, Combo/HOME, lifecycle release), `ControllerFaceLayout.swift` (Auto/Nintendo/Xbox), `ControllerMappingStore.swift` (persisted mapping/hotkeys/face layout), `ControllerGamepadSettingsPage.swift`. |
| Skins | `ControllerSkin/` and `ControllerSkinArtwork/` modules (archive/validation, layout, background/holes, item art, thumbnails, screen integration/filters, `SkinScreenFilterEncoding.swift` for the GPU filter support list and JSON chain), `ControllerSkinIntegration.swift` (bridge to the app), `SkinSettingsView.swift`, `SkinImportDirectoryInbox.swift`, `SkinButtonSoundPlayer.swift`, `SkinScreenFilters.swift` (readback Core Image chain), `SkinManagementRouter.swift`. |
| PC-free import (0.7.0) | `PortablePackage.swift` (schema v3 models, limits, rules, `GameImportError`/tokens, `DocumentsGamePacks` pack.json scan), `PortablePackageArchive.swift` (strict streaming ZIP32 reader, CRC-32, disk space), `GamePackInspection.swift` (app team, Mach-O, SuperBlob, DER/CMS certificates, Tier-1 verification), `GameImportService.swift` (prepare/install/rollback/quarantine/remove, generated pushed GameInfo.json + pack.json), `ImportInbox.swift` (`Documents/Import Here/` scans, Files open-in, confirmation state machine) |
| System / camera / extras | `SystemSettingsModel.swift` (console profile, cameras, small-screen positions, render resolution), `SystemSettingsBridge.swift` (`zk_*` system setters), `SharedFontSupport.swift`, `ConsoleFontFile.swift`, `CameraCaptureService.swift`, `CameraFrameMath.swift`, `CameraFrameStore.swift`, `AmiiboBridge.swift`, `AmiiboStore.swift`, `AmiiboKeysStore.swift`, `AmiiboPageView.swift`, `MotionTilt.swift` (0.6.5 two-axis math dormant + 0.6.6 three-axis device→S mapping/sanitize + 0.7.0 fixed always-on defaults), `MotionBridge.swift` (`zk_set_motion`; `zk_set_tilt` dormant), `CoreMotionTiltSource.swift` (gravity + rotationRate), `MotionTiltPadView.swift` (dormant after the 0.7.0 touch-pad UI retirement; `MotionSettingsPage.swift` was removed with the Motion settings page in 0.7.0), `CheatBridge.swift`, `CheatManager.swift` (file model + editor validation), `CheatEditorView.swift` (in-game Add/Edit/Delete sheet), `CheatFilePicker.swift`, `DLCBridge.swift`, `DLCModels.swift`. |
| Local Play | `LocalPlayView.swift`, `LocalPlayModel.swift`, `LocalPlayCoordinator.swift`, `LocalPlayDiscovery.swift`, `LocalPlayElection.swift`, `LocalPlayAutoLaunch.swift`, `LocalPlayP2PAutoLaunch.swift`, `LocalPlayP2PSpike.swift`, `LocalPlayLanRoute.swift`, `LocalPlayInterface.swift`, `LocalPlayErrorMessage.swift`, `LocalPlayDiagnosticsExtras.swift`, `SystemSettingsBridge` helpers (Bonjour/TCP room + translated NWM_UDS in the Zakuro runtime). |
| Performance / GPU | `PerformanceOverlayView.swift`, `PerformanceMetrics.swift`, `AdvancedGraphics.swift` (six switches), `MoltenVKTuning.swift` (profiles/env), `GraphicsWarmUp.swift` (pipeline-cache stats; first-load warm-up types unreachable), `MetalScreenView.swift`. |
| Keyboard / localization / shared | `KeyboardRequest.swift`, `KeyboardOverlayView.swift`, `Localization.swift` (`L10n`, language resolution, locale observer), `ShareSheet.swift`, `Resources/en.lproj/Localizable.strings`, `Resources/zh-Hans.lproj/Localizable.strings`. |

`ios/ZakuroBridge.h` is the C FFI/ABI bridge; all calls that take a runtime handle
must run on the single serial queue owned by `ROMSession`. The pure Swift test suites compile
selected source files directly (see Tests and checks); keeping geometry/policy
source files free of UIKit (or guarded with `#if canImport(UIKit)`) lets them run on
the host with `swiftc`.
