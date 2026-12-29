# 3ds2apple macOS launcher

A SwiftUI macOS app for the AOT-first product flow (v2: Library -> Deploy),
aligned with the Windows launcher (current product version **0.6.6 build 1**;
CFBundleShortVersionString stays numeric **0.6.6**;
the 0.1.x/0.2.x records below are history).

## Current status (0.6.6, 2026-12-23)

**Verified path.** The maintainers confirmed that the macOS launcher works for
real-device use and deployment on a real Mac + iPhone (2026-12-21 user
confirmation); the 0.6.6 launcher follows the same verified launcher path. The
0.6.6 release asset is the published universal package
`3ds2apple-0.6.6-macos-universal.zip`: 6,742,721 B, sha256
`ae24a9fbbea40a1ee750a7a9a65abb62aa5b2f5ac20a78683f42177bdebd23ce`, 21 entries —
`3ds2apple-launcher.app`, four licence texts at the ZIP root (`LICENSE`,
`NOTICE`, `THIRD_PARTY.md`, `THIRD_PARTY_LICENSES.md`) and
`licenses/Apache-2.0.txt` under `licenses/`. The 0.6.6 build passed the Release
build and **342/342** launcher self-checks (in-tree and freshly extracted from the
ZIP); it also rendered 18 mock non-game frames during the VM build (logged in
`macos-build-0.6.6.log` and archived under
`verification-0.6.6/release-0.6.6/macos-frames-0.6.6/` in the host release evidence
— see **Evidence / QA** below).

Prerequisites (the release `.app` is the launcher only; it does **not** bundle
the local AOT toolchain, `xcodegen` or the repository checkout):

- **macOS 13+** on Intel or Apple silicon (universal binary; built and tested
  with Xcode 26.6 on macOS 26.7.3; Xcode 15+ is the minimum).
- **Xcode 15+ signed in with your own Apple ID**: Xcode automatic signing plus
  `xcrun devicectl` installs the composed IPA. No Apple ID, password, certificate
  or UDID is stored by the launcher.
- **Apple clang** from Xcode for local GamePack AOT builds (3dsrecomp generates
  C; Xcode's iOS clang compiles it).
- **`xcodegen`** (`brew install xcodegen`) and a **repository checkout with the
  built helper tools**: `build/ios/libzakuro_ios.a` (`scripts/build-zakuro-ios.sh`),
  `builder/target/release/3ds2apple-pack` (`cd builder && cargo build --release`),
  `tools/devpush/target/release/devpush`, a 3dsrecomp binary or checkout, and the
  build scripts in the checkout (see `scripts/README.md`). Building these helper
  tools needs Rust/cargo — plus the `aarch64-apple-ios` target for
  `libzakuro_ios.a`; 3dsrecomp from a checkout also builds with cargo — while
  with prebuilt binaries in place Deploy itself needs no cargo (see
  `scripts/README.md` Requirements). The release `.app` does not contain these
  tools.
- **Not notarised (Gatekeeper)**: macOS 13/14 — right-click → **Open** on first
  launch; macOS 15+ (Sequoia/Tahoe) — allow it under System Settings → Privacy &
  Security → **Open Anyway**.

The product flow:

    Library: import your own decrypted .3ds/.cci/.cia; cards show the ROM's own SMDH
             cover.png icon, the localized title for the app language and the
             publisher (read-only, no name input), and games can be removed
      -> Deploy: select one or several games, press one button:
         batch compile one GamePack.dylib per game (local AOT)
      -> compose ONE ROM-free library IPA: shell + Frameworks/GamePack-<TITLEID>.dylib
         + schema-2 GameCatalog.json
      -> embed the verified Frameworks/MoltenVK.framework in the shell before signing
         (hardware PICA200/Metal renderer + system Metal HUD; no software fallback)
      -> verify that IPA (real packs + catalogue, no ROM) before anything is installed
      -> sign with your own Apple ID via Xcode automatic signing + devicectl install,
         reading back the bundle ID of the app that was actually installed
      -> push ONLY Documents/Games/<TITLEID>/GameRom.cci (or GameRom.cia) + cover.png (optional)
         + GameInfo.json (last) for each selected game with the actual installed
         bundle ID, verify size/sha + listing
      -> Done ("可以打开手机 App 游玩" / "Ready to play")

iOS will not dlopen unsigned code from the app container, so the AOT code lives
inside the signed IPA and Documents only receives game data. Deploying a new
selection re-composes the IPA; pushed ROM data persists across re-installs.

The pushed `GameInfo.json` also carries the base metadata the launcher already
read from the ROM's SMDH at import time, so the iOS library card needs no ROM
parsing: `displayName` is the SMDH title for the launcher's current UI language
(English fallback), `displayNames` keeps every original localized title, plus
optional `publisher`, optional `region` (SMDH region lockout: `EU`, `US`,
`EU+AU`, `region-free`; omitted when unknown), optional `cover` (`cover.png`, the
pushed SMDH icon; local user data, never committed), `rom.size`/`rom.sha256` of
the real pushed data, `launcherVersion` and `pushedAt`. `schemaVersion` stays 1
and every added field is optional, so older manifests keep parsing.

For **streaming-sized ROMs at or above 1 GiB** the pushed manifest records
`rom.size` but deliberately omits the optional `rom.sha256`: the shell would
otherwise SHA-256 the whole multi-GB file at startup (observed as iOS jetsam
before streaming began). Schema 1 already treats `rom.size` and `rom.sha256`
as optional, so old shells remain compatible; ordinary small ROMs still include
the hash, and the launcher's own build identity/deploy marker keeps the full
source-ROM hash independently.

Nothing in the launcher implements signing or USB/AFC itself: it orchestrates
Xcode/devicectl and the device bridge, and it never stores an Apple ID, password,
certificate or device UDID.

## UI (two centered sections + minimal Settings)

Navigation is exactly two tabs centered in the header (**游戏库 / Library** and
**部署 / Deploy**) plus a gear for Settings; there is no sidebar. The launcher
shows a persistent readiness light next to the gear: green **已完成准备 / Ready**
after the automatic startup probe passes, red **未完成准备 / Not ready** when a
local tool or the Apple ID/Xcode signing is missing (raw details live in the
tooltip and the log — there is no manual "check" button).

- **Library** - game cards with the ROM's own SMDH icon (packages/<TITLEID>/
  cover.png), the localized SMDH title for the app language, publisher,
  title/Title ID, phase badge, ROM/GamePack sizes and one staged-data line. Import
  is the single **导入 / Import** button in the header: one file picker (title
  **导入 ROM 或构建包 / Import ROM or build package**, multi-select) accepts decrypted
  ROMs (.3ds/.cci/.ncch/.cxi/.cia) and `.32a` build packages, and the extension dispatches
  to the ROM import (headers only, single or multi) or the build-package import with
  its replace-conflict flow. Missing or unsupported files are reported and nothing is
  imported for them. A game whose ROM has no SMDH icon keeps the initials placeholder.
  Importing a ROM that is already in the library re-imports its package with
  ``--force`` (SMDH cover/metadata self-heal, built GamePack kept).
  Each card has text-only **导出 / Export** (disabled until a real AOT GamePack
  exists; the card points at building it first) and a red destructive **移除 /
  Remove** with its confirmation alert; the buttons sit in a wrapping row so the
  card stays inside the minimum window width. **Export** opens a sheet where the
  user picks the format and destination:
  - **已完成构建包 / Finished build package** (`.32a`) — writes
    `workspace/export/32a/<TITLEID>-<English SMDH name>.32a` (or the chosen folder):
    the GamePack, GameInfo, optional cover and the user's ROM when the CLI can find one
    (package copy, queued ROM path or `workspace/launcher-roms`).
  - **可自签安装包 / Ready-to-sign package** (unsigned single-game IPA) — composes one
    unsigned, self-contained single-game IPA from the pinned shell template: the
    GamePack + the user's own ROM embedded as `Roms/<TITLEID>.<cci|3ds|ncch|cxi|cia>` + a
    `GameCatalog.json` with `autoLaunch: true` and the matching `romFile` (the pack CLI
    writes the catalogue with `--auto-launch`; the launcher injects the embedded-data
    path) + the SMDH cover replacing every template `AppIcon*.png` (NSImage), zipped
    with `ditto` into `workspace/export/ipa/<TITLEID>-<English SMDH name>.ipa` (or the
    chosen save path). A missing ROM or an unsupported extension fails with a clear
    error; the staged bundle is checked to contain exactly one non-empty `Roms/` file
    named by the catalogue before zipping. The output is roughly GamePack + ROM in
    size.
  The sheet shows only these format labels, the destination and the warnings; the
  long per-format descriptions were removed.
  The `.32a` export inherits the faster ROM-entry compression from the shared pack
  CLI (see [../../builder/README.md](../../builder/README.md)), and the Swift
  single-game IPA export now runs `ditto` with `--zlibCompressionLevel 1`
  (Fastest), matching the Windows/Linux single-game policy: measured about **7%
  faster** export for roughly **0.5–2% larger** IPA. `ditto` applies the level to
  the whole archive (shell and pack entries included), unlike the Windows
  per-entry override. The retry ROM-hash shortcut and the per-stage timing log
  lines remain Windows/Linux Core features.
  Both files are named `<TITLEID>-<English SMDH name><ext>` (no build slug, version
  or `unsigned` suffix) and the success message is just `Exported: <path>`.
  After signing and installing the single-game IPA, the home screen shows the game's
  own localized name (the launcher rewrites `CFBundleDisplayName`/`CFBundleName` and
  adds `InfoPlist.strings` files for every SMDH `displayNames` language, English
  always present), the app opens
  straight into the game with no library or home page, a data-validation failure
  shows a dedicated error screen with Try again (0.6.1 removed the in-app Export logs control), and the in-game menu
  omits Per-Application Settings and Close game because there is nothing to return to
  and no second game to override.
  In both cases the sheet states that the file can contain the user's own game data,
  so it stays in the local portable workspace and must never be uploaded or shared;
  the IPA is unsigned and the user must sign it with Sideloadly/AltStore. Nothing is
  signed, installed or uploaded by the launcher. Importing a `.32a` is validated by
  the Rust CLI (`3ds2apple-pack builds`) before anything is installed into
  `workspace/packages/<TITLEID>/`; an existing package asks for confirmation before
  it is replaced. The imported entry's ROM path is the imported `.32a` itself; later
  builds, deploys and IPA exports resolve the ROM packed inside it, so the original
  ROM file is no longer needed.
  The macOS launcher has the same **续签 / Refresh signing** button on the Deploy
  page. The launcher records the last Deploy-composed or single-game exported IPA
  plus the signed shell app (entitlements and provisioning profile). A refresh
  unpacks that IPA, re-codesigns the app and its nested Frameworks/MoltenVK and
  GamePack dylibs with the local Apple Development certificate, copies the saved
  provisioning profile, codesigns the app with the saved entitlements, runs
  `codesign --verify --deep --strict`, then overwrite-installs with
  `xcrun devicectl device install app` — so the existing app is updated, not
  replaced. It never recompiles, recomposes, deletes the app or wipes data
  (Documents and saves survive), and it only renews the 7-day free Apple ID
  signature: adding games or updating GamePacks still needs Deploy. Disabled
  until an IPA exists; a missing saved signed shell app reports that one Deploy
  is needed first. The VM ran `xcodebuild` and `--selfcheck` 287/287; the build
  VM has no attached device, and real-device use and deploy are covered by the
  maintainer confirmation (2026-12-21).
  The launcher **Settings** sheet also holds the **高级构建设置 / Advanced build
  settings** card (moved from Deploy): optimization level (values O1/O2/O3/Oz, default
  O2; the Picker displays `O1 · Fast build` / `O2 · Recommended (default)` /
  `O3 · Speed first` / `Oz · Size first`, and the build still receives the raw
  value),
  LTO (default off) and fast-math (default off; it changes guest floating-point
  results and is for measurement/experiments only), each with its impact text and a
  **恢复默认值 / Reset to defaults** button. Defaults keep the -O2 / no-LTO /
  no-fast-math baseline; the options are passed to `3ds2apple-pack build`
  (`--opt-level/--lto/--fast-math`), which forwards `THREEDS2APPLE_AOT_*` to the
  scripts for the next build and invalidates the affected build-cache entries.
- **Deploy** - device status, the checkbox selection list (one or several games),
  the single **一键部署 / Deploy selected** button, the **续签 / Refresh signing**
  button (disabled until an IPA exists; it re-signs and overwrite-installs the last
  composed/exported IPA in place to renew the 7-day signature with the local Apple
  Development certificate, keeping Documents and saves), the detected compile-hardware
  line (logical cores · RAM · 3dsrecomp's automatic full-core parallelism), then
  the ordered step report
  (check device & Apple ID -> compile -> compose IPA -> verify IPA -> sign &
  install -> push game data -> Done) with inline logs; failures leave a Retry
  button; success shows an explicit Done state.
- **Settings** (gear) - language (System / English / 简体中文), Apple ID/Xcode
  signing status (read-only, auto-detected Team ID), device status + installed
  app ID, the **高级构建设置 / Advanced build settings** card (AOT optimization
  level, LTO, fast-math; moved here from Deploy), logs (export/clear), About. No build-mode, tool-path, UDID, bundle-ID or
  sign/install-strategy controls.

Language: the interface follows the macOS system UI language (Simplified Chinese
-> zh-Hans, everything else -> English) and can be forced from Settings; the
choice persists in UserDefaults. All UI chrome is localized in
`Sources/Localization.swift`; raw pipeline output stays in its original wording.

Icon: `Resources/AppIcon.icns` is generated from the iOS shell app icon, so both
apps look alike; the same icon is used for the bundle, the Dock/window and the
About panel. Regenerate it with `bash scripts/make-app-icon.sh`.

## Build and run (macOS 13+, Xcode 15+; tested with Xcode 26.6)

    cd launcher/macos
    PATH=/usr/local/bin:$PATH xcodegen generate --spec project.yml
    xcodebuild -project 3ds2apple-launcher.xcodeproj -scheme 3ds2apple-launcher \
      -configuration Release -destination 'platform=macOS' -derivedDataPath build build
    open build/Build/Products/Release/3ds2apple-launcher.app

Release builds are universal (arm64 + x86_64). Headless modes used on the build VM:

    BIN=build/Build/Products/Release/3ds2apple-launcher.app/Contents/MacOS/3ds2apple-launcher
    "$BIN" --selfcheck                                    # 287 logic/flow/i18n/shell-runtime checks, exit 0/1
    "$BIN" --screenshot-dir screenshots --mock --lang all  # offscreen non-game UI PNGs

`scripts/vm-build.sh` does the whole Release build, the self-checks (287), the
dark/light + English/Chinese screenshots (18) and the user-facing ZIP in one shot
on a Mac; it needs no ROM, phone, Apple ID or network. The committed
`screenshots/*.png` set is from the 0.2.x cycle and predates the one-dialog
Export/Import flow and the Settings build-options card. Each release run of
`vm-build.sh` renders 18 mock non-game frames during the VM build and logs their
filenames and sizes in `macos-build.log`; those PNGs are not archived in the
host evidence directory, and the public site uses the retained 0.6.2 macOS
frames. The ZIP is written to
**out/launchers/3ds2apple-launcher-<version>-macos-app.zip** (gitignored) and
contains the `.app` plus four licence texts at the ZIP root (`LICENSE`, `NOTICE`,
`THIRD_PARTY.md`, `THIRD_PARTY_LICENSES.md`) and `licenses/Apache-2.0.txt` +
`licenses/s2arm/NOTICE` under `licenses/`, byte-identical to the repository files (enforced by
`scripts/release/verify-release.sh`); the licence texts ship inside the package
and are never separate Release assets. **0.7.0:** the packages additionally carry `licenses/s2arm/NOTICE` (full upstream S2Arm NOTICE for the Apache-2.0 attribution of the PC-free self-signing port; see `NOTICE`, `THIRD_PARTY_LICENSES.md §2.9`, `tools/pcfree-selfsign/README.md`). Regenerate the icon with
`bash scripts/make-app-icon.sh`.

## Portable data folder (0.2.4)

Every writable path comes from one portable data root, the same policy as the
Windows launcher 0.2.4:

1. `<folder containing the .app>/3ds2apple-data/` when that folder is writable
   (portable, preferred; a launcher copied to a USB stick keeps its data next to
   it),
2. `~/Library/Application Support/3ds2apple/` when the app folder is read-only,
   or when macOS runs the app from a read-only AppTranslocation path,
3. a temporary folder only when both are unusable.
   `THREEDS2APPLE_DATA_DIR` overrides the root for QA (the self-check uses it).

Layout under the root: `workspace/` (pack CLI output tree + `launcher-roms/`
game-data copies for the device push), `logs/` (launcher.log + exported logs),
`build/` (signed shell DerivedData + IPA inspection scratch), `staging/`
(GameInfo staging) and `ipa/` (composed library IPAs). On the first launch with
the new root the previous `<checkout>/out` workspace and the old launcher log are
adopted once (hardlink first, then a size-limited copy, then a `migration.json`
marker; the legacy tree is left untouched). Imported games are restored from the
workspace on every launch, so a restart no longer empties the library.

Local AOT builds on macOS now reuse generated-C objects: `scripts/build-recomp-ios.sh`
points 3dsrecomp's `CC` at a generated POSIX sh wrapper (and uses the same wrapper
for the serial fallback), caching arm64 objects under `build/aot-cache/<game>`.
The key covers the generated C, iOS clang hash, Xcode SDK identity, generated headers
and compile flags; the cache falls back to the real compiler on any error and is safe
to delete. Knobs are documented in `scripts/README.md` (`THREEDS2APPLE_CC_CACHE`,
`_CACHE_DIR`, `_CACHE_MAX_MB`). This path requires a repository checkout + Xcode +
the built tools; the release `.app` does not bundle the local-AOT scripts or
toolchain.

The checkout is still auto-detected for the read-only tool inputs in this order:
`THREEDS2APPLE_ROOT`, walking up from the executable, then `~/3ds2apple`,
`~/Projects/3ds2apple`, `~/repos/3ds2apple` (a valid checkout contains
`ios/app` and `scripts/` or `builder/`). Tool lookup is per tool:

- `3ds2apple-pack`: `THREEDS2APPLE_PACK` (explicit override); the app bundle's
  `Resources/tools/` (absent from the release ZIP); the developer path
  `~/zk017/zakuro/builder/target/{release,debug}/3ds2apple-pack`; then
  `<checkout>/builder/target/{release,debug}/3ds2apple-pack`; then `PATH`.
- `devpush`: `DEVPUSH_EXE` (explicit override); the app bundle's
  `Resources/tools/` (absent from the release ZIP); then
  `<checkout>/tools/devpush/target/{release,debug}/devpush`; then `PATH`.
- `xcodegen`: only `/usr/local/bin/xcodegen`, `/opt/homebrew/bin/xcodegen`
  and `/usr/bin/xcodegen` (it does not search the bundle, the checkout or
  `PATH`).
- `xcodebuild`, `xcrun` (for `devicectl`), `codesign` and `security` are the
  system tools under `/usr/bin` from a full Xcode install (not just the Command
  Line Tools).

### Pack CLI version requirement (0.2.2-beta3)

The launcher drives `3ds2apple-pack` and must use a CLI built from the current
`builder/` sources: it needs `builds export|import|list` and
`catalog --auto-launch`. Toolchain lookup prefers a local builder checkout
(`$HOME/zk017/zakuro/builder/target/…`, then `<checkout>/builder/target/…`) before
PATH, so rebuild it on the Mac before a VM build:
`cd builder && cargo build --release`. A stale CLI is reported as an actionable
"rebuild 3ds2apple-pack" error instead of the bare clap `--help` line.
Settings persist in `UserDefaults`; the launcher writes only inside the portable
data root (and regenerable build products in the checkout when a developer runs
it from a source tree).

## Optional texture packs (0.3.6)

Library cards accept a Citra/Azahar PNG texture pack as a folder or .zip. The
launcher validates `pack.json` / the `tex1_<w>x<h>_<hash>_<format>.png` naming,
stores the pack per game in the portable data root (Windows/Linux
`textures/<TITLEID>`, macOS `<dataRoot>/workspace/launcher-textures/<TITLEID>`;
the legacy checkout `out/` tree is only read during the one-time migration) and
pushes it with the game data to
`Documents/data/<TITLEID>/mods/<TITLEID>/textures`; `GameInfo.json` gains an
optional `texturePack` metadata block. Only colour PNGs are supported (DDS/KTX
and normal maps are ignored); packs are user-supplied local data and are never
bundled into the signed IPA or committed to git. The Library card exposes
import / remove / re-push textures; the deploy flow replaces the remote texture
directory so a removed pack does not linger on the phone.

Library cards also accept a **decrypted** game-update CIA for an existing base
game. The launcher inspects it (update title, base title, version, contents; an
encrypted update is rejected with `encrypted update; decrypt it first`), stores
the CIA per base title (macOS `<dataRoot>/workspace/launcher-updates/<BASE_TITLEID>`;
the legacy checkout `out/` tree is only read during the one-time migration),
extracts content 0 for the local AOT build.
The Windows/Linux launcher builds that GamePack with the **base title ID** for the
shim/install name; the macOS launcher imports and pushes the decrypted update
(the macOS local AOT update build remains a separate follow-up).
The original update CIA is pushed to `Documents/Games/<BASE_TITLEID>/update.cia`;
`GameInfo.json` gains an optional `update` metadata block
(`file`/`titleID`/`version`/`bytes`/`sha256`) without changing schema 1. The
base game's ROM/GameInfo/cover stay unchanged, and the update is never imported
or pushed as a separate game. The update archive is user-supplied local data and
is never bundled into the IPA or committed to git.

## Optional cheat codes (0.5.2; 0.6.6 canonical/format alignment)

Library cards expose **Import cheats…** / **Remove cheats** in the right-click
menu. The user picks their own Citra/Azahar .txt; the file name must be exactly
the card's 16-digit title ID plus .txt (<TITLEID>.txt) and the launcher parses
UTF-8 text in the Citra/Azahar Gateway format: [name] sections, optional
*citra_enabled markers, XXXXXXXX YYYYYYYY code lines (17 ASCII characters: 8 hex
digits, one separator, 8 hex digits), * notes and other lines (invalid lines are
kept and counted but not run; // and # are not comments).
Limits: at most 256 KiB per file, 128 cheats and 1024 non-note lines per cheat
(including invalid lines). Only non-UTF-8 input, a wrong file name (or title-ID
mismatch), a missing or unreadable source, limit violations and write failures are
rejected with a clear reason; tolerated input is rewritten in canonical form (LF
line endings, no BOM/NUL, valid code separators normalized to a single space, notes
before code, one trailing blank line per section) and archived.
Importing keeps the file's own *citra_enabled state; the launcher does not enable
a code on its own. No codes are built in. Editing individual cheats
(Add/Edit/Delete/Save) is done in the in-game Cheats page on the device; to
change the launcher archive, import/replace the file again (it replaces the
device copy on the next deploy).

The validated file is archived under the portable data root at
cheats/<TITLEID> - <SMDH English name>/<TITLEID>.txt. Deploy pushes it to the
app's Documents/Cheats/<TITLEID>.txt (the folder is created when missing) and
asks before replacing an existing device file. Removing the launcher-side file
leaves the phone copy until a later deploy/cleanup.

## App-global skin and font imports (0.5.2)

Library cards expose **Import skin… / Remove pending skin** and **Import font… /
Remove font** in the right-click menu. These are app-global user files, not tied to
one game: the next Deploy copies them into the installed app's container.

- **Skin**: pick a `.manicskin` or `.deltaskin` package. The launcher checks the
  extension, the size (at most 100 MiB) and that the ZIP is readable, then keeps one
  pending skin under `<data root>/skin-imports/` (replacing an earlier pending skin
  after confirmation). Deploy pushes it to `Documents/Skin Imports/<filename>`; the
  app auto-imports the inbox and deletes the source file, so the launcher clears its
  pending copy after a successful push.
- **Font**: pick the console's `shared_font.bin`. It must be exactly **3,145,728**
  bytes and carry the 3DS CFNU block the app validates (status/version/block size and
  the `CFNU` magic at 0x80). The launcher stores it under `<data root>/fonts/` and
  Deploy writes it to `Documents/Fonts/shared_font.bin` after asking before replacing
  the existing font; the app applies it after restart. Remove font deletes only the
  launcher copy.

No skin or font content is bundled; both are user-supplied local data and never enter
the signed IPA or git.

## Launcher self-update (0.4.1 A)

The macOS launcher now has the same version check / safe update feature as the
Windows/Linux launcher (parity on the user-visible behaviour, Swift implementation):

- **Settings -> Launcher updates** shows the current/latest version, a stable /
  prerelease channel picker, a manual **Check for updates** button and the last
  check time. A throttled automatic check (24 h default,
  THREEDS2APPLE_UPDATE_INTERVAL_HOURS; 0 disables) runs after the startup readiness
  check and is fire-and-forget: offline / GitHub rate limit (HTTP 403/429 with
  x-ratelimit-remaining: 0) / non-200 only show an inline message.
- **Skip this version** persists in UserDefaults (key zl.updateSkippedVersion);
  **Do not skip** clears it. Channel persists as zl.updateChannel.
- **Assets**: the release asset is selected by the canonical name
  (3ds2apple-<ver>-macos-universal.zip; checksum sidecars rejected) and the
  download is checked against the release API digest (SHA-256) when present and
  the asset size; without a digest the SHA-256 is computed and recorded. A
  mismatch deletes the package and never offers an install.
- **Restart-to-install**: the verified .zip is extracted with ditto into
  <portable data root>/launcher-updates/staging/<version>/, the staged
  3ds2apple-launcher.app is validated (bundle id com.kratos.3ds2apple.launcher +
  CFBundleShortVersionString + launcher executable) and re-hashed. A detached
  POSIX helper waits for the launcher PID to exit, renames the running .app to
  launcher-updates/backup/<previous version>/, moves the staged bundle in, writes
  apply-result.json and `open`s the new app. The running app is never replaced by
  itself; a failed swap restores the previous bundle and the result is reported on
  the next start. **Roll back to <version>** restores the kept bundle through the
  same helper.
- **Headless self-check**: --selfcheck now includes the update matrix (semver,
  release parsing, macOS asset selection, newest/behind/offline/rate-limited/
  prerelease/checksum-failure/skipped, throttle, verified download, staging, and a
  real apply+rollback helper run with fake .app bundles under /tmp). No network
  and no ROM data are needed.
- **Environment overrides** for QA: THREEDS2APPLE_UPDATE_API=<releases URL> points
  the check at a fixture server, THREEDS2APPLE_UPDATE_DISABLE=1 disables checks.
- **Evidence** (0.4.1, historical): not kept locally (removed by the earlier
  keep-only cleanups; history is in GitHub Releases/tags); the
  macOS selfcheck is run by the VM build script
  launcher/macos/scripts/vm-build.sh.
## Layout

    Sources/
      LauncherMain.swift       entry point (app / --selfcheck / --screenshot-dir)
      AppModel.swift           state machine: library + one-click Deploy chain
      Models.swift             value types (game, deploy report, IPA inspection, push plan, ...)
      PortableData.swift       portable data root policy + one-time <checkout>/out migration
      Hardware.swift           logical/physical cores + RAM probe for the compile line
      LauncherSettings.swift   small persisted state (language, portable root, installed library + bundle ID, last IPA + signed shell for refresh signing)
      CommandRunner.swift      async Process wrapper + mock runner
      Toolchain.swift          auto-detected tools + readiness probe + Team ID detection
      PackBackend.swift        typed 3ds2apple-pack CLI wrapper + JSON parsing (incl. SMDH displayNames/publisher/coverPath)
      GameInfoWriter.swift     launcher -> shell GameInfo.json (push layout)
      PushPlanner.swift        Documents/Games/TITLEID (ROM/cover/GameInfo) + Documents/data/TITLEID (textures)
      InstallBackend.swift     signed shell build, IPA inspection, codesign + devicectl, in-place refresh signing, Apple error mapper
      ShellRuntime.swift       pinned MoltenVK.framework source + embedding / Metal-HUD readiness verification
      DeviceBridge.swift       devpush contract v1 client (NDJSON) + mock bridge
      MockBackends.swift       deterministic fixtures, mock CLI/installer/bridge
      SelfCheck*.swift         headless logic + flow + i18n checks
      Localization.swift       LauncherLanguage + complete en / zh-Hans strings
      SnapshotRenderer.swift   offscreen SwiftUI screenshots (en/zh, dark/light)
      Views/                   theme, components, centered-tab shell + readiness light, Library, Deploy, minimal Settings
    Resources/                 app icon (.icns/.png) + en/zh-Hans InfoPlist.strings
    scripts/vm-build.sh        Release build + self-check + screenshots + .app/licence-text ZIP in out/launchers
    scripts/make-app-icon.sh   regenerate the icon from the iOS app icon
    screenshots/               generated non-game UI evidence (committed)

## Evidence / QA

> **Local evidence policy:** only the current 0.6.6 release evidence is kept locally
> (`verification-0.6.6/`); 0.6.5 and earlier local evidence was removed by the
> keep-only-latest cleanup (2026-12-23 for 0.6.5). Earlier sections below are retained
> as history; release details and downloadable assets are in GitHub Releases/tags.

### launcher 0.6.6 build 1 (0.6.6 release, 2026-12-23)

The 0.6.6 package on the macOS VM (macOS 26.7.3, Xcode 26.6, headless; VM repo
`741d41b`, shell `f62b72be…`):

- xcodebuild: BUILD SUCCEEDED (Release), 0 errors; universal binary
  (x86_64 + arm64, 10,011,648-byte executable, sha256
  §c578772147d34855ecbc8fa833311a639797f94c902372d1e524148e40b1cbcf§), bundle
  com.kratos.3ds2apple.launcher, version 0.6.6 build 1.
- embedded MoltenVK.framework: 4,822,128 bytes, sha256
  `6cd5888490d08b36356d04c50c05e2eda5b9bcb3d0338ece693a28987de96aff`,
  copied from the pinned ROM-free shell template `f62b72be…` (0.6.6 build 1).
- self-check: **342/342 checks passed** (exit 0), including the shell-runtime
  identity check and the update apply/rollback matrix; the packaged app, freshly
  extracted from the ZIP, also passed **342/342**.
- screenshots: 18 mock non-game frames rendered during the VM build (dark + light,
  English + Simplified Chinese); filenames and sizes are logged in
  `macos-build-0.6.6.log` and the PNG set is archived under `macos-frames-0.6.6/`
  in the host release evidence directory.
- artifact: the 0.6.6 release asset `3ds2apple-0.6.6-macos-universal.zip`
  (6,742,721 bytes, sha256
  `ae24a9fbbea40a1ee750a7a9a65abb62aa5b2f5ac20a78683f42177bdebd23ce`, 21 entries:
  `.app` + four licence texts at the ZIP root + `licenses/Apache-2.0.txt`, all
  matching the repository byte-for-byte).
- real-device use and deployment: the 0.6.6 launcher follows the verified path
  confirmed by the maintainers on 2026-12-21 (see **Real-device deployment** below).
- evidence: `verification-0.6.6/release-0.6.6/` (`macos-build-0.6.6.log`,
  `macos-frames-0.6.6/`, `3ds2apple-launcher-0.6.6-macos-app.zip`) and
  `out/release/v0.6.6/3ds2apple-0.6.6-macos-universal.zip`.

### launcher 0.6.5 build 1 (0.6.5 release, 2026-12-22)

The 0.6.5 package on the macOS VM (macOS 26.7.3, Xcode 26.6, headless; VM repo
`fc74e2ff00a987ecfbda406e7bf76a60030825b4`, shell `e1ac795b…`):

- xcodebuild: BUILD SUCCEEDED (Release), 0 errors; universal binary
  (x86_64 + arm64, 9,919,712-byte executable), bundle
  com.kratos.3ds2apple.launcher, version 0.6.5 build 1.
- embedded MoltenVK.framework: 4,822,128 bytes, sha256
  `6cd5888490d08b36356d04c50c05e2eda5b9bcb3d0338ece693a28987de96aff`,
  copied from the pinned ROM-free shell template `e1ac795b…` (0.6.5 build 1).
- self-check: **287/287 checks passed** (exit 0), including the shell-runtime
  identity check and the update apply/rollback matrix; the packaged app, freshly
  extracted from the ZIP, also passed **287/287**.
- screenshots: 18 mock non-game frames rendered during the VM build (dark + light,
  English + Simplified Chinese); filenames and sizes were logged in
  `macos-build-0.6.5.log` and the PNG set was archived under `macos-frames-0.6.5/`
  in the 0.6.5 release evidence (removed from this host by the 2026-12-23
  keep-only-0.6.6 cleanup; history is in GitHub `v0.6.5`).
- artifact: the 0.6.5 release asset `3ds2apple-0.6.5-macos-universal.zip`
  (6,701,786 bytes, sha256
  `73ad865987a68c684808424de975f67336de9b94861e7ebe3220dbae561d9488`, 21 entries:
  `.app` + four licence texts at the ZIP root + `licenses/Apache-2.0.txt`, all
  matching the repository byte-for-byte).
- real-device use and deployment: the 0.6.5 launcher follows the verified path
  confirmed by the maintainers on 2026-12-21 (see **Real-device deployment** below).
- public record: the `v0.6.5` release and tag
  (https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.5). The 0.6.5 local
  evidence (build log, frames, asset) was removed by the 2026-12-23 keep-only-0.6.6
  cleanup; release details and downloadable assets remain on GitHub.

### launcher 0.6.4 build 1 (0.6.4 release, 2026-12-21)

The 0.6.4 package on the macOS VM (macOS 26.7.3, Xcode 26.6, headless; VM repo
`a71dbd19ace3701d685c42bff1850b9cba5cc6ef`, shell `896bae09…`):

- xcodebuild: BUILD SUCCEEDED (Release), 0 errors; universal binary
  (x86_64 + arm64, 9,919,712-byte executable), bundle
  com.kratos.3ds2apple.launcher, version 0.6.4 build 1.
- embedded MoltenVK.framework: 4,822,128 bytes, sha256
  `6cd5888490d08b36356d04c50c05e2eda5b9bcb3d0338ece693a28987de96aff`,
  copied from the pinned ROM-free shell template `896bae09…` (0.6.4 build 1).
- self-check: **287/287 checks passed** (exit 0), including the shell-runtime
  identity check and the update apply/rollback matrix; the packaged app, freshly
  extracted from the ZIP, also passed **287/287**.
- screenshots: 18 mock non-game frames rendered during the VM build (dark + light,
  English + Simplified Chinese); filenames and sizes are logged in
  `macos-build.log`; no PNG set is archived in the host evidence directory.
- artifact: the 0.6.4 release asset `3ds2apple-0.6.4-macos-universal.zip`
  (6,697,989 bytes, sha256
  `eb501a7d8e9c9f97d390b246a5ed3fabf97110845b4fda72a2ecca65aa5d42bc`, 21 entries:
  `.app` + four licence texts at the ZIP root + `licenses/Apache-2.0.txt`, all
  matching the repository byte-for-byte).
- real-device use and deployment: the 0.6.4 launcher follows the verified path
  confirmed by the maintainers on 2026-12-21 (see **Real-device deployment** below).
- public record: the `v0.6.4` release and tag
  (https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.4).

### launcher 0.6.3 build 1 (0.6.3 release, 2026-12-21)

The 0.6.3 package on the macOS VM (macOS 26.7.3, Xcode 26.6, headless; VM repo
`1ba6e15`, shell `04f621b3…`):

- xcodebuild: BUILD SUCCEEDED (Release), 0 errors; universal binary
  (x86_64 + arm64, 9,919,712-byte executable), bundle
  com.kratos.3ds2apple.launcher, version 0.6.3 build 1.
- embedded MoltenVK.framework: 4,822,128 bytes, sha256
  `6cd5888490d08b36356d04c50c05e2eda5b9bcb3d0338ece693a28987de96aff`,
  copied from the pinned ROM-free shell template `04f621b3…` (0.6.3 build 1).
- self-check: **287/287 checks passed** (exit 0), including the shell-runtime
  identity check and the update apply/rollback matrix; the packaged app, freshly
  extracted from the ZIP, also passed **287/287**.
- screenshots: 18 mock non-game frames rendered during the VM build (dark + light,
  English + Simplified Chinese); filenames and sizes are logged in
  `macos-build.log`; no PNG set is archived in the host evidence directory.
- artifact: the 0.6.3 release asset `3ds2apple-0.6.3-macos-universal.zip`
  (6,693,291 bytes, sha256
  `38311452f8274eb34980ed8876a84298efe2dd5220967b6ed3553182542ca8c5`, 21 entries:
  `.app` + four licence texts at the ZIP root + `licenses/Apache-2.0.txt`, all
  matching the repository byte-for-byte).
- real-device use and deployment: confirmed by the maintainers on 2026-12-21
  (see **Real-device deployment** below).
- public record: the `v0.6.3` release and tag
  (https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.3).

### launcher 0.1.5 build 1 (0.1.5 release, 2026-11-20)

The 0.1.5 package on the macOS VM (macOS 26.7.3, Xcode 26.6, headless):

- xcodebuild: BUILD SUCCEEDED (Release), 0 errors; universal binary
  (x86_64 + arm64), bundle com.kratos.3ds2apple.launcher, version 0.1.5 build 1.
- self-check: **212/212 checks passed** (exit 0), including the shell-runtime
  identity check: the pinned ROM-free shell template is exactly 6,259,066 bytes,
  sha256 72b08c96…, package version 0.1.5; the packaged app, freshly extracted
  from the ZIP, also passed 212/212.
- screenshots: 18 non-game PNGs regenerated; the Settings version label shows
  "Version 0.1.5 (1)".
- artifact: out/launchers/3ds2apple-launcher-0.1.5-macos-app.zip
  (5,532,777 bytes, sha256
  bba678ce0862794b2de73a2901bf25410db355900a31c3a50254725cb9e6407c); GitHub
  Release v0.1.5. Real-device acceptance had not yet been run at that point;
  use and deployment were confirmed later (2026-12-21).
### launcher 0.1.5-beta1 build 1 (local 0.1.5-beta1 pre-release, 2026-11-20)

The 0.1.5-beta1 package on the macOS VM (macOS 26.7.3, Xcode 26.6, headless):

- xcodebuild: BUILD SUCCEEDED (Release), 0 errors; universal binary
  (x86_64 + arm64, 7,155,312-byte executable), bundle
  com.kratos.3ds2apple.launcher, version 0.1.5 build 1.
- self-check: **212/212 checks passed** (exit 0), including the shell-runtime
  identity check: the pinned ROM-free shell template is exactly 6,141,225 bytes,
  sha256 21ee0de8…, carries the pinned 4,822,128-byte MoltenVK 1.4.2 framework
  (sha256 6cd58884…), keeps the Metal HUD + Documents file-sharing keys and
  reports CFBundleShortVersionString 0.1.5 / CFBundleVersion 1. The packaged
  app, freshly extracted from the ZIP, also passed 212/212.
- screenshots: 18 non-game PNGs regenerated; the Settings version label changed
  to "Version 0.1.5 (1)", so the four Settings screenshots changed and the other
  fourteen stayed byte-identical.
- artifact: out/launchers/3ds2apple-launcher-0.1.5-beta1-macos-app.zip
  (5,532,861 bytes, sha256
  1176c7e74602ca99b50ee5f7aa6e214e44d221604b96915c7bd62b679f7030bc), one .app
  plus LICENSE/NOTICE/THIRD_PARTY.md at the ZIP root (THIRD_PARTY.md is the new
  397,553-byte file with the Rust transitive licence list). Only packaging,
  compliance and tooling changed since 0.1.4, so game behaviour is expected to
  be identical. Real-device acceptance had not yet been run at that point;
  use and deployment were confirmed later (2026-12-21).

### launcher 0.1.4 build 1 (0.1.4 release, 2026-11-19)

The 0.1.4 package on the macOS VM (macOS 26.7.3, Xcode 26.6, headless):

- xcodebuild: BUILD SUCCEEDED (Release), 0 errors; universal binary
  (x86_64 + arm64, 7,155,136-byte executable), bundle
  com.kratos.3ds2apple.launcher, version 0.1.4 build 1.
- self-check: **212/212 checks passed** (exit 0), including the shell-runtime
  identity check: the pinned ROM-free shell template is exactly 6,141,211 bytes,
  sha256 8f3e24a3…, carries the pinned 4,822,128-byte MoltenVK 1.4.2 framework
  (sha256 6cd58884…), keeps the Metal HUD + Documents file-sharing Info.plist keys
  and reports CFBundleShortVersionString 0.1.4 / CFBundleVersion 1. The packaged
  app, freshly extracted from the ZIP, also passed 212/212.
- screenshots: 18 non-game PNGs, English + Simplified Chinese, dark + light;
  the Settings version label is unchanged ("Version 0.1.4 (1)"), so all 18 stayed
  byte-identical to the committed ones (no regeneration needed).
- artifact: out/launchers/3ds2apple-launcher-0.1.4-macos-app.zip
  (5,509,291 bytes, sha256
  d7e006323597076fcbeeaa7327abc98c10b3cd8689ccd56a2b1cd5df1023a0f3), one .app
  plus LICENSE/NOTICE/THIRD_PARTY.md at the ZIP root (19 entries, 13,996,641 bytes
  uncompressed) including Contents/Resources/MoltenVK.framework. The launcher
  embeds the MoltenVK framework; local AOT builds still require a checkout + Xcode
  + the built tools (the package does not bundle them). Real-device acceptance
  had not yet been run at that point; use and deployment were confirmed later
  (2026-12-21).

### launcher 0.1.4-beta2 build 1 (local 0.1.4-beta2 pre-release, 2026-11-19)

The 0.1.4-beta2 package on the macOS VM (macOS 26.7.3, Xcode 26.6, headless):

- xcodebuild: BUILD SUCCEEDED (Release), 0 errors; universal binary
  (x86_64 + arm64, 7,155,312-byte executable), bundle
  com.kratos.3ds2apple.launcher, version 0.1.4 build 1 (the numeric CFBundle
  version; the product version is 0.1.4-beta2).
- self-check: **212/212 checks passed** (exit 0), including the shell-runtime
  identity check: the pinned ROM-free shell template is exactly 6,141,225 bytes,
  sha256 350009ba…, carries the pinned 4,822,128-byte MoltenVK 1.4.2 framework
  (sha256 6cd58884…), keeps the Metal HUD + Documents file-sharing Info.plist keys
  and reports CFBundleShortVersionString 0.1.4 / CFBundleVersion 1. The packaged
  app, freshly extracted from the ZIP, also passed 212/212.
- screenshots: 18 non-game PNGs, English + Simplified Chinese, dark + light;
  the bundle version shown in Settings is unchanged ("Version 0.1.4 (1)"), so all
  18 stayed byte-identical to the committed ones (no regeneration needed).
- artifact: out/launchers/3ds2apple-launcher-0.1.4-beta2-macos-app.zip
  (5,509,373 bytes, sha256
  d639595ae33fbe4cd1ff6ce93d006e49ade19ee48d084541b9d20eff31545c4b), one .app
  plus LICENSE/NOTICE/THIRD_PARTY.md at the ZIP root (19 entries, 13,996,817 bytes
  uncompressed) including Contents/Resources/MoltenVK.framework. The launcher
  embeds the MoltenVK framework; local AOT builds still require a checkout + Xcode
  + the built tools (the package does not bundle them). Real-device acceptance
  had not yet been run at that point; use and deployment were confirmed later
  (2026-12-21).

### launcher 0.1.4-beta1 build 1 (local 0.1.4-beta1 pre-release, 2026-11-19)

The 0.1.4-beta1 package on the macOS VM (macOS 26.7.3, Xcode 26.6, headless):

- xcodebuild: BUILD SUCCEEDED (Release), 0 errors; universal binary
  (x86_64 + arm64, 7,155,312-byte executable), bundle
  com.kratos.3ds2apple.launcher, version 0.1.4 build 1 (the numeric CFBundle
  version; the product version is 0.1.4-beta1).
- self-check: **212/212 checks passed** (exit 0), including the shell-runtime
  identity check: the pinned ROM-free shell template is exactly 6,140,904 bytes,
  sha256 2b80bdf8…, carries the pinned 4,822,128-byte MoltenVK 1.4.2 framework
  (sha256 6cd58884…), keeps the Metal HUD + Documents file-sharing Info.plist keys
  and reports CFBundleShortVersionString 0.1.4 / CFBundleVersion 1. The packaged
  app, freshly extracted from the ZIP, also passed 212/212.
- screenshots: 18 non-game PNGs, English + Simplified Chinese, dark + light
  (Library SMDH icons/names/publisher; Deploy hardware line and GameInfo push
  steps; Settings "Version 0.1.4 (1)" + data folder + compile hardware); the 4
  Settings shots were regenerated for 0.1.4, the other 14 stayed byte-identical.
- artifact: out/launchers/3ds2apple-launcher-0.1.4-beta1-macos-app.zip
  (5,509,368 bytes, sha256
  000a46a36c2272024477a81fb3d72174a3aa945f9c873b508640e92439616978), one .app
  plus LICENSE/NOTICE/THIRD_PARTY.md at the ZIP root (19 entries, 13,996,817 bytes
  uncompressed) including Contents/Resources/MoltenVK.framework. The launcher
  embeds the MoltenVK framework; local AOT builds still require a checkout + Xcode
  + the built tools (the package does not bundle them). Real-device acceptance
  had not yet been run at that point; use and deployment were confirmed later
  (2026-12-21).

### launcher 0.1.3 build 1 (final 0.1.3 release, 2026-11-18)

The 0.1.3 package on the macOS VM (macOS 26.7.3, Xcode 26.6, headless):

- xcodebuild: BUILD SUCCEEDED (Release), 0 errors; universal binary
  (x86_64 + arm64, 7,155,520-byte executable), bundle
  com.kratos.3ds2apple.launcher, version 0.1.3 build 1.
- self-check: **212/212 checks passed** (exit 0), including the shell-runtime
  identity check: the pinned ROM-free shell template is exactly 6,100,961 bytes,
  sha256 54d26a8f…, carries the pinned 4,822,128-byte MoltenVK 1.4.2 framework
  (sha256 6cd58884…), keeps the Metal HUD + Documents file-sharing Info.plist keys
  and reports CFBundleShortVersionString 0.1.3 / CFBundleVersion 1. The packaged
  app, freshly extracted from the ZIP, also passed 212/212.
- screenshots: 18 non-game PNGs, English + Simplified Chinese, dark + light
  (Library SMDH icons/names/publisher; Deploy hardware line and GameInfo push
  steps; Settings "Version 0.1.3 (1)" + data folder + compile hardware); the 4
  Settings shots were regenerated for 0.1.3, the other 14 stayed byte-identical.
- artifact: out/launchers/3ds2apple-launcher-0.1.3-macos-app.zip
  (5,509,112 bytes, sha256
  913b82c74db5889e04493ed60793c6d8afaa0164e220784e807ff5707e42484b), one .app
  plus LICENSE/NOTICE/THIRD_PARTY.md at the ZIP root (19 entries, 13,996,574 bytes
  uncompressed) including Contents/Resources/MoltenVK.framework. The launcher
  embeds the MoltenVK framework; local AOT builds still require a checkout + Xcode
  + the built tools (the package does not bundle them). Real-device acceptance
  had not yet been run at that point; use and deployment were confirmed later
  (2026-12-21).

### launcher 0.1.2 build 1 (final 0.1.2 release, 2026-11-17)

The 0.1.2 package on the macOS VM (macOS 26.7.3, Xcode 26.6, headless):

- xcodebuild: BUILD SUCCEEDED (Release), 0 errors; universal binary
  (x86_64 + arm64, 7,155,520-byte executable), bundle
  com.kratos.3ds2apple.launcher, version 0.1.2 build 1.
- self-check: **212/212 checks passed** (exit 0), including the shell-runtime
  identity check: the pinned ROM-free shell template is exactly 5,803,595 bytes,
  sha256 843dded9…, carries the pinned 4,822,128-byte MoltenVK 1.4.2 framework
  (sha256 6cd58884…), keeps the Metal HUD + Documents file-sharing Info.plist keys
  and reports CFBundleShortVersionString 0.1.2 / CFBundleVersion 1. The packaged
  app, freshly extracted from the ZIP, also passed 212/212.
- screenshots: 18 non-game PNGs, English + Simplified Chinese, dark + light
  (Library SMDH icons/names/publisher; Deploy hardware line and GameInfo push
  steps; Settings "Version 0.1.2 (1)" + data folder + compile hardware); all 18
  are byte-identical to the committed ones (macOS launcher UI is unchanged).
- artifact: out/launchers/3ds2apple-launcher-0.1.2-macos-app.zip
  (5,509,112 bytes, sha256
  31df25b13846f1414c98e8395686bf4da85ba7d277120a6292c33116b052a2a6), one .app
  plus LICENSE/NOTICE/THIRD_PARTY.md at the ZIP root (19 entries, 13,996,574 bytes
  uncompressed) including Contents/Resources/MoltenVK.framework. The launcher
  embeds the MoltenVK framework; local AOT builds still require a checkout + Xcode
  + the built tools (the package does not bundle them). Real-device acceptance
  had not yet been run at that point (the shared VM has no attached iPhone or
  Apple ID signing assets); it was confirmed later (2026-12-21), and the
  deployment checklist is under **Real-device deployment** below.

### launcher 0.1.1 build 1 (rebuilt 0.1.1, 2026-11-17)

The 0.1.2 package on the macOS VM (macOS 26.7.3, Xcode 26.6, headless):

- xcodebuild: BUILD SUCCEEDED (Release), 0 errors; universal binary
  (x86_64 + arm64, 7,155,472-byte executable), bundle
  com.kratos.3ds2apple.launcher, version 0.1.2 build 1.
- self-check: **212/212 checks passed** (exit 0), including the shell-runtime
  identity check: the pinned ROM-free shell template is exactly 5,800,569 bytes,
  sha256 83a8c86e…, carries the pinned 4,822,128-byte MoltenVK 1.4.2 framework
  (sha256 6cd58884…), keeps the Metal HUD + Documents file-sharing Info.plist keys
  and reports CFBundleShortVersionString 0.1.2 / CFBundleVersion 1. The packaged
  app, freshly extracted from the ZIP, also passed 212/212.
- screenshots: 18 non-game PNGs, English + Simplified Chinese, dark + light
  (Library SMDH icons/names/publisher; Deploy hardware line and GameInfo push
  steps; Settings "Version 0.1.2 (1)" + data folder + compile hardware); the 4
  Settings shots were regenerated for 0.1.2, the other 14 stayed byte-identical.
- artifact: out/launchers/3ds2apple-launcher-0.1.2-macos-app.zip
  (5,509,098 bytes, sha256
  3b027d8c506c7286f387c06b49eb6e679855e32528fee535efd288d27e780cd9), one .app
  plus LICENSE/NOTICE/THIRD_PARTY.md at the ZIP root (19 entries, 13,996,526 bytes
  uncompressed) including Contents/Resources/MoltenVK.framework. The launcher
  embeds the MoltenVK framework; local AOT builds still require a checkout + Xcode
  + the built tools (the package does not bundle them). Real-device acceptance
  had not yet been run at that point (the shared VM has no attached iPhone or
  Apple ID signing assets); it was confirmed later (2026-12-21), and the
  deployment checklist is under **Real-device deployment** below.

### launcher 0.1.1 build 1 (rebuilt 0.1.1, 2026-11-17)

The 0.1.1 package on the macOS VM (macOS 26.7.3, Xcode 26.6, headless):

- xcodebuild: BUILD SUCCEEDED (Release), 0 errors; universal binary
  (x86_64 + arm64, 7,155,584-byte executable), bundle
  com.kratos.3ds2apple.launcher, version 0.1.1 build 1.
- self-check: **212/212 checks passed** (exit 0), including the shell-runtime
  identity check: the pinned ROM-free shell template is exactly 5,628,924 bytes,
  sha256 a7b26136…, carries the pinned 4,822,128-byte MoltenVK 1.4.2 framework
  (sha256 6cd58884…), keeps the Metal HUD + Documents file-sharing Info.plist keys
  and reports CFBundleShortVersionString 0.1.1 / CFBundleVersion 1. The packaged
  app, freshly extracted from the ZIP, also passed 212/212.
- screenshots: 18 non-game PNGs, English + Simplified Chinese, dark + light
  (Library SMDH icons/names/publisher; Deploy hardware line and GameInfo push
  steps; Settings "Version 0.1.1 (1)" + data folder + compile hardware); the
  rebuild regenerated all 18 shots byte-identically to the committed ones.
- artifact: out/launchers/3ds2apple-launcher-0.1.1-macos-app.zip
  (5,509,099 bytes, sha256
  720a9472c2488c846577f8566dec6bf8df1b8970e9a5c4872a91fa8b2b14da95), one .app
  plus LICENSE/NOTICE/THIRD_PARTY.md at the ZIP root (19 entries, 13,996,638 bytes
  uncompressed) including Contents/Resources/MoltenVK.framework. The launcher
  embeds the MoltenVK framework; local AOT builds still require a checkout + Xcode
  + the built tools (the package does not bundle them). Real-device acceptance
  had not yet been run at that point (the shared VM has no attached iPhone or
  Apple ID signing assets); it was confirmed later (2026-12-21), and the
  deployment checklist is under **Real-device deployment** below.

### launcher 0.1.0 build 1 (product version reset, 2026-11-16)

The rebuilt 0.1.0 build 1 package on the macOS VM (Xcode 26.6, headless):

- xcodebuild: BUILD SUCCEEDED (Release), 0 errors; universal binary
  (x86_64 + arm64, 7,154,240-byte executable), bundle
  com.kratos.3ds2apple.launcher, version 0.1.0 build 1.
- self-check: **207/207 checks passed** (exit 0), including the shell-runtime
  identity check: the pinned ROM-free shell template is exactly 5,487,673 bytes,
  sha256 b54a00f4…, carries the pinned 4,822,128-byte MoltenVK 1.4.2 framework
  (sha256 6cd58884…), keeps the Metal HUD + Documents file-sharing Info.plist keys
  and reports CFBundleShortVersionString 0.1.0 / CFBundleVersion 1. The packaged
  app, freshly extracted from the ZIP, also passed 207/207.
- screenshots: 18 non-game PNGs, English + Simplified Chinese, dark + light
  (Library SMDH icons/names/publisher, Deploy hardware line, Settings
  "Version 0.1.0 (1)" + data folder + compile hardware); the 4 Settings shots were
  regenerated for the reset, the other 14 stayed byte-identical.
- artifact: out/launchers/3ds2apple-launcher-0.1.0-macos-app.zip
  (5,498,294 bytes, sha256
  d44416dd7120f2492a2016577eece1ef60c823593a1543154edd6677a88439f7), one
  .app only (16 entries, 13,973,837 bytes uncompressed) including
  Contents/Resources/MoltenVK.framework. The launcher embeds the MoltenVK
  framework; local AOT builds still require a checkout + Xcode + the built tools
  (the package does not bundle them). The already-published 0.1.0 asset predates the
  licence-text packaging change; releases from 0.1.1 on carry
  LICENSE/NOTICE/THIRD_PARTY.md at the ZIP root.
- real-device acceptance had not yet been run at that point: the shared VM has no
  attached iPhone and no Apple ID signing assets. Signing/install/push need the
  player's own Xcode account and a USB device; it was confirmed later (2026-12-21),
  and the deployment checklist is under **Real-device deployment** below.
- raw VM logs: /tmp/zl-010-build.log, /tmp/zl-launcher-selfcheck.log,
  /tmp/zl-launcher-selfcheck-packaged.log; copied to
  out/launchers/build-logs-macos-0.1.0/ in the WSL tree.

### historical: pre-reset 0.2.4 build 7 record

The Windows-0.2.4-sync revision (launcher 0.2.4, **build 7** with the task-8
forced re-import self-heal) on the macOS VM (Xcode 26.6, headless), 2026-11-16:

- xcodebuild: BUILD SUCCEEDED (Release), 0 errors; universal binary
  (x86_64 + arm64, 7,120,032-byte executable), bundle
  com.kratos.3ds2apple.launcher, version 0.2.4 build 7.
- self-check: **207/207 checks passed** (exit 0), including the new checks for
  portable data root resolution/fallback/migration, SMDH displayNames/publisher/
  coverPath parsing, localized name selection, the hardware line and the
  re-import `--force` path (first import never forces; re-importing an existing
  game forces the pack CLI so an old SMDH cover is re-extracted in place and the
  built GamePack is kept). The packaged app, freshly extracted from the ZIP, also
  passed 207/207.
- screenshots: 18 non-game PNGs, English + Simplified Chinese, dark + light:
  Library (SMDH icons, localized names, publisher; populated/empty/red light),
  Deploy selection (hardware line) / running / Done / failed, minimal Settings
  (Version 0.2.4 (6), data folder, compile hardware).
- portable data root: the headless run logs
  `data root: /tmp/zl-launcher-data-vm [explicit]`; the live app resolves
  `<app folder>/3ds2apple-data` first and falls back to Application Support.
  The migration self-check adopts a synthetic old `<checkout>/out` tree without
  touching it (packages + cover.png adopted, `work/` scratch skipped, marker
  written once).
- shell template pin at that time: `out/shell/3ds2apple-shell.ipa` 0.2.3
  build 11 (5,487,675 bytes, sha256 831357db…); the embedded
  Frameworks/MoltenVK.framework is still the pinned 4,822,128-byte MoltenVK 1.4.2
  (sha256 6cd58884…). The 0.1.0 build 1 rebuild is pinned at the top of this
  section.
- artifact: out/launchers/3ds2apple-launcher-0.2.4-macos-app.zip
  (5,495,796 bytes, sha256
  8c34398f7a25709598626769adc56d146ea89ff9f3718313c7c0d796f719d28b), one
  .app only (16 entries, 13,939,629 bytes uncompressed) including
  Contents/Resources/MoltenVK.framework. The shell template still came from the
  checkout (the package does not bundle the local AOT toolchain or shell template).

## Real-device deployment

**Status: verified.** The maintainers confirmed the macOS launcher works for
real-device use and deployment on a real Mac + iPhone (2026-12-21); the 0.6.6
release asset is the current verified package. The 0.1.x records above predate that
confirmation and are kept as history only. The shared build VM has no attached
iPhone or Apple ID signing assets, so the VM covers the Release build, the 342/342
self-checks and the 18 mock frames rendered and logged during the VM build rather
than a device run.

The checklist below documents the deployment flow and triage notes; use it to
verify a new build or diagnose a deployment on your own Mac + iPhone.
Prerequisites: macOS 13+; Xcode 15+ signed in to your own Apple ID (automatic
signing + `devicectl`); Apple clang; `xcodegen`; an iPhone/iPad on iOS 16+ with
Developer Mode enabled; USB cable; the checkout with `build/ios/libzakuro_ios.a`
built and the helper tools (`3ds2apple-pack`, `devpush`, 3dsrecomp; building them
needs Rust/cargo, and `libzakuro_ios.a` needs the `aarch64-apple-ios` target —
prebuilt binaries need no cargo at Deploy; see `scripts/README.md`); decrypted
ROMs you own. The release `.app` does not bundle the local AOT toolchain and is
not notarised (macOS 13/14: right-click → Open; macOS 15+: System Settings →
Privacy & Security → Open Anyway).

1. Library -> Import a ROM: the card appears with the ROM's SMDH cover icon, the
   localized title for the app language and the publisher (remove is optional;
   there is no rename).
2. Deploy -> select one or two games -> press 一键部署 / Deploy selected.
3. Expected: the Deploy page shows the detected hardware line (cores · RAM ·
   3dsrecomp auto-parallelism); preflight shows the detected Team ID and device;
   step 2 builds the GamePacks; step 3 composes one IPA under
   `<portable-data>/ipa`; step 4 reports "N pack(s), schema-2 catalogue, no ROM";
   step 5 installs and shows the actual installed bundle ID; step 6 pushes
   GameRom + GameInfo per game; step 7 says 可以打开手机 App 游玩 / Ready to play.
   Settings > About shows the resolved data folder and the compile hardware.
4. Device triage: 9120 -> re-sign-in Xcode Accounts; 9401 -> trust/Developer
   Mode/free-account limit; "no signing assets" -> add Apple ID in Xcode; device
   not found -> cable/Trust/unlock; push stall -> reconnect and retry (the push
   is idempotent, GameInfo goes last).
5. Re-deploying with a different selection re-composes the IPA; pushed Documents
   data is kept. After a clean app reinstall, re-deploy to push the data again.
6. Cleanup: no ROM/IPA/dylib/GameInfo.json from a test may be committed to git.

Build commands for the launcher are above; the end-user flow is documented in
the root [README.md](../../README.md).

## Licensing / attribution

GPL-3.0-or-later from 0.6.1, same as the repository (0.6.0 and earlier releases
were Apache-2.0; see [THIRD_PARTY_LICENSES.md](../../THIRD_PARTY_LICENSES.md)).
The launcher embeds the unmodified MoltenVK 1.4.2 framework (Apache-2.0) from the
pinned shell template and runs local GamePack builds with 3dsrecomp (MIT) and the
3ds2apple-pack CLI from this repository; apart from MoltenVK and Xcode's own
tooling, no third-party code is compiled into the app. The S2Arm-study checkout
(Apache-2.0) was read as an architectural reference only; no source was copied.
The Azahar/Citra NWM_UDS port lives in the iOS runtime, not in this launcher.
Signing is done by Apple's Xcode tooling with the user's own Apple ID; the official
Impactor is never bundled by this app. The app icon reuses the project's own iOS
shell icon.

> **0.7.0 PC-free export**: the Windows/Linux launchers export the signed-GamePack `.32a` (schema v3) today; the macOS SwiftUI launcher does not yet expose the PC-free export format (follow-up). Use the Windows or Linux launcher for PC-free exports until the SwiftUI implementation lands.
