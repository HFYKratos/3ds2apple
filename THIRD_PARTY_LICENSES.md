# Third-party licences and GPL-3.0-or-later compliance

> Last updated: 2026-12-16 (3ds2apple 0.6.1 development line; 17-group stack, 0015 FRD/L4-1, 0016 L4-2a and 0017 L4-2b modification records).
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
| Citra Emulator Project | https://github.com/citra-emu/citra | Azahar is a Citra fork; the ported files carry the Citra Emulator Project copyright. Some upstream files used by group 0015 (the former 0079/0080 FRD/L4-1 layers: `frd.cpp`, `frd_u.cpp`) are licensed GPLv2-or-later and are used here under GPL-3.0-or-later | GPL-3.0-or-later |

The Azahar Emulator's `LICENSE.txt` is the GNU GPL v3 text followed by a table of icon-asset
credits. 3ds2apple copies no Azahar/Citra icons, images, fonts, UI or front-end code, so that
asset-credit table does not apply; the GPL-3.0-or-later licence does, and our root `LICENSE` is
the same GNU GPL v3 text.

Upstream files from which our code has been translated/ported (as of group 0017 / L4-2b in this
repository):

- `src/core/hle/service/nwm/uds_beacon.{h,cpp}` — beacon frame/tag layout, NetworkInfo SHA-1 tag, encrypted data tags (MD5 + AES-CTR), `DecryptBeaconData` helpers, BeaconData CTR (group 0016);
- `src/core/hle/service/nwm/uds_data.{h,cpp}` — LLC header, `SecureDataHeader`, EAPoL Start/Logoff/NodeInfo frame layouts (EAPoL NodeInfo node id at 0x20 and Logoff slot table in group 0016);
- `src/core/hle/service/nwm/nwm_uds.{h,cpp}` and `uds_common.h` — `NetworkInfo`, `NodeInfo`, `ConnectionStatus`, `NodeMap`, `ConnectionType`/`NetworkStatus` layouts, the session/command logic translated over `WifiPacket` (L2a/L2b), host lifecycle, connection-status events, node-slot table, application-data and host/guest handshake timing (group 0014, formerly 0078), L4-1 command semantics (group 0015, formerly 0080), L4-2a Auth/EAPoL/Logoff/beacon timing and scan handling (group 0016), and L4-2b mapped-buffer/event (0x000F), application-data (0x0010 without 0x88B6), Destroy node_info and scan reply semantics (group 0017);
- `src/core/hle/service/nwm/uds_connection.{h,cpp}` — authentication/EAPoL/NodeMap session state (L2a) and the Auth/Assoc/EAPoL/NodeMap handshake shapes (group 0016);
- `src/core/hle/service/frd/frd.cpp` and `frd_u.cpp` — FRD command table and static-buffer/zero-stub semantics used by group 0015 (formerly patch 0079): `UnscrambleLocalFriendCode` (0x001C), `GetMyPresence` (0x0008), `GetFriendKeyList` (0x0011), `GetFriendAttributeFlags` (0x0015), `GetFriendProfile` (0x0017), `GetLastResponseResult` (0x0023), the full FRD login state/table (500 ms Login event/FrdState/values), and the "unimplemented command = success" behaviour. These upstream files are Copyright 2014 / 2015-2024 Citra Emulator Project / Azahar Emulator Project and are licensed GPLv2-or-later; they are used here under GPL-3.0-or-later;
- `src/network/room_member.h` — `Network::WifiPacket` framing semantics.

The golden fixtures under `crates/zakuro-core/src/services/uds_azahar/testdata/` for group 0016
were extracted from the Azahar 2127.1.1 pcap evidence (`verification-0.6.1/azahar-compare/` and
`azahar-l4-2/golden-fixtures/`); they contain only protocol bytes and test nicknames, no game
data.

### 2.2 Our translation and modifications

The port lives in the Rust module `crates/zakuro-core/src/services/uds_azahar/` (`mod.rs`,
`wire.rs`, `identity.rs`, `beacon.rs`, `data.rs`, `transport.rs` from L1; `connection.rs` and
`session.rs` from L2a; `secure.rs` from L3), registered from
`crates/zakuro-core/src/services/mod.rs`, plus modifications in
`crates/zakuro-core/src/services/uds.rs` and `crates/zakuro-core/src/services/frd.rs`. It is
maintained as the ordered **17-group** Zakuro patch stack
`ios/zakuro-ios/patches/0001-…-0017` (`ios/zakuro-ios/patches/GROUPS.md` lists every group, its
files/functions and T1 tree hash). On 2026-12-16 the former 80-group sequence was consolidated
into 15 groups: 0001–0009 are the original functional groups (unchanged, same sha256 as before);
0010–0015 merge the former 0010–0080 (71 incremental patches) by contiguous net diff into six
functional groups, with dead experimental code removed from the final tree (T1_15
`11921f37368d88614c86a2fea767b8f13c34c3b3`); 0016 (L4-2a) and 0017 (L4-2b) are new, bringing the stack to 17 groups. The former 80-group patches and
boundary trees remain only in git history (main `c1fbe44`) and the old round evidence.

The Azahar/Citra-derived layers are groups **0012–0017** (the former 0025–0080 layers):

| Group patch | Former patches / commits | Files | Content |
|---|---|---|---|
| `0012-azahar-l1-l3.patch` (2,661 lines, sha256 `1c77cf27636c163b253d597fc262f57295f40353a23db3095e410661311fb9e8`; T1 N28 `e79f00638102369d58f03adb2677bc5ffff1e914`) | old 0025–0028 (`e7b948a2ae247453292cad8f9c0e6ddc1aa7082f`, `afb59530197542e95aab4d601a30645a660633d3`, `70c0859d7324648736525b8be0a3a9fedf13e7fe`, `353a1a1d6d12e6717703f4c7e8f086cdbc2afabb`, 2026-12-14) | `uds_azahar/{mod,wire,identity,beacon,data,transport,connection,session,secure}.rs`, `uds.rs`, `services/mod.rs` | L1 wire/beacon/identity + `DecryptBeaconData`; L2a session/auth/assoc/EAPoL/NodeMap; L2b nwm::UDS routing; L3 SecureData/CCMP/AAD/sequence + SendTo/Pull/Bind data plane; dead cleanup: removed the unused `Session.received_beacons` duplicate queue |
| `0013-azahar-readiness-route.patch` (997 lines, sha256 `88feefd14c313cd23306cc4e049bc23c2fa12da4c681e8ef4b8e8e03bfaa9bf7`; T1 N68 `565dd70a31a1b33b526bc0b88f427892ad4dba30`) | old 0029–0068 | `uds.rs`, `uds_azahar/{session,data,beacon,transport}.rs` | Azahar readiness/placeholder/routing iterations (net of the 40 former patches: host/guest ready, appdata barrier, early-auth replay/identity, guest node2/peer, guest-network writeback, pre-set beacon, first-52/node2 experiments); dead cleanup: removed the disabled `GUEST_FIELD_NORMALIZATION_ENABLED` branch |
| `0014-azahar-clean-route-p1a.patch` (1,497 lines, sha256 `c9d9fc57f359b77816bd220e5917b6a617ba6322c34ed322f6eb172d7a4b81e8`; T1 N78 `c58265a3ac4201224e32b8bf66fa3066a58220f7`) | old 0069–0078, including `51fc50413af4fa9f1931ba510bd8bcb345010d24` (former 0078 host lifecycle parity, 736 lines, sha256 `e789d2ad0a5ac8ec40fb710a829ea1b481b9588859f913210639c9679d967f57`) | `uds.rs`, `uds_azahar/session.rs` | Clean host/guest handshake route + P1a: host 40/112 burst, pre-guest initial 176 c1, 429-byte beacon, EAPoL→c2, guest native c2/52(c2)→40/268, node2 handling, host lifecycle/state-event parity and native guest handling |
| `0015-frd-l4-1.patch` (2,127 lines, sha256 `2df3b3b676a62895851fd48d7d8898ecb5206a0883ad5b606a14e50bbfef0b9a`; T1_15 `11921f37368d88614c86a2fea767b8f13c34c3b3`) | old 0079–0080: `e02878cb34faa98630ff3a184f53317513fb9577` (former 0079 FRD stubs, 225 lines, sha256 `f43d5ddb6adffad0a367192649804f6032b609f1b1c97eadbb9a224a35b02add`), `541a6ac1b61dadb8300155b288cec3766870243b` (former 0080 L4-1, 2026-12-16), plus consolidation cleanup | `uds.rs`, `uds_azahar/{session,data,beacon,secure}.rs`, `services/frd.rs`, `services/mod.rs` (tests), `services/uds.rs` (visibility) | FRD command stubs: `UnscrambleLocalFriendCode` (0x001C), `GetMyPresence` (0x0008), `GetFriendKeyList` (0x0011), `GetFriendAttributeFlags` (0x0015), `GetFriendProfile` (0x0017), `GetLastResponseResult` (0x0023) return success with Azahar's zero-filled buffers; unimplemented FRD commands answer success; full FRD login state/table (500 ms Login event/FrdState/values) and nwm::SOC unknown-command success; L4-1 command semantics (0x0002/3/4/5/7/9/C/D/F/13/1A, bind events, table-external/unknown commands); dead cleanup: removed `UdsState.passphrase` and unused `LinkPhase` variants |
| `0016-azahar-l4-2a-wire.patch` (795 lines, sha256 `14cdfed0cf919900d7973a201aecc7c720d7d74f24b85c6aa005bf2cabef9fd0`; T1_16 `cf16c743ffad45fad83641335a3022e2287d2b98`) | new (L4-2a, 2026-12-16; main `5f55f61`) | `uds.rs`, `uds_azahar/{session,data,beacon}.rs`, `uds_beacon_crypto.rs`, 9 deterministic `testdata/` fixtures | Golden-pcap wire alignment: Auth 6B (no 40B NodeInfo), EAPoL NodeInfo node id at 0x20, Logoff client_mac=0 with the full slot table, BeaconData bitmask=0 + CTR `u32_le`, first beacon scheduled at Begin+102.4 ms (`SetApplicationData` no longer immediate), removal of node2 normalization/self-node injection (0058/0062/0064), Auth retransmit/full-room ordering, spectator NodeIDSpec=0, 0x0011 size=0 shape, scan trace fields; byte-exact fixtures for Auth/Assoc/EAPoL Start/Logoff/NodeMap/BeaconData and the full 429-byte beacon |
| `0017-azahar-l4-2b-state-lifecycle.patch` (332 lines, sha256 `80ae1797e299a1ebd559b1315a3c1c87209b9cf818340367f6823be86845ddfb`; T1_17 `8e20c4b329735b16893129c81252d9ac134d5795`) | new (L4-2b, 2026-12-16; main `f369477`) | `uds.rs` (+138/−33) | L4-2b state convergence and lifecycle/scan reply: removed the duplicate `UdsState.node_map` cache (`node_map()` now derives from `peers`); 0x000F mapped-buffer/event reply (normal=1, translate=2; the event does not signal); 0x0010 no longer triggers 0x88B6 (updates app-data only, carried by the next beacon); Destroy keeps `node_info`; scan reply shape; 0073–0077 timing fallbacks retained for L4-3 |

The foundation groups `0010-uds-protocol-foundation.patch` (2,070 lines, sha256
`c40ce1158653ee6b72a8ce4a72a8765e17824be4bf019edcb8ff44ecc4af9970`; former 0010–0017; T1 S17
`2f16dc1ba1e5e01ee46abbb22b01003072ad1b5f`) and `0011-uds-auth-identity-services.patch` (894
lines, sha256 `25aeaacdefe7cbabcc9b43f0d86bfbed4c6499bd94b8ab40db83a7ace290e3dc`; former
0018–0024; T1 S24 `76f48352d018494dadc83cffc77be720bccb288e`) are the project's own UDS
protocol/authentication/identity code consolidated in the same net-diff merge; 0001–0009 are the
original functional groups and are unchanged. The Local Play room capacity limit (8 including
the host), the redesigned Local Play settings page and its accessibility fixes are the
project's own app/room code in main (`f407cb9`, `144429c`, `50b4a17`, `68281eb`), not Azahar/Citra
patch layers.

Commits and builds: group 0015 was merged in main `906d211` (2026-12-16), its round tooling
adaptation in `f091fef`, and round 0015 built the IPA
`f96110c78f72be34eab5feee692af657e4b6730f6b663c001f82432d218e26f3` (190,355,427 B); the 0015-ui2
(UI-v2 + room capacity 8) build, based on `50b4a17`, is
`e3228d1f30f47260bdcadff6f9d9044196d12a529a2ec72e2e24ce1f3e976e8a` (190,365,498 B); group 0016
was merged in main `5f55f61` (2026-12-16; round 0016 expect later merged in main `2e76c72`; round 0016 built the IPA `9708dcb0059698395e12b98744f89cafca7c301e2840c568c6e7252f473c7e3f`, 190,367,363 B) and group 0017 in main `f369477` (2026-12-16; UDS 58/58, golden 4/4, full 237+1), with the round 0017 build and the W1a/W1b two-device regression pending at the time of
writing. Group 0015–0017's modification records:

- **0015 (`uds.rs`, `uds_azahar`, `frd.rs`, `services/mod.rs`, `services/uds.rs`)**: Rust
  adaptation of Azahar's NWM_UDS command/FRD semantics and FRD login table (`nwm_uds.cpp`,
  `frd.cpp`, `frd_u.cpp`; upstream Copyright 2014 / 2015-2024 Citra Emulator Project / Azahar
  Emulator Project; FRD files GPLv2-or-later used under GPL-3.0-or-later), plus the project's
  own consolidation/dead-code cleanup. The patch comments mark the changed blocks and cite the
  upstream files; the former-patch commits (`e02878c`, `541a6ac`) and this file record the date
  and scope.
- **0016 (`uds.rs`, `uds_azahar/*`, `uds_beacon_crypto.rs`, `testdata/`)**: Rust adaptation of
  Azahar's 802.11/UDS wire shapes, beacon encryption CTR, EAPoL/Auth/Logoff/NodeMap framing and
  beacon scheduling from `nwm_uds.cpp`/`uds_data.cpp`/`uds_beacon.cpp`/`uds_connection.cpp`; the
  golden fixtures are derived from the Azahar 2127.1.1 pcap evidence
  (`verification-0.6.1/azahar-compare/`, `azahar-l4-2/golden-fixtures/`) and the committed
  `testdata/` contains only protocol bytes and test nicknames, no game data.
- **0017 (`uds.rs`)**: Rust adaptation of Azahar's 0x000F mapped-buffer/event reply, 0x0010 application-data update without an immediate 0x88B6 writeback, Destroy node-info retention and scan reply shape from `nwm_uds.cpp`/`uds_data.cpp`/`uds_beacon.cpp` (upstream references recorded in the patch comments), plus the project's own state convergence (`UdsState.node_map` duplicate cache removed). The remaining timing fallbacks (0073–0077, 0069a 40/112, 0035, 0039–0042) and the data plane/CCMP/Deauth cleanup are reserved for L4-3; no game data is included.

Record scope: this file records the Azahar/Citra-derived layers through **group 0017 (L4-2b,
2026-12-16)**. L4-3 (group 0018 onward — data plane/CCMP/Deauth and cleanup of the remaining
READY/fallback and 0x88B6 timing paths) and later layers continue along the
0.6.1 development line; the corresponding patch entries, attribution and build-instruction
fields are appended here as those layers land.

Modifications for 3ds2apple, as recorded in each source header, patch comment and this file:

- C++ to Rust translation of the upstream logic, preserving the upstream byte layouts, constants and state-machine semantics;
- our own room `Link` transport and Local Play room/Bonjour layer carry `WifiPacket` frames, replacing Citra's network room;
- host/guest lifecycle, node-map/beacon/application-data ordering, FRD command stubs and L4 command/wire semantics implemented to match Azahar's semantics (groups 0012–0017; formerly patches 0025–0080);
- the Local Play room capacity limit (8 including the host), the Local Play settings UI redesign and its accessibility fixes are the project's own code (main commits `f407cb9`, `144429c`, `50b4a17`, `68281eb`), not Azahar/Citra-derived;
- small test helpers and diagnostics added; CCMP stays in our own `uds_ccmp` module for L3;
- no Azahar/Citra icons, assets, UI or front-end code are used, and no Azahar/Citra source is vendored: the translated/modified code is maintained here.

Every ported file keeps the upstream copyright notice (`Copyright 2014-2026 Citra Emulator
Project / Azahar Emulator Project`; `Copyright 2017-2024 Citra Emulator Project / Azahar
Emulator Project` where the upstream file says so), the upstream file reference, the
`SPDX-License-Identifier: GPL-3.0-or-later` tag and a dated modification notice (for example
`Modifications for 3ds2apple (2026-12-14): ...`). The former 0078/0079/0080 changes and the
0015–0017 consolidation/L4-2a/L4-2b steps are recorded in their patch source comments and in this file
(2026-12-16). The full GPLv3 text is in [`LICENSE`](LICENSE).

### 2.3 Previous 'GPL read-only' statements

Before 2026-12-14, project documentation said that GPL projects (Azahar, Citra) were read only
and that no GPL code or text was copied. That was true of the independent implementation at the
time. It is superseded by the project's 2026-12-14 decision: from 0.6.1 the NWM_UDS layer is
translated/ported from Azahar/Citra under GPL-3.0-or-later with the attribution and modification
records in this file (extended through the 17-group stack, 0015 FRD/L4-1, 0016 L4-2a and 0017 L4-2b
on 2026-12-16), and 3ds2apple itself is GPL-3.0-or-later. Older statements remain in git
history and in 0.6.0 and earlier release assets; do not apply them to 0.6.1 and later.

## 3. Corresponding source and build instructions (GPLv3)

For every release from 0.6.1 on:

- **Corresponding source**: the complete source of the published binaries is this public
  repository, https://github.com/HFYKratos/3ds2apple, at the git tag matching the release, plus
  the GitHub-generated source archive of that tag. The Azahar/Citra-derived local-wireless and
  related service code (groups 0012–0017 of the 17-group patch stack; formerly 0025–0080) is tracked in the repository like all other source,
  and the upstream commit, ported/modified files and modifications are recorded in section 2.
- **Build instructions** (no credentials or private components are required):
  - `CONTRIBUTING.md` (development and release rules), `scripts/README.md` and the launcher
    READMEs (`launcher/windows`, `launcher/macos`, `launcher/linux`) for building the launchers and
    the release packages;
  - `ios/app/README.md` for the iOS app. The runtime is built by `scripts/build-zakuro-ios.sh` (or
    `scripts/build-linked-ios-lib.sh`), which fetches pinned Zakuro `14e5786` and applies
    `ios/zakuro-ios/patches/*.patch` in order through `scripts/lib/zakuro-patches.sh`;
    `ios/zakuro-ios/patches/GROUPS.md` lists all 17 groups (0001–0017; 0012–0017 are the Azahar/Citra-derived
    layers and parity fixes, the former 0025–0080) and their T1 tree hashes; release builds set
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
| Azahar Emulator / Citra Emulator Project (NWM_UDS) | GPL-3.0-or-later | Translated/ported since 0.6.1 (groups 0012–0017 of the 17-group stack, the former 0025–0080 layers, including host lifecycle, FRD stubs, L4-1, L4-2a and L4-2b); attribution and modifications in section 2 |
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
  that it was modified and the date; each layer (including the former 0078/0079/0080 and the
  0015–0017 L4-1/L4-2a/L4-2b steps) records its upstream references and modifications in the patch
  source comments and in section 2 of this file (2026-12-16); this file records the modification
  classes.
- **No added restrictions (§7)**: no EULA, DRM, anti-circumvention or other restrictions are added.
- **Trademarks**: 3ds2apple is not affiliated with, endorsed by or sponsored by Nintendo; no
  Nintendo ROMs, keys, BIOS, system files, fonts or game assets are distributed.
- **Third-party licences preserved**: all existing third-party licence texts and source links
  remain in `THIRD_PARTY.md`, `licenses/` and the release packages.

## 7. Questions

Open an issue or discussion at https://github.com/HFYKratos/3ds2apple. This document is a
compliance record, not legal advice; the licence texts govern.
