# Third-party licences and GPL-3.0-or-later compliance

> Last updated: 2026-12-16 (3ds2apple 0.6.1 development line; adds the 0078/0079 modification record).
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

## 2. Azahar / Citra-derived local-wireless (NWM_UDS) and related service code (GPL-3.0-or-later)

### 2.1 Upstream sources

| Upstream | Source | Revision | Licence |
|---|---|---|---|
| Azahar Emulator | https://github.com/azahar-emu/azahar | `73a6ea19a970cba077a99fe9deedaef07f264089` (2026-12-13) | GPL-3.0-or-later |
| Citra Emulator Project | https://github.com/citra-emu/citra | Azahar is a Citra fork; the ported files carry the Citra Emulator Project copyright. Some upstream files used by patch 0079 (`frd.cpp`, `frd_u.cpp`) are licensed GPLv2-or-later and are used here under GPL-3.0-or-later | GPL-3.0-or-later |

The Azahar Emulator's `LICENSE.txt` is the GNU GPL v3 text followed by a table of icon-asset
credits. 3ds2apple copies no Azahar/Citra icons, images, fonts, UI or front-end code, so that
asset-credit table does not apply; the GPL-3.0-or-later licence does, and our root `LICENSE` is
the same GNU GPL v3 text.

Upstream files from which our code has been translated/ported (as of patch 0079 in this
repository):

- `src/core/hle/service/nwm/uds_beacon.{h,cpp}` — beacon frame/tag layout, NetworkInfo SHA-1 tag, encrypted data tags (MD5 + AES-CTR), `DecryptBeaconData` helpers;
- `src/core/hle/service/nwm/uds_data.{h,cpp}` — LLC header, `SecureDataHeader`, EAPoL Start/Logoff frame layouts;
- `src/core/hle/service/nwm/nwm_uds.{h,cpp}` and `uds_common.h` — `NetworkInfo`, `NodeInfo`, `ConnectionStatus`, `NodeMap`, `ConnectionType`/`NetworkStatus` layouts, the session/command logic translated over `WifiPacket` (L2a/L2b), and (0078) host lifecycle, connection-status events, node-slot table, application-data and host/guest handshake timing;
- `src/core/hle/service/nwm/uds_connection.{h,cpp}` — authentication/EAPoL/NodeMap session state (L2a);
- `src/core/hle/service/frd/frd.cpp` and `frd_u.cpp` — FRD command table and static-buffer/zero-stub semantics used by patch 0079: `UnscrambleLocalFriendCode` (0x001C), `GetMyPresence` (0x0008), `GetFriendKeyList` (0x0011), `GetFriendAttributeFlags` (0x0015), `GetFriendProfile` (0x0017), `GetLastResponseResult` (0x0023) and the "unimplemented command = success" behaviour. These upstream files are Copyright 2014 / 2015-2024 Citra Emulator Project / Azahar Emulator Project and are licensed GPLv2-or-later; they are used here under GPL-3.0-or-later;
- `src/network/room_member.h` — `Network::WifiPacket` framing semantics.

### 2.2 Our translation and modifications

The port lives in the Rust module `crates/zakuro-core/src/services/uds_azahar/` (`mod.rs`,
`wire.rs`, `identity.rs`, `beacon.rs`, `data.rs`, `transport.rs` from L1; `connection.rs` and
`session.rs` from L2a; `secure.rs` from L3), registered from
`crates/zakuro-core/src/services/mod.rs`, plus modifications in
`crates/zakuro-core/src/services/uds.rs` and `crates/zakuro-core/src/services/frd.rs`. It is
maintained as the ordered Zakuro patch stack `ios/zakuro-ios/patches/0025-…-0079` (79 group
patches in total; 0025–0079 are the Azahar/Citra-derived layers and their host/guest parity
fixes; `ios/zakuro-ios/patches/GROUPS.md` lists every patch, its files/functions and its T1
tree hash):

| Layer | Patches (first commit) | Files | Content |
|---|---|---|---|
| L1 wire / beacon / identity | `0025-azahar-l1-wire-beacon-identity.patch` (`e7b948a2ae247453292cad8f9c0e6ddc1aa7082f`, 2026-12-14) | `uds_azahar/{mod,wire,identity,beacon,data,transport}.rs`, `services/mod.rs` | 802.11 wire, beacon, scan and identity; `DecryptBeaconData` |
| L2a session / auth / EAPoL / NodeMap | `0026-azahar-l2-session-auth-eapol.patch` (`afb59530197542e95aab4d601a30645a660633d3`, 2026-12-14) | `uds_azahar/{connection,session,data,mod}.rs` | Authentication/Association/EAPoL/NodeMap session state |
| L2b route session | `0027-azahar-l2b-route-session.patch` (main commit `70c0859d7324648736525b8be0a3a9fedf13e7fe`, 2026-12-14) | `uds.rs`, `uds_azahar/session.rs` | nwm::UDS host/join/leave/take/tick over the Azahar session; `WifiPacket` over room Link; early Auth replay; beacon scan; appdata/status sync |
| L3 secure data plane | `0028-azahar-l3-data-secure.patch` (`353a1a1d6d12e6717703f4c7e8f086cdbc2afabb`, 2026-12-14) | `uds_azahar/{mod,secure}.rs`, `uds.rs` | LLC + `SecureDataHeader` + CCMP/AAD/sequence; SendTo/Pull/Bind over `WifiPacket`; pending data and broadcast/unicast delivery |
| L4 host/guest handshake and local-wireless parity | `0029`–`0077` (2026-12-14 – 2026-12-16) | `uds.rs`, `uds_azahar/session.rs`, `uds_azahar/secure.rs` | Iterative host/guest application handshake, node-map/beacon/application-data and timing fixes developed with the real-device trace evidence; each patch records the change in its source comments and commit message |
| L4 host lifecycle parity | `0078-azahar-host-lifecycle-parity.patch` (`51fc50413af4fa9f1931ba510bd8bcb345010d24`, 2026-12-16; 736 lines, sha256 `e789d2ad0a5ac8ec40fb710a829ea1b481b9588859f913210639c9679d967f57`) | `uds.rs`, `uds_azahar/session.rs` | Begin emits one host-ready state event and Azahar state fields; 4-slot `node_info` and 429-byte full-slot beacon; host `GetStatus`/`GetNodeInformation`/`SetApplicationData`/pre-guest initial 176(c1); `SetApplicationData` applies immediately; EAPoL exposes node2/NodeMap/event and the host sends c2; the guest's first 176 is native c2 and first 52 counter=2; removes the earlier deferred host-ready route; tests in `uds.rs` |
| L4 FRD command stubs | `0079-azahar-frd-unscramble-stub.patch` (`e02878cb34faa98630ff3a184f53317513fb9577`, 2026-12-16; 225 lines, sha256 `f43d5ddb6adffad0a367192649804f6032b609f1b1c97eadbb9a224a35b02add`) | `services/frd.rs`, `services/mod.rs` (tests), `services/uds.rs` (visibility) | Azahar-parity FRD stubs: `UnscrambleLocalFriendCode` (0x001C) plus `GetMyPresence` (0x0008), `GetFriendKeyList` (0x0011), `GetFriendAttributeFlags` (0x0015), `GetFriendProfile` (0x0017) and `GetLastResponseResult` (0x0023) return success with the zero-filled static buffers/zeros matching Azahar's `frd.cpp`; unimplemented FRD commands answer success instead of falling through to the offline NOT_CONNECTED path; trace lines for FRD stubs; tests in `services/mod.rs` |

The latest two patches (0078/0079) were merged on 2026-12-16. Their modification records:

- **0078 (`uds.rs`, `uds_azahar/session.rs`)**: Rust translation/adaptation of the Azahar
  NWM_UDS host lifecycle, connection-status event, node-slot/beacon and application-data
  handshake semantics (`nwm_uds.cpp`, `uds_common.h`, `uds_connection.cpp`), replacing the
  project's earlier deferred-host-ready workaround. The patch source comments mark the changed
  blocks `0078 (P1a, Azahar parity)`; the commit and this file record the date and scope.
- **0079 (`frd.rs`, `services/mod.rs`, `uds.rs`)**: Rust reimplementation of Azahar's FRD
  static-buffer and unknown-command success stubs. The command IDs, static-buffer sizes and
  zero-filled success semantics follow Azahar's `src/core/hle/service/frd/frd.cpp` and the
  `frd_u.cpp` command table (upstream Copyright 2014 / 2015-2024 Citra Emulator Project /
  Azahar Emulator Project, GPLv2-or-later; used under GPL-3.0-or-later). The patch comments cite
  `frd.cpp` and mark the changed blocks `0079 (P1b, Azahar parity)`; `frd.rs` is a Zakuro
  (MIT) service file modified by this GPL-3.0-or-later patch, and the distributed runtime is
  GPL-3.0-or-later. The modifications are a Rust adaptation of the stub semantics, not a
  verbatim copy of the C++ source.

Record scope: this file records the Azahar/Citra-derived layers through patch 0079
(2026-12-16). NWM_UDS/FRD layered porting continues along the 0.6.1 development line
(patches 0080 onward; L4 host/guest command and application-layer parity, see the commit
history and ios/zakuro-ios/patches/GROUPS.md); the corresponding patch entries, attribution and
build-instruction fields are appended here as those layers land.

Modifications for 3ds2apple, as recorded in each source header, patch comment and this file:

- C++ to Rust translation of the upstream logic, preserving the upstream byte layouts, constants and state-machine semantics;
- our own room `Link` transport carries `WifiPacket` frames, replacing Citra's network room; the Local Play room/Bonjour layer remains our independent code;
- host/guest lifecycle, node-map/beacon/application-data ordering and FRD command stubs implemented to match Azahar's semantics (patches 0029–0079);
- small test helpers and diagnostics added; CCMP stays in our own `uds_ccmp` module for L3;
- no Azahar/Citra icons, assets, UI or front-end code are used, and no Azahar/Citra source is vendored: the translated/modified code is maintained here.

Every ported file keeps the upstream copyright notice (`Copyright 2014-2026 Citra Emulator
Project / Azahar Emulator Project`; `Copyright 2017-2024 Citra Emulator Project / Azahar
Emulator Project` where the upstream file says so), the upstream file reference, the
`SPDX-License-Identifier: GPL-3.0-or-later` tag and a dated modification notice (for example
`Modifications for 3ds2apple (2026-12-14): ...`). The 0078/0079 changes are recorded in their
patch source comments and in this file (2026-12-16). The full GPLv3 text is in [`LICENSE`](LICENSE).

### 2.3 Previous 'GPL read-only' statements

Before 2026-12-14, project documentation said that GPL projects (Azahar, Citra) were read only
and that no GPL code or text was copied. That was true of the independent implementation at the
time. It is superseded by the project's 2026-12-14 decision: from 0.6.1 the NWM_UDS layer is
translated/ported from Azahar/Citra under GPL-3.0-or-later with the attribution and modification
records in this file (extended with the 0078/0079 host-lifecycle and FRD command-stub changes on
2026-12-16), and 3ds2apple itself is GPL-3.0-or-later. Older statements remain in git
history and in 0.6.0 and earlier release assets; do not apply them to 0.6.1 and later.

## 3. Corresponding source and build instructions (GPLv3)

For every release from 0.6.1 on:

- **Corresponding source**: the complete source of the published binaries is this public
  repository, https://github.com/HFYKratos/3ds2apple, at the git tag matching the release, plus
  the GitHub-generated source archive of that tag. The Azahar/Citra-derived local-wireless and
  related service code (patches 0025–0079) is tracked in the repository like all other source,
  and the upstream commit, ported/modified files and modifications are recorded in section 2.
- **Build instructions** (no credentials or private components are required):
  - `CONTRIBUTING.md` (development and release rules), `scripts/README.md` and the launcher
    READMEs (`launcher/windows`, `launcher/macos`, `launcher/linux`) for building the launchers and
    the release packages;
  - `ios/app/README.md` for the iOS app. The runtime is built by `scripts/build-zakuro-ios.sh` (or
    `scripts/build-linked-ios-lib.sh`), which fetches pinned Zakuro `14e5786` and applies
    `ios/zakuro-ios/patches/*.patch` in order through `scripts/lib/zakuro-patches.sh`;
    `ios/zakuro-ios/patches/GROUPS.md` lists all 79 groups (0025–0079 are the Azahar/Citra-derived
    layers and parity fixes) and their T1 tree hashes; release builds set
    `ZAKURO_STRICT_PATCHES=1` so a patch failure is fatal;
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
| Azahar Emulator / Citra Emulator Project (NWM_UDS) | GPL-3.0-or-later | Translated/ported since 0.6.1 (patches 0025–0079, including 0078 host lifecycle/FRD stubs); attribution and modifications in section 2 |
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
  that it was modified and the date; the 0078/0079 changes record their upstream references and
  modifications in the patch source comments and in section 2 of this file (2026-12-16); this file
  records the modification classes.
- **No added restrictions (§7)**: no EULA, DRM, anti-circumvention or other restrictions are added.
- **Trademarks**: 3ds2apple is not affiliated with, endorsed by or sponsored by Nintendo; no
  Nintendo ROMs, keys, BIOS, system files, fonts or game assets are distributed.
- **Third-party licences preserved**: all existing third-party licence texts and source links
  remain in `THIRD_PARTY.md`, `licenses/` and the release packages.

## 7. Questions

Open an issue or discussion at https://github.com/HFYKratos/3ds2apple. This document is a
compliance record, not legal advice; the licence texts govern.
