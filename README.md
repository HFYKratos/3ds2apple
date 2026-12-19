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
  <a href="https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.2"><img src="https://img.shields.io/badge/release-v0.6.2-brightgreen" alt="Latest release: v0.6.2"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases/latest"><img src="https://img.shields.io/badge/platforms-iOS%2016%2B%20%C2%B7%20Windows%2010%2F11%20%C2%B7%20macOS%2013%2B%20%C2%B7%20Linux%20x86__64-blue" alt="Platforms: iOS 16+, Windows 10/11, macOS 13+, Linux x86_64"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases"><img src="https://img.shields.io/github/downloads/HFYKratos/3ds2apple/total?label=downloads" alt="GitHub downloads"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/HFYKratos/3ds2apple/ci.yml?branch=main&label=CI" alt="CI status"></a>
</p>

**Run your own Nintendo 3DS games natively on iPhone and iPad — AOT-compiled ARM64, Metal via MoltenVK, no CPU JIT and no interpreter fallback.**

> [!NOTE]
> 3ds2apple is free and open source (GPL-3.0-or-later from 0.6.1; 0.6.0 and earlier Apache-2.0). The launchers and the app ship no games, keys or BIOS: you build your library from decrypted ROMs that you own and dump yourself.

## Download

<p align="center">
  <a href="https://github.com/HFYKratos/3ds2apple/releases/download/v0.6.2/3ds2apple-0.6.2-windows-x64.zip"><img src="https://img.shields.io/badge/Download-Windows%20x64-0078D6?style=for-the-badge&logo=windows&logoColor=white" alt="Download the Windows launcher"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases/download/v0.6.2/3ds2apple-0.6.2-macos-universal.zip"><img src="https://img.shields.io/badge/Download-macOS%20universal-000000?style=for-the-badge&logo=apple&logoColor=white" alt="Download the macOS launcher"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases/download/v0.6.2/3ds2apple-0.6.2-linux-x86_64.tar.gz"><img src="https://img.shields.io/badge/Download-Linux%20x64-FCC624?style=for-the-badge&logo=linux&logoColor=black" alt="Download the Linux launcher"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases"><img src="https://img.shields.io/badge/All%20releases-GitHub-lightgrey?style=for-the-badge&logo=github&logoColor=white" alt="All releases on GitHub"></a>
</p>

<details>
<summary><b>0.6.2 file sizes and SHA-256</b></summary>

| File | Size | SHA-256 |
|---|---:|---|
| `3ds2apple-0.6.2-windows-x64.zip` | 155,608,457 B (155.6 MB) | `1afca22619eb9e6567d2a90e5ac8fffab1e505cd3f1f50f7f95e0305eeb99613` |
| `3ds2apple-0.6.2-macos-universal.zip` | 6,683,875 B (6.7 MB) | `e2ec092c03a7eb969a7232592e1029d4aa62a8007cdbda8b68d886801103a37b` |
| `3ds2apple-0.6.2-linux-x86_64.tar.gz` | 206,307,981 B (206.3 MB) | `8324a0f1b342c5529c298783f4c8d01b120955a9347a7b615fe894433704214d` |

</details>

<p align="center"><sub><b>Latest stable release: v0.6.2</b> (2026-12-19) · Windows 10/11 launcher (verified path) · macOS 13+ launcher (developer preview, see <a href="https://github.com/HFYKratos/3ds2apple/issues/1">#1</a>) · Linux x86_64 launcher (verified path; local AOT build included) · the iOS app is composed, signed and installed by the launcher with your own Apple ID, so there is no separate iOS download.</sub></p>

<p align="center">
  <img src="docs/assets/hero.png" width="880" alt="3ds2apple 0.6.2 hero image: iPhone 0.6.2 Settings and Layout captures with empty-library launcher captures on a dark grid; no game data.">
</p>

## What is 3ds2apple?

3ds2apple is a native port pipeline for your own Nintendo 3DS games, not an emulator app. Import a decrypted ROM you dumped yourself into the Windows, macOS or Linux launcher: 3dsrecomp translates the game to C, a local LLVM or Apple clang toolchain (or the Linux launcher's bundled 3dsrecomp + LLVM/LLD 23.1.7) builds an ARM64 `GamePack`, and the launcher composes a ROM-free base IPA, signs and installs it with your own Apple ID, then pushes only the game data into the app's Documents folder. On the phone, the Zakuro HLE runtime executes that native code directly and MoltenVK maps the PICA200 GPU path to Metal — no CPU JIT, no interpreter fallback.

One app holds your whole library. **0.6.2** aligns the default on-screen controls with Azahar, adds Azahar-style vector buttons, a Hybrid sidebar top/bottom swap, an upper-right small-screen default, safer touch and content-box handling for skins and Quick save/load, resettable virtual controls with reliable skin auto-hide, and upgraded gamepad mapping; **Local Play (Experimental)** keeps its room flow with further local-wireless alignment and regressions. The launchers can also export portable `.32a` builds or unsigned single-game IPAs, carry your own decrypted update/DLC data, and update themselves safely.

**Full feature reference, screenshots, FAQ and limits live on the website:** [hfykratos.github.io/3ds2apple](https://hfykratos.github.io/3ds2apple/) · [简体中文](https://hfykratos.github.io/3ds2apple/zh/)

## Highlights

- **Native AOT, not emulation** — each title is statically recompiled to ARM64 and runs through the Zakuro HLE runtime; Metal via MoltenVK draws every layout with zero per-frame readback. [Why native →](https://hfykratos.github.io/3ds2apple/#why)
- **Local Play (Experimental), further refined** — the Create a room section now hides while you are in a room; rooms up to 8 people including the host, auto-start with stale-room cleanup, full-room refusal and retry, and further local-wireless alignment and regressions. [Local Play →](https://hfykratos.github.io/3ds2apple/#localplay)
- **Azahar-aligned controls and layouts** — the default on-screen control set and positions follow Azahar, with vector L/R pills, light circular buttons, a unified D-pad and stick caps; Hybrid sidebar top/bottom swap; an upper-right small-screen default; Quick save/load in safe-area margins. [Controls →](https://hfykratos.github.io/3ds2apple/#controls) · [Layouts →](https://hfykratos.github.io/3ds2apple/#layouts)
- **Touch, skins and Quick that hold up** — UIKit touch capture, one shared safe-area content box for picture, controls and skins, whole-skin content-box fixes, resettable virtual controls, persistent skin auto-hide with a reachable Settings gear, and Quick save/load at 16%/84% inward (portrait) or in the leading safe strip (landscape). [Features →](https://hfykratos.github.io/3ds2apple/#features)
- **Full New 3DS controls and gamepad mapping** — 6 landscape and 3 portrait presets plus custom rectangles, editable in-game; Auto / Nintendo / Xbox face-button layouts, Reset controller mapping, 0–35% dead zone, Cycle Layout, input release on background/disconnect and disabled system gestures; your own DeltaSkin/ManicSkin skins and PNG texture packs. [Controls →](https://hfykratos.github.io/3ds2apple/#controls)
- **One app, your whole library** — every selected game is a `GamePack` inside one signed app; multi-GB ROMs stream through a windowed cache. [Features →](https://hfykratos.github.io/3ds2apple/#features)
- **Graphics, system and extras** — internal resolution up to 8x, GPU vertex shading, six experimental renderer switches, performance overlay; region/language/clock/New 3DS mode, camera pictures and live camera, your own decrypted amiibo dump and cheat files. [Features →](https://hfykratos.github.io/3ds2apple/#features)
- **Builds, updates and DLC** — export a portable `.32a` or an unsigned single-game IPA (optionally carrying decrypted update/DLC data); import decrypted CIA/update/DLC; repeat builds reuse compiled objects; launchers self-update with size/SHA-256 checks and rollback. [Features →](https://hfykratos.github.io/3ds2apple/#features)
- **Open source, GPLv3** — source and build instructions are in this repository; Azahar/Citra-derived local-wireless code, Azahar touch-overlay defaults and button components, and other third-party components are recorded in `NOTICE` and `THIRD_PARTY_LICENSES.md`. [Under the hood →](https://hfykratos.github.io/3ds2apple/#under-the-hood)
## Quick start

1. **Download and launch the launcher** for your computer. Windows and Linux are the verified paths; macOS is a developer preview that needs Xcode and a checkout. Details per platform are on the [website](https://hfykratos.github.io/3ds2apple/#start).
2. **Import your own decrypted ROM** (or a prepared `.32a` package), select the games and press **Deploy**. The launcher compiles the GamePacks, composes and signs a ROM-free app with your Apple ID, installs it over USB and pushes only the game data. A free Apple ID allows three apps per device and about seven days of signing — deploy again to refresh.
3. **Open the app and play.** Add or remove games by deploying again; your pushed data and saves survive. Stop by the [FAQ](https://hfykratos.github.io/3ds2apple/#faq) for signing, updates, saves, performance and troubleshooting, and the [limits](https://hfykratos.github.io/3ds2apple/#limits) page for what is still experimental.

## Platforms

| Platform | Status | Notes |
|---|---|---|
| iOS 16+ (iPhone/iPad) | Runs the composed app | Native ARM64 AOT, Metal via MoltenVK; no CPU JIT or interpreter; no separate iOS download |
| Windows 10/11 x64 | Verified path | C#/Avalonia launcher; bundles the local AOT toolchain and official Impactor; device-aware deploys |
| macOS 13+ (Intel + Apple silicon) | Developer preview | SwiftUI launcher, Xcode signing and `devicectl`; not self-contained yet; real-device acceptance tracked in [#1](https://github.com/HFYKratos/3ds2apple/issues/1) |
| Linux x86_64 | Verified path | Shared Avalonia launcher; bundled 3dsrecomp + LLVM/LLD 23.1.7, plumesign-linux and devpush; X11 or Wayland with `usbmuxd` |

## Legal and limits

3ds2apple is licensed under **GPL-3.0-or-later** from 0.6.1. Releases **0.6.0 and earlier were Apache-2.0**; their original licence stays in the immutable tags and release assets, and the Apache-2.0 text is preserved at [`licenses/Apache-2.0.txt`](licenses/Apache-2.0.txt). The launchers and the app ship **no Nintendo ROMs, decryption keys, BIOS, system files, game assets or gameplay screenshots**, and provide no ROM download or piracy support. Use only games that you legally own and dump yourself. 3ds2apple is not affiliated with, sponsored or endorsed by Nintendo or Apple.

Some titles may fail to boot or run slowly, Local Play is experimental and needs devices that can reach each other on the same network, macOS is a developer preview, and the renderer switches are experimental. In Hybrid and Large layouts, on-screen buttons may overlap the sidebar screen — use Edit layout or switch to Single/Side/Original; gamepad compatibility can vary by controller. Read the full [limits](https://hfykratos.github.io/3ds2apple/#limits) and [FAQ](https://hfykratos.github.io/3ds2apple/#faq) before relying on a feature.

The iOS app's and launchers' About pages and copyright fields state GPL-3.0-or-later from 0.6.1 (0.6.0 and earlier Apache-2.0) and link the compliance record.

**Licences and compliance:** [LICENSE](LICENSE) · [NOTICE](NOTICE) · [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md) (GPLv3 compliance and Azahar/Citra attribution) · [THIRD_PARTY.md](THIRD_PARTY.md) · [licenses/Apache-2.0.txt](licenses/Apache-2.0.txt).

## Links

[Website](https://hfykratos.github.io/3ds2apple/) · [Press kit](https://hfykratos.github.io/3ds2apple/press/) · [Releases](https://github.com/HFYKratos/3ds2apple/releases) · [v0.6.2 release notes](https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.2) · [FAQ](https://hfykratos.github.io/3ds2apple/#faq) · [Discussions](https://github.com/HFYKratos/3ds2apple/discussions) · [Issues](https://github.com/HFYKratos/3ds2apple/issues) · [Contributing](CONTRIBUTING.md) · [Release policy](CONTRIBUTING.md#release-policy) · [Source](https://github.com/HFYKratos/3ds2apple)

<sub>Built on open-source work: Zakuro, 3dsrecomp, MoltenVK, Impactor, apple-codesign, pocket-native, the Azahar Emulator and Citra Emulator Project (NWM_UDS local-wireless implementation and related service stubs translated under GPL-3.0-or-later), and LLVM. Thanks to everyone testing builds on real hardware.</sub>
