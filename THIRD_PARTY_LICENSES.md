# Third-party licences and GPL-3.0-or-later compliance

> Last updated: 2026-12-21 (3ds2apple 0.6.3: 13-patch stack with 0012 C1 local guest
> writeback and 0013 GPU skin filters + Azahar Hybrid/global-Swap geometry; Azahar
> screen-layout alignment; 0012/0013 hashes, T1 trees and modification records. The
> 0.6.1/0.6.2 records below are retained.)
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

Upstream files from which our code has been translated/ported (as of the 12-group stack / L4-4 in this
repository):

- `src/core/hle/service/nwm/uds_beacon.{h,cpp}` — beacon frame/tag layout, NetworkInfo SHA-1 tag, encrypted data tags (MD5 + AES-CTR), `DecryptBeaconData` helpers, BeaconData CTR (group 0012, formerly 0016);
- `src/core/hle/service/nwm/uds_data.{h,cpp}` — LLC header, `SecureDataHeader`, EAPoL Start/Logoff/NodeInfo frame layouts (EAPoL NodeInfo node id at 0x20 and Logoff slot table, formerly 0016), plaintext data payload layout (`generate_data_payload`, seq=0) and Bind/PullPacket raw-frame handling (L4-3, formerly temp 0019);
- `src/core/hle/service/nwm/nwm_uds.{h,cpp}` and `uds_common.h` — `NetworkInfo`, `NodeInfo`, `ConnectionStatus`, `NodeMap`, `ConnectionType`/`NetworkStatus` layouts, the session/command logic translated over `WifiPacket` (L2a/L2b), host lifecycle, connection-status events, node-slot table, application-data and host/guest handshake timing (P1a, formerly 0078), L4-1 command semantics (formerly 0080), L4-2a Auth/EAPoL/Logoff/beacon timing and scan handling (formerly 0016), L4-2b mapped-buffer/event (0x000F), application-data (0x0010 without 0x88B6), Destroy node_info and scan reply semantics (formerly 0017), L4-2c early guest sync (formerly 0018), L4-3 Eject/Deauth/Disconnect/Destroy, reconnect and data-plane routing (formerly temp 0019; all in group 0012), and C1 local guest writeback of the post-EAPoL network data into the guest's saved ConnectNetwork2 buffer at join and reconnect (0.6.3, group 0012);
- `src/core/hle/service/nwm/uds_connection.{h,cpp}` — authentication/EAPoL/NodeMap session state (L2a) and the Auth/Assoc/EAPoL/NodeMap handshake shapes (group 0012);
- `src/core/hle/service/frd/frd.cpp` and `frd_u.cpp` — FRD command table and static-buffer/zero-stub semantics (group 0012, formerly 0015 / patch 0079): `UnscrambleLocalFriendCode` (0x001C), `GetMyPresence` (0x0008), `GetFriendKeyList` (0x0011), `GetFriendAttributeFlags` (0x0015), `GetFriendProfile` (0x0017), `GetLastResponseResult` (0x0023), plus the unimplemented-command success behaviour;
- `src/network/room_member.h` — `Network::WifiPacket` framing semantics.

The golden fixtures under `crates/zakuro-core/src/services/uds_azahar/testdata/` for the L4-2a
frames were extracted from the Azahar 2127.1.1 pcap evidence (`verification-0.6.1/azahar-compare/`
and `azahar-l4-2/golden-fixtures/`); they contain only protocol bytes and test nicknames, no game
data; L4-3 adds a plaintext data-frame fixture.

### 2.2 Our translation and modifications

The port lives in the Rust module `crates/zakuro-core/src/services/uds_azahar/` (`mod.rs`,
`wire.rs`, `identity.rs`, `beacon.rs`, `data.rs`, `transport.rs` from L1; `connection.rs` and
`session.rs` from L2a; `secure.rs` from L3), registered from
`crates/zakuro-core/src/services/mod.rs`, plus modifications in
`crates/zakuro-core/src/services/uds.rs` and `crates/zakuro-core/src/services/frd.rs`. It is
maintained in the ordered **13-patch** Zakuro patch stack
`ios/zakuro-ios/patches/0001-…-0013` (`0001–0012` are the 12-group local-wireless stack;
`0013-hybrid-sidebar-swap.patch` is the presenter new-feature patch — Hybrid sidebar swap
since 0.6.2, plus GPU skin filters and Azahar's swapped Hybrid/global-Swap geometry since
0.6.3; `ios/zakuro-ios/patches/GROUPS.md` lists every patch, its files/functions and T1 tree
hash). On 2026-12-17 the online patches were consolidated (task-65)
from the interim 18-group form into 12 groups (main `4844ade`): 0001–0009 are unchanged;
`0010-uds-protocol.patch` (2,070 lines, sha256 `c40ce1158653ee6b72a8ce4a72a8765e17824be4bf019edcb8ff44ecc4af9970`; the former 0010–0017; tree `2f16dc1ba1e5e01ee46abbb22b01003072ad1b5f`);
`0011-uds-auth-identity-services.patch` (894 lines, sha256 `25aeaacdefe7cbabcc9b43f0d86bfbed4c6499bd94b8ab40db83a7ace290e3dc`; the former 0018–0024; tree `76f48352d018494dadc83cffc77be720bccb288e`); and
`0012-azahar-localplay.patch` (6,596 lines, sha256 `fdbf3a527e77bd5510f65e2777f13e9e4e3d17525075bcf4286ee7d12d15f88c`; the former 0025–0080 plus L4-2a (former 0016), L4-2b (0017), L4-2c (0018), L4-3 (temporary 0019) and L4-4 (2026-12-17 iteration inside 0012; no new patch); round 0012 baseline tree T1_12 `1f0e545d3b458c846b2c2cdcac307ef6e93b3c94` == temporary T1_19; L4-4 final tree T1_12 `964dfb1d97a8c15062a6e39036d4e7fd111512bb`; the pre-L4-4 5,783-line `fe2d6709e485351469ec27a8aa60e50b55a1ac1762a26a74a500c08035b7f361` 0012 stays as the round 0012 baseline/rollback evidence). Validation on the L4-4 final tree: strict 12 applied / 0 failed, roundtrip reverse→clean base and forward→T1_12, UDS 66/66, Azahar 26/26, golden 5/5, room 2/2, full 246 pass + 1 existing loader, cargo check 0; markers remain new 27 / retained 17 / gone 71 / literals 1 (`azahar-l4-4/markers-l4-4.json`, `azahar-patch-consolidation-2/markers-0012.json`). L4-4 carries two product fixes (both in `uds_azahar/session.rs`): (a) simultaneous-join Logoff targeting — NodeMap stays broadcast, while the EAPoL Logoff is sent to the new guest and each connected member (including connected spectators) but not to other guests still connecting, so a connecting guest no longer treats another guest's Logoff as its own (the golden Logoff frame bytes are unchanged); (b) full-room EAPoL half-open Auth cleanup — when Auth has been admitted to the map but EAPoL finds no slot, the half-open entry is removed so a retry after the timeout can reuse the lowest free slot. L4-4 also adds multi-node 3–16 / spectator / full-room / fuzz / long-run coverage (UDS mesh 4 and 8 players, 16-slot session/NodeMap/Logoff/795-byte beacon, spectator, 5 s timeout/room loss, Air/session fuzz, command boundaries, ~614 s offline long run; real two-device S1 is pending). The former 0013–0018 patch files were removed and remain only in git history (main `b04c6aa` and earlier; the old 80-group sequence remains in git history `c1fbe44` and old round evidence); no 0019 file was kept — the temporary `0019-azahar-l4-3-temp.patch` (2,514 lines, sha256 `949c21726d636b9d31ec49cc26f6a6f98e786db13d1c99e95aa84c8b637121b0`; T1_19 `1f0e545d…`) remains only as evidence under `azahar-l4-3/`, and 0013+ is reserved for future features. The stack was previously consolidated into 15 groups on 2026-12-16 (main `906d211`) and extended by 0016–0018 before the 2026-12-17 consolidation.

The Azahar/Citra-derived layer is group **0012** (the former 0025–0080 layers plus L4-1, L4-2a/b/c and L4-3). Among other things it carries: L1–L3 (wire/beacon/identity, session/auth/EAPoL/NodeMap, SecureData/CCMP); the readiness/route iterations; the clean handshake route and P1a host-lifecycle parity (former 0078); FRD command stubs (former 0079: 0x001C `UnscrambleLocalFriendCode` and the related zero-filled success/unknown-command stubs); L4-1 command/FRD semantics and cleanup (former 0080); L4-2a wire alignment and golden fixtures (former 0016); L4-2b state convergence, mapped scan, 0x0010 without 0x88B6 and Destroy node_info (former 0017); L4-2c early guest 0x88B6 sync before c2 (former 0018); and L4-3: Azahar plaintext SecureData (LLC + SecureDataHeader + payload, seq=0), one unique Bind per channel with a raw-frame queue, PullPacket parsing/error codes, 0x0014/0x0017 semantics, Eject/Deauth/Disconnect/Destroy and guest reconnect, and removal of the READY/0x88B5/0x88B6-replay/40-112-burst/pending-air/hold-rewrite-fallback timing paths. A minimal early 0x88B6 (host EAPoL guest-joined → c2) is retained as a documented deviation (`azahar-l4-3/FINDING-early-0x88b6.md`), and `secure.rs`/`uds_ccmp` are retained as a documented extension (offline tests only, not on the active wire). Groups 0010 and 0011 are the project's own UDS protocol/authentication/identity code, not Azahar/Citra-derived. The Local Play room capacity limit (8 including the host), the redesigned Local Play settings page, the Nearby capacity refresh, the auto-start peer-probe fix and their accessibility fixes are the project's own app/room code in main (`f407cb9`, `144429c`, `50b4a17`, `68281eb`, `a353dad`, `4c978c3`), not Azahar/Citra patch layers.

Commits and builds: group 0015 merged in main `906d211` (2026-12-16), round tooling `f091fef`, round 0015 IPA `f96110c78f72be34eab5feee692af657e4b6730f6b663c001f82432d218e26f3` (190,355,427 B); 0015-ui2 (UI-v2 + capacity 8) IPA `e3228d1f30f47260bdcadff6f9d9044196d12a529a2ec72e2e24ce1f3e976e8a` (190,365,498 B); 0016 merged in main `5f55f61`, round 0016 expect `2e76c72`, round 0016 IPA `9708dcb0059698395e12b98744f89cafca7c301e2840c568c6e7252f473c7e3f` (190,367,363 B); 0017 merged in main `f369477`, round 0017 expect `a587085`, round 0017 IPA `b1f6943dbf1bc4a876752668c696805fffa03a75edacb5f91e43c4d4b37259cf` (190,364,667 B), A-only G1 PASS 62.455 s and O-1 12/12 (qa); 0018 (L4-2c early guest sync, patch `0018-azahar-l4-2c-early-guest-sync.patch`, sha256 `abfa99e36a60dede31b09e951a9a83411110c270c3e0766a93d815de061e8bf6`, T1_18 `97a99c7d92cbe76f0c082df4c96c698953fd9ff6`) merged in main `caadc02`, rounds 0018 in `f8724fa`, round 0018 IPA `9498d0bbc9877d0d835927fb547f5ffae1841258f54bef687437c1e907e13d4d` (190,368,226 B), W1a PASS (G2 + trace 11/11) and W1b PASS (cross-evidence: A guest seed accepted by B host; B host early logs rotated); 0017 W1a had failed (c2 17 ms before READY-sync) and the 0016 fallback W1a passed, so 0018 is the W1 fix. 0018-ui (task-61 Nearby capacity refresh, main `a353dad`; rounds `b04c6aa`) IPA `aea92092004de0e4523b4a6b91960f8329411824e62674f8dbdb681f98d1917f` (190,379,406 B), Nearby 14/14 PASS and A-only G1 62.460 s PASS. The task-64 auto-start peer-probe fix is merged in main `4c978c3`, and L4-3 is consolidated in main `4844ade` (2026-12-17). Round 0012 (12-group, base 4c978c3) built the MHXX-only IPA e9abe6ddc438ceef39021db4b338a5c727ffcc1e18a5125761349394af31c81f (190,376,348 B; unsigned 8f3e55c5cd48ac05992940359c2d730f683d57bfeff4bc67f31e87a55e6e1644; strict 12/0/0; T1_12; LocalPlayTests 107 / SettingsModelTests 67; markers new 27 / retained 17 / gone 71 / literals 1), after the consolidation cut; rounds/0012 was merged in main e9e0044 (2026-12-17; launcher adaptation 4d00db8), and on 2026-12-17 the round 0012 W2 regression passed: A-only G1 62.496 s; join/hall 40 s with trace 13/13; Disconnect/Deauth/reconnect with node2 slot reuse; capacity 14/14; auto-start 9/9. W2 verified the L4-3 data plane, Deauth/leave/reconnect and the task-64 auto-start fix. L4-4 was merged in main `7d8825e` (2026-12-17; new T1_12 `964dfb1d97a8c15062a6e39036d4e7fd111512bb`), with the round 0012-l4-4 expect in main `372a74a`. Round 0012-l4-4 (base `7d8825e`) built the MHXX-only IPA `c1287d127c94b20c9f1b5b1edef530297bea2e832ec037c50423bc4a76e3db5d` (190,378,822 B; unsigned `c357af86111eeb418c3d35e90b930fb2976be023b26533dd27e1bcf09bfa356f`; lib `750325480d5feb96cae48054e64049fad85aa14cdb408dd49d9a05523c0efd55`; uds blob `472fb543…`; LocalPlayTests 107 / SettingsModelTests 67; strict 12/0/0; markers new 27 / retained 17 / gone 71 / literals 1). On 2026-12-17 the round 0012-l4-4 A-only G1 passed (host-alone 62.522 s; tx176=[1]; data_tx=1, secure_tx=0; no READY/pre-guest/Shutdown/Destroy/Unbind/48/Eject) and the 5-minute host-alone soak passed (300.869 s; 429-byte beacons only, ≈9.73/s; RSS stable; no Destroy/Eject/48 or UDS fallback; extdata unchanged). On 2026-12-17 the short two-device S1 passed with directed Logoff (host 691 directed=14 / broadcast=0; NodeMap broadcast 33=14; guest 672=5; early 291=1; first 52 counter=2; 40/112 and 40/268; 40 s hall; trace 13/13; no READY/36/Eject/rewrite), and S2 passed (guest Disconnect → Deauth → Shutdown; the host removal line was captured immediately; reconnect reused node2 with from_node=2 ×138 and no leak; both returned to the hall; extdata unchanged). L4-5 and the final release gate were pending at the time of writing. The round 0012 baseline IPA `e9abe6ddc438ceef39021db4b338a5c727ffcc1e18a5125761349394af31c81f` (T1 `1f0e545d…`) and 0018-ui `aea92092…` remain as rollback baselines. The capacity 2/8→8/8→ninth-person `refusedFull`→back-to-2/8 path and the Nearby full-row refresh were verified on 0018/0018-ui (`azahar-l4-2c/w1a-cap`, `nearby-fix`). Group 0015–0019's modification records (all now carried by group 0012):

- **P1a / FRD / L4-1 (former 0015; T1_15 `11921f37368d88614c86a2fea767b8f13c34c3b3`)**: Rust adaptation of Azahar's NWM_UDS command/FRD semantics and FRD login table (`nwm_uds.cpp`, `frd.cpp`, `frd_u.cpp`; FRD files GPLv2-or-later used under GPL-3.0-or-later), plus the project's own consolidation/dead-code cleanup; upstream references are recorded in the patch comments.
- **L4-2a (former 0016; T1_16 `cf16c743ffad45fad83641335a3022e2287d2b98`)**: Rust adaptation of Azahar's 802.11/UDS wire shapes, beacon encryption CTR, EAPoL/Auth/Logoff/NodeMap framing and beacon scheduling from `nwm_uds.cpp`/`uds_data.cpp`/`uds_beacon.cpp`/`uds_connection.cpp`.
- **L4-2b (former 0017; T1_17 `8e20c4b329735b16893129c81252d9ac134d5795`)**: Rust adaptation of Azahar's 0x000F mapped-buffer/event reply, 0x0010 application-data update without an immediate 0x88B6 writeback, Destroy node-info retention and scan reply shape, plus removal of the duplicate `UdsState.node_map` cache.
- **L4-2c (former 0018; T1_18 `97a99c7d92cbe76f0c082df4c96c698953fd9ff6`)**: early guest 0x88B6 sync between host EAPoL guest-joined and the c2 176, fixing the 0017 join-order race; evidence `azahar-l4-2c/`.
- **L4-3 (temporary 0019; T1_19 `1f0e545d3b458c846b2c2cdcac307ef6e93b3c94`)**: Rust adaptation of Azahar's plaintext data plane/relay, Bind/PullPacket (0x0014/0x0017), Eject/Deauth/Disconnect/Destroy and reconnect from `nwm_uds.cpp`/`uds_data.cpp`/`uds_connection.cpp`; removal of the old timing fallbacks; minimal early 0x88B6 retained; evidence `azahar-l4-3/`.
- **L4-4 (2026-12-17, inside 0012; T1_12 `964dfb1d…`; main `7d8825e`; round 0012-l4-4 expect `372a74a`)**: multi-node/spectator/full-room/fuzz/long-run coverage plus the two session.rs product fixes (simultaneous-join Logoff targeting and full-room half-open Auth cleanup); tests and marker audit recorded above; S1 directed Logoff and S2 reconnect verified on real devices; evidence `azahar-l4-4/`, round 0012-l4-4 build `build-mhxx-azahar-0012-l4-4/`.
- **12-group consolidation (task-65, main `4844ade`)**: regeneration of 0010/0011/0012 by functional boundary from the final cumulative tree; round 0012 baseline T1_12 == T1_19; L4-4 later updates T1_12 to `964dfb1d…`; evidence `azahar-patch-consolidation-2/`.
- **C1 local guest writeback (0.6.3, inside 0012, 2026-12-21; T1_12 `2d659b8c…`)**: in `finish_azahar_join` (`crates/zakuro-core/src/services/uds.rs`), after the EAPoL handshake and before the connection-completion reply, the guest writes the post-EAPoL network data (`total_nodes=2`, host MAC, member limit and the scan/join-time application data and attributes) back into the saved ConnectNetwork2 buffer (word 4) locally. This applies to `CLIENT` only; a spectator's buffer stays untouched. It replaces the removed host-pushed early 0x88B6 sync so that the guest buffer already holds the joined network when the game reads it, following Azahar's guest-side local handling of the network data on connect without a host early 0x88B6 frame. Removed: the host early 0x88B6 sync frame/trace, `host_network_sync_frame`, `last_host_appdata` and the guest 0x88B6 handler; `SetApplicationData` still only stores the application data for the next scheduled beacon (no 0x88B6 writeback). 0012 is now **7,627 lines**, sha256 `20f8a3f25c71768fcaf201c99b1ed4516482ed7793a8c38f1d9753feef66bd49`, tree T1_12 `2d659b8cdddcc3c7fadc979b9113bbb8d6c72b3d`; tests: UDS 40/40 (+4 new: no 0x88B6 on the join wire, legacy 0x88B6 ignored, spectator skips local writeback, delayed SetApplicationData keeps the scan application data), Azahar 28/28, golden 5/5, room 2/2, full core 252 pass + 1 existing loader (non-gating); strict 13/0/0; markers 32 new / 16 retained / 73 gone / 1 literal. The two-device local-wireless regressions (join/hall, both host roles, reconnect/Deauth) passed on real devices on 2026-12-20, and the A-side host-alone run passed. The 0.6.2 0012 (`9f9e7145…`, 7,473 lines, T1_12 `4fc4e012…`) and the 0.6.1 values remain as history/rollback.
- **0013 — GPU skin filters and Azahar Hybrid/global-Swap geometry (0.6.3, 2026-12-21; T1_13 `1b8c8718…`)**: the 0.6.2 `0013-hybrid-sidebar-swap.patch` (`6393364e…`, 212 lines, T1_13 `2d0de70c…`; 0.6.2 release `3249d99b…`) is extended to **2,664 lines**, sha256 `3d24e4c62669ee4945ebadf90cc67f588e342e88195fc89e5017a1f875ce930c`, tree T1_13 `1b8c8718965ede617534e6876d7e86a3252f9155` (including two SPIR-V shader binaries). It adds: (a) **GPU skin screen filters** — eight Core Image colour filters (`CIColorControls`, `CIExposureAdjust`, `CIGammaAdjust`, `CIHueAdjust`, `CIColorMatrix`, `CIColorInvert`, `CIColorClamp`, `CIColorPolynomial`) evaluated in the Vulkan presenter with original GLSL shaders, SPIR-V binaries, a CPU golden reference and a per-frame uniform buffer; unsupported filters are skipped with explicit warnings, an empty chain keeps the original pipeline bit-for-bit, and the readback path keeps the full Core Image chain. This is the project's own implementation of Apple's documented Core Image filter semantics and contains no Azahar/Citra code; (b) **Azahar's swapped Hybrid/global-Swap geometry** (see section 2.5) in the presenter layout/place functions (`crates/zakuro-gpu/src/backend/mod.rs`, `vulkan.rs`) and the overlay ABI (`ios/ZakuroBridge.h`, `ios/zakuro-ios/src/presenter.rs`, `zk_present_layout_size_swaps`, `zk_presenter_set_screen_filters`, `zk_presenter_filter_supported`). GPU backend 37/37, presenter overlay 23/23; strict 13/0/0; markers unchanged at 32/16/73/1. GPU filters (basic and unsupported filters, restore) and the Azahar Hybrid/global-Swap geometry and touch rules passed on real devices on 2026-12-20/21.

Record scope: this file records the Azahar/Citra-derived layers through **group 0012 (L4-4, the 2026-12-17 12-group consolidation and the 0.6.3 C1 local guest writeback) and the Azahar-derived screen-layout alignment / Hybrid-global-Swap geometry in 0013 and the Swift layout module (section 2.5, 0.6.3)**. Round 0012 (baseline) W2 passed on 2026-12-17 (A-only G1 62.496 s; join/hall 40 s; Disconnect/Deauth/reconnect with node2 slot reuse; capacity 14/14; auto-start 9/9), verifying the L4-3 data plane/Deauth/leave/reconnect and the task-64 auto-start fix. Round 0012-l4-4 A-only G1 passed (62.522 s), the 5-minute host-alone soak passed (300.869 s) and the short two-device S1 passed with directed Logoff (host 691 directed=14 / broadcast=0; NodeMap broadcast 33=14; guest 672=5; 40 s hall; trace 13/13); S2 passed (Disconnect → Deauth → Shutdown; host removal captured immediately; reconnect reused node2 with from_node=2 ×138, no leak; extdata unchanged). L4-5 and the final release gate were pending at the time of writing. Later changes and their records are appended here as they land.

Modifications for 3ds2apple, as recorded in each source header, patch comment and this file:

- C++ to Rust translation of the upstream logic, preserving the upstream byte layouts, constants and state-machine semantics;
- our own room `Link` transport and Local Play room/Bonjour layer carry `WifiPacket` frames, replacing Citra's network room;
- host/guest lifecycle, node-map/beacon/application-data ordering, FRD command stubs and L4 command/wire/lifecycle semantics implemented to match Azahar's semantics (group 0012, the former 0025–0080 plus L4-2/L4-3; groups 0010/0011 are the project's own UDS protocol/auth code);
- C1 local guest writeback (0.6.3, group 0012): the guest's post-EAPoL network data is written locally into its saved ConnectNetwork2 buffer, following Azahar's guest-side handling instead of a host-pushed early 0x88B6 frame; the host early 0x88B6 sync and its helpers are removed;
- Azahar screen-layout alignment and Hybrid/global-Swap geometry (0.6.3, section 2.5): an original Swift/Rust implementation of Azahar's public layout rules, defaults and swap arrangements (landscape centre / portrait top alignment, eight small-screen positions, Large Screen Proportion 1–5 default 2.25, swapped forms of Large/Single/Side by Side/Original/Portrait Default/Portrait Original/Hybrid, Hybrid sidebar swap, and the 497.78×240 swapped Hybrid box with its display-only repeated lower-screen slot);
- GPU skin screen filters (0.6.3, 0013) are the project's own implementation of Apple's documented Core Image filter semantics (eight colour filters, original GLSL/SPIR-V shaders and Vulkan pipelines, CPU golden reference); no Azahar/Citra code is involved;
- the Local Play room capacity limit (8 including the host), the Local Play settings UI redesign, the Nearby capacity refresh, the auto-start probe fix and their accessibility fixes are the project's own code (main commits `f407cb9`, `144429c`, `50b4a17`, `68281eb`, `a353dad`, `4c978c3`), not Azahar/Citra-derived;
- small test helpers and diagnostics added; `secure.rs`/`uds_ccmp` retained as a documented extension (offline tests only, not on the active wire);
- no Azahar/Citra icons, assets, UI or front-end code are used, and no Azahar/Citra source is vendored: the translated/modified code is maintained here.

Every ported file keeps the upstream copyright notice (`Copyright 2014-2026 Citra Emulator Project / Azahar Emulator Project`; `Copyright 2017-2024 Citra Emulator Project / Azahar Emulator Project` where the upstream file says so), the upstream file reference, the `SPDX-License-Identifier: GPL-3.0-or-later` tag and a dated modification notice (for example `Modifications for 3ds2apple (2026-12-14): ...`). The former 0078/0079/0080 changes and the 0015–0018, temporary 0019 and 12-group consolidation L4-1/L4-2a/L4-2b/L4-2c/L4-3 steps are recorded in their patch source comments and in this file (2026-12-16/17); the 0.6.3 C1 local guest writeback is recorded in the 0012 source comments (`uds.rs`, marked `C1 (0.6.3)`) and in this file. The 0.6.3 Azahar-derived layout work is an original implementation rather than a translated port: `ios/app/Sources/AzaharScreenLayoutGeometry.swift` carries `SPDX-License-Identifier: GPL-3.0-or-later` and the upstream files/revision in its header; the swapped Hybrid/global-Swap presenter geometry in 0013 is recorded in the patch comments and in section 2.5 of this file (2026-12-21). The full GPLv3 text is in [`LICENSE`](LICENSE).

### 2.3 Previous 'GPL read-only' statements

Before 2026-12-14, project documentation said that GPL projects (Azahar, Citra) were read only
and that no GPL code or text was copied. That was true of the independent implementation at the
time. It is superseded by the project's 2026-12-14 decision: from 0.6.1 the NWM_UDS layer is
translated/ported from Azahar/Citra under GPL-3.0-or-later with the attribution and modification
records in this file (extended through the 12-group consolidation, the former 0015–0019 groups, the
L4-2a/b/c + L4-3 + L4-4 work on 2026-12-16/17, and the 0.6.3 C1 local guest writeback, screen-layout alignment and Hybrid/global-Swap geometry on 2026-12-19/21), and 3ds2apple itself is GPL-3.0-or-later. Older statements remain in git
history and in 0.6.0 and earlier release assets; do not apply them to 0.6.1 and later.

### 2.4 Azahar Android touch-overlay default layout and button components (GPL-3.0-or-later, since 0.6.2)

| Upstream | Source | Revision | Licence |
|---|---|---|---|
| Azahar Emulator — Android N3DS touch overlay | https://github.com/azahar-emu/azahar (`src/android/app/src/main/java/org/citra/citra_emu/overlay/InputOverlay.kt`, `InputOverlayDrawableButton.kt`, `InputOverlayDrawableDpad.kt`, `InputOverlayDrawableJoystick.kt`, `src/android/app/src/main/res/values/integers.xml`) | `9103e90217ea1ca7252dd03e2cc73d366fe0c91f` (2026-12-11; includes PR #2468, merged 2026-08-27) | GPL-3.0-or-later |

Since 0.6.2 the default on-screen control layout is aligned with Azahar's
Android N3DS touch overlay. We use as reference data: the default enabled button
set (A/B/X/Y, L/R, Start/Select, D-pad, Circle Pad enabled; ZL/ZR, C-Stick, Home,
Swap, Turbo, Combo disabled) and the default per-mille positions/sizes from
`integers.xml`, including PR #2468's 20-per-mille upward shift of the portrait
A/B/X/Y buttons. The Swift implementation is
`ios/app/Sources/AzaharControlDefaults.swift` (SPDX GPL-3.0-or-later): it converts
the per-mille top-left entries into this project's normalised centre/size
`ControlPlacement` model at the reference content boxes (932×430 / 430×932),
derives the D-pad arms from Azahar's 0.22 cross, maps our app-only controls
(Settings to Azahar's HOME slot, Fast-forward to Turbo, Swap to Swap, and Quick
save/load to our own safe-area margin anchors) and keeps our 0.85 opacity. No
Azahar/Citra icons, PNG drawables, fonts, layouts or other UI assets are copied,
and no Azahar Kotlin/Java code is translated. Modifications for 3ds2apple
(2026-12-18): normalisation, the app-only mapping, quick margin anchors and the
one-time migration from the previous Delta-skin default.


**Button components (added in 0.6.2, 2026-12-18).** The vector on-screen
button components follow Azahar's Android overlay drawables and interaction
code at the same revision: `InputOverlayDrawableButton.kt`,
`InputOverlayDrawableDpad.kt`, `InputOverlayDrawableJoystick.kt` (plus
`InputOverlay.kt` / `integers.xml`). Measured reference values: L/R shoulder
pills of 2.04:1 visible aspect inside the 0.18 square slot; light circular
face/Start/Select buttons; one unified cross D-pad with 32.3% arm thickness,
square slot hit area, per-axis 0.5 dead zone and up to two adjacent directions;
analog-stick caps of 65% (main) and 77% (C-stick); reference fill `#EAEAEA`,
glyph `#1F1F1F` and pressed `#151515` (our 0.85 opacity and high-contrast
outlines retained). The app implementation is a new SwiftUI vector
reimplementation in `ios/app/Sources/AzaharControlVisuals.swift`,
`VirtualControlsView.swift`, `VirtualControlTouchMath.swift` and
`InGameControlEditOverlay.swift`; no Azahar PNG drawables, XML resources, fonts
or Kotlin/Java code are copied. The upstream GPL-3.0-or-later licence and
attribution apply; modifications for 3ds2apple (2026-12-18): vector geometry
and interaction reimplemented for our layout/hit-testing/accessibility. The
internal research montage is evidence only and is not packaged.

### 2.5 Azahar screen-layout alignment and Hybrid/global-Swap geometry (GPL-3.0-or-later, since 0.6.3)

| Upstream | Source | Revision | Licence |
|---|---|---|---|
| Azahar Emulator — screen layout, small-screen positions, proportion and swap rules | https://github.com/azahar-emu/azahar (`src/core/frontend/framebuffer_layout.cpp`; `src/android/app/src/main/java/org/citra/citra_emu/display/ScreenLayout.kt`; `src/android/app/src/main/java/org/citra/citra_emu/features/settings/model/IntSetting.kt`, `FloatSetting.kt`; `src/common/settings.h`, `src/common/default_ini.h`) | `9103e90217ea1ca7252dd03e2cc73d366fe0c91f` (2026-12-17) | GPL-3.0-or-later |

Since 0.6.3 the built-in screen-layout presets are aligned with Azahar's layout rules and
defaults. Reference data and formulas taken from the upstream files above:
`LargeFrameLayout` (the eight `SmallScreenPosition` placements — TopRight default=0,
MiddleRight, BottomRight, TopLeft, MiddleLeft, BottomLeft, Above, Below — the size split
`scale_factor`, and the fact that the global swap changes which screen is large: the
320×240 lower screen becomes large while the upper screen scales by 1/proportion),
`SingleFrameLayout` (single screen; swapped uses the lower screen's 320×240 4:3 slot),
`PortraitTopFullFrameLayout` (0.8 normal, 1.25 swapped), `PortraitOriginalFrameLayout`,
and `HybridScreenLayout` (1.8 normal, 2.25 swapped, with the additional lower-screen
slot); the `SmallScreenPosition` and `PortraitScreenLayout` value orders in
`ScreenLayout.kt`/`settings.h`; the Large Screen Proportion default 2.25 and range 1–5
in `FloatSetting.kt`/`default_ini.h`; and the landscape preset cycle order
(`[2, 1, 3, 4, 0, 5]` = Large, Single, Side by Side, Hybrid, Original, Custom).

Our implementation is original Swift and Rust, not copied or translated Azahar/Citra
code:

- `ios/app/Sources/AzaharScreenLayoutGeometry.swift` (SPDX `GPL-3.0-or-later`; new pure
  geometry: `largeArrangement`, `sideArrangement`, `originalArrangement`,
  `portraitTopFullWidthArrangement`, `portraitOriginalArrangement`, the corresponding
  placements, `slotSwapApplies`, `screenViewports`, `effectiveLayout`, the proportion
  clamp/step and the landscape cycle order).
- `ios/app/Sources/HybridSidebarSwap.swift`, `ScreenGeometry.swift`,
  `PresetScreenGeometry.swift`, `PreviewScreenViewports.swift`,
  `CustomScreenLayout.swift`, `GameView.swift`, `ContentView.swift`, `AppSettings.swift`,
  `SettingsPages.swift` and the per-game settings integrate those placements with the
  runtime, the readback fallback, the touch map and the Built-in preview; the 0.6.2
  Hybrid sidebar swap is kept and works orthogonally to the global Swap screens setting.
- `crates/zakuro-gpu/src/backend/mod.rs` (`layout_with_swaps`, `layout_size_with_swaps`,
  `place_with_swaps`, `HYBRID_SWAPPED_SCALE = 2.25`) and `ios/zakuro-ios/src/presenter.rs`
  / `ios/ZakuroBridge.h` implement Azahar's swapped Hybrid/global-Swap geometry: box
  497.78×240 (drawable 498×240; 240×498 rotated), centred; the left large 320×240 shows
  the lower screen; the right column is 177.78 wide with a 106.667-high upper slot
  (upper screen) and a 133.333-high lower slot that repeats the lower screen (display
  only); touch follows the left large screen's lower-screen content only; the sidebar
  swap still exchanges the two right-column slots and leaves the left large screen as
  the lower screen either way.

Modifications for 3ds2apple (2026-12-19/21): conversion of the upstream rules and
values into this project's normalised placement model and content-box fit; landscape
centre alignment and portrait top alignment; the Large Screen Proportion setting
(1–5, default 2.25, step 0.05, clamped; persisted per app and reset by Reset All); the
eight small-screen positions; a three-entry portrait cycle (Default, Original, Custom —
Azahar's `portraitValues` lists only Default and Custom, which reads as an upstream
oversight, so Original stays); the swapped forms of Large, Single, Side by Side,
Original, Portrait Default and Portrait Original; and the swapped Hybrid/global-Swap
geometry in the presenter. Custom layouts and skins are unchanged; the Hybrid sidebar
swap (0.6.2) is project-own and orthogonal. No Azahar/Citra icons, images, fonts, UI,
Kotlin or other source code are copied. The upstream GPL-3.0-or-later licence and
attribution apply. The GPU skin screen filters in 0013 are not Azahar-derived (section
2.2).

## 3. Corresponding source and build instructions (GPLv3)

For every release from 0.6.1 on:

- **Corresponding source**: the complete source of the published binaries is this public
  repository, https://github.com/HFYKratos/3ds2apple, at the git tag matching the release, plus
  the GitHub-generated source archive of that tag. The Azahar/Citra-derived local-wireless and
  related service code (group 0012 of the 12-group local-wireless stack, updated with the 0.6.3
  C1 local guest writeback; the former 0025–0080 layers plus L4-2a/b/c, L4-3, L4-4 and C1) and
  the Azahar-derived screen-layout alignment and Hybrid/global-Swap geometry (the 0.6.3 Swift
  layout module and 0013) are tracked in the repository like all other source,
  and the upstream commit, ported/modified files and modifications are recorded in sections 2
  and 2.5.
- **Build instructions** (no credentials or private components are required):
  - `CONTRIBUTING.md` (development and release rules), `scripts/README.md` and the launcher
    READMEs (`launcher/windows`, `launcher/macos`, `launcher/linux`) for building the launchers and
    the release packages;
  - `ios/app/README.md` for the iOS app. The runtime is built by `scripts/build-zakuro-ios.sh` (or
    `scripts/build-linked-ios-lib.sh`), which fetches pinned Zakuro `14e5786` and applies
    `ios/zakuro-ios/patches/*.patch` in order through `scripts/lib/zakuro-patches.sh`;
    `ios/zakuro-ios/patches/GROUPS.md` lists all 13 patches (0001–0012 are the 12-group local-wireless stack: 0001–0009 the original functional groups, 0010/0011 the project's own UDS protocol/auth groups and 0012 the Azahar/Citra-derived local-wireless group, the former 0025–0080 plus L4-2/L4-3/L4-4/C1; 0013 is the presenter new-feature patch: Hybrid sidebar swap, GPU skin filters and Azahar's swapped Hybrid/global-Swap geometry) and their T1 tree hashes; release builds set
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
| Azahar Emulator / Citra Emulator Project (NWM_UDS) | GPL-3.0-or-later | Translated/ported since 0.6.1 (group 0012 of the 12-group local-wireless stack, the former 0025–0080 layers plus L4-1, L4-2a/b/c, L4-3, L4-4 and the 0.6.3 C1 local guest writeback); attribution and modifications in section 2 |
| Azahar Emulator (Android touch-overlay defaults) | GPL-3.0-or-later | Default on-screen control set/layout data since 0.6.2; attribution and modifications in section 2.4; no assets copied |
| Azahar Emulator (screen-layout presets, proportion and swap geometry) | GPL-3.0-or-later | Layout rules, defaults and swapped arrangements since 0.6.3 (Swift layout module and 0013 presenter geometry); attribution and modifications in section 2.5; no source or assets copied |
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
  0015–0018, temporary 0019, L4-4 and 12-group consolidation L4-1/L4-2a/L4-2b/L4-2c/L4-3/L4-4 steps) records its upstream references and modifications in the patch
  source comments and in section 2 of this file (2026-12-16); the 0.6.3 C1 local guest
  writeback is recorded in the 0012 source comments and the Azahar screen-layout alignment and
  Hybrid/global-Swap geometry are recorded in the Swift layout header, the 0013 patch comments
  and section 2.5 (2026-12-21); this file records the modification classes.
- **No added restrictions (§7)**: no EULA, DRM, anti-circumvention or other restrictions are added.
- **Trademarks**: 3ds2apple is not affiliated with, endorsed by or sponsored by Nintendo; no
  Nintendo ROMs, keys, BIOS, system files, fonts or game assets are distributed.
- **Third-party licences preserved**: all existing third-party licence texts and source links
  remain in `THIRD_PARTY.md`, `licenses/` and the release packages.

## 7. Questions

Open an issue or discussion at https://github.com/HFYKratos/3ds2apple. This document is a
compliance record, not legal advice; the licence texts govern.
