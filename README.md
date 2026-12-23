<p align="center"><img src="docs/assets/readme-icon.png" width="128" alt="3ds2apple icon"></p>

<h1 align="center">3ds2apple</h1>

<p align="center">
  <a href="README.md">EN</a> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.ja.md">日本語</a> · <a href="README.ko.md">한국어</a>
</p>

<p align="center">
  <a href="#download"><b>Download</b></a> ·
  <a href="https://hfykratos.github.io/3ds2apple/">Website</a> ·
  <a href="https://hfykratos.github.io/3ds2apple/#localplay">Local Play</a> ·
  <a href="https://hfykratos.github.io/3ds2apple/#faq">FAQ</a> ·
  <a href="https://hfykratos.github.io/3ds2apple/press/">Press kit</a> ·
  <a href="https://github.com/HFYKratos/3ds2apple/releases">Releases</a> ·
  <a href="https://github.com/HFYKratos/3ds2apple/discussions">Discussions</a> ·
  <a href="CONTRIBUTING.md">Contributing</a>
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPLv3-blue" alt="License: GPL-3.0-or-later"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.6"><img src="https://img.shields.io/badge/release-v0.6.6-brightgreen" alt="Latest release: v0.6.6"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases/latest"><img src="https://img.shields.io/badge/platforms-iOS%2016%2B%20%C2%B7%20Windows%2010%2F11%20%C2%B7%20macOS%2013%2B%20%C2%B7%20Linux%20x86__64-blue" alt="Platforms: iOS 16+, Windows 10/11, macOS 13+, Linux x86_64"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases"><img src="https://img.shields.io/github/downloads/HFYKratos/3ds2apple/total?label=downloads" alt="GitHub downloads"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/HFYKratos/3ds2apple/ci.yml?branch=main&label=CI" alt="CI status"></a>
</p>

**Run your own Nintendo 3DS games natively on iPhone and iPad — AOT-compiled ARM64, Metal via MoltenVK, no CPU JIT and no interpreter fallback.**

> [!NOTE]
> 3ds2apple is free and open source (GPL-3.0-or-later from 0.6.1; 0.6.0 and earlier Apache-2.0). The launchers and the app ship no games, keys or BIOS: you build your library from decrypted ROMs that you own and dump yourself.

## Download

<p align="center">
  <a href="https://github.com/HFYKratos/3ds2apple/releases/download/v0.6.6/3ds2apple-0.6.6-windows-x64.zip"><img src="https://img.shields.io/badge/Download-Windows%20x64-0078D6?style=for-the-badge&logo=windows&logoColor=white" alt="Download the Windows launcher"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases/download/v0.6.6/3ds2apple-0.6.6-macos-universal.zip"><img src="https://img.shields.io/badge/Download-macOS%20universal-000000?style=for-the-badge&logo=apple&logoColor=white" alt="Download the macOS launcher"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases/download/v0.6.6/3ds2apple-0.6.6-linux-x86_64.tar.gz"><img src="https://img.shields.io/badge/Download-Linux%20x64-FCC624?style=for-the-badge&logo=linux&logoColor=black" alt="Download the Linux launcher"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases"><img src="https://img.shields.io/badge/All%20releases-GitHub-lightgrey?style=for-the-badge&logo=github&logoColor=white" alt="All releases on GitHub"></a>
</p>

<details>
<summary><b>0.6.6 file sizes and SHA-256</b></summary>

| File | Size | SHA-256 |
|---|---:|---|
| `3ds2apple-0.6.6-windows-x64.zip` | 155,963,683 B (156.0 MB) | `24a993b7698898caa719e9eb40f8d3e86a583a5031dbc41273731c91222be750` |
| `3ds2apple-0.6.6-macos-universal.zip` | 6,742,721 B (6.7 MB) | `ae24a9fbbea40a1ee750a7a9a65abb62aa5b2f5ac20a78683f42177bdebd23ce` |
| `3ds2apple-0.6.6-linux-x86_64.tar.gz` | 206,673,696 B (206.7 MB) | `a84f22d2fc5d522338ace1fe4f852af0861965a105a52d8d018ab496a948e3ff` |

</details>

<p align="center"><sub><b>Latest stable release: v0.6.6</b> (2026-12-23) · Windows 10/11 launcher (verified path) · macOS 13+ launcher (verified path; needs Xcode 15+ and a checkout) · Linux x86_64 launcher (verified path; local AOT build included) · the iOS app is composed, signed and installed by the launcher with your own Apple ID, so there is no separate iOS download.</sub></p>

<p align="center">
  <img src="docs/assets/hero.png" width="880" alt="3ds2apple 0.6.6 hero image: retained 0.6.4/0.6.3 iPhone Settings and Layout captures with an empty-library Windows launcher capture on a dark grid; no game data.">
</p>

## What is 3ds2apple?

3ds2apple is a native port pipeline for your own Nintendo 3DS games, not an emulator app. Import a decrypted ROM you dumped yourself into the Windows, macOS or Linux launcher: 3dsrecomp translates the game to C, a local LLVM or Apple clang toolchain (or the Linux launcher's bundled 3dsrecomp + LLVM/LLD 23.1.7) builds an ARM64 `GamePack`, and the launcher composes a ROM-free base IPA, signs and installs it with your own Apple ID, then pushes only the game data into the app's Documents folder. On the phone, the Zakuro HLE runtime executes that native code directly and MoltenVK maps the PICA200 GPU path to Metal — no CPU JIT, no interpreter fallback.

One app holds your whole library. **0.6.6** adds **three-axis motion (gravity + rotation rate, including yaw)** from CoreMotion device motion — the touch pad remains two-axis tilt — an in-game cheat editor with Add/Edit/Delete/Save and an Azahar-aligned cheat engine, and diagnostic export (share a report and keep a copy in `Documents/Diagnostics/`); **0.6.5** added complete read/write for encrypted retail amiibo dumps when you supply your own NFC key file (an amiitool-compatible 160-byte `key_retail.bin`-format key in `Documents/Amiibo/Keys/`, or imported from the Files app; keys stay local and are never bundled, downloaded, logged or uploaded; without a key, the key-less read-only fallback remains), and two-axis tilt (no yaw); **0.6.4** brought the Amiibo page rewrite (write-back with backups, Restore/Format, key-less read-only encrypted retail dumps), an explicit Edit Cancel and 16 accessibility elements, and skin Quick fixes; **0.6.3** brought whole-window skins that fill the display (with rotation-aware auto-hide), an Azahar-aligned screen-layout system with a Large Screen Proportion slider and three-slot Hybrid + global Swap geometry, GPU skin screen filters, and guest-side local writeback for Local Play; **0.6.2**'s Azahar-aligned default controls and vector buttons, upper-right small screen, Hybrid sidebar swap and gamepad mapping remain. The launchers can also export portable `.32a` builds or unsigned single-game IPAs, carry your own decrypted update/DLC data, and update themselves safely.

**Full feature reference, screenshots, FAQ and limits live on the website:** [hfykratos.github.io/3ds2apple](https://hfykratos.github.io/3ds2apple/) · [简体中文](https://hfykratos.github.io/3ds2apple/zh/)

## Highlights

- **Native AOT, not emulation** — each title is statically recompiled to ARM64 and runs through the Zakuro HLE runtime; Metal via MoltenVK draws every layout with zero per-frame readback. [Why native →](https://hfykratos.github.io/3ds2apple/#why)
- **Local Play (Experimental), further refined** — the guest now writes the joined network data back locally at handshake time (once per join/reconnect; spectators unchanged) instead of the old early-sync frame; two-device joins and 40+ s halls in both host directions plus guest-cut → Deauth → reconnect were verified. Rooms hold up to 8, auto-start hides stale candidates, and the other 0.6.2 room refinements remain. [Local Play →](https://hfykratos.github.io/3ds2apple/#localplay)
- **Azahar-aligned controls and layouts** — default on-screen controls and vector buttons follow Azahar; the screen-layout presets now match Azahar's geometry: landscape centring, portrait top alignment, Large Screen Proportion 1–5 (default 2.25), eight small-screen positions at the current proportion, swapped geometry for Single / Side by Side / Original / Portrait Default / Portrait Original, and a 497.78×240 Hybrid + global Swap three-slot layout where only the left large screen takes touch; the upper-right small-screen default, Hybrid sidebar swap and Quick safe-area margins remain. [Controls →](https://hfykratos.github.io/3ds2apple/#controls) · [Layouts →](https://hfykratos.github.io/3ds2apple/#layouts)
- **Skins that fill the window, and a precise Edit layout** — a selected skin now fills the whole window (notch / Dynamic Island included), with background, art, hit areas, screens, holes, touch, controls, gear and editor in one coordinate space; rotation into a skin direction auto-hides the app controls and restores them on the way back; Built-in previews share the running geometry; `screens[].filters` run on the GPU (eight colour filters, up to 12 per screen, unsupported entries warned and skipped, full Core Image chain on readback); Edit layout matches the runtime (anchored Quick, clamping, D-pad group, locked orientation, 16 accessible elements); Cancel discards the draft and resumes the game, Reset confirms, and Done saves Custom; while the pause menu is open the app controls and Settings gear are hidden from accessibility. In a skin, the app's margin Quick save/load draw above the skin art and hit frames, and the skin's SAVE/LOAD chips are suppressed whenever the app draws Quick (anchored, or custom while controls are shown), so Quick is never duplicated. [Features →](https://hfykratos.github.io/3ds2apple/#features)
- **Full New 3DS controls and gamepad mapping** — 6 landscape and 3 portrait presets plus custom rectangles, edited in-game with a runtime-accurate Edit layout; Auto / Nintendo / Xbox face-button layouts (introduced in 0.6.2), Reset controller mapping, 0–35% dead zone, Cycle Layout, input release on background/disconnect and disabled system gestures; your own DeltaSkin/ManicSkin skins and PNG texture packs. [Controls →](https://hfykratos.github.io/3ds2apple/#controls)
- **One app, your whole library** — every selected game is a `GamePack` inside one signed app; multi-GB ROMs stream through a windowed cache. [Features →](https://hfykratos.github.io/3ds2apple/#features)
- **Amiibo: your own dumps, with your own keys** — the in-game Amiibo page reads and writes encrypted retail dumps when you supply your own NFC key file (amiitool-compatible 160-byte `key_retail.bin` format in `Documents/Amiibo/Keys/`, or imported from the Files app): writes are saved back in encrypted form after a pre-write backup, with Restore backup and Format; without a key, the key-less read-only fallback remains. Keys stay local — never bundled, downloaded, logged or uploaded — and can be removed at any time; the app does not read the console's system `keys.bin` or derive keys from hardware. [Features →](https://hfykratos.github.io/3ds2apple/#features)
- **Three-axis motion, with yaw** — the Motion page (off by default) now feeds **three-axis motion — gravity + rotation rate, including yaw — from CoreMotion device motion** for games that read the console's accelerometer and gyroscope; the **Touch pad** remains a two-axis tilt source with sensitivity, deadzone, tilt limit and invert X/Y (shaping applies to the touch pad only; there is no recenter control in 0.6.6 — the pad springs back on release and Device motion is raw). Motion input returns to zero on pause, menu, keyboard, editing, background or leaving the title; motion access follows the system's Motion & Fitness privacy setting, and if access is denied or no data arrives, input stays at zero and the source does not switch by itself (switch to Touch pad instead; Device motion is unavailable on the simulator). Raw sensor data is not recorded or uploaded; controller motion is not included. [Features →](https://hfykratos.github.io/3ds2apple/#features)
- **Graphics, system and extras** — internal resolution up to 8x, GPU vertex shading, six experimental renderer switches, performance overlay; region/language/clock/New 3DS mode, camera pictures and live camera, an Amiibo page that manages your own dumps end to end (list and switch tags, pre-write backups and Restore, Format, atomic write-back of decrypted dumps, complete read/write of encrypted retail dumps with your own key file, and key-less read-only fallback), and your own cheat files. [Features →](https://hfykratos.github.io/3ds2apple/#features)
- **Cheats you can edit on device** — the in-game Cheats page shows the running title's own Citra/Azahar `.txt` file from `Documents/Cheats/<TITLEID>.txt` and now lets you add, edit, delete and save cheats on device: name and code are required, notes are optional; invalid code lines are kept with a warning and not run; deleting a cheat or leaving unsaved edits asks for confirmation, while Import and enable/disable stay. The cheat engine aligns Gateway handling (conditional, loop, offset, increment and patch codes and related forms) with Azahar; the launchers import, validate, replace and remove your file. Cheats remain in-game only and user-supplied: no database is bundled or downloaded, and data patches are the supported case. [Features →](https://hfykratos.github.io/3ds2apple/#features)
- **Diagnostic export** — Settings → Debug → Diagnostics → **Export diagnostics** saves a report with the build, runtime state, motion state and derived fields (two-axis tilt and three-axis gravity/rotation-rate; zero while paused/not sampling; live values are in the app log) and the app log to `Documents/Diagnostics/`, then opens the share sheet. Raw sensor streams, NFC key bytes, Apple ID, UDID and device serial numbers are never included. [Features →](https://hfykratos.github.io/3ds2apple/#features)
- **Builds, updates and DLC** — export a portable `.32a` or an unsigned single-game IPA (optionally carrying decrypted update/DLC data); import decrypted CIA/update/DLC; repeat builds reuse compiled objects; launchers self-update with size/SHA-256 checks and rollback. [Features →](https://hfykratos.github.io/3ds2apple/#features)
- **Open source, GPLv3** — source and build instructions are in this repository; Azahar/Citra-derived local-wireless code, Azahar touch-overlay defaults and button components, Azahar screen-layout rules, the Azahar HID/motion and Azahar/Citra cheat-engine behaviour references and the other third-party components are recorded in `NOTICE` and `THIRD_PARTY_LICENSES.md`. [Under the hood →](https://hfykratos.github.io/3ds2apple/#under-the-hood)
## Quick start

1. **Download and launch the launcher** for your computer. All three desktop launchers — Windows, macOS and Linux — are verified paths; the macOS launcher needs macOS 13+, Xcode 15+ signed in with your own Apple ID, Apple clang, `xcodegen`, and a repository checkout with the built helper tools (the release `.app` does not bundle the local AOT toolchain). Details per platform are on the [website](https://hfykratos.github.io/3ds2apple/#start).
2. **Import your own decrypted ROM** (or a prepared `.32a` package), select the games and press **Deploy**. The launcher compiles the GamePacks, composes and signs a ROM-free app with your Apple ID, installs it over USB and pushes only the game data. A free Apple ID allows three apps per device and about seven days of signing — deploy again to refresh.
3. **Open the app and play.** Add or remove games by deploying again; your pushed data and saves survive. Stop by the [FAQ](https://hfykratos.github.io/3ds2apple/#faq) for signing, updates, saves, performance and troubleshooting, and the [limits](https://hfykratos.github.io/3ds2apple/#limits) page for what is still experimental.

## Platforms

| Platform | Status | Notes |
|---|---|---|
| iOS 16+ (iPhone/iPad) | Runs the composed app | Native ARM64 AOT, Metal via MoltenVK; no CPU JIT or interpreter; no separate iOS download |
| Windows 10/11 x64 | Verified path | C#/Avalonia launcher; bundles the local AOT toolchain and official Impactor; device-aware deploys |
| macOS 13+ (Intel + Apple silicon) | Verified path | SwiftUI launcher; Apple clang, Xcode 15+ automatic signing with your own Apple ID, `devicectl` and `xcodegen`; not notarised (macOS 13/14: right-click → Open; macOS 15+: System Settings → Privacy & Security → Open Anyway); needs a repository checkout and built helper tools — the release `.app` does not bundle the local AOT toolchain |
| Linux x86_64 | Verified path | Shared Avalonia launcher; bundled 3dsrecomp + LLVM/LLD 23.1.7, plumesign-linux and devpush; X11 or Wayland with `usbmuxd` |

## Legal and limits

3ds2apple is licensed under **GPL-3.0-or-later** from 0.6.1. Releases **0.6.0 and earlier were Apache-2.0**; their original licence stays in the immutable tags and release assets, and the Apache-2.0 text is preserved at [`licenses/Apache-2.0.txt`](licenses/Apache-2.0.txt). The launchers and the app ship **no Nintendo ROMs, decryption keys, BIOS, system files, game assets or gameplay screenshots**, and provide no ROM download or piracy support. Use only games that you legally own and dump yourself. 3ds2apple is not affiliated with, sponsored or endorsed by Nintendo or Apple.

Some titles may fail to boot or run slowly, Local Play is experimental and needs devices that can reach each other on the same network, and the renderer switches are experimental. The macOS launcher needs macOS 13+, Xcode 15+ signed in with your own Apple ID, Apple clang, `xcodegen` and a repository checkout with the built helper tools; its release `.app` is not notarised (macOS 13/14: right-click → Open on first launch; macOS 15+: System Settings → Privacy & Security → Open Anyway) and does not bundle the local AOT toolchain. Building the helper tools (`libzakuro_ios.a`, `3ds2apple-pack`, `devpush`; 3dsrecomp when used from a checkout) needs Rust/cargo — plus the `aarch64-apple-ios` target for `libzakuro_ios.a`; with prebuilt binaries, Deploy needs no cargo (see [`scripts/README.md`](scripts/README.md) Requirements). In Hybrid and Large layouts, on-screen buttons may overlap the sidebar screen — use Edit layout or switch to Single/Side/Original; gamepad compatibility can vary by controller. A selected skin draws in whole-window coordinates; when a skin is active its layout governs placement (the presets, proportion and Swap do not override it), and unsupported skin filters are skipped on the GPU path with a warning while readback keeps the full chain. In a skin, the app's margin Quick buttons draw above the skin art, and skin SAVE/LOAD chips are suppressed whenever the app draws Quick; only an anchorless custom Quick with the controls hidden leaves them to the skin. An Amiibo tag is loaded from your own 540-byte .bin in Documents/Amiibo. With your own NFC key file — an amiitool-compatible 160-byte `key_retail.bin` format key in `Documents/Amiibo/Keys/` (or imported from the Files app) — encrypted retail dumps can be read and written back in encrypted form after a pre-write backup, with Restore backup and Format; without a key they stay read-only (the character is visible; writes stay in memory for the session and are not saved). Keys stay local and are never bundled, downloaded, logged or uploaded; the app does not read the console's system `keys.bin` or derive keys from hardware. A wrong key or corrupted dump is reported as an error instead of silently falling back to read-only. Use only keys and dumps you legally own. Game writes to a decrypted dump are saved back to the loaded .bin on flush, after a copy is stored in Documents/Amiibo/Backups. Motion is off by default; Device motion supplies raw three-axis motion input (gravity + rotation rate, including yaw) from CoreMotion for games that read the console's accelerometer and gyroscope, while the touch pad remains two-axis tilt and sensitivity, deadzone, tilt limit and invert X/Y apply to the touch pad only; there is no recenter control in 0.6.6 — the touch pad springs back on release and Device motion is raw. Motion input returns to zero on pause, menu, keyboard, editing, background or leaving the title; raw motion data is not recorded or uploaded; if motion access is denied or no data arrives, input stays at zero and the source does not switch by itself (Device motion is unavailable on the simulator); controller motion is not included. No title-specific three-axis motion behaviour is verified in this release. Cheats are user-supplied Citra/Azahar `.txt` files managed only in the in-game menu (no bundled or downloaded database; data patches supported; codes that rewrite game code can slow an AOT build), and diagnostic export writes a local report under `Documents/Diagnostics/` that is shared only when you choose. Read the full [limits](https://hfykratos.github.io/3ds2apple/#limits) and [FAQ](https://hfykratos.github.io/3ds2apple/#faq) before relying on a feature.

The iOS app's and launchers' About pages and copyright fields state GPL-3.0-or-later from 0.6.1 (0.6.0 and earlier Apache-2.0) and link the compliance record.

**Licences and compliance:** [LICENSE](LICENSE) · [NOTICE](NOTICE) · [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md) (GPLv3 compliance and Azahar/Citra attribution) · [THIRD_PARTY.md](THIRD_PARTY.md) · [licenses/Apache-2.0.txt](licenses/Apache-2.0.txt).

## Links

[Website](https://hfykratos.github.io/3ds2apple/) · [Press kit](https://hfykratos.github.io/3ds2apple/press/) · [Releases](https://github.com/HFYKratos/3ds2apple/releases) · [v0.6.6 release notes](https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.6) · [FAQ](https://hfykratos.github.io/3ds2apple/#faq) · [Discussions](https://github.com/HFYKratos/3ds2apple/discussions) · [Issues](https://github.com/HFYKratos/3ds2apple/issues) · [Contributing](CONTRIBUTING.md) · [Release policy](CONTRIBUTING.md#release-policy) · [Source](https://github.com/HFYKratos/3ds2apple)

<sub>Built on open-source work: Zakuro, 3dsrecomp, MoltenVK, Impactor, apple-codesign, pocket-native, the Azahar Emulator and Citra Emulator Project (NWM_UDS local-wireless implementation and related service stubs, Android touch-overlay reference data, screen-layout rules and button components, translated/implemented under GPL-3.0-or-later), and LLVM. Thanks to everyone testing builds on real hardware.</sub>
