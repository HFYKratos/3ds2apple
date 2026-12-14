# Third-party licences and GPL-3.0-or-later compliance

> Last updated: 2026-12-14 (3ds2apple 0.6.1 development line).
> This file is the GPLv3 compliance record for 3ds2apple. It supplements, and does not replace,
> [`NOTICE`](NOTICE) and [`THIRD_PARTY.md`](THIRD_PARTY.md): `THIRD_PARTY.md` carries the full
> third-party component inventory and licence texts, and `NOTICE` carries the project's legal
> notices. All existing third-party licence texts in this repository remain in force and are
> preserved unchanged.

## 1. Project licence (0.6.1 and later)

3ds2apple is licensed under the **GNU General Public License, version 3 or (at your option) any
later version (GPL-3.0-or-later)**. The full licence text is the root [`LICENSE`](LICENSE).
Copyright 2026 Kratos huang and the 3ds2apple contributors.

### Earlier releases (0.6.0 and earlier)

Releases **0.6.0 and earlier** were published under the **Apache License 2.0**. The Apache-2.0
text is preserved in this repository at [`licenses/Apache-2.0.txt`](licenses/Apache-2.0.txt), and
the original `LICENSE` of each release remains in its immutable git tag and GitHub Release assets
(for example tag `v0.6.0`, https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.0). The
relicensing takes effect from 0.6.1; it does not alter the licence terms of copies already
received under Apache-2.0. The Apache-2.0 text also continues to be shipped in 0.6.1 and later
packages under `licenses/Apache-2.0.txt`, both because the historical project licence is kept and
because third-party components such as MoltenVK and LLVM are Apache-2.0.

## 2. Azahar / Citra-derived NWM_UDS code (GPL-3.0-or-later)

### 2.1 Upstream sources

| Upstream | Source | Revision | Licence |
|---|---|---|---|
| Azahar Emulator | https://github.com/azahar-emu/azahar | `73a6ea19a970cba077a99fe9deedaef07f264089` (2026-12-13) | GPL-3.0-or-later |
| Citra Emulator Project | https://github.com/citra-emu/citra | Azahar is a Citra fork; the ported files carry the Citra Emulator Project copyright | GPL-3.0-or-later |

The Azahar Emulator's `LICENSE.txt` is the GNU GPL v3 text followed by a table of icon-asset
credits. 3ds2apple copies no Azahar/Citra icons, images, fonts, UI or front-end code, so that
asset-credit table does not apply; the GPL-3.0-or-later licence does, and our root `LICENSE` is
the same GNU GPL v3 text.

Upstream files from which our code has been translated/ported (as of the L1 layer in this
repository):

- `src/core/hle/service/nwm/uds_beacon.{h,cpp}` — beacon frame/tag layout, NetworkInfo SHA-1 tag, encrypted data tags (MD5 + AES-CTR), `DecryptBeaconData` helpers;
- `src/core/hle/service/nwm/uds_data.{h,cpp}` — LLC header, `SecureDataHeader`, EAPoL Start/Logoff frame layouts;
- `src/core/hle/service/nwm/nwm_uds.{h,cpp}` and `uds_common.h` — `NetworkInfo`, `NodeInfo`, `ConnectionStatus`, `NodeMap`, `ConnectionType`/`NetworkStatus` layouts, and (L2a) the session/command logic translated over `WifiPacket`;
- `src/core/hle/service/nwm/uds_connection.{h,cpp}` — authentication/EAPoL/NodeMap session state (L2a);
- `src/network/room_member.h` — `Network::WifiPacket` framing semantics.

### 2.2 Our translation and modifications

The port lives in the Rust module `crates/zakuro-core/src/services/uds_azahar/` (`mod.rs`,
`wire.rs`, `identity.rs`, `beacon.rs`, `data.rs`, `transport.rs`), registered from
`crates/zakuro-core/src/services/mod.rs`. It was added by the Zakuro patch
`ios/zakuro-ios/patches/0025-azahar-l1-wire-beacon-identity.patch` (L1: 802.11 wire, beacon,
scan and identity) in commit `e7b948a2ae247453292cad8f9c0e6ddc1aa7082f` (2026-12-14). Layer L2a
(authentication/EAPoL/NodeMap session) was added by patch
`ios/zakuro-ios/patches/0026-azahar-l2-session-auth-eapol.patch` in main commit
`afb59530197542e95aab4d601a30645a660633d3` (2026-12-14), porting `uds_connection.{h,cpp}` and
the `nwm_uds.cpp` session logic. Further layers (L2b association/events/timeouts, L3 secure
data/LLC/CCMP, L4 host/guest application handshake) are ported into the same module layer by
layer; each layer keeps the same headers and is tracked in this file and in the git history.

Modifications for 3ds2apple, as recorded in each source header:

- C++ to Rust translation of the upstream logic, preserving the upstream byte layouts, constants and state-machine semantics;
- our own room `Link` transport carries `WifiPacket` frames, replacing Citra's network room; the Local Play room/Bonjour layer remains our independent code;
- small test helpers and diagnostics added; CCMP stays in our own `uds_ccmp` module for L3;
- no Azahar/Citra icons, assets, UI or front-end code are used, and no Azahar/Citra source is vendored: the translated code is maintained here.

Every ported file keeps the upstream copyright notice (`Copyright 2014-2026 Citra Emulator
Project / Azahar Emulator Project`; `Copyright 2017-2024 Citra Emulator Project / Azahar
Emulator Project` where the upstream file says so), the upstream file reference, the
`SPDX-License-Identifier: GPL-3.0-or-later` tag and a dated modification notice (for example
`Modifications for 3ds2apple (2026-12-14): ...`). The full GPLv3 text is in [`LICENSE`](LICENSE).

### 2.3 Previous 'GPL read-only' statements

Before 2026-12-14, project documentation said that GPL projects (Azahar, Citra) were read only
and that no GPL code or text was copied. That was true of the independent implementation at the
time. It is superseded by the project's 2026-12-14 decision: from 0.6.1 the NWM_UDS layer is
translated/ported from Azahar/Citra under GPL-3.0-or-later with the attribution and modification
records in this file, and 3ds2apple itself is GPL-3.0-or-later. Older statements remain in git
history and in 0.6.0 and earlier release assets; do not apply them to 0.6.1 and later.

## 3. Corresponding source and build instructions (GPLv3)

For every release from 0.6.1 on:

- **Corresponding source**: the complete source of the published binaries is this public
  repository, https://github.com/HFYKratos/3ds2apple, at the git tag matching the release, plus
  the GitHub-generated source archive of that tag. The Azahar/Citra-derived code is tracked in
  the repository like all other source, and the upstream commit, ported files and modifications
  are recorded in section 2.
- **Build instructions** (no credentials or private components are required):
  - `CONTRIBUTING.md` (development and release rules), `scripts/README.md` and the launcher
    READMEs (`launcher/windows`, `launcher/macos`, `launcher/linux`) for building the launchers and
    the release packages;
  - `ios/app/README.md` for the iOS app and the `ios/zakuro-ios/patches/` stack for the runtime;
  - `scripts/release/assemble-release.sh` and `scripts/release/verify-release.sh` for the release
    packaging and checking pipeline.
- **Release packages carry the licence texts**: from 0.6.1, each Windows/macOS/Linux package
  contains `LICENSE` (GPL-3.0-or-later), `NOTICE`, `THIRD_PARTY.md`, `THIRD_PARTY_LICENSES.md` and
  `licenses/Apache-2.0.txt`; the Linux package also carries the four texts under `licenses/`. The
  Windows/macOS launchers embed the same project texts in their payload and extract them on first
  run. Packages are the three canonical release assets (Windows x64 zip, macOS universal zip,
  Linux x86_64 tar.gz); licence texts are not separate assets.
- **No additional restrictions**: the project adds no EULA, DRM, anti-circumvention or other
  terms on top of the GPL. The iOS app is signed by the user with their own Apple ID; it is not
  distributed through the App Store by the project.

## 4. Release package licence files

| Asset | Root / folder licence files |
|---|---|
| `3ds2apple-<ver>-windows-x64.zip` (0.6.1+) | `3ds2apple-launcher.exe` + `LICENSE`, `NOTICE`, `THIRD_PARTY.md`, `THIRD_PARTY_LICENSES.md`, `licenses/Apache-2.0.txt` at the ZIP root |
| `3ds2apple-<ver>-macos-universal.zip` (0.6.1+) | `3ds2apple-launcher.app` + `LICENSE`, `NOTICE`, `THIRD_PARTY.md`, `THIRD_PARTY_LICENSES.md`, `licenses/Apache-2.0.txt` at the top level |
| `3ds2apple-<ver>-linux-x86_64.tar.gz` (0.6.1+) | launcher folder with `LICENSE`, `NOTICE`, `THIRD_PARTY.md`, `THIRD_PARTY_LICENSES.md`, plus `licenses/LICENSE`, `licenses/NOTICE`, `licenses/THIRD_PARTY.md`, `licenses/THIRD_PARTY_LICENSES.md`, `licenses/Apache-2.0.txt` |

Packages from 0.1.1 to 0.6.0 carried `LICENSE`, `NOTICE` and `THIRD_PARTY.md` (with `LICENSE` being
the Apache-2.0 text); those immutable assets remain as published. The launcher payloads also keep
the third-party licence files under `ThirdParty/Impactor/` and `Bin/llvm/LICENSE.TXT`.

## 5. Third-party components and preserved licence texts

The full machine-generated inventory and the licence texts of all third-party components are in
[`THIRD_PARTY.md`](THIRD_PARTY.md). Existing third-party licence texts are preserved in this
repository and in the packages; nothing was removed for the relicensing. In summary:

| Component | Licence | Notes |
|---|---|---|
| Azahar Emulator / Citra Emulator Project (NWM_UDS) | GPL-3.0-or-later | Translated/ported since 0.6.1; attribution and modifications in section 2 |
| Zakuro | MIT | HLE runtime and PICA200 renderer patches |
| 3dsrecomp | MIT (declared in Cargo.toml) | Build tool only; pinned revision; not vendored |
| MoltenVK 1.4.2 | Apache-2.0 | Unmodified framework; licence text at `licenses/Apache-2.0.txt` and in `THIRD_PARTY.md` |
| LLVM/Clang/LLD 23.1.7 | Apache-2.0 WITH LLVM-exception | Bundled build tool; licence ships alongside the tools |
| Impactor v2.7.3 / plumesign | MIT | Bundled unmodified in the Windows launcher; texts in `licenses/impactor/` |
| apple-codesign 0.29.0 | MPL-2.0 | Embedded in Impactor; text in `licenses/impactor/` |
| idevice (tools/devpush) | MIT | Pinned commit `d32c8189c51c2789496b0768039419c3705498c3` (v0.1.68) |
| S2Arm | Apache-2.0 | API-usage reference for the device bridge and design reference for Local Play; not vendored |
| amiitool (amiibo tag algorithms) | MIT | Algorithm reference/port in `crates/zakuro-core/src/amiibo.rs`; text in `THIRD_PARTY.md` |
| Rust crates and other dependencies | per crate (MIT / Apache-2.0 / BSD / MPL / etc.) | Full list and texts in `THIRD_PARTY.md` |

Impactor, plumesign, MoltenVK and the LLVM toolchain binaries are downloaded from their official
releases at build/packaging time, verified against pinned SHA-256 values, and are not committed
to this repository; their licence texts and source links are kept in `licenses/` and
`THIRD_PARTY.md`.

## 6. GPLv3 compliance checklist

- **Licence text and notices (GPLv3 §4/§5)**: root `LICENSE` is the full GPLv3 text; source files
  carry SPDX identifiers and copyright/modification notices; packages include `LICENSE`, `NOTICE`,
  `THIRD_PARTY.md`, `THIRD_PARTY_LICENSES.md` and `licenses/Apache-2.0.txt`.
- **Conveying source (§6)**: releasing binaries from a tag of this public repository provides the
  corresponding source (repository + tag + GitHub source archive); build instructions are listed
  in section 3; no private components are needed.
- **Modification notices (§5a)**: each ported file states the upstream file, copyright, the fact
  that it was modified and the date; this file records the modification classes.
- **No added restrictions (§7)**: no EULA, DRM, anti-circumvention or other restrictions are added.
- **Trademarks**: 3ds2apple is not affiliated with, endorsed by or sponsored by Nintendo; no
  Nintendo ROMs, keys, BIOS, system files, fonts or game assets are distributed.
- **Third-party licences preserved**: all existing third-party licence texts and source links
  remain in `THIRD_PARTY.md`, `licenses/` and the release packages.

## 7. Questions

Open an issue or discussion at https://github.com/HFYKratos/3ds2apple. This document is a
compliance record, not legal advice; the licence texts govern.
