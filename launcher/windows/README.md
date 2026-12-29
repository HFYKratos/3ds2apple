# 3ds2apple launcher for Windows (MVP)

Status: **launcher 0.6.6 build 1 (0.6.6 release, 2026-12-23)** — current package:
`out/release/v0.6.6/3ds2apple-windows-x64.zip` **155,963,683 B**, SHA-256
`24a993b7698898caa719e9eb40f8d3e86a583a5031dbc41273731c91222be750` (6 entries:
`3ds2apple-launcher.exe` 161,814,584 B / `a89d8388…` + `LICENSE`, `NOTICE`,
`THIRD_PARTY.md`, `THIRD_PARTY_LICENSES.md`, `licenses/Apache-2.0.txt`), embedding
the 0.6.6 build 1 shell template (`f62b72be…`, 8,727,753 B). Windows core tests
**583/583 pass**; clean-folder `--self-test` **47 PASS / 0 FAIL / 0 WARN** on
Linux/WSL and natively on the Windows VM. Portable data
folder beside the exe (LocalAppData only when read-only, with one-time migration),
hardware-aware compile line (cores/RAM + 3dsrecomp auto-parallelism), ROM metadata UI
from the pack CLI (SMDH `cover.png` icon, localized `displayNames`, `publisher`; no
editable name box), and the 0.2.5 (pre-reset numbering) SMDH icon fix: the pack CLI now
decodes the large icon at SMDH `0x24C0` with the 8x8-tile/Morton pixel layout, so
Library covers are the real game icons. Re-importing a
game that is already in the library passes `--force`, which re-extracts a stale extracted
cover and keeps an existing built GamePack (a user-supplied cover is never overwritten).
The legacy Build Agent path (`builder/{agent,cli,linux,windows}`, `MacAgent*` providers)
is deleted; the local 3dsrecomp + LLVM/LLD build is the only path and the single-file
exe no longer embeds `builder-windows.exe` (~1.24 MB smaller).
0.1.2 added Library **Build now / Build all** with a recorded
build-compatibility cache (see below) and removes every device identifier from the
UI, log and diagnostics export. The launcher adds a Deploy
**Stop** action (cancels the running step and terminates its tool process tree) and
window-close cleanup (a running deploy is stopped and its 3dsrecomp/clang/lld/
devpush/plumesign processes are terminated before the launcher exits), and merges the
two duplicate "not built yet" Library strings into one status line. This checkout compiles cleanly (0 errors, warnings as
errors) and its **583 unit/integration tests pass**. The packaged single-file exe runs its clean-folder
`--self-test` on Linux/WSL with the embedded payload (**47 PASS / 0 FAIL / 0 WARN**), and on a
Windows host natively through `scripts/release/win-selftest.sh` / `winvm.sh selftest`
(**47 PASS / 0 FAIL / 0 WARN**; 0.6.6 evidence under `verification-0.6.6/release-0.6.6/windows/`).
The UI has exactly two sections (Library, Deploy) plus a Settings page; it is
localized (English / 简体中文) and uses the iOS app icon. The Library has one **Export** action per built game that opens a format/destination
dialog (a portable `.32a` build package or an unsigned single-game IPA), one header
**Import** whose picker accepts decrypted ROMs (.3ds/.cci/.ncch/.cxi/.cia, multi-select)
and `.32a` build packages (dispatched by extension), **Build now** on every card and
a red destructive **Remove**; the advanced AOT build settings moved from Deploy to
Settings. The user-facing package is a ZIP
with exactly one self-contained exe (the 0.6.6 package: 155,963,683 B, SHA-256
`24a993b7698898caa719e9eb40f8d3e86a583a5031dbc41273731c91222be750`; the exe is
161,814,584 B, SHA-256 `a89d8388…`; it embeds the LLVM 23.1.7 Windows toolchain,
which dominates its size; early package sizes: 0.1.5 157,455,106 B, 0.1.4 157,292,331 B).
The Windows 11 device path (import, local compile, Impactor signing, devpush and
launch) was verified by the maintainers on the 0.1.0 build and exercised through the
0.6.x releases; current 0.6.6 evidence lives under `verification-0.6.6/` (WinVM
47 PASS/0 FAIL/0 WARN + host clean-folder self-test). The shipped public Windows
screenshots remain the 0.6.2 baseline under `docs/assets/screenshots/`; the older
`docs/ui/v4-*.png` captures (developer-only `--ui-smoke` mode) predate the one-dialog
Export/Import flow and the Settings build options and are kept as history. Device
acceptance steps: see the root [README.md](../../README.md) usage section.

Architecture correction (Lead, 2026-11-14): iOS cannot dlopen a loose unsigned
dylib from Documents. The **GamePack.dylib lives inside the signed app IPA**
(Frameworks/GamePack-<TITLEID>.dylib + bundle GameCatalog.json); Documents only
receives the user's **GameRom.cci/GameRom.cia + optional cover.png + GameInfo.json** (the
manifest is pushed last). Adding/removing a game
recomposes and reinstalls the IPA; pushed ROM data is expected to survive an
overwrite install/update (a clean uninstall clears app data; verify on device).

The pushed `GameInfo.json` now also carries the base metadata the launcher
already read from the ROM's SMDH at import time, so the iOS library card needs no
ROM parsing at all: `displayName` (the SMDH title for the launcher's current UI
language, English fallback), `displayNames` (every localized SMDH title, the
original languages preserved), `publisher`, optional `region` (from the SMDH
region-lockout bits, e.g. `EU` / `US` / `EU+AU` / `region-free`; omitted when
unknown), optional `cover` (the pushed `cover.png` file name; the icon is local
user data and is never committed), `rom.size`/`rom.sha256` (the real pushed data,
re-checked by the shell), `launcherVersion` and `pushedAt`. `schemaVersion` stays
1, every added field is optional, and older manifests keep parsing.

For **streaming-sized ROMs at or above 1 GiB** the pushed manifest records
`rom.size` but deliberately omits the optional `rom.sha256`: the shell would
otherwise SHA-256 the whole multi-GB file at startup (observed as iOS jetsam
before streaming began). Schema 1 already treats `rom.size` and `rom.sha256`
as optional, so old shells remain compatible; ordinary small ROMs still include
the hash, and the launcher's own build identity/deploy marker keeps the full
source-ROM hash independently.

Shell-template identity is validated before signing: version >= 0.1.0, build >= 1
(manifest and Info.plist), bundle catalogue schema 2 + empty for the template, no
Roms/. The current template is **0.6.6 build 1** — `out/shell/3ds2apple-shell.ipa`
**8,727,753 B**, SHA-256
`f62b72be710160837474facdae800df32a63ed8645bc76243993bc01c75e74fe` (manifest 263 B /
`60655908…`, 31 entries, empty catalogue `{"schemaVersion":2,"games":[]}`, app binary
22,331,080 B; copied to `launcher/windows/shell/` for staging). It is built from the
0.6.6 product tree (T1_15 `d7434d58…`, 15 patch groups) with
CFBundleShortVersionString / ThreeDS2ApplePackageVersion = 0.6.6, CFBundleVersion 1,
and contains `Frameworks/MoltenVK.framework` (4,822,128 B; GPU renderer + Metal HUD);
`IpaComposer` copies
every non-GamePack template entry, so the framework survives composition and is signed
with the app. Device identifiers (UDID, usbmux id, serial number, ECID) are never
written to the UI, the launcher log or the diagnostics export: UI/log text uses a
non-identifying description such as `iPhone (USB)`, and a full identifier only ever
travels as an internal devpush/plumesign command argument.

## What it does

1. **Library**: the header has one **Import** action. Its picker accepts decrypted ROMs
   (.3ds/.cci/.ncch/.cxi/.cia, multi-select) and `.32a` build packages, and the extension
   decides the path: ROMs are read header-only (title ID, product code, name) by the
   existing 3ds2apple-pack CLI and added to the library without copying the ROM, while a
   `.32a` goes through the build-package import and its replace-conflict flow. An imported
   package whose `manifest.json` matches the current build recipe also restores its build
   record: the import status confirms the build cache is recorded (or explains a
   mismatch/legacy package) and **Build now**/**Deploy** reuse its GamePack instead of
   recompiling. Missing or
   unsupported files are reported and nothing is imported for them; re-importing a ROM
   already in the library refreshes its SMDH metadata. **Build now** on one card
   or **Build all** in the header compiles the GamePack ahead of a deploy and shows
   progress plus the recorded cache state. Cards show the title, publisher, ROM size,
   GamePack size/state and the build-cache label (`Built · cache b1a2b3c4` or the exact
   reason a rebuild is needed); a game that was never built shows one combined status
   line, and the **Export** button stays disabled until a real GamePack exists (the card
   says to build first). **Export** opens the format/destination dialog described below;
   **Remove** is the red destructive card action with its confirmation. The action row
   wraps instead of overflowing at the 900 px minimum window width. SHA-256 values stay
   in the verification/log output and are not shown as raw digests in the UI.
   Install/push actions stay on the Deploy page.
2. **Deploy**: the page opens with a prerequisite panel — five green/red status lights
   (iPhone/iPad connected over USB, signing tools pinned to the Impactor v2.7.3 SHA-256,
   local build toolchain, devpush device bridge, shell template) with one short fix hint
   on every red row; **Refresh status** re-probes everything (opening Deploy does too) and
   **Open Impactor** covers the Apple-ID login the launcher cannot detect. Then tick one
   or many library games and press **一键部署 / Deploy selected**. The launcher first reads
   the connected phone (installed app version, installed games, deploy marker) and skips
   every step that is already current - the "Device state" card shows what it found and
   what the run will do (see "Device-aware incremental deploy" below). One action then runs,
   in order, with a live per-step state and one Retry button on failure:
   - compile each selected game locally (3dsrecomp + open-source LLVM/LLD on this PC; real
     packs already built are reused, including packs restored from an imported `.32a`
     build cache). The old macOS Build Agent / preview choices are gone
     and there is no silent fallback — a missing toolchain is one actionable error.
   - compose one ROM-free app IPA from the pinned shell template + all selected packs +
     a schema-2 GameCatalog.json, and **verify the packs + catalogue before signing**.
     The composed catalogue never carries a bundled-ROM `romFile` (nor
     `romSha256`/`romBytes`), even for packs restored from an imported `.32a`
     that embeds its GameRom: that provenance only describes the build package.
     The game data is pushed to Documents/Games, and iOS treats a catalogue
     `romFile` as a required `Roms/<TITLEID>.<ext>` inside the app bundle, so
     keeping it would make the card show "game data missing" and block launch.
   - sign and install the whole IPA with the bundled official Impactor v2.7.3 + plumesign
     (unmodified, SHA-256 pinned, MIT + MPL-2.0 licences preserved).
   - push each selected GameRom.cci/GameRom.cia + optional cover.png + optional
     update.cia + GameInfo.json (last) into Documents/Games/<TITLEID>/ via the
     device bridge (devpush contract v1) using the
     **actual installed bundle id**, with size/SHA verification and read-back.
   - mark done ("可以在手机上玩了") only after every selected game verified.
     While the chain runs a **Stop** button stops it: the cancellation token reaches
     compile/compose/install/push/verify, the running step's whole process tree is
     terminated (Windows falls back to `taskkill /T /F`), the stopped step is marked
     "Cancelled" and the page returns to a deployable state; compiled packs are kept
     for the next attempt. Closing the launcher window during a deploy runs the same
     cleanup before the window closes, so no background compiler/signer survives.
   - **Refresh signing** (Windows; the macOS launcher has the same button) —
     the Deploy prerequisites header has a **Refresh signing** button. It re-signs and
     overwrite-installs the last IPA recorded in the portable state — the most recent
     Deploy-composed app IPA or single-game export — through the existing
     Impactor/plumesign install service, using the installed bundle id so the existing
     app is updated in place. It never recompiles, recomposes, deletes the app or adds
     games/GamePacks; Documents data and saves stay. It exists to renew the 7-day free
     Apple ID signature without a rebuild. The button is disabled until an IPA exists
     and its hint says so; pressing it without one reports "deploy/export first".
3. **Settings** (gear): language, Apple ID / Open Impactor, device status/refresh, logs
   (show/export/open/self-test), about, and the **Advanced build settings** card (AOT
   optimization level, LTO, fast-math) that used to be on Deploy. The language picker keeps showing the current
   language after a switch (labels refresh in place; the persisted key format is
   unchanged). Build mode, tool paths, UDID and bundle-id overrides are no longer user
   settings — bundled tools are auto-detected, and the device UDID is internal only
   (never displayed or logged).

No ROM, key, IPA, generated C or Apple credential is stored in this repository.

### Build cache: what makes a GamePack reusable

Each successful local build records a **`buildCompatVersion`** marker plus the ROM
SHA-256 in `state.json` (user data, never in a log). The marker is composed of the
recompiler ABI/generation, GamePack dylib ABI, hand-written shim ABI, catalogue and
GameInfo schema versions, and the probed clang/ld64.lld versions. Deploy and both
"Build now"/"Build all" reuse a cached GamePack **only when the marker and the ROM
SHA-256 both still match** the current state; a launcher or shell update with an
unchanged build recipe keeps the cache, while a toolchain/shim/schema change or a
changed ROM forces a rebuild. The ROM is re-hashed whenever its size or last-write
time changed; the Library card only compares that cheap fingerprint and the recorded
marker, so no multi-GB ROM is read just to draw the card. The marker is deliberately
independent of the launcher and shell versions, so updating the launcher or the shell
template with an unchanged recipe keeps every GamePack. Packs built by a launcher
older than 0.1.2 have no marker yet: they are rebuilt once on the next Deploy or
"Build now", after which the cache applies normally.

On a retry of a build whose ROM is unchanged, the ROM SHA-256 is now skipped: the
launcher records the SHA-256 together with the ROM's size and last-write time, and
`BuildFingerprint.Hint` passes that digest only when both still match exactly, so a
retry of a 300–460 MB ROM saves the 0.7–1.0 s ROM hash (retry build time down by
roughly a quarter to a third in the retry-cache baseline). Any mismatch, a missing
hint or an error falls back to the full hash; cold builds are unchanged and the
cache never keys off a stale digest. Build, compose, single-game export and deploy
also log their own timing lines — `Local build timing:` (romIdentity/cacheProbe/
recomp/archiveCacheSave/shim/link/record/cached), `compose timing:`,
`single-game IPA timing:` and `deploy timing:` — so a slow step is visible in the
launcher log without instrumenting by hand.

### Device-aware incremental deploy (0.1.6-beta2)

Deploy no longer always composes, installs and pushes everything. Once the phone is
connected it reads the device state before building anything:

- `devpush app-attr --json` for the installed app identity: `CFBundleShortVersionString`,
  `CFBundleVersion` and the shell's own `ThreeDS2ApplePackageVersion`;
- `devpush ls Documents/Games` plus `stat` for each `GameRom.cci` / `GameRom.cia` / `GameInfo.json`;
- `Documents/.3ds2apple-deploy.json` — a launcher-written marker recording the app
  package version and, per installed game, the `buildCompatVersion`, GamePack SHA-256 and
  ROM SHA-256 of the last successful deploy.

Rules (implemented by `Deploy/DeviceDeployState.cs` `DeviceDeployPlanner` and unit
tested in `DeviceDeployTests.cs`; the Deploy page shows them in the "Device state" card
and the log):

| Phone state | Deploy action |
|---|---|
| App not installed | full flow: compile, compose, sign, install, push the selected games |
| App package version differs from the launcher shell (or an old shell does not report it) | recompose an IPA with the union of the installed games' GamePacks and the selected ones, overwrite-install (Documents and saves are preserved), then push only missing/outdated data |
| No marker on an existing install | unknown state: update once (union with every built library game) and seed the marker |
| App current, a GamePack build identity changed | recompose + overwrite-install, then push only changed data |
| App current, only data missing/outdated | push only; no reinstall |
| Phone has game data whose TITLEID is not in this library (orphaned) | the data is never touched/deleted; when an overwrite install is needed the deploy pauses with a warning and a confirmation button (import+build the ROMs to keep their app entries, or confirm: app entries disappear, GameRom/saves stay, and the marker records them as data-only) |
| Everything current | no-op: "already up to date" |

Phone-only ("orphaned") game data is never deleted and never silently dropped: the
Deploy page lists those games in the device-state card, and an overwrite install stops at
the warning/confirmation card unless the user explicitly confirms. After a confirmed
update the marker records those TITLEIDs as `dataOnly` (their GameRom/saves stay in
Documents, only the app entry is gone) and the device card keeps showing them; importing
the ROM and building its GamePack brings the game back on the next deploy.

The app is never uninstalled (a clean uninstall would clear Documents/saves). Skipped
steps are reported as `Skipped` with the reason; the marker is written after a successful
install/push, and a marker write failure only warns (the next deploy treats the phone
state as unknown and updates once). The macOS launcher keeps the previous full deploy
path for now: this incremental behaviour is Windows-only.

### Library Export dialog, Import picker and build packages

The Library has one **Export** action per card (enabled only for a real AOT GamePack;
the card explains that Export becomes available after the GamePack exists) and one
header **Import** whose picker accepts decrypted ROMs and `.32a` build packages.
**Export** opens an in-window dialog:

- **Format**: **Finished build package** (`.32a`), **Ready-to-sign package**
  (unsigned single-game IPA), or **PC-free package (signed GamePack)** (0.7.0;
  schema v3 `.32a`, see below). The dialog shows only these labels and the warnings;
  the old long per-format descriptions were removed.
- **Destination**: a folder for the `.32a` (default `workspace/export/32a`) or a
  save-file path for the IPA (default `workspace/export/ipa`); the folder is created
  before exporting.
- **File name**: both formats are written as `<TITLEID>-<English SMDH name><ext>`
  (illegal file-name characters become `_`); there is no build slug, launcher
  version or `unsigned` suffix.
- **Warnings**: the chosen file can contain the user's own game data and must stay
  local, and the IPA is unsigned and needs Sideloadly or AltStore.
- **Result**: a successful export shows just `Exported: <path>`.

**PC-free package (signed GamePack, 0.7.0)** reuses the same `.32a` container and
`<TITLEID>-<English SMDH name>.32a` name but writes into `workspace/export/pcfree/`
as **schema v3**: the GamePack is signed offline with the identity resolved from
the most recent plumesign-signed IPA — `embedded.mobileprovision` from the signed
IPA + the matching Apple development certificate + `~/.config/PlumeImpactor/keys/
<TEAM>/key.pem`. The launcher first signs the unsigned GamePack into a temporary minimal `.app` as
`Frameworks/GamePack-<TID>.dylib` with `plumesign sign --package … --pem <identity>
[--provision <profile>]` (no `--apple-id`, no network, no Apple ID/p12 in the
launcher or the package), then replaces that draft with the **S2Arm selfsign
shape** that iOS 16 AMFI requires for a dylib loaded from `Documents/GamePacks/`
(ported in `BuildPipeline/PcFreeSelfSign.cs`): CodeDirectory v0x20400 / SHA-256 /
16 KiB pages / 7 special slots, identifier = the installed app's bundle id, XML
entitlements (slot -5) + **DER entitlements (slot -7)** carrying only
`application-identifier` and `com.apple.developer.team-identifier`, detached CMS
over the CodeDirectory (contentType/signingTime/messageDigest/Apple cdhashes2/
cdhashes) chained leaf + WWDR G3 + Apple Root, and rewritten `LC_CODE_SIGNATURE` /
`__LINKEDIT`. A dylib that only carries plumesign's XML entitlements is rejected by
amfid with `missing DER entitlements` (`0xe8008029`) even when it loads inside the
app bundle. The launcher verifies the final result (bare-dylib CodeDirectory with
DER slot -7 and the expected XML/DER slot hashes, leaf certificate equals the
profile certificate, certificate chain, stored sections unchanged) and then calls `3ds2apple-pack builds
export --title-id … --signed-pack <signed.dylib> --signature-team <TEAM>
--signature-cert-sha256 <HEX>` so the pack CLI remains the single `.32a` writer:
`pack`/`GameInfo.pack`/`update.aotPackSha256` point at the signed GamePack and
the manifest carries the top-level `signature { format: apple-codesign-cms, kind:
apple-development, teamId, certificateSha256, unsignedBytes, unsignedSha256 }`
block. The dialog shows the resolved team/certificate and profile expiry, disables
the format when no signed IPA/identity is available (with a hint to Deploy/sign
once), and warns that the package contains signed game code (and the user's ROM
when the CLI resolves one), must stay local, needs the 0.7.0+ app of the same
team (Import Here / Files), does not install or refresh the app and is not
on-device compilation. Old v1/v2 export/import is unchanged; importing a v3
package through the launcher still works (the pack CLI stores the signed GamePack
and normalized GameInfo in `packages/<TITLE_ID>/`). macOS launcher support is a
follow-up.

For the `.32a` format the pack CLI writes `<portable data root>/workspace/export/32a/<TITLEID>-<English SMDH name>.32a`,
a ZIP with `manifest.json` (schema v1), `GamePack-<TITLEID>.dylib`, `GameInfo.json`,
optional `cover.png` and the user's `GameRom.<ext>` when the CLI can find it (the
package copy, the queued ROM path or `workspace/launcher-roms`). Without a ROM the
export still succeeds and the UI states that deploying it needs the original ROM.
The bundled ROM entry is written with deflate **level 1** (`ROM_ENTRY_COMPRESSION =
Fast` in `builder/pack/src/builds.rs`) while the manifest, GameInfo, cover and
GamePack entries keep the level-6 default: measured `.32a` export is about
**55–65 %** faster for **+1.2–4.6 %** more bytes, and the constant flips back to
`Default` in one line. The ZIP reader accepts both levels, so packages from either
CLI import cleanly.
Picking a `.32a` in the header **Import** runs the build-package import: it validates
the ZIP/manifest/SHA-256/Mach-O structure, installs into
`workspace/out/packages/<TITLEID>/`, marks the queue built and refreshes the Library
so the game is immediately deployable. The package's `manifest.json` also carries the
build recipe: format/schema, the clang+LLVM toolchain, the AOT O-level/LTO/fast-math
options, the GamePack SHA-256/bytes/ABI, the ROM SHA-256/bytes, the build time and the
source launcher version. `BuildPackageManifestReader` validates it and, when the recipe
matches the current `BuildCompatibility`, writes the normal library build record so
`BuildCachePolicy` reuses the package's GamePack on the next **Build now**/**Deploy** —
the import status confirms **build cache recorded** ("Build cache recorded — this
package can be deployed without recompiling."). A different recipe/toolchain ("Built
with a different build recipe/toolchain — the next deploy will recompile it."), a
package without embedded game data ("No game data embedded — the build cache cannot be
recorded; deploying needs the original ROM.") or a legacy package without the manifest
("No manifest in this package (older CLI) — the next deploy will recompile it.") never
pretends reuse: nothing is recorded and the status says why. The imported entry's ROM path is the imported
`.32a` file itself; later builds, the data push and the single-game IPA export
resolve the ROM packed inside it (the package copy, else a launcher-owned extraction),
so the original ROM file is no longer needed. An existing package is reported as a conflict
with a **Replace existing package** confirmation (unrelated user files in the package
directory are kept). The launcher only passes paths and parses the pack CLI JSON; the
Rust CLI (`3ds2apple-pack builds export|import|list`, see
[builder/README.md](../../builder/README.md)) is the single writer/validator of the
format. A successful export shows just `Exported: <path>` (or the exact error) inline in
the Library and in the launcher log; the UI states that **a .32a can contain game data, so it must stay
local** (never upload or commit it). Nothing is signed, installed or uploaded. Tests:
`BuildPackageServiceTests.cs` (argument mapping, JSON parsing, conflict/replace,
missing CLI, workspace state, `.32a` manifest build-cache restore,
toolchain/options mismatch, no-ROM and legacy fallbacks), `ExportNamingAndRomPathTests.cs` (both export names
with sanitizing, imported-package `RomPath`, embedded GameRom resolution),
`SingleGameIpaExportTests.cs` (localized IPA app label + `InfoPlist.strings`, path-only
success copy), `ExportAndSigningRefreshTests.cs` (default export folders and folder
creation, the new format labels with the descriptions gone, refresh-success copy,
no-IPA/no-installer paths, refresh install with the installed bundle id, state
persistence) and the Rust `builder/pack` tests (`builds::tests` + the CLI round trip
in `tests/cli_local.rs`, 16/16).

### Advanced build settings (Settings page)

The **Advanced build settings** card lives in Settings (Deploy no longer shows it):
the AOT optimization level (O1/O2/O3/Oz), link-time optimization and fast-math, plus
a **Reset to defaults** button. Each option carries its impact text:

- **Optimization level** (default O2): the dropdown labels the values while the build
  still receives O1/O2/O3/Oz. `O1 · Fast build` builds fastest; `O2 · Recommended (default)`
  is the shipped default; `O3 · Speed first` favors runtime speed at a longer build;
  `Oz · Size first` favors the smallest package. The hint reads: “O1 / O2 / O3 favor
  speed as the number grows (slower builds, usually larger packs); Oz favors the
  smallest pack (usually slower than O2/O3). Measure on device.”
- **LTO** (default off): longer build/link time, a possible small performance gain.
- **Fast-math** (default off): changes guest floating-point results; for measurement
  and experiments only, and never enabled by the default release build.

The defaults are exactly the shipped behaviour (O2 / LTO off / fast-math off) and
keep the default build command unchanged.

- The values persist in the portable `state.json` and apply to the **next**
  build. Changing one invalidates the build-cache key: `buildCompatVersion`
  now includes `opts=opt=..;lto=..;fastmath=..`, so affected games rebuild on the
  next **Build now**/**Deploy** instead of reusing a stale pack (unchanged
  defaults keep reusing existing packs until the toolchain marker changes).
- The Windows local build (3dsrecomp + LLVM) compiles the generated C with a
  fixed `-O2` after CC's leading arguments. 0.3.5 ships a `3ds2apple-cc`
  compiler driver (self-contained .NET 10 single-file R2R, embedded in the
  launcher payload as `Bin/3ds2apple-cc.exe`) as Windows' CC for **default and
  advanced** builds: it appends non-default `-O3`/`-flto`/`-ffast-math`
  after the fixed flags and keeps a content-addressed generated-C object cache
  (source C + clang/deps hashes + flags; output/input paths and argument order do
  not participate). A miss compiles normally and stores atomically; a hit copies
  the cached arm64 object; any helper/cache error falls back to the real compile.
  `THREEDS2APPLE_CC_CACHE=0` disables reuse and `THREEDS2APPLE_CC_CACHE_DIR`
  overrides the cache folder; the launcher log reports
  `Local build cc-cache: hits=… misses=…`. A developer build without the helper
  keeps the previous direct-clang / small `.cmd` wrapper behaviour.
- The macOS launcher passes the same options to `3ds2apple-pack build`, which
  forwards `THREEDS2APPLE_AOT_*` to `scripts/`.
- Unverified on Windows hardware: the wrapper path is unit-tested but a real
  native build with non-default options still needs a Windows/QA pass.

### Ready-to-sign package (unsigned single-game IPA) export with embedded game data (Library Export dialog)

In the Library card's **Export** dialog, the **Ready-to-sign package** format
composes one **unsigned, self-contained** single-game IPA from the pinned shell
template with the destination chosen by the user (default `workspace/export/ipa`). The
file is named `<TITLEID>-<English SMDH name>.ipa`. After the user signs and installs
it, the home screen shows the game's own name, the app has no library/home page and
opens directly into the game, and a data-validation failure shows a dedicated error
screen instead of a library:

1. the pack CLI writes a schema-2 `GameCatalog.json` for the one title with
   `--auto-launch`; the launcher adds the root `autoLaunch: true` and the
   canonical `romFile` (`Roms/<TITLEID>.<cci|3ds|ncch|cxi|cia>`) to the single game
   entry, matching `builder/pack` `rom_relative_path`;
2. `IpaComposer` composes the template + the single
   `Frameworks/GamePack-<TITLEID>.dylib`;
3. the IPA is rewritten to embed the user's own ROM as
   `Roms/<TITLEID>.<ext>` (extension taken from the library ROM path, lower-cased;
   missing ROM or an unsupported extension fails with an actionable message),
   carry the autoLaunch/romFile catalogue, and replace every template
   `AppIcon*.png` with the game's SMDH cover resized to the template pixel size
   (SkiaSharp; the 48x48 SMDH icon is upscaled, which is soft but recognisable).
   A missing/unreadable cover keeps the template icons and adds a warning;
4. `Info.plist` is rewritten so `CFBundleDisplayName`/`CFBundleName` are the
   game's English SMDH name, and `<lang>.lproj/InfoPlist.strings` is added for
   every SMDH `displayNames` language (English always present), so the device
   home screen shows the game's own localized name instead of 3ds2apple;
5. the result is verified (Payload/*.app, exactly one non-empty `Roms/` entry
   matching the catalogue `romFile`, no extra `Roms/` entries, schema-2 catalogue
   with one title + autoLaunch + romFile, GamePack present, SHA-256) and written to
   `<portable data root>/workspace/export/ipa/<TITLEID>-<English SMDH name>.ipa`.

The ROM entry is written with `CompressionLevel.Fastest` by default
(`SingleGameIpaExporter.DefaultRomCompression`): measured single-game export is
about **39–55 %** faster for roughly **+9.5–10.1 %** more IPA bytes. Callers that
prefer the smallest file pass `romCompression: CompressionLevel.Optimal` (or flip
the one constant); the default can be overridden per call.

The output is roughly the GamePack plus the ROM in size (logged with the byte
counts). A successful export shows just `Exported: <path>`; the export dialog's
warning states that the IPA is **unsigned and with your own game data embedded:**
sign it with Sideloadly or AltStore, keep this file local and never upload or
share it. Nothing is signed, installed or uploaded. Tests:
`SingleGameIpaExportTests` (embedded ROM entry + catalogue romFile, extension
normalisation, missing/unsupported ROM failures, exactly-one-Roms gate, icon
generator, missing cover fallback, template/pack/catalog failures).

## Stack

- .NET 10 + **Avalonia 12.2.1** desktop UI (same stack family S2Arm's Windows
  launcher uses; our code is original — S2Arm is an Apache-2.0 reference only).
- Projects: ThreeDsTwoApple.Launcher.Core (no UI: tool clients, contracts, batch
  Deploy pipeline + device-aware deploy planner + composed-IPA verifier, IPA composition,
  signing, push, localization catalog, embedded single-file payload, build-compatibility
  cache) / ThreeDsTwoApple.Launcher.Desktop (Avalonia shell) /
  ThreeDsTwoApple.Launcher.Core.Tests (292 xUnit tests).
- All external work goes through CLI tools passed as argument arrays (never a
  shell string): 3ds2apple-pack, devpush, the official plumesign.
  The launcher never re-implements ROM parsing, the AOT compile/link,
  AFC/house_arrest or signing.

## Layout

    launcher/windows/
      Launcher.slnx                     solution (Core + Desktop + tests)
      Directory.Build.props             shared C# settings
      build.ps1                         build / test / self-test wrapper
      src/ThreeDsTwoApple.Launcher.Core/
        LauncherServices.cs             composition root (tools, workspace, clients)
        SelfTest.cs                     --self-test host check
        Localization/Localization.cs    English + zh-Hans UI catalogue, OS detection, override
        Distribution/DistributionLayout.cs  embedded payload inventory + first-run extraction
        Tools/                          ProcessRunner + process-tree killer/shutdown registry, PackCli
                                        (inspect/add/list/catalog/record/verify), ToolLocator
        Deploy/DeployOrchestrator.cs            one-click Build->Compose->Install->Push->Verify chain + injected interfaces
        Deploy/ComposedIpaVerifier.cs           hard gate: all real packs + non-empty schema-2 catalogue before signing
        BuildPipeline/IpaComposer.cs            shell template + packs + GameCatalog -> installable IPA
        BuildPipeline/LocalWinbuildPackProvider.cs  3dsrecomp + LLVM/LLD local build (the only Deploy path)
        BuildPipeline/BuildCompatibility.cs     buildCompatVersion marker + build-cache reuse policy
        BuildPipeline/BuildPackageManifest.cs   .32a manifest reader + import build-cache restore
        BuildPipeline/LibraryBuildService.cs    Library "Build now"/"Build all" (same cache rules as Deploy)
        BuildPipeline/BuildProviders.cs         build provider contract + preview placeholder (not offered by the v2 UI)
        BuildPipeline/GamePackInspector.cs      Mach-O check so only real AOT packs are installed
        BuildPipeline/BuildSlug.cs              deterministic ASCII build slug for the local build
        Signing/                        Impactor pins/verifier, plumesign runner, error catalog,
                                        shell template manifest + whole-IPA install service
        Device/                         devpush/1 JSON/NDJSON client + read-only usbmuxd ListDevices
        Deploy/                         GameInfo.json writer, ROM+GameInfo push plan + verification
        LauncherState/                      persistent state + logs (portable workspace)
      Portable/                           <exe-dir>/3ds2apple-data layout policy, writability
                                          probe, one-time LocalAppData workspace migration
      Hardware/                           logical/physical cores + RAM probe for the compile line
      src/Launcher.Desktop/             Avalonia UI (Program, App, MainWindow, view model,
                                        Localization/LocalizedText, Assets/app.ico + placeholder)
      tests/ThreeDsTwoApple.Launcher.Core.Tests/   292 xUnit tests (incl. ExportAndSigningRefreshTests +
                                                  ExportNamingAndRomPathTests + SingleGameIpaExportTests +
                                                  DeployFlowTests + DeviceDeployTests + DeployCancellationTests +
                                                  ProcessRunnerTests + BuildCacheTests + ComposedIpaVerifierTests)
      vendor/impactor/             PINS.json + MIT / MPL-2.0 licence texts + source note
      shell/                            shell template IPA placement + manifest example (unchanged):
                                        the template is ROM-free and pinned; packs are injected at install time
      docs/ui/                          rendered UI evidence (English + 简体中文 screenshots)
      tools/                            fetch-impactor.ps1/.sh (verified official v2.7.3),
                                        prepare-dist.ps1 (multi-file dev package),
                                        prepare-dist-singlefile.sh/.ps1 (exe + licence-text ZIP)
      .gitignore                        excludes bin/obj and downloaded third-party binaries

Directory names are chosen so the repository-wide ignore rules cannot hide them:
build/ would hide Build/, workspace/ would hide Workspace/, third_party/ would hide
third_party/ - so the source dirs are BuildPipeline/ and LauncherState/ and the pinned
Impactor metadata lives under vendor/impactor/ (verified with git check-ignore).

## Optional texture packs (0.3.6)

Library cards accept a Citra/Azahar PNG texture pack as a folder or .zip. The
launcher validates `pack.json` / the `tex1_<w>x<h>_<hash>_<format>.png` naming,
stores the pack per game in the portable data root (Windows/Linux
`textures/<TITLEID>`, macOS `out/launcher-textures/<TITLEID>`) and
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
the CIA per base title (Windows/Linux workspace `updates/<BASE_TITLEID>`), extracts content 0 for the local AOT build
and builds that GamePack with the **base title ID** for the shim/install name.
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
*citra_enabled markers, XXXXXXXX YYYYYYYY code lines (a code line is 17 ASCII
characters: 8 hex, any one separator, 8 hex; valid separators are normalized to
a single space), * notes and other lines (invalid lines are kept and counted but
not run; // and # are not comments). Limits: at most 256 KiB per file, 128
cheats and 1024 non-note lines per cheat (including invalid lines). Only
non-UTF-8 input, a wrong file name or title-ID mismatch, a missing or unreadable
source, limit violations and write failures are rejected with a clear reason;
tolerated input is rewritten in canonical form (LF line endings, no BOM/NUL,
notes before code, one trailing blank line per section) and archived. Importing
keeps the file's own *citra_enabled state; the launcher does not enable a code
on its own. No codes are built in. Editing individual cheats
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

The Windows/Linux launcher checks the public GitHub Releases for a newer launcher
and can download, verify and stage it without ever replacing the binary of the
running process:

- **Check**: Settings -> Launcher updates shows the current/latest version and a
  manual **Check for updates** button. A throttled automatic check (24 h default,
  set by THREEDS2APPLE_UPDATE_INTERVAL_HOURS, 0 disables it) runs after startup
  and is fire-and-forget: offline, GitHub rate limits (HTTP 403/429 with
  x-ratelimit-remaining: 0) or any non-200 answer only produce an inline
  "could not check" message.
- **Channels**: stable (final releases only) and prerelease (also release
  candidates; the highest semantic version wins). The selection survives restarts.
- **Skip**: "Skip this version" persists the skipped version; manual checks still
  offer it and "Do not skip" clears the flag.
- **Assets**: the canonical release names are selected per platform/arch
  (3ds2apple-<ver>-windows-x64.zip, 3ds2apple-<ver>-linux-x86_64.tar.gz);
  checksum/signature sidecars are never chosen.
- **Download + verify**: the package is streamed into
  <portable data root>/launcher-updates/cache/<version>/, then checked against
  the release API digest (SHA-256) when present and the asset size; without an
  API digest the SHA-256 is computed and recorded. A mismatch deletes the file and
  the UI never offers an install.
- **Restart-to-install**: the verified package is extracted to
  launcher-updates/staging/<version>/, validated (launcher executable + licence
  texts) and re-hashed. The app then starts a detached helper script
  (launcher-updates/update-apply-<version>.sh), which waits for the launcher PID
  to exit, renames the install folder to launcher-updates/backup/<previous
  version>/, moves the staged tree in, writes apply-result.json and relaunches.
  On a failed swap the previous install is restored and the failure is reported
  on the next start. The previous version is kept until the next update, so
  **Roll back to <version>** (and --rollback-update) can restore it with the same
  helper.
- **Headless commands** (QA/automation; never required by the GUI):
  --check-updates [--channel stable|prerelease] [--json], --download-update,
  --update-status [--json], --apply-update [--restart] [--install-root DIR],
  --rollback-update [--restart], --skip-version <ver>, --clear-skip.
  Optional --data-root DIR keeps a sandbox; --api-url URL points the check at a
  fixture server. The GitHub API URL can also be overridden with
  THREEDS2APPLE_UPDATE_API and checks disabled with
  THREEDS2APPLE_UPDATE_DISABLE=1 (self-tests/mock runs).
- **Tests**: launcher/windows/tests/ThreeDsTwoApple.Launcher.Core.Tests/Updates/
  covers the seven states (newest/behind/offline/rate-limited/prerelease/
  checksum-failure/skipped), the throttle, semver/asset selection, verified
  download and a real Linux apply+rollback helper run. --self-test covers the
  same matrix offline; the 0.4.1 fixture acceptance harness (removed with the
  0.4.1 local evidence in later keep-only cleanups; history in GitHub Releases/tags)
  drove the whole flow against local fixtures. macOS has the same feature with a Swift
  implementation (LauncherUpdateService.swift); see launcher/macos/README.md.
## Requirements

End user (Windows): Windows 10 22H2/11 x86_64; Apple Devices (or iTunes) for the
USB device service; USB data cable; iPhone/iPad with Developer Mode, trusted and
unlocked during install/push; the user's own legally acquired decrypted ROMs.

Developer: .NET 10 SDK (NuGet once); optional Rust for 3ds2apple-pack /
devpush; PowerShell 5.1+ for the packaging scripts.

Real AOT builds run locally: 3dsrecomp + the official LLVM 23.1.7 toolchain and
the hand-written Darwin stubs in tools/winbuild (see tools/winbuild/README.md). No Mac,
no Xcode and no Build Agent are required; the old remote macOS Build Agent stack
was deleted on 2026-11-16.

## Build and test on Windows

    cd launcher/windows
    powershell -ExecutionPolicy Bypass -File build.ps1 -Task all
    # or:
    dotnet build Launcher.slnx -c Debug
    dotnet test tests/ThreeDsTwoApple.Launcher.Core.Tests/ThreeDsTwoApple.Launcher.Core.Tests.csproj
    dotnet run --project src/Launcher.Desktop/ThreeDsTwoApple.Launcher.Desktop.csproj -- --self-test
    dotnet run --project src/Launcher.Desktop/ThreeDsTwoApple.Launcher.Desktop.csproj

## Native self-test on the Windows validation VM (maintainer harness)

The release gate's Windows native self-test can run unattended on the local QEMU
Windows 11 VM (`/mnt/data/3ds2apple/windows`, host-local; never tracked):

    /mnt/data/3ds2apple/windows/scripts/winvm.sh selftest \
      --zip out/release/<ver>/3ds2apple-<ver>-windows-x64.zip --expect-version <ver>

- The harness boots an overlay of the installed base disk with a fresh FAT32 SEED
  (release zip, `run-selftest.cmd`, `install-task.cmd`, `PINS.json`), waits for the
  guest clean-folder `--self-test`, collects `SEED\result.log` and checks the gate
  (exit code 0, exact `SELF-TEST OK`, expected PASS/FAIL/WARN counts and version;
  **0.6.6: 47 PASS / 0 FAIL / 0 WARN**, `3ds2apple-launcher-windows/0.6.6`, run
  `20261223-104811`, result log
  `verification-0.6.6/release-0.6.6/windows/native-selftest-result.log`; 0.6.1/0.6.2
  also 47 PASS, their evidence was removed by keep-only cleanups).
- Unattended by design (verified 0.6.2; re-verified 0.6.6): the installed base disk carries the
  ONSTART task `3ds2apple-WinVM-SelfTest` (SYSTEM) that starts
  `C:\Windows\winvm-run-seed.cmd` -> `D:\run-selftest.cmd`; it ran the full
  clean-folder self-test as SYSTEM and shut the VM down with **no login input**
  (0.6.6 and 0.6.2: **47 PASS / 0 FAIL / 0 WARN**, `SELF-TEST OK`, exit 0,
  `3ds2apple-launcher-windows/0.6.6` / `0.6.2`). Slow boots (~3-5 min until Task Scheduler
  starts the task) are normal on this image.
- `install-task.cmd` (invoked from the answer file's specialize pass, or once
  elevated via `fix-autorun.cmd`) installs AutoAdminLogon + ONSTART (SYSTEM) +
  ONLOGON (tester) for fresh/unpatched base disks. `--fallback` additionally
  enables an **opt-in** monitor-driven login fallback (HID wake, tester
  password, Win+R, `D:\run-selftest.cmd`; `--fallback-delay S`, default 120 s);
  it is OFF by default and experimental (an unpatched base needs
  `fix-autorun.cmd` or `--fallback`). The tester password lives only in the
  local VM SEED answer file, never in this repository; base disk/SEED/ISO stay
  out of git.
- **Task-96 outcome (2026-12-17, verified on the installed base):** the earlier
  "base has no ONSTART task" finding was wrong - the base disk already had it
  (as this README said). The task-96 rewrite of `run-selftest.cmd` put an
  unescaped `(needs elevation)` in a WARN `echo` inside an `if ( ... )` block;
  batch aborted with `此时不应有 rely` and left `C:\selftest.lock`, so both the
  SYSTEM auto-run and manual runs failed. Fixed (parentheses removed); with a
  fresh SEED the 0.6.2 native self-test then completed unattended as SYSTEM
  (47 PASS; 0.6.2 and 0.6.3 evidence was removed in the keep-only cleanups;
  current 0.6.6 selftest evidence: `verification-0.6.6/release-0.6.6/windows/`;
  task-96 notes in `verification-maintenance/winvm-selftest-auto/`). Do **not** edit the SEED
  image while the VM is running - the guest keeps its cached FAT view (rebuild
  the SEED instead). The fresh-install autounattend path is still untested
  (requires a reinstall).
## GPU-less VM UI screenshots (`--ui-smoke` + software renderer)

`--ui-smoke` renders the real main window to a PNG via `RenderTargetBitmap` and exits;
it is a developer/QA path, not used by the shipped launcher. On a GPU-less QEMU
Windows VM the default Avalonia Win32 path (`AngleEgl` + `WinUIComposition`) can hang
**before any window is created** (the headless `--self-test` path is unaffected: 47 PASS).
Two opt-in environment variables make the same `--ui-smoke` path usable there; **both are
default-off and change nothing unless set**:

- `THREEDS2APPLE_WIN32_SOFTWARE=1` - `Program.cs` (`BuildAvaloniaApp`) adds
  `Win32PlatformOptions { RenderingMode = [Software], CompositionMode = [RedirectionSurface],
  ShouldRenderOnUIThread = true }`. Needed for the WinVM screenshots; unset = the historical
  `UsePlatformDetect()` behaviour.
- `THREEDS2APPLE_UI_SMOKE_INIT_TIMEOUT_MS` (e.g. `8000`) - `App.axaml.cs` bounds the
  `--ui-smoke` startup probe (`await initialize`) with `Task.WhenAny` so an offline/slow
  device/update probe cannot block the screenshot. Only read in `--ui-smoke`; unset = the
  historical unbounded wait.

Existing `--ui-smoke` knobs still apply: `THREEDS2APPLE_UPDATE_DISABLE=1`,
`THREEDS2APPLE_DATA_DIR`, `THREEDS2APPLE_UI_SMOKE_SHOT` (PNG path), `_VIEW`
(`settings`, `deploy`, `deploy-running`, `deploy-cancelled`), `_LANGUAGE` (`en`, `zh-Hans`),
`_FIXTURE` (directory for the synthetic `SeedDeveloperSmokeFixtures` Example Game rows),
`_DELAY_MS`, `_OPEN_MENU`, `_OPEN_EXPORT`. Diagnostics printed: `ui-smoke: starting
Avalonia (software=0|1, args=...)`, `ui-smoke: optimization labels ...`, `ui-smoke:
screenshot <path>`, `ui-smoke: window created, XAML loaded and bindings evaluated
(bounds=WxH)` (0.6.2 Windows shots: 1120x781).

### WinVM flow (interactive tester session required)

`--ui-smoke` must run in the interactive `tester` desktop; from a SYSTEM/session-0 task it
still hangs before window creation even with the software renderer. AutoAdminLogon on the
installed base can fail (boot stops at the lock screen) and monitor-typed passwords may be
rejected, so the proven flow sets the autologon up from the SYSTEM ONSTART task on a
**disposable overlay** (never the base disk) and lets Windows log in on the next boot:

1. `winvm.sh build-seed --zip <windows zip>`; replace the SEED `run-selftest.cmd` with
   `run-bootstrap.cmd` and add `run-shots-interactive.cmd` (the 0.6.2 helper copies were
   deleted in the 2026-12-21 keep-only-0.6.3 cleanup; 0.6.3 evidence was in turn removed
   by the 2026-12-23 keep-only-0.6.6 cleanup; recreate them from this procedure).
2. Boot 1 (SYSTEM ONSTART): `net user tester <ephemeral password>`, set Winlogon
   `AutoAdminLogon=1`, `DefaultUserName=tester`, `DefaultPassword=<same>`,
   `DefaultDomainName=%COMPUTERNAME%`, `DisableCAD=1`, `ForceAutoLogon=1`; copy
   `run-shots-interactive.cmd` to `C:\ProgramData\Microsoft\Windows\Start Menu\Programs\Startup\`;
   write a flag under `C:\shots\`; `shutdown /r`.
3. Boot 2: ONSTART sees the flag and exits; Windows autologs in as `tester`; the Startup
   script sets `THREEDS2APPLE_WIN32_SOFTWARE=1`, `THREEDS2APPLE_UPDATE_DISABLE=1`,
   `THREEDS2APPLE_UI_SMOKE_INIT_TIMEOUT_MS=8000`, extracts `launcher.zip`, runs the 9
   `--ui-smoke` cases (empty library EN/ZH, settings EN/ZH, synthetic Example Game fixture
   EN/ZH, deploy idle/running/cancelled EN), writes PNGs to `SEED\shots-out` +
   `SEED\shots.log`, then `SEED\shots.done`.
4. Host: poll the SEED for `shots.done`, `mcopy` `shots-out` + logs, `quit` the VM, remove the
   overlay and restore the normal self-test SEED (`winvm.sh build-seed --zip <release zip>`).
   The 0.6.2 run used `run-shots-vm3.sh`; its capture scripts/evidence were deleted in the
   2026-12-21 keep-only-0.6.3 cleanup (0.6.3 evidence was in turn removed by the
   2026-12-23 keep-only-0.6.6 cleanup; history is in git/records and the shipped 0.6.2
   Windows screenshots remain in `docs/assets/screenshots/`); recreate them per this procedure.

Safety: screenshots use only the dev fixture (`Example Game` / `Second Example`, synthetic
IDs, `Example Publisher`) or the empty library; no real ROMs, commercial names, Apple
ID/Team ID/UDID/device names/certificate data or usernames. The VM's usbmux/tool-missing
messages and `C:\shots` paths are expected in Settings/Deploy captures (see the audit notes
before using them publicly).


**Build gotcha (fresh git worktrees).** `prepare-dist-singlefile.sh` embeds
`Bin/3dsrecomp.exe` from `launcher/windows/Bin/3dsrecomp.exe` (staged, git-ignored) or
`third_party/3dsrecomp/target/...`. A fresh worktree does not have those untracked files;
the build then WARNs and the packaged `--self-test` fails 2 checks (`Bin/3dsrecomp.exe`
missing). Copy `launcher/windows/Bin/3dsrecomp.exe` from the main checkout (or build the
pinned tool) before building the Windows zip from a worktree. Verified 2026-12-19: with
that binary staged, the merged-branch zip (155,607,122 B) passes the WinVM native gate
47 PASS / 0 FAIL / 0 WARN with the software-render env unset (default path).

## Build and test on Linux/WSL (what CI can do)

    export DOTNET_ROOT=$HOME/.dotnet10
    export PATH=$HOME/.dotnet10:$PATH
    dotnet build Launcher.slnx
    dotnet test tests/ThreeDsTwoApple.Launcher.Core.Tests
    dotnet src/Launcher.Desktop/bin/Debug/net10.0/3ds2apple-launcher.dll --self-test

Current checkout (0.6.6, 2026-12-23): solution builds cleanly (0 errors, warnings as
errors) and **583/583 tests pass**. The release single-file package
`out/release/v0.6.6/3ds2apple-windows-x64.zip` (**155,963,683 B**, SHA-256
`24a993b7698898caa719e9eb40f8d3e86a583a5031dbc41273731c91222be750`) contains one
`3ds2apple-launcher.exe` (161,814,584 B, SHA-256 `a89d8388…`) plus the four licence
texts and `licenses/Apache-2.0.txt` (6 entries). It embeds the 0.6.6 build 1 shell
template (incl. MoltenVK framework), pinned official Impactor v2.7.3/plumesign, the
Bin tool CLIs (rebuilt `3ds2apple-pack` 0.6.6 / `devpush` 0.2.2), 3dsrecomp.exe and the
official LLVM 23.1.7 payload. Its clean-folder `--self-test` passes on the Linux/WSL
host (`47 PASS / 0 FAIL / 0 WARN`, first-run extraction exercised with an isolated HOME)
and natively on the Windows VM (`47 PASS`, `3ds2apple-launcher-windows/0.6.6`).
Historical 0.2.2 example: 150,011,456 B zip / 156,653,598 B exe (0.2.2/build-10 shell,
326 embedded files) — its local evidence is history only. Earlier Windows UI captures in
`docs/ui/v4-*.png` are historical; the shipped public Windows screenshots remain the
0.6.2 baseline under `docs/assets/screenshots/`.

## Assemble a distribution (release step)

    powershell -ExecutionPolicy Bypass -File tools/fetch-impactor.ps1   # official v2.7.3, verified
    powershell -ExecutionPolicy Bypass -File tools/prepare-dist.ps1 -Version 0.6.6
    # -SkipShell builds a preview package without the shell template IPA
    # (the 0.6.6 release asset is built by tools/prepare-dist-singlefile.sh; the
    #  multi-file prepare-dist.ps1 path is the developer layout)

prepare-dist.ps1 publishes the launcher self-contained multi-file (developer mode:
users install no .NET), builds/copies Bin/3ds2apple-pack.exe, Bin/devpush.exe,
adds the verified ThirdParty/Impactor bundle and the pinned
shell template IPA + manifest, and writes SHA256SUMS.

## Single-file one-exe distribution (task-28)

**0.7.0:** the packages additionally carry `licenses/s2arm/NOTICE` (the full upstream S2Arm NOTICE for the Apache-2.0 attribution of the PC-free self-signing port; see `NOTICE`, `THIRD_PARTY_LICENSES.md §2.9` and `tools/pcfree-selfsign/README.md`). The 0.6.6 package facts below are historical.

The shipped Windows package is a ZIP containing `3ds2apple-launcher.exe`
(self-contained .NET single-file) plus `LICENSE`, `NOTICE`, `THIRD_PARTY.md`,
`THIRD_PARTY_LICENSES.md`, `licenses/Apache-2.0.txt` and `licenses/s2arm/NOTICE` at the ZIP root,
byte-identical to the repository files and enforced by
`scripts/release/verify-release.sh`. Release builds embed the
ROM-free shell IPA + manifest, the pinned official Impactor/plumesign + licence texts,
`Bin/3ds2apple-pack.exe`, `Bin/devpush.exe` and
LICENSE/NOTICE/THIRD_PARTY.md/THIRD_PARTY_LICENSES.md/licenses/Apache-2.0.txt + licenses/s2arm/NOTICE as
resources; on first run they are extracted to
`%LOCALAPPDATA%\3ds2apple\distribution\<version>\` and every tool/service resolves from
there. `THREEDS2APPLE_DIST` and the multi-file layout still work for development.

    # stage shell/manifest.json + shell/3ds2apple-shell.ipa, vendor/impactor (verified),
    # and Bin/*.exe first (see shell/README.md, tools/fetch-impactor.sh)
    launcher/windows/tools/prepare-dist-singlefile.sh    # output defaults to out/launchers/
    # Windows twin: powershell -ExecutionPolicy Bypass -File tools/prepare-dist-singlefile.ps1
    unzip -l dist/3ds2apple-windows-single-<version>.zip   # exe + LICENSE + NOTICE + THIRD_PARTY.md + THIRD_PARTY_LICENSES.md + licenses/Apache-2.0.txt + licenses/s2arm/NOTICE
    # clean-folder check: copy only the exe into an empty folder and run --self-test

Staged payload inputs are git-ignored (`Bin/`, `shell/*.ipa`, `shell/manifest.json`,
`vendor/impactor/*.exe`); the release ZIP is never committed.

### Bundled pack CLI freshness gate (0.2.2-beta3)

`prepare-dist-singlefile.sh` / `.ps1` always rebuild `Bin/3ds2apple-pack.exe` and
`Bin/devpush.exe` from this checkout's `builder/` + `tools/devpush` sources for
`x86_64-pc-windows-gnu`, then refuse to package unless the pack CLI embeds the
current `builder/Cargo.toml` version and the `builds` + `catalog --auto-launch`
commands. (0.2.2-beta2 shipped a stale 0.2.0 CLI, so both Library exports failed
with "For more information, try '--help'.".) A missing cargo / rustup target /
mingw-w64 toolchain aborts packaging instead of reusing an old binary; the shipped
`--self-test` also probes the same capabilities statically.

The shell template IPA is a macOS build product (ROM-free, empty catalogue) —
follow [shell/README.md](shell/README.md). It is deliberately absent from git.

## Manual verification

Check the packaged exe with its clean-folder `--self-test` (payload, shell
template, bundled Impactor/LLVM, tool probes) and Settings → self-test. The
end-to-end device flow (ROM import → local build → IPA composition → Impactor
sign-in → install/update → ROM-only push → verify-after-push) is the root
[README.md](../../README.md) usage section; signing error mapping stays in the
launcher error catalog (9120 / 9401 / 1100 / anisette / 2FA).

## Dependencies on other tasks

- **task-16/20 device bridge**: devpush/1 contract v1 is implemented by
  Core/Device/DevPushClient.cs and checked against the real binary + mock backend;
  [tools/devpush/README.md](../../tools/devpush/README.md) is authoritative. The
  launcher pushes GameRom.cci/GameRom.cia + cover.png (optional) + GameInfo.json directly via devpush.
- **task-17 shell**: the shell loads the pack from the bundle GameCatalog and the
  ROM from Documents; the GameInfo.json split was agreed (pack metadata is
  informational/bundle-relative, ROM is verified when present). The ROM-free shell
  template IPA artifact must be built on macOS and handed to this distribution.
- **task-22 local LLVM/lld**: implemented and now the only build path: GamePacks
  are compiled locally with 3dsrecomp + LLVM/LLD, so the launcher no longer needs
  a macOS host (the old Build Agent path was deleted on 2026-11-16).
- **Lead**: THIRD_PARTY/NOTICE were already updated by task-16 for Impactor (MIT),
  apple-codesign (MPL-2.0), idevice (MIT) and S2Arm (Apache-2.0 reference); the
  bundled Impactor licence texts live in vendor/impactor/.

## Legal

3ds2apple is licensed under GPL-3.0-or-later from 0.6.1; releases 0.6.0 and earlier
were published under Apache-2.0 (see the root `LICENSE`, `NOTICE`,
`THIRD_PARTY_LICENSES.md` and `licenses/Apache-2.0.txt`). Only use ROMs you own and
have decrypted yourself. This launcher does not provide, download or unlock games,
keys, BIOS/firmware or Apple credentials. The bundled Impactor/plumesign are
third-party tools distributed under their own licences; the composed app IPA is
ROM-free (game data is pushed separately) and must not be redistributed with game
data. See the project root NOTICE, THIRD_PARTY.md and THIRD_PARTY_LICENSES.md.
