# Third-party licences and GPL-3.0-or-later compliance

> Last updated: 2026-12-29 (3ds2apple 0.7.0 development: S2Arm Apache-2.0 attribution
> for the launcher's PC-free GamePack self-signing port — new section 2.9 and section 5
> entry; no new Rust crates. The 0.6.6 release record is in section 2.8 and remains in
> force; the 0.6.4/0.6.5 records in sections 2.6–2.7 remain in force; the 0.6.1–0.6.3
> records in sections 2.1–2.5 remain in force; references below to the 13-group stack
> describe 0.6.1–0.6.5; the 0.7.0 release record and final patch-stack update are to be
> completed at release).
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

## 2. Azahar / Citra-derived local-wireless (NWM_UDS), related service code and NFC/NFP (amiibo) behaviour reference (GPL-3.0-or-later)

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

The golden fixtures under `crates/zakuro-core/src/services/uds_azahar/testdata/` are carried by the
tracked group 0012 patch
(https://github.com/HFYKratos/3ds2apple/blob/v0.6.1/ios/zakuro-ios/patches/0012-azahar-localplay.patch);
the L4-2a frames were extracted from an Azahar 2127.1.1 pcap comparison recorded in the 0.6.1 local
verification archive. That archive is not distributed with the repository or the release assets (it
was removed from the local workspace on 2026-12-21); the public historical entry point is the 0.6.1
release/tag, https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.1 . The fixtures contain only
protocol bytes and test nicknames, no game data; L4-3 adds a plaintext data-frame fixture.

### 2.2 Our translation and modifications

The port lives in the Rust module `crates/zakuro-core/src/services/uds_azahar/` (`mod.rs`,
`wire.rs`, `identity.rs`, `beacon.rs`, `data.rs`, `transport.rs` from L1; `connection.rs` and
`session.rs` from L2a; `secure.rs` from L3), registered from
`crates/zakuro-core/src/services/mod.rs`, plus modifications in
`crates/zakuro-core/src/services/uds.rs` and `crates/zakuro-core/src/services/frd.rs`. It is
maintained in the ordered **13-group** Zakuro patch stack
`ios/zakuro-ios/patches/0001-…-0013` (`ios/zakuro-ios/patches/GROUPS.md` lists every
group, its files/functions and T1 tree hash). Group 0012 is the Azahar/Citra-derived
local-wireless group (its 0.6.2 record follows; 0.6.3 updates it in section 2.5.1);
group 0013 is the project's presenter group (Hybrid sidebar swap; 0.6.3 GPU skin filters
and Azahar Hybrid/global-Swap geometry; section 2.5.3). On 2026-12-17 the online patches were consolidated (task-65)
from the interim 18-group form into 12 groups (main `4844ade`): 0001–0009 are unchanged;
`0010-uds-protocol.patch` (2,070 lines, sha256 `c40ce1158653ee6b72a8ce4a72a8765e17824be4bf019edcb8ff44ecc4af9970`; the former 0010–0017; tree `2f16dc1ba1e5e01ee46abbb22b01003072ad1b5f`);
`0011-uds-auth-identity-services.patch` (894 lines, sha256 `25aeaacdefe7cbabcc9b43f0d86bfbed4c6499bd94b8ab40db83a7ace290e3dc`; the former 0018–0024; tree `76f48352d018494dadc83cffc77be720bccb288e`); and
`0012-azahar-localplay.patch` (0.6.1 figures: 6,596 lines, sha256 `fdbf3a527e77bd5510f65e2777f13e9e4e3d17525075bcf4286ee7d12d15f88c`; the former 0025–0080 plus L4-2a (former 0016), L4-2b (0017), L4-2c (0018), L4-3 (temporary 0019) and L4-4 (2026-12-17 iteration inside 0012; no new patch); round 0012 baseline tree T1_12 `1f0e545d3b458c846b2c2cdcac307ef6e93b3c94` == temporary T1_19; L4-4 final tree T1_12 `964dfb1d97a8c15062a6e39036d4e7fd111512bb`; the pre-L4-4 5,783-line `fe2d6709e485351469ec27a8aa60e50b55a1ac1762a26a74a500c08035b7f361` 0012 stays as the round 0012 baseline/rollback evidence). Validation on the L4-4 final tree: strict 12 applied / 0 failed, roundtrip reverse→clean base and forward→T1_12, UDS 66/66, Azahar 26/26, golden 5/5, room 2/2, full 246 pass + 1 existing loader, cargo check 0; markers remain new 27 / retained 17 / gone 71 / literals 1 (the marker-audit JSON files from that cycle were local-archive only and are not distributed; the tracked round config is https://github.com/HFYKratos/3ds2apple/blob/v0.6.1/launcher/tools/azahar/rounds/0012-l4-4.json and the public historical entry point is https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.1 ). L4-4 carries two product fixes (both in `uds_azahar/session.rs`): (a) simultaneous-join Logoff targeting — NodeMap stays broadcast, while the EAPoL Logoff is sent to the new guest and each connected member (including connected spectators) but not to other guests still connecting, so a connecting guest no longer treats another guest's Logoff as its own (the golden Logoff frame bytes are unchanged); (b) full-room EAPoL half-open Auth cleanup — when Auth has been admitted to the map but EAPoL finds no slot, the half-open entry is removed so a retry after the timeout can reuse the lowest free slot. L4-4 also adds multi-node 3–16 / spectator / full-room / fuzz / long-run coverage (UDS mesh 4 and 8 players, 16-slot session/NodeMap/Logoff/795-byte beacon, spectator, 5 s timeout/room loss, Air/session fuzz, command boundaries, ~614 s offline long run; real two-device S1 is pending). The former 0013–0018 patch files were removed and remain only in git history (main `b04c6aa` and earlier; the old 80-group sequence remains in git history `c1fbe44` and the old local round-evidence archive (not distributed with the repository or release assets; tracked pre-consolidation round configs: https://github.com/HFYKratos/3ds2apple/tree/v0.6.1/launcher/tools/azahar/rounds/archive/pre-consolidation ; 0.6.1 release/tag: https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.1 )); no 0019 file was kept — the temporary `0019-azahar-l4-3-temp.patch` (2,514 lines, sha256 `949c21726d636b9d31ec49cc26f6a6f98e786db13d1c99e95aa84c8b637121b0`; T1_19 `1f0e545d…`) was a local-only patch kept in the 0.6.1 verification archive (not distributed; release/tag: https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.1 ), and 0013+ is reserved for future features. The stack was previously consolidated into 15 groups on 2026-12-16 (main `906d211`) and extended by 0016–0018 before the 2026-12-17 consolidation. 0.6.2 later updated group 0012 to 7,473 lines, sha256 `9f9e7145819304f4ade50b9ec201bc90ae6d4b365271c10690ffad468376ec10`, T1_12 `4fc4e012aff71fb06c37a04de14f425dbd55ef06` (L4-B); 0.6.3 updates it to 7,627 lines, sha256 `20f8a3f25c71768fcaf201c99b1ed4516482ed7793a8c38f1d9753feef66bd49`, T1_12 `2d659b8cdddcc3c7fadc979b9113bbb8d6c72b3d` — see section 2.5.1.

The Azahar/Citra-derived layer is group **0012** (the former 0025–0080 layers plus L4-1, L4-2a/b/c and L4-3). Among other things it carries: L1–L3 (wire/beacon/identity, session/auth/EAPoL/NodeMap, SecureData/CCMP); the readiness/route iterations; the clean handshake route and P1a host-lifecycle parity (former 0078); FRD command stubs (former 0079: 0x001C `UnscrambleLocalFriendCode` and the related zero-filled success/unknown-command stubs); L4-1 command/FRD semantics and cleanup (former 0080); L4-2a wire alignment and golden fixtures (former 0016); L4-2b state convergence, mapped scan, 0x0010 without 0x88B6 and Destroy node_info (former 0017); L4-2c early guest 0x88B6 sync before c2 (former 0018); and L4-3: Azahar plaintext SecureData (LLC + SecureDataHeader + payload, seq=0), one unique Bind per channel with a raw-frame queue, PullPacket parsing/error codes, 0x0014/0x0017 semantics, Eject/Deauth/Disconnect/Destroy and guest reconnect, and removal of the READY/0x88B5/0x88B6-replay/40-112-burst/pending-air/hold-rewrite-fallback timing paths. A minimal early 0x88B6 (host EAPoL guest-joined → c2) is retained as a documented deviation (the finding note was kept in the 0.6.1 local verification archive, not distributed; public historical entry point: https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.1 ), and `secure.rs`/`uds_ccmp` are retained as a documented extension (offline tests only, not on the active wire). Groups 0010 and 0011 are the project's own UDS protocol/authentication/identity code, not Azahar/Citra-derived. The Local Play room capacity limit (8 including the host), the redesigned Local Play settings page, the Nearby capacity refresh, the auto-start peer-probe fix and their accessibility fixes are the project's own app/room code in main (`f407cb9`, `144429c`, `50b4a17`, `68281eb`, `a353dad`, `4c978c3`), not Azahar/Citra patch layers.

Commits and builds: group 0015 merged in main `906d211` (2026-12-16), round tooling `f091fef`, round 0015 IPA `f96110c78f72be34eab5feee692af657e4b6730f6b663c001f82432d218e26f3` (190,355,427 B); 0015-ui2 (UI-v2 + capacity 8) IPA `e3228d1f30f47260bdcadff6f9d9044196d12a529a2ec72e2e24ce1f3e976e8a` (190,365,498 B); 0016 merged in main `5f55f61`, round 0016 expect `2e76c72`, round 0016 IPA `9708dcb0059698395e12b98744f89cafca7c301e2840c568c6e7252f473c7e3f` (190,367,363 B); 0017 merged in main `f369477`, round 0017 expect `a587085`, round 0017 IPA `b1f6943dbf1bc4a876752668c696805fffa03a75edacb5f91e43c4d4b37259cf` (190,364,667 B), A-only G1 PASS 62.455 s and O-1 12/12 (qa); 0018 (L4-2c early guest sync, patch `0018-azahar-l4-2c-early-guest-sync.patch`, sha256 `abfa99e36a60dede31b09e951a9a83411110c270c3e0766a93d815de061e8bf6`, T1_18 `97a99c7d92cbe76f0c082df4c96c698953fd9ff6`) merged in main `caadc02`, rounds 0018 in `f8724fa`, round 0018 IPA `9498d0bbc9877d0d835927fb547f5ffae1841258f54bef687437c1e907e13d4d` (190,368,226 B), W1a PASS (G2 + trace 11/11) and W1b PASS (cross-evidence: A guest seed accepted by B host; B host early logs rotated); 0017 W1a had failed (c2 17 ms before READY-sync) and the 0016 fallback W1a passed, so 0018 is the W1 fix. 0018-ui (task-61 Nearby capacity refresh, main `a353dad`; rounds `b04c6aa`) IPA `aea92092004de0e4523b4a6b91960f8329411824e62674f8dbdb681f98d1917f` (190,379,406 B), Nearby 14/14 PASS and A-only G1 62.460 s PASS. The task-64 auto-start peer-probe fix is merged in main `4c978c3`, and L4-3 is consolidated in main `4844ade` (2026-12-17). Round 0012 (12-group, base 4c978c3) built the MHXX-only IPA e9abe6ddc438ceef39021db4b338a5c727ffcc1e18a5125761349394af31c81f (190,376,348 B; unsigned 8f3e55c5cd48ac05992940359c2d730f683d57bfeff4bc67f31e87a55e6e1644; strict 12/0/0; T1_12; LocalPlayTests 107 / SettingsModelTests 67; markers new 27 / retained 17 / gone 71 / literals 1), after the consolidation cut; rounds/0012 was merged in main e9e0044 (2026-12-17; launcher adaptation 4d00db8), and on 2026-12-17 the round 0012 W2 regression passed: A-only G1 62.496 s; join/hall 40 s with trace 13/13; Disconnect/Deauth/reconnect with node2 slot reuse; capacity 14/14; auto-start 9/9. W2 verified the L4-3 data plane, Deauth/leave/reconnect and the task-64 auto-start fix. L4-4 was merged in main `7d8825e` (2026-12-17; new T1_12 `964dfb1d97a8c15062a6e39036d4e7fd111512bb`), with the round 0012-l4-4 expect in main `372a74a`. Round 0012-l4-4 (base `7d8825e`) built the MHXX-only IPA `c1287d127c94b20c9f1b5b1edef530297bea2e832ec037c50423bc4a76e3db5d` (190,378,822 B; unsigned `c357af86111eeb418c3d35e90b930fb2976be023b26533dd27e1bcf09bfa356f`; lib `750325480d5feb96cae48054e64049fad85aa14cdb408dd49d9a05523c0efd55`; uds blob `472fb543…`; LocalPlayTests 107 / SettingsModelTests 67; strict 12/0/0; markers new 27 / retained 17 / gone 71 / literals 1). On 2026-12-17 the round 0012-l4-4 A-only G1 passed (host-alone 62.522 s; tx176=[1]; data_tx=1, secure_tx=0; no READY/pre-guest/Shutdown/Destroy/Unbind/48/Eject) and the 5-minute host-alone soak passed (300.869 s; 429-byte beacons only, ≈9.73/s; RSS stable; no Destroy/Eject/48 or UDS fallback; extdata unchanged). On 2026-12-17 the short two-device S1 passed with directed Logoff (host 691 directed=14 / broadcast=0; NodeMap broadcast 33=14; guest 672=5; early 291=1; first 52 counter=2; 40/112 and 40/268; 40 s hall; trace 13/13; no READY/36/Eject/rewrite), and S2 passed (guest Disconnect → Deauth → Shutdown; the host removal line was captured immediately; reconnect reused node2 with from_node=2 ×138 and no leak; both returned to the hall; extdata unchanged). L4-5 and the final release gate were pending at the time of writing. The round 0012 baseline IPA `e9abe6ddc438ceef39021db4b338a5c727ffcc1e18a5125761349394af31c81f` (T1 `1f0e545d…`) and 0018-ui `aea92092…` remain as rollback baselines. The capacity 2/8→8/8→ninth-person `refusedFull`→back-to-2/8 path and the Nearby full-row refresh were verified on 0018/0018-ui (the check records were kept in the 0.6.1 local verification archive, not distributed; public historical entry point: https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.1 ). Group 0015–0019's modification records (all now carried by group 0012):

- **P1a / FRD / L4-1 (former 0015; T1_15 `11921f37368d88614c86a2fea767b8f13c34c3b3`)**: Rust adaptation of Azahar's NWM_UDS command/FRD semantics and FRD login table (`nwm_uds.cpp`, `frd.cpp`, `frd_u.cpp`; FRD files GPLv2-or-later used under GPL-3.0-or-later), plus the project's own consolidation/dead-code cleanup; upstream references are recorded in the patch comments.
- **L4-2a (former 0016; T1_16 `cf16c743ffad45fad83641335a3022e2287d2b98`)**: Rust adaptation of Azahar's 802.11/UDS wire shapes, beacon encryption CTR, EAPoL/Auth/Logoff/NodeMap framing and beacon scheduling from `nwm_uds.cpp`/`uds_data.cpp`/`uds_beacon.cpp`/`uds_connection.cpp`.
- **L4-2b (former 0017; T1_17 `8e20c4b329735b16893129c81252d9ac134d5795`)**: Rust adaptation of Azahar's 0x000F mapped-buffer/event reply, 0x0010 application-data update without an immediate 0x88B6 writeback, Destroy node-info retention and scan reply shape, plus removal of the duplicate `UdsState.node_map` cache.
- **L4-2c (former 0018; T1_18 `97a99c7d92cbe76f0c082df4c96c698953fd9ff6`)**: early guest 0x88B6 sync between host EAPoL guest-joined and the c2 176, fixing the 0017 join-order race; the check records were kept in the 0.6.1 local verification archive (not distributed; public historical entry point: https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.1 ).
- **L4-3 (temporary 0019; T1_19 `1f0e545d3b458c846b2c2cdcac307ef6e93b3c94`)**: Rust adaptation of Azahar's plaintext data plane/relay, Bind/PullPacket (0x0014/0x0017), Eject/Deauth/Disconnect/Destroy and reconnect from `nwm_uds.cpp`/`uds_data.cpp`/`uds_connection.cpp`; removal of the old timing fallbacks; minimal early 0x88B6 retained; the check records were kept in the 0.6.1 local verification archive (not distributed; public historical entry point: https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.1 ).
- **L4-4 (2026-12-17, inside 0012; T1_12 `964dfb1d…`; main `7d8825e`; round 0012-l4-4 expect `372a74a`)**: multi-node/spectator/full-room/fuzz/long-run coverage plus the two session.rs product fixes (simultaneous-join Logoff targeting and full-room half-open Auth cleanup); tests and marker audit recorded above; S1 directed Logoff and S2 reconnect verified on real devices; the check records and the round-0012-l4-4 build tree were kept locally in the 0.6.1 verification archive (not distributed; tracked round config: https://github.com/HFYKratos/3ds2apple/blob/v0.6.1/launcher/tools/azahar/rounds/0012-l4-4.json ; public historical entry point: https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.1 ).
- **12-group consolidation (task-65, main `4844ade`)**: regeneration of 0010/0011/0012 by functional boundary from the final cumulative tree; round 0012 baseline T1_12 == T1_19; L4-4 later updates T1_12 to `964dfb1d…`; the check records were kept in the 0.6.1 local verification archive (not distributed; tracked round configs: https://github.com/HFYKratos/3ds2apple/tree/v0.6.1/launcher/tools/azahar/rounds ; public historical entry point: https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.1 ).
- **Group 0012 local guest writeback (0.6.3, inside 0012)**: a project modification to the Azahar/Citra-derived layer; see section 2.5.1.
- **Group 0013 — GPU skin filters and Azahar Hybrid/global-Swap geometry (0.6.3)**: the project's presenter group, extended in 0.6.3; see section 2.5.3.
Record scope: this file records the Azahar/Citra-derived layers through **group 0012 (L4-4 and the 2026-12-17 12-group consolidation)**, the **0.6.2 Android touch-overlay record (section 2.4)**, and from 0.6.3 the **group 0012 local-writeback update and the Azahar screen-layout / Hybrid geometry and group 0013 presenter work (section 2.5)**. The 0.6.2 changes to group 0012 (L4-B: EjectSpectators / UpdateNetworkAttribute / host Deauth NodeMap / Destroy 3×Deauth, 7,473-line 0012) and group 0013 (212-line Hybrid sidebar swap) were not separately recorded at the 0.6.2 release; their values are recorded in sections 2.2 and 2.5.1–2.5.3. Round 0012 (baseline) W2 passed on 2026-12-17 (A-only G1 62.496 s; join/hall 40 s; Disconnect/Deauth/reconnect with node2 slot reuse; capacity 14/14; auto-start 9/9), verifying the L4-3 data plane/Deauth/leave/reconnect and the task-64 auto-start fix. Round 0012-l4-4 A-only G1 passed (62.522 s), the 5-minute host-alone soak passed (300.869 s) and the short two-device S1 passed with directed Logoff (host 691 directed=14 / broadcast=0; NodeMap broadcast 33=14; guest 672=5; 40 s hall; trace 13/13); S2 passed (Disconnect → Deauth → Shutdown; host removal captured immediately; reconnect reused node2 with from_node=2 ×138, no leak; extdata unchanged). L4-5 and the final release gate were pending at the time of writing. Later changes and their records are appended here as they land.

Modifications for 3ds2apple, as recorded in each source header, patch comment and this file:

- C++ to Rust translation of the upstream logic, preserving the upstream byte layouts, constants and state-machine semantics;
- our own room `Link` transport and Local Play room/Bonjour layer carry `WifiPacket` frames, replacing Citra's network room;
- host/guest lifecycle, node-map/beacon/application-data ordering, FRD command stubs and L4 command/wire/lifecycle semantics implemented to match Azahar's semantics (group 0012, the former 0025–0080 plus L4-2/L4-3; groups 0010/0011 are the project's own UDS protocol/auth code);
- C1 local guest writeback (0.6.3, group 0012): the guest's post-EAPoL network data is written locally into its saved ConnectNetwork2 buffer, following Azahar's guest-side handling instead of a host-pushed early 0x88B6 frame; the host early 0x88B6 sync and its helpers are removed;
- Azahar screen-layout alignment and Hybrid/global-Swap geometry (0.6.3, section 2.5.2–2.5.3): an original Swift/Rust implementation of Azahar's public layout rules, defaults and swap arrangements (landscape centre / portrait top alignment, eight small-screen positions, Large Screen Proportion 1–5 default 2.25 in the app settings, swapped forms of Large/Single/Side by Side/Original/Portrait Default/Portrait Original/Hybrid, the project's 0.6.2 Hybrid sidebar swap, and the 497.78×240 swapped Hybrid box with its display-only repeated lower-screen slot);
- GPU skin screen filters (0.6.3, 0013) are the project's own implementation of Apple's documented Core Image filter semantics (eight colour filters, original GLSL/SPIR-V shaders and Vulkan pipelines, CPU golden reference); no Azahar/Citra code is involved;
- the Local Play room capacity limit (8 including the host), the Local Play settings UI redesign, the Nearby capacity refresh, the auto-start probe fix and their accessibility fixes are the project's own code (main commits `f407cb9`, `144429c`, `50b4a17`, `68281eb`, `a353dad`, `4c978c3`), not Azahar/Citra-derived;
- small test helpers and diagnostics added; `secure.rs`/`uds_ccmp` retained as a documented extension (offline tests only, not on the active wire);
- no Azahar/Citra icons, assets, UI or front-end code are used, and no Azahar/Citra source is vendored: the translated/modified code is maintained here.

Every ported file keeps the upstream copyright notice (`Copyright 2014-2026 Citra Emulator Project / Azahar Emulator Project`; `Copyright 2017-2024 Citra Emulator Project / Azahar Emulator Project` where the upstream file says so), the upstream file reference, the `SPDX-License-Identifier: GPL-3.0-or-later` tag and a dated modification notice (for example `Modifications for 3ds2apple (2026-12-14): ...`). The former 0078/0079/0080 changes and the 0015–0018, temporary 0019 and 12-group consolidation L4-1/L4-2a/L4-2b/L4-2c/L4-3 steps are recorded in their patch source comments and in this file (2026-12-16/17); the 0.6.3 modifications (group 0012 join-time local writeback; group 0013 presenter/layout work) are dated 2026-12-19 in the patch comments and recorded in section 2.5 of this file. The 0.6.3 Azahar-derived layout work is an original implementation rather than a translated port: `ios/app/Sources/AzaharScreenLayoutGeometry.swift` carries `SPDX-License-Identifier: GPL-3.0-or-later` and the upstream files/revision in its header; the swapped Hybrid/global-Swap presenter geometry in 0013 is recorded in section 2.5.2–2.5.3 of this file (2026-12-21). The full GPLv3 text is in [`LICENSE`](LICENSE).

### 2.3 Previous 'GPL read-only' statements

Before 2026-12-14, project documentation said that GPL projects (Azahar, Citra) were read only
and that no GPL code or text was copied. That was true of the independent implementation at the
time. It is superseded by the project's 2026-12-14 decision: from 0.6.1 the NWM_UDS layer is
translated/ported from Azahar/Citra under GPL-3.0-or-later with the attribution and modification
records in this file (extended through the 12-group consolidation, the former 0015–0019 groups,
the L4-2a/b/c + L4-3 + L4-4 work on 2026-12-16/17, the 0.6.2 Android touch-overlay work,
and the 0.6.3 local-writeback, screen-layout alignment and Hybrid/global-Swap geometry
work; section 2.5), and 3ds2apple itself is GPL-3.0-or-later. Older statements remain in git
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
and no Azahar Kotlin/Java code is copied; the implementations are independent and
behaviour-aligned. Modifications for 3ds2apple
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

### 2.5 0.6.3 (2026-12-21): group 0012 local-writeback update, Azahar screen-layout alignment and group 0013 presenter geometry

#### 2.5.1 Group 0012 local guest writeback (modification to the Azahar/Citra-derived layer)

In 0.6.3 (released 2026-12-21; development change 2026-12-19, main `c4337ee`), the project
modified group `0012-azahar-localplay.patch` in `crates/zakuro-core/src/services/uds.rs`,
keeping the same 27 files and the same upstream translation base recorded in section 2.2.
The change replaces the previous minimal host early-0x88B6 sync (a documented deviation
from Azahar introduced in the earlier layers) with a local guest writeback: in
`finish_azahar_join`, after `sync_azahar()` and before the join reply / `signal_status`,
the post-EAPoL `uds.network` is written into the guest's saved ConnectNetwork2 network
buffer (word 4) for CLIENT joins only (spectators keep their buffer untouched). The host
early-0x88B6 send path and its `host early sync to=` trace, the `host_network_sync_frame`
and `last_host_appdata` helpers, and the guest 0x88B6 handler and its
`guest appdata synced from=` trace are removed; the new trace is
`[uds-trace] guest network writeback game_pointer=... total=2 appdata=200 attrs=0x8000
before_c2=true`. No timer is added and the host c2 timing is unchanged;
`SetApplicationData` still never broadcasts 0x88B6. This is a project modification to the
Azahar/Citra-derived layer, not new upstream code.

`0012-azahar-localplay.patch` is now 7,627 lines (395,747 B), sha256
`20f8a3f25c71768fcaf201c99b1ed4516482ed7793a8c38f1d9753feef66bd49`, with T1_12
`2d659b8cdddcc3c7fadc979b9113bbb8d6c72b3d`. For reference, 0.6.2 shipped a 7,473-line
0012 (sha256 `9f9e7145819304f4ade50b9ec201bc90ae6d4b365271c10690ffad468376ec10`, T1_12
`4fc4e012aff71fb06c37a04de14f425dbd55ef06`), and the L4-4 record in section 2.2 gives
0.6.1's 6,596-line `fdbf3a52…` / T1_12 `964dfb1d…`; those records remain as history and
rollback values. Offline validation on the updated tree: strict 13 applied / 0 failed;
roundtrip reverse to clean base `5ed9e349619744f5a3e1495273089427dd0b0d9a` and forward to
T1_13 `1b8c8718965ede617534e6876d7e86a3252f9155`; UDS 40/40 (+4 tests over the 0.6.2
36/36), Azahar 28/28, golden 5/5, room 2/2, full 252 pass + 1 existing loader,
`cargo check -p zakuro-core` 0 warnings; markers now new 32 / retained 16 / gone 73 /
literals 1 (the retired `host early sync to=` and `guest appdata synced from=` literals
are absent; the new writeback literal is present; the 71 legacy gone literals stay
absent; `pull reply bind=` 4; eject static 3). On 2026-12-19/20, two-device real-device
join/hall verification passed with both host roles (13/13 checks each; the early-sync
291/272/synced counters are zero; the guest local writeback occurs once per join before
c2; the directed Logoff has no broadcast; NodeMap 33; guest 672; first 52 counter=2;
40/112 and 40/268; 40 s hall), the guest Disconnect / Deauth / reconnect test passed (host
removal captured immediately; the reconnect reused node slot 2 with `from_node=2`), and
the one-device host-alone run passed.

#### 2.5.2 Azahar screen-layout alignment and Hybrid / global-Swap geometry (GPL-3.0-or-later, since 0.6.3)

| Upstream | Source | Revision | Licence |
|---|---|---|---|
| Azahar Emulator — screen-layout rules and Android defaults | https://github.com/azahar-emu/azahar (`src/core/frontend/framebuffer_layout.cpp` and `.h`; `src/android/app/src/main/java/org/citra/citra_emu/display/ScreenLayout.kt`; `src/android/app/src/main/java/org/citra/citra_emu/display/ScreenAdjustmentUtil.kt`; `src/android/app/src/main/java/org/citra/citra_emu/features/settings/model/IntSetting.kt`, `FloatSetting.kt`; `src/android/app/src/main/java/org/citra/citra_emu/features/settings/ui/SettingsFragmentPresenter.kt`; `src/android/app/src/main/res/values/arrays.xml`, `strings.xml`; `src/common/settings.h`; `src/android/app/src/main/jni/default_ini.h`) | `9103e90217ea1ca7252dd03e2cc73d366fe0c91f` (authored 2026-12-11, committed 2026-12-17; the same pinned revision as section 2.4) | GPL-3.0-or-later (the Android `ScreenLayout.kt` file is GPLv2-or-later and is used here under GPL-3.0-or-later) |

Since 0.6.3 the screen-layout presets and the Hybrid / global "Swap screens" geometry are
aligned with Azahar's layout rules and defaults. Used as reference rules/data only:
Large Screen Proportion default 2.25 (`FloatSetting.kt`, `default_ini.h`; the Android
slider range 1 to 5, step 0.05, is from `SettingsFragmentPresenter.kt` — the generic C++
`settings.h` default of 4.0 and range 1–16 is not the Android default used here), the
eight small-screen positions (upper-right by default), landscape centring and portrait
top alignment, the Large / Single / Side / Original / Portrait Default / Portrait
Original / Hybrid arrangements and their swapped-screen forms, the landscape preset cycle
order `[2, 1, 3, 4, 0, 5]` (Large, Single, Side by Side, Hybrid, Original, Custom) and the
portrait cycle array `[0, 1]` (Default, Custom) from `res/values/arrays.xml` and
`ScreenAdjustmentUtil.kt` — portrait keeps Default, Original, Custom (the Android
`portraitValues` array currently lists only Default and Custom, which reads as an upstream
omission) — the normal Hybrid 578 × 240 layout and the Hybrid + global Swap 497.78 × 240
three-slot layout (left large viewport the lower screen 320 × 240; right column 177.78
wide: upper slot 177.78 × 106.67 the upper screen, lower slot 177.78 × 133.33 the lower
screen repeated; centred; touch only within the left large viewport under global Swap),
and the orthogonal Hybrid sidebar swap (right-column slots exchanged, left large
unchanged). Gap 0, aspect Default (fit) and integer scaling off match the Android
defaults; the slider, hints and localisations are the project's own UI.

The implementation is our own code: Swift `ios/app/Sources/AzaharScreenLayoutGeometry.swift`
(new; SPDX GPL-3.0-or-later; upstream reference and modification note in the header),
together with `AppSettings.swift`, `GameView.swift`, `ContentView.swift`,
`BuiltInScreenPreviewGeometry.swift`, `PresetScreenGeometry.swift`,
`CustomScreenLayout.swift`, `CustomScreenLayoutValuesView.swift`,
`PreviewScreenViewports.swift`, `SettingsPages.swift`, `HybridSidebarSwap.swift` and
`ScreenGeometry.swift` (plus en/zh-Hans strings); Rust presenter geometry in
`crates/zakuro-gpu/src/backend/mod.rs` (`HYBRID_SWAPPED_SCALE`, `size_with_swaps`,
`layout_with_swaps`, `layout_size_with_swaps`, `layout_hybrid_swapped`,
`place_hybrid_swapped`, `place_with_swaps`), with the overlay ABI in
`ios/ZakuroBridge.h` and `ios/zakuro-ios/src/presenter.rs` (`zk_present_layout_size_swaps`;
`touch_map_impl` uses the swapped lower-screen main viewport). No Azahar/Citra Kotlin,
Java or C++ source is copied — the implementations are independent and behaviour-aligned
— and no Azahar/Citra icons, images, fonts, layouts or other assets are copied.
Modifications for 3ds2apple (2026-12-19; main
`2c085c8`, localisation `1b0c043`/`c413d20`; presenter `5fe0f4b`; Swift wiring `36a1c2e`;
swapped custom-viewport native-aspect fix `e863bea`): original Swift/Rust implementation
of the layout rules, the iOS stage/content-box mapping, the three-slot readback/preview
mirror and the project's own settings UI. Custom layouts are unchanged, and when a skin
is active its own layout is used as before (the presets, proportion and Swap settings do
not override it — existing behaviour); the Hybrid sidebar swap (a project-own 0.6.2
setting) is orthogonal to the global Swap screens setting. With global Swap on, the
sidebar swap exchanges the two right-column slots and leaves the left large screen as the
lower screen.

#### 2.5.3 Group 0013: project-original GPU skin-screen filters and Azahar-aligned Hybrid + global-Swap presenter geometry

`0013-hybrid-sidebar-swap.patch` was introduced in 0.6.2 (2026-12-19) as a project
presenter group carrying the Hybrid sidebar-swap setting (212 lines, sha256
`6393364ed8ed732dd6a1ac23fb0cf9f7bbe719f839387afe3a56bbac57b6632a`, 0.6.2 release T1_13
`3249d99b431f1ae2f379442d54a8ce246da8710f`; the intermediate T1_13 after the 0.6.3 C1
update while 0013 was still the old 212-line patch was `2d0de70c…`); the 0.6.2 record in
this file did not cover group 0013, and it is recorded here from 0.6.3 on. In 0.6.3
(released 2026-12-21; development 2026-12-19, main `5fe0f4b`, Swift wiring `36a1c2e`) the
group is extended to 2,664 lines (138,196 B), sha256
`3d24e4c62669ee4945ebadf90cc67f588e342e88195fc89e5017a1f875ce930c` (including two
project-generated SPIR-V modules, 15,120 B and 17,376 B; binary diff), T1_13
`1b8c8718965ede617534e6876d7e86a3252f9155`; the full 13-group stack applies on clean base
`5ed9e349619744f5a3e1495273089427dd0b0d9a` (pinned Zakuro `14e5786`) to T1_13, with
0001–0011 unchanged.

The 0.6.3 extension contains:

- **Project-original GPU skin-screen-filter code (not Azahar/Citra-derived)**:
  `crates/zakuro-gpu/src/backend/skin_filter.rs` (new), `present_filter.frag` / `.spv`,
  `present_stereo_filter.frag` / `.spv`, `backend/vulkan.rs`, `backend/mod.rs`, `lib.rs`,
  and `raster/hardware.rs` (a `Debug` derive for an existing test build only); overlay
  `ios/ZakuroBridge.h` and `ios/zakuro-ios/src/presenter.rs`
  (`zk_presenter_set_screen_filters`, `zk_presenter_filter_supported`); Swift wiring in
  `ios/app/Sources/ControllerSkin/SkinScreenFilterEncoding.swift`, `SkinScreenFilters.swift`,
  `SkinValidation.swift`, `SkinStore.swift`, `ControllerSkinIntegration.swift`,
  `ROMSession.swift`, `GameView.swift` and `DiagnosticsReport.swift`; tests. The presenter
  applies eight supported colour filters (`CIColorControls`, `CIExposureAdjust`,
  `CIGammaAdjust`, `CIHueAdjust`, `CIColorMatrix`, `CIColorInvert`, `CIColorClamp`,
  `CIColorPolynomial`) in linear sRGB and encodes back to sRGB; an empty chain uses the
  original unfiltered pipeline bit-for-bit; unsupported, malformed or over-cap entries are
  skipped with warnings; the Core Image readback path is unchanged. The filter names and
  semantics follow Apple's public Core Image colour-filter operations; no Azahar/Citra or
  Apple code is copied (Core Image is the iOS system framework used by the existing
  readback path).
- **Azahar-aligned Hybrid + global Swap geometry and touch rules** from section 2.5.2, as
  an original Rust/overlay/Swift implementation: the 497.78 × 240 three-slot layout,
  centring, show-screen identity (filters and pictures follow the screen, not the slot),
  global-Swap touch limited to the left large 320 × 240 viewport, and the orthogonal
  sidebar swap.

Modification record (2026-12-19/21): original implementation of the Azahar layout rules;
no upstream source or assets copied. Validation on the final tree: strict 13 applied /
0 failed; roundtrip reverse to clean base and forward to T1_13; `cargo test -p zakuro-gpu
--lib --no-default-features --features vulkan backend::` 37/37; `cargo test -p zakuro-ios
--lib presenter::` 23/23; gpu full 243 passed / 4 ignored; gpu check 0 errors and 5
pre-existing warnings; generated SPIR-V re-validated and byte-identical to the committed
modules.

#### 2.5.4 0.6.3 release record and verification scope

The 0.6.3 release (2026-12-21) ships the 13-group stack and the 0.6.3 product shell
(sha256 `04f621b3221aaf3738ad5fdda33353d611f43fb962faa0098c349e36196db158`, 8,465,508 B;
built from product tree main `e863bea`), reused for the release; the three platform
packages are rebuilt from this repository at tag `v0.6.3` with the updated legal texts.
The other 0.6.3 UI/presenter changes and fixes (whole-skin full-window rendering,
rotation auto-hide, Built-in preview and Edit-layout work, the GPU-filter Swift wiring,
the swapped custom-viewport native-aspect fix and the build/test fixes) are the project's
own code. Corresponding source: this repository at tag `v0.6.3` plus the GitHub source
archive; build instructions in section 3 remain unchanged.

Real-device verification of the 0.6.3 changes (2026-12-19/20, two test devices; plus
further one-device regressions on 2026-12-21 for the remaining UI changes): the
two-device join/hall and reconnect checks in section 2.5.1; the screen-layout alignment
geometry (non-swapped and swapped Large / Single / Side / Original / Hybrid / Portrait
Default / Portrait Original, eight small-screen positions, proportion, centring and
touch; measured within about 2 pt); GPU skin-screen filters (a filtered skin, an
unsupported-filter skin with skip warnings, and recovery to the unfiltered baseline);
and the Hybrid + global Swap geometry and touch (the 497.78 × 240 three-slot presenter
geometry with the shown-screen slot identities; only the left large viewport touchable
under global Swap; sidebar swap orthogonal). The three-slot readback/preview mirror,
readback filter application and filters combined with the swapped/Hybrid three-slot
layout are covered by unit tests rather than device pixel comparisons.

### 2.6 0.6.4 (2026-12-21): NFC/NFP (amiibo) HLE rewrite — Azahar behaviour reference, independent implementation; release record

#### 2.6.1 Upstream behaviour reference and our independent implementation

**Upstream behaviour reference.** Azahar Emulator, https://github.com/azahar-emu/azahar at commit
`9103e90217ea1ca7252dd03e2cc73d366fe0c91f` (2026-12-17; the same revision as the 0.6.2 Android
touch-overlay and 0.6.3 screen-layout references above). Reference files (read-only snapshots with
SHA-256 checksums were taken and recorded in the 0.6.4 review evidence; they are not distributed
with the repository or release packages):

| Upstream file | Copyright notice | Licence |
|---|---|---|
| `src/core/hle/service/nfc/nfc.cpp` | Copyright 2016–2025 Citra Emulator Project / Azahar Emulator Project | GPLv2-or-later |
| `src/core/hle/service/nfc/nfc.h`, `nfc_u.cpp`, `nfc_u.h` | Copyright 2016 Citra Emulator Project | GPLv2-or-later |
| `src/core/hle/service/nfc/nfc_device.cpp`, `nfc_device.h`, `nfc_types.h` | Copyright 2022 yuzu Emulator Project | GPLv2-or-later |
| `src/core/hle/service/nfc/nfc_m.cpp` | Copyright 2016–2025 Citra Emulator Project / Azahar Emulator Project | GPLv2-or-later |
| `src/core/hle/service/nfc/nfc_m.h` | Copyright 2016 Citra Emulator Project | GPLv2-or-later |
| `src/core/hle/service/nfc/nfc_results.h` | Copyright 2023 Citra Emulator Project | GPLv2-or-later |

`src/core/hle/service/nfc/amiibo_crypto.{cpp,h}` (Copyright 2022 yuzu Emulator Project,
GPLv2-or-later, with portions Copyright 2017 socram8888/amiitool, MIT) and
`src/core/hw/aes/key.{cpp,h}` (NfcSecret/keys.bin design) were consulted only to evaluate the key
policy; they are not used, ported or copied, and no key derivation, AES/HMAC crypto, decryption or
`keys.bin` access is implemented.

The reference purpose was the public 3dbrew NFC/NFP documentation together with Azahar's HLE
behaviour: the nfc:u (0x0001–0x001B) and nfc:m (0x0401–0x0407) command set, the NFC device state
machine (including partially-mounted tags), NFC module error codes, the TagInfo (0x2C/11 data words)
and TagInfo2 (0x60/24 data words), ModelInfo, RegisterInfo, CommonInfo, AdminInfo and
RegisterInfoPrivate layouts, the application-area/registration/Format flows, and the key-less
read-only generic presentation of encrypted retail dumps (clear-field validation only).

**Our implementation.** 0.6.4 modifies Zakuro patch group **0007-amiibo-nfc.patch**
(`ios/zakuro-ios/patches/0007-amiibo-nfc.patch`): 3,144 lines, 143,218 B, sha256
`64123b753f5756cb6001f3123b8e94d4e252582fb075d20a43342eb9daadaffc` (the 0.6.0–0.6.3 patch was
883 lines, sha256 `d4694f31cc95c537c651d062cbcbf94f2f698c4f58f8a2f438b71cfc1283c762`).
`crates/zakuro-core/src/amiibo.rs` and `crates/zakuro-core/src/services/nfc.rs` are an independent
Rust rewrite; no Azahar/Citra C++ source is copied — the implementation is independent and
behaviour-aligned. The overlay
`ios/zakuro-ios/src/settings.rs`, `ios/ZakuroBridge.h` and `ios/zakuro-ios/README.md` expose the
write-back/read-only/status/format/restore FFI; the app-side `ios/app/Sources/Amiibo*.swift`,
`ROMSession.swift`, `DiagnosticsReport.swift`, L10n and tests are the project's own code.
`Cargo.toml`/`lib.rs` keep the `sha2` dependency unchanged to keep group 0007/T1 frozen; the
dependency comment (`the amiibo tag's SHA256-HMAC signing`) is a historical remnant, and the crate
uses `sha2` only for the generated UID of wumiibo identity-only bins — not for any HMAC, key
derivation or decryption. CRC-32 is the crate's own IEEE CRC-32 implementation and names are
copied as UTF-16BE, both without `sha2`.

**Modification record.** The rewrite implements the full nfc:u and nfc:m command set and the
NFC/NFP device state machine; corrects the TagInfo/TagInfo2 wire layouts and the structure/name/CRC
encodings; adds application-area, register-info, AdminInfo and Format handling; persists game
writes by having Flush atomically write the 540-byte decrypted dump back to its loaded `.bin`
(temp file, sync, permissions, rename; the 20-byte tail is preserved; failure keeps the in-memory
change and returns an NFC failure; read-only dumps are not written); serves encrypted retail dumps
read-only without keys from their clear fields only (identity/model_info plus generic settings;
encrypted bytes are never interpreted as plaintext; writes stay in memory for the session and are
not saved); generates a UID for wumiibo identity-only bins (which write back as full plaintext);
and exposes status JSON, read-only, format and restore FFI. Deliberate deviations from Azahar: no
3-second auto-remove timer (tags stay in range while loaded; an app clear/swap is immediate); Mii
checksums are not recomputed on SetRegisterInfoPrivate; clear/format fill with zeros deterministically
instead of random bytes; nfc:u 0x000A Restore remains a no-op success. User-supplied NFC keys for
full read/write of encrypted retail dumps are not implemented in 0.6.4.

**Licence.** The Azahar NFC reference files are GPLv2-or-later (yuzu/Citra-derived). 3ds2apple is
GPL-3.0-or-later; GPLv2-or-later works are compatible with GPLv3 and may be combined and
distributed under GPLv3. Even though the 0.6.4 rewrite is independent and no source was copied, the
Azahar NFC/NFP behaviour reference and upstream copyrights are recorded here, in `NOTICE` and in
`THIRD_PARTY.md`. No third-party code is added by 0.6.4; no NFC keys, tag dumps, key material or
`amiibo_crypto`/amiitool code are used.

**Historical attribution correction (amiitool, MIT).** The earlier `0031-amiibo-nfc-live-tag.patch`
in the pre-0.6.0 development history included an amiitool-referenced tag-crypto path; the amiitool
MIT attribution and licence text were added on 2026-12-02 and were carried in the 0.6.0–0.6.3 legal
texts. The 0007 patch shipped in 0.6.0–0.6.3 was already the decrypted-only implementation (no
AES-CTR/HMAC key derivation, no keys; `sha2` only for generated UIDs), and 0.6.4 contains no
`amiibo_crypto` or amiitool code. The MIT copyright notice and licence text are retained in
`THIRD_PARTY.md` for that history and for the immutable 0.6.0–0.6.3 release packages; they do not
apply to any 0.6.4 runtime code.

#### 2.6.2 0.6.4 release record and scope

The 0.6.4 release (2026-12-21) ships the 13-group stack with group 0007 rewritten as recorded in
section 2.6.1 (0001–0006 and 0008–0013 are unchanged in content; T1_6
`7a4c150e6b15f6925b1529e9d0a3fcdb0e915920` is unchanged, T1_7–T1_13 are re-derived for the new
0007 and the chain is recorded in `ios/zakuro-ios/patches/GROUPS.md`, T1_13
`3cee12afac6ef4a7edbf6cec8afda1f5f3431dbe`), and the 0.6.4 product shell built from this repository
at the matching release tag `v0.6.4`. The 0.6.4 UI changes (Edit-layout Cancel and 16 accessibility
elements, accessibility hiding while the pause menu is open, skin Quick de-duplication and margin
Quick layering), the L10n cleanup, the CoreImage readback-filter unit tests, the app-side amiibo
backup/restore/format/read-only UI and the build/version changes are the project's own code;
corresponding source is this repository at tag `v0.6.4` plus the GitHub-generated source archive,
and build instructions in section 3 remain unchanged. Release package figures and verification
outcomes (host and device) are recorded in the 0.6.4 release evidence and on the GitHub Release.

**Documentation correction (0.6.4).** References in this file, `NOTICE` and `THIRD_PARTY.md` to the
removed local 0.6.1 verification archive were replaced with the public GitHub tag/release `v0.6.1`
and the tracked files at that tag (the local archive was never distributed with the repository or
release packages); the correction changed no licence terms.

### 2.7 0.6.5 (2026-12-22): user-supplied NFC key crypto (group 0007 update) — independent implementation; release record

#### 2.7.1 Upstream behaviour references and our independent implementation

**Upstream behaviour references.** Azahar Emulator, https://github.com/azahar-emu/azahar at
commit `9103e90217ea1ca7252dd03e2cc73d366fe0c91f` (the same revision as the 0.6.2–0.6.4 references above); read-only reference
snapshots were taken and checksummed in the 0.6.5 review evidence and are not distributed
with the repository or release packages:

| Upstream file | Copyright notice | Licence |
|---|---|---|
| `src/core/hle/service/nfc/amiibo_crypto.cpp`, `amiibo_crypto.h` | Copyright 2022 yuzu Emulator Project; portions Copyright 2017 socram8888/amiitool | GPLv2-or-later (amiitool portions MIT) |
| `src/core/hw/aes/key.cpp` | Citra Emulator Project / Azahar Emulator Project | GPLv3-or-later |
| `src/core/hw/aes/key.h` | Citra Emulator Project / Azahar Emulator Project | GPLv2-or-later |

The MIT-licensed amiitool project (https://github.com/socram8888/amiitool; keygen.c, drbg.c
and amiibo.c; Copyright 2015-2017 Marcos Del Sol Vives, Copyright 2016 javiMaD, Copyright
2016 Michael Armbruster) was also used as an algorithm/format behaviour reference only. No
amiitool C code, Azahar/Citra C++ source, test vectors, real keys or real ciphertext are
copied; the Rust implementation is independent and behaviour-aligned, and the reference
purpose was the public 3dbrew/algorithm documentation together with the behaviour of the
master-key derivation, AES-128-CTR data encryption and decryption, HMAC-SHA256 tag/data
signatures and HMAC-SHA256 DRBG key-derivation sequences.

**Our implementation.** 0.6.5 updates Zakuro patch group **0007-amiibo-nfc.patch**
(`ios/zakuro-ios/patches/0007-amiibo-nfc.patch`): 4,179 lines, 190,290 B,
sha256 `ba1f471980409afc7ebe9f770adfc1028b9f428bd123f851811f89e4f4db00fe` (0.6.4: 3,144 lines, 143,218 B, sha256
`64123b753f5756cb6001f3123b8e94d4e252582fb075d20a43342eb9daadaffc`, kept as history).
0.6.5 adds `crates/zakuro-core/src/amiibo_crypto.rs` (a self-contained crypto module) and
updates `crates/zakuro-core/src/amiibo.rs`; `crates/zakuro-core/src/lib.rs` adds only a
`mod amiibo_crypto;` declaration, while `crates/zakuro-core/src/services/nfc.rs` and
`Cargo.toml` are unchanged in 0.6.5 (the 0.6.4 independent Rust NFC/NFP implementation in
`amiibo.rs`/`services/nfc.rs` remains the base). No Azahar/Citra C++ or amiitool C source is
copied. The crypto is self-contained Rust: AES-128-CTR data encryption and decryption,
HMAC-SHA256 tag/data signatures and HMAC-SHA256 DRBG key derivation are implemented by the
project; no new third-party crates are added and `Cargo.toml` is unchanged (the existing
`sha2` crate provides SHA-256/HMAC hashing; the dependency set is unchanged). The overlay `ios/ZakuroBridge.h`,
`ios/zakuro-ios/src/lib.rs`, `ios/zakuro-ios/src/settings.rs` and
`ios/zakuro-ios/README.md` expose the new user-key/retail-encrypted FFI and the additive
`zk_set_tilt` entry point; the app-side Amiibo key management and Motion pages are the
project's own code.

**User key policy.** User-supplied keys are optional: the app ships no keys, downloads no
keys and never reads the console's system `keys.bin`, `nfcSecret`, `nfcKeyY` or `nfcIv`
data, nor derives keys from hardware. A user may supply their own amiitool-compatible
160-byte `key_retail.bin` file under `Documents/Amiibo/Keys/` (or import it from the Files
app); the runtime reads only the explicitly selected path when the user enables it (lazy
load; no automatic directory scan). Key bytes are never logged, written to diagnostics or
uploaded, and no network access is used; removing the key zeroises the loaded keys.
Invalid or missing keys or bad files return clear errors and keep the previously loaded keys
and tag unchanged. Without a key, encrypted retail dumps remain read-only (clear fields
only; writes stay in memory and are not saved); with a key they load as `retail-encrypted`
(writable) and are written back in encrypted form, with a pre-write backup, Restore backup
and Format as in 0.6.4.

**Modification record (2026-12-22).** 0.6.5 adds user-key crypto and key management to the
0.6.4 NFC/NFP rewrite: validation and lazy loading of the 160-byte amiitool-compatible
`key_retail.bin` format; AES-128-CTR decrypt/encrypt and HMAC-SHA256 verification of
tag/data signatures; encrypted write-back of retail dumps with pre-write backups,
Restore/Format through the app flows; read-only fallback without keys; status fields
(`keys_loaded`, `encrypted_rw`, `keys_error`) and clear/remove behaviour; error handling
that preserves previously loaded keys and tag. 0.6.5 also adds the additive `zk_set_tilt`
overlay entry point (consume-once thread-local 2-axis tilt, clamped to ±π/2) used by the
app's Motion page; it changes no Zakuro HID contract, adds no new patch group and carries
no new licence obligation. The 0.6.5 patch adds no dependency: the existing `sha2` crate is used for SHA-256/HMAC
hashing (including the generated-UID path), and `Cargo.toml` is unchanged.

**Licence.** The Azahar reference files are GPLv2-or-later (amiibo_crypto, with portions
2017 socram8888/amiitool MIT; key.h) and GPLv3-or-later (key.cpp); 3ds2apple is
GPL-3.0-or-later, and these works are compatible with and used as behaviour references
under the project's GPL-3.0-or-later licence. amiitool is MIT; its copyright notice and
licence text are retained in `THIRD_PARTY.md`. No third-party code is added by 0.6.5 and no
new third-party crate is introduced; no NFC keys, tag dumps, test vectors or real
ciphertext are contained in the repository or release packages.

#### 2.7.2 0.6.5 release record and scope

The 0.6.5 release (2026-12-22) ships the 13-group stack with group 0007 updated as recorded in
section 2.7.1 (groups 0001–0006 and 0008–0013 are unchanged in content; T1_7–T1_13 are
re-derived for the new 0007 and the chain is recorded in
`ios/zakuro-ios/patches/GROUPS.md`, T1_13 `1913811c355d78379c84c03132b834756f2fd17e`; the 0.6.5 T1 reference is
`uds-0013-065-ref` and the round is `0013-065b1`), and the 0.6.5 product shell built from this
repository at the matching release tag `v0.6.5`. The 0.6.5 UI additions (Amiibo key
management and the Motion page for two-axis tilt, no yaw) and the build/version changes are
the project's own code; corresponding source is this repository at tag `v0.6.5` plus the
GitHub-generated source archive, and build instructions in section 3 remain unchanged. The
0.6.4 and earlier packages remain immutable with their own licence texts; release package
figures and verification outcomes are recorded in the 0.6.5 release evidence and on the
GitHub Release.

### 2.8 0.6.6 (2026-12-23): three-axis motion and cheat-engine alignment — Azahar/Citra behaviour references, independent implementations; release record

#### 2.8.1 Upstream behaviour references and our independent implementations

**Upstream behaviour references.** Azahar Emulator, https://github.com/azahar-emu/azahar at
commit `9103e90217ea1ca7252dd03e2cc73d366fe0c91f` (the same revision as the 0.6.2–0.6.5 references above); read-only
reference snapshots were taken, checksummed and archived in the 0.6.6 review evidence and
are not distributed with the repository or release packages:

| Upstream snapshot file | Copyright notice | Licence | Role |
|---|---|---|---|
| `src/core/hle/service/hid/hid.cpp`, `hid.h` | Copyright 2015-2026 Citra Emulator Project / Azahar Emulator Project | GPLv3-or-later | Behaviour reference for HID motion state, gravity/angular-rate sampling and motion/tilt semantics |
| `src/core/hle/service/hid/hid_user.cpp`, `hid_user.h` | Copyright 2015 Citra Emulator Project | GPLv2-or-later | Behaviour reference for user HID service semantics |
| `src/core/hle/service/hid/hid_spvr.cpp`, `hid_spvr.h` | Copyright 2015 Citra Emulator Project | GPLv2-or-later | Behaviour reference for HID supervisor/service semantics |
| `src/android/app/src/main/jni/ndk_motion.cpp`, `ndk_motion.h` | Copyright 2020-2026 Citra Emulator Project / Azahar Emulator Project | GPLv2-or-later | Behaviour reference for device-motion polling, screen-orientation axis mapping and pause/resume sensor enable/disable |
| `src/input_common/motion_emu.cpp`, `motion_emu.h` | Copyright 2017-2026 Citra Emulator Project / Azahar Emulator Project | GPLv3-or-later | Behaviour reference for tilt emulation parameters (sensitivity/tilt clamp; behaviour reference for the 0.6.5 two-axis touch pad, which is unchanged) |
| `src/citra_qt/configuration/configure_motion_touch.cpp` | Copyright 2018-2026 Citra Emulator Project / Azahar Emulator Project | GPLv3-or-later | Settings/UI behaviour reference only for motion configuration and calibration flows |
| `src/citra_qt/configuration/configure_motion_touch.h` | Copyright 2018-2026 Citra Emulator Project / Azahar Emulator Project | GPLv2-or-later | Settings/UI behaviour reference only |
| `src/common/string_util.cpp` | Copyright 2014-2026 Citra Emulator Project / Azahar Emulator Project | GPLv2-or-later | String-handling behaviour reference for cheat/header trimming and parsing |
| `src/core/cheats/gateway_cheat.cpp`, `gateway_cheat.h` | Copyright 2018-2026 / 2018-2025 Citra Emulator Project / Azahar Emulator Project | GPLv2-or-later | Behaviour/format reference for Gateway cheat codes, opcodes and enable/disable execution |
| `src/core/cheats/cheats.cpp`, `cheats.h` | Copyright 2018-2026 / 2018-2025 Citra Emulator Project / Azahar Emulator Project | GPLv2-or-later | Behaviour/format reference for the cheat text parser, section/line model, 50,000,000-tick cadence and enable state |
| `src/core/cheats/cheat_base.cpp`, `cheat_base.h` | Copyright 2018 Citra Emulator Project / Copyright 2018-2025 Citra Emulator Project / Azahar Emulator Project | GPLv2-or-later | Behaviour reference for the cheat base model |
| `src/android/app/src/main/jni/cheats/cheat.cpp`, `cheat.h`, `cheat_engine.cpp` | Copyright 2022 Citra Emulator Project | GPLv2-or-later | Behaviour reference only for cheat listing/enable/engine flows on Android |
| `src/citra_qt/configuration/configure_cheats.cpp` | Copyright Citra Emulator Project / Lime3DS Emulator Project | GPLv2-or-later | Behaviour/UX reference only for cheat listing, add/edit/delete/save and enable flows; no Qt/UI code or resources are copied |
| `src/citra_qt/configuration/configure_cheats.ui` | generated Qt UI file (no separate copyright header) | GPLv2-or-later (distributed with the same Qt configuration code) | Behaviour/UX reference only; no Qt/UI code or resources are copied |

The reference snapshots were verified against the Azahar tree at commit `9103e90217ea1ca7252dd03e2cc73d366fe0c91f`
(checksums recorded in the 0.6.6 evidence). No Azahar/Citra C++, Qt/Android UI source,
test vectors, cheat codes or data are copied; the Rust implementations are independent
and behaviour-aligned.

**Our implementation — three-axis motion (group 0014).** 0.6.6 adds
`ios/zakuro-ios/patches/0014-motion-3axis.patch`: 301 lines, 15,437 B,
sha256 `2c43ec91bb7c84f9ed65d2829653fd5706b8fcac9e2d09af48c44456bf4de3b4`. It extends the independent Rust HID layer
(`crates/zakuro-core/src/services/hid.rs`, with replay/input state in
`crates/zakuro-core/src/replay.rs` and `crates/zakuro/src/input.rs`) with raw three-axis
motion input: `InputState.motion: Option<MotionInput>` carrying gravity and angular-rate
values (the 0.6.5 two-axis tilt path is retained for the touch pad), and the overlay entry
point `zk_set_motion` (`ios/ZakuroBridge.h`, `ios/zakuro-ios/src/lib.rs`,
`ios/zakuro-ios/README.md`). The app-side CoreMotion three-axis source, motion settings,
two-axis touch pad, accessibility identifier and diagnostics are the project's own code.
No new third-party crates are added and `Cargo.toml` is unchanged.

**Our implementation — cheat engine and editor (group 0015).** 0.6.6 adds
`ios/zakuro-ios/patches/0015-cheats.patch`: 422 lines, 24,515 B,
sha256 `e11aec4f48df5b967fda67bef03ad9acd269dcbfea18fc926fa0c1db6e66dca2`. It updates the independent Rust cheat engine in
`crates/zakuro-core/src/cheats.rs` (parser, canonical writer and engine; the patch also
adds the `next_cheat_cycle` field in `crates/zakuro-core/src/lib.rs` and saves/restores
it in `crates/zakuro-core/src/state/mod.rs`) to align Gateway opcode handling and
text-format behaviour with Azahar/Citra: Citra/Azahar `.txt` files with `[name]`
sections, `XXXXXXXX YYYYYYYY` code lines (17 ASCII characters; canonical output uses a
single space), `*citra_enabled` markers, `*` notes and other lines (invalid lines are
kept and counted but not run; `//` and `#` are not comments); one leading UTF-8 BOM is
ignored, CRLF is accepted and written back as LF, NUL bytes are dropped and headers are
parsed character-safely; limits are 256 KiB per file, 128 cheats and 1024 non-note lines
per cheat (including invalid lines); player cheats run on a 50,000,000-emulated-cycle
tick (about 5.36 times a second, the Azahar/Luma cadence; the first tick is at 50M
cycles and enable/disable takes effect at the next tick), while built-in enhancements
still run every frame; JSON status keeps schema 1 with `lines` = runnable valid code
lines and `invalidLines` = preserved non-code lines; data patches are the supported
case. The ABI wrapper (`ios/zakuro-ios/src/cheats.rs`), `ios/ZakuroBridge.h`,
`ios/zakuro-ios/README.md` and the in-game Cheats page Add/Edit/Delete/Save flows are
the project's own code. Cheat files are user-supplied Citra/Azahar-format `.txt` files
under `Documents/Cheats/<TITLEID>.txt`, managed only in the in-game menu; the launchers
only import/validate/rewrite canonically/replace/remove the user's own file. The app
bundles no cheat database and downloads none; no cheat codes or data are copied from
any third party. No new third-party crates are added and `Cargo.toml` is unchanged.

**Licence.** The Azahar/Citra reference files are GPLv3-or-later (`hid.*`, `motion_emu.*`,
`configure_motion_touch.cpp`) and GPLv2-or-later (`hid_user.*`, `hid_spvr.*`,
`ndk_motion.*`, `configure_motion_touch.h`, `string_util.cpp`, `gateway_cheat.*`,
`cheats.*`, `cheat_base.*`, `src/android/app/src/main/jni/cheats/cheat.cpp`, `cheat.h`, `cheat_engine.cpp`, `configure_cheats.*`); 3ds2apple is GPL-3.0-or-later, and these works are compatible with
and used as behaviour references under the project's GPL-3.0-or-later licence. No
third-party code is added by 0.6.6 and no new third-party crate is introduced; no
Azahar/Citra source, UI files, test vectors or cheat data are contained in the repository
or release packages.

**Modification record (2026-12-23).** 0.6.6 adds three-axis motion to the Zakuro HID layer:
`InputState.motion` with raw gravity/angular-rate input, the `zk_set_motion` overlay entry
point, and app-side CoreMotion three-axis source/settings with orientation mapping and
upright/zeroing on pause, menu, keyboard, editing, privacy cover, background and exit
(the 3-axis path is raw with no recenter/calibration baseline; Recenter is removed; the
touch pad remains two-axis with its own shaping, and the motion pad exposes its own
accessibility identifier). 0.6.6 also aligns the Rust cheat engine with Azahar/Citra
Gateway semantics and adds in-game Add/Edit/Delete/Save management for user-supplied
Citra/Azahar `.txt` files in `Documents/Cheats/<TITLEID>.txt` (no bundled or downloaded
cheat database). These changes carry no new third-party code, licence text or crate.

#### 2.8.2 0.6.6 release record and scope

The 0.6.6 release (2026-12-23) ships the **15-group** stack: groups 0001–0013 are unchanged
in content from 0.6.5 (T1_13 remains `1913811c355d78379c84c03132b834756f2fd17e`), and 0.6.6
adds group 0014-motion-3axis.patch and group 0015-cheats.patch as recorded in section
2.8.1. T1_1–T1_13 are unchanged; T1_14 is `78ab3008acd6bd4ab68bd70a8b11d28a89e82cc3` and T1_15 is `d7434d5806284cd35d730c7be8fab51b8e8dd3bb` (the chain
is recorded in `ios/zakuro-ios/patches/GROUPS.md`; the 0.6.6 T1 reference is `uds-0015-066-ref`
and the round is `0015-066b1`). The 0.6.6 product shell is built from this repository at
the matching release tag `v0.6.6`. The 0.6.6 UI additions (three-axis CoreMotion source
and motion settings, motion-pad accessibility identifier fix, in-game cheat
Add/Edit/Delete/Save editor, and diagnostic export) and the build/version changes are the
project's own code; corresponding source is this repository at tag `v0.6.6` plus the
GitHub-generated source archive, and build instructions in section 3 remain unchanged.
The 0.6.5 and earlier packages remain immutable with their own licence texts; release
package figures and verification outcomes are recorded in the 0.6.6 release evidence and
on the GitHub Release.

### 2.9 S2Arm (Apache-2.0): launcher PC-free GamePack self-signing port (0.7.0)

#### 2.9.1 Upstream source and licence

The launcher's PC-free package export signs a GamePack dylib for loading from
Documents on the iPhone by porting and adapting the self-signing algorithm from
**S2Arm** (https://github.com/jhaizhou-ops/S2Arm, main snapshot
`0beba688c22aca70bd06e118e73daf7bc98affd5`, 2026-12-29), specifically
`pack/selfsign/src/main.rs` and `pack/selfsign/src/certs.rs` (the same algorithm as
`runtime/src/selfsign.c`). S2Arm is licensed under the **Apache License 2.0**
(Copyright 2026 S2Arm contributors). The licence text is kept at
`licenses/Apache-2.0.txt` and shipped in every release package. S2Arm's upstream
NOTICE is at
https://github.com/jhaizhou-ops/S2Arm/blob/0beba688c22aca70bd06e118e73daf7bc98affd5/NOTICE ;
only the S2Arm copyright notice and the selfsign algorithm pertain to this port;
the other S2Arm components, engine, keys and game assets are not used. The full
upstream NOTICE (11,479 B, SHA-256
`290894057d5c16200bc73998162b015368b19d003e038d394a45882bc7105e78`) is included
at `licenses/s2arm/NOTICE` (with source/commit/fetch note in
`licenses/s2arm/README.md`) and is carried in the 0.7.0 release packages for
Apache-2.0 section 4(d); it is retained in full, and entries for unrelated S2Arm
components are included only to preserve the upstream attribution.

#### 2.9.2 Our port and modifications

Ported/adapted file (0.7.0):
`launcher/windows/src/ThreeDsTwoApple.Launcher.Core/BuildPipeline/PcFreeSelfSign.cs`
(a C# adaptation of the S2Arm Rust selfsign tool for the Windows/Linux shared
launcher; it is not linked into the iOS app). It recreates the same signing
shape: CodeDirectory v0x20400, SHA-256, 16 KiB pages, seven special slots;
identifier = target app bundle id; XML (slot -5) and DER (slot -7) entitlements
containing only `application-identifier` = `<team>.<app bundle id>` and
`com.apple.developer.team-identifier` = `<team>`; detached CMS SignedData with
contentType/signingTime/messageDigest/Apple `cdhashes2`/`cdhashes`; certificate
chain leaf + WWDR G3 + Apple Root CA; RSA PKCS#1 v1.5 + SHA-256; rewriting
`LC_CODE_SIGNATURE` and `__LINKEDIT` over a draft signature generated by
plumesign. The Apple public certificates are embedded unmodified
(`Resources/PcFreeWWDRG3.cer`, 1,109 B, SHA-256 `dcf21878…`;
`Resources/PcFreeAppleRootCA.cer`, 1,215 B, SHA-256 `b0b1730e…`). A project-built
32,936 B arm64 dummy executable (`Resources/PcFreeDummyExecutable`, from
`int main(void){return 0;}`) exists only to let plumesign produce the draft
signature that the selfsign step replaces. Modifications from upstream: the Rust
implementation (which uses the `ring` crate) was reimplemented in C# for the
launcher using .NET RSA/SHA-256; there is no Rust `ring` dependency, no S2Arm
runtime, Switch engine, game code, key material or game assets; the Apple
certificates are public and unmodified; the dummy executable is project-built.
Attribution and port record: `tools/pcfree-selfsign/README.md`, the file header of
`PcFreeSelfSign.cs`, and `NOTICE`.

#### 2.9.3 Endorsement and distribution

No endorsement by the S2Arm contributors is implied. The port is used only when a
user exports a PC-free package from the launcher; the iOS app contains no S2Arm
code. The 0.7.0 release must ship the updated `NOTICE`, `THIRD_PARTY_LICENSES.md`,
`THIRD_PARTY.md`, `licenses/Apache-2.0.txt` and `licenses/s2arm/NOTICE` (the full
upstream S2Arm NOTICE) in the release packages; launcher packaging and
verification must include `licenses/s2arm/NOTICE` before release. The 0.7.0 release
record is to be completed at release.

## 3. Corresponding source and build instructions (GPLv3)

For every release from 0.6.1 on:

- **Corresponding source**: the complete source of the published binaries is this public
  repository, https://github.com/HFYKratos/3ds2apple, at the git tag matching the release, plus
  the GitHub-generated source archive of that tag. The Azahar/Citra-derived local-wireless and
  related service code (group 0012 of the 13-group stack; the former 0025–0080 layers plus
  L4-2a/b/c, L4-3, L4-4 and the 0.6.3 local-writeback update) and the Azahar screen-layout
  rules / Hybrid + global-Swap geometry (group 0013 and the Swift app, section 2.5) are
  tracked in the repository like all other source, and the upstream commit, ported/modified
  files and modifications are recorded in section 2.5. The 0.6.4 independent NFC/NFP
  (amiibo) rewrite (group 0007) is tracked in the repository like all other source, with the
  Azahar GPLv2-or-later NFC HLE files as behaviour reference only and its reference files,
  modification record and release record in section 2.6. The 0.6.5 user-key crypto update
  to group 0007 (independent Rust AES-128-CTR/HMAC-SHA256/DRBG implementation; amiitool MIT
  and Azahar amiibo_crypto/hw-aes behaviour references) and the 0.6.5 overlay tilt change
  are tracked in the repository and recorded in section 2.7. The 0.6.6 three-axis motion
  and cheat-engine alignments (new groups 0014-motion-3axis.patch and 0015-cheats.patch;
  independent Rust implementations with Azahar/Citra GPLv3-or-later/GPLv2-or-later
  behaviour references; no new crates) are tracked in the repository and recorded in
  section 2.8.
- **Build instructions** (no credentials or private components are required):
  - `CONTRIBUTING.md` (development and release rules), `scripts/README.md` and the launcher
    READMEs (`launcher/windows`, `launcher/macos`, `launcher/linux`) for building the launchers and
    the release packages;
  - `ios/app/README.md` for the iOS app. The runtime is built by `scripts/build-zakuro-ios.sh` (or
    `scripts/build-linked-ios-lib.sh`), which fetches pinned Zakuro `14e5786` and applies
    `ios/zakuro-ios/patches/*.patch` in order through `scripts/lib/zakuro-patches.sh`;
    `ios/zakuro-ios/patches/GROUPS.md` lists all 13 groups (0001–0009 are the original functional groups, 0010/0011 are the project's own UDS protocol/auth groups, 0012 is the Azahar/Citra-derived local-wireless group — the former 0025–0080 plus L4-2/L4-3/L4-4 and the 0.6.3 local-writeback update — and 0013 is the project's presenter group, containing the project-original GPU skin filters and the Azahar-aligned Hybrid/global-Swap geometry) and their T1 tree hashes; release builds set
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
the third-party licence files under `ThirdParty/Impactor/` and `Bin/llvm/LICENSE.TXT`. From 0.7.0,
the packages additionally carry `licenses/s2arm/NOTICE` (the full upstream S2Arm NOTICE; see
section 2.9), and launcher packaging/verification must include it before release.

## 5. Third-party components and preserved licence texts

The full machine-generated inventory and the licence texts of all third-party components are in
[`THIRD_PARTY.md`](THIRD_PARTY.md). Existing third-party licence texts are preserved in this
repository and in the packages; nothing was removed for the relicensing. In summary:

| Component | Licence | Notes |
|---|---|---|
| Azahar Emulator / Citra Emulator Project (NWM_UDS) | GPL-3.0-or-later | Translated/ported since 0.6.1 (group 0012 of the 13-group stack, the former 0025–0080 layers plus L4-1, L4-2a/b/c, L4-3 and L4-4; 0.6.3: group 0012 local-writeback update, section 2.5.1); attribution and modifications in section 2 |
| Azahar Emulator (Android touch-overlay defaults; screen layout and Hybrid geometry) | GPL-3.0-or-later (Android `ScreenLayout.kt` GPLv2-or-later, used under GPL-3.0-or-later) | Default on-screen control set/layout data and vector button components since 0.6.2; screen-layout presets and Hybrid / global-Swap geometry since 0.6.3 (Swift layout module and group 0013 presenter geometry); attribution and modifications in sections 2.4 and 2.5.2–2.5.3; no code or assets copied |
| Azahar Emulator — NFC/NFP (amiibo) HLE behaviour and 0.6.5 user-key crypto reference | GPLv2-or-later upstream files (yuzu 2022 / Citra 2016–2025 / Azahar; behaviour reference only) | Since 0.6.4, the independent Rust NFC/NFP rewrite (group 0007); since 0.6.5, also the independent user-key crypto (AES-128-CTR, HMAC-SHA256, DRBG) with Azahar `amiibo_crypto.{cpp,h}` (yuzu 2022 GPLv2-or-later, portions 2017 socram8888/amiitool MIT) and `hw/aes/key.{cpp,h}` (key.cpp GPLv3-or-later, key.h GPLv2-or-later) at commit `9103e90217ea1ca7252dd03e2cc73d366fe0c91f` as behaviour references only; no C++/C source copied; sections 2.6/2.7 |
| Azahar Emulator — amiibo_crypto and hw-aes key handling (0.6.5) | GPLv2-or-later / GPLv3-or-later (amiibo_crypto: yuzu 2022 GPLv2-or-later with portions 2017 socram8888/amiitool MIT; key.cpp GPLv3-or-later, key.h GPLv2-or-later; behaviour reference only) | Behaviour reference for the 0.6.5 independent Rust user-key crypto (key-file layout, AES-128-CTR, HMAC-SHA256, DRBG); no source, test vectors, real keys or real ciphertext copied; section 2.7.1 |
| Azahar Emulator / Citra Emulator Project — three-axis motion / HID behaviour reference (0.6.6) | GPLv3-or-later / GPLv2-or-later upstream files (Citra 2015–2026 / Azahar; behaviour reference only) | Since 0.6.6, the independent Rust three-axis motion support (group 0014-motion-3axis.patch; `crates/zakuro-core/src/services/hid.rs`, `crates/zakuro-core/src/replay.rs`, `crates/zakuro/src/input.rs`, `InputState.motion`, overlay `zk_set_motion`) follows Azahar's `src/core/hle/service/hid/` files (`hid.*`, `hid_user.*`, `hid_spvr.*`, `motion_emu.*`, `ndk_motion.*`; `configure_motion_touch.*` UI/settings reference; `string_util.cpp` string-handling reference) at commit `9103e90217ea1ca7252dd03e2cc73d366fe0c91f`; no C++/Qt source, UI files or test vectors copied; section 2.8.1 |
| Azahar Emulator / Citra Emulator Project — cheat-engine and editor behaviour reference (0.6.6) | GPLv2-or-later upstream files (Citra 2018–2026 / Azahar; `configure_cheats.*` Citra/Lime3DS; behaviour/format reference only) | Since 0.6.6, the independent Rust cheat engine and in-game editor (`crates/zakuro-core/src/cheats.rs`, `ios/zakuro-ios/src/cheats.rs`; group 0015-cheats.patch) align Gateway/text-format behaviour with `gateway_cheat.*`, `cheats.*`, `cheat_base.*` and the Android/desktop cheat flows (`src/android/app/src/main/jni/cheats/cheat.cpp`, `cheat.h`, `cheat_engine.cpp`; `configure_cheats.cpp`/`.ui`) at commit `9103e90217ea1ca7252dd03e2cc73d366fe0c91f`; user-supplied files only, no bundled/downloaded database; no C++/Qt/Android source, UI files, vectors or cheat data copied; section 2.8.1 |
| Zakuro | MIT | HLE runtime and PICA200 renderer patches |
| 3dsrecomp | MIT (declared in Cargo.toml) | Build tool only; pinned revision; not vendored |
| MoltenVK 1.4.2 | Apache-2.0 | Unmodified framework; licence text at `licenses/Apache-2.0.txt` and in `THIRD_PARTY.md` |
| LLVM/Clang/LLD 23.1.7 | Apache-2.0 WITH LLVM-exception | Bundled build tool; licence ships alongside the tools |
| Impactor v2.7.3 / plumesign | MIT | Bundled unmodified in the Windows launcher; texts in `licenses/impactor/` |
| apple-codesign 0.29.0 | MPL-2.0 | Embedded in Impactor; text in `licenses/impactor/` |
| idevice (tools/devpush) | MIT | Pinned commit `d32c8189c51c2789496b0768039419c3705498c3` (v0.1.68) |
| S2Arm | Apache-2.0 | API-usage reference for the device bridge and design reference for Local Play; since 0.7.0 the launcher's PC-free GamePack self-signing code (`PcFreeSelfSign.cs`) is ported/adapted from S2Arm `pack/selfsign` (Copyright 2026 S2Arm contributors); attribution and modifications in section 2.9, `NOTICE` and `tools/pcfree-selfsign/README.md`; upstream NOTICE in `licenses/s2arm/NOTICE`; not vendored as upstream source |
| amiitool (amiibo tag algorithms) | MIT | Historical attribution and 0.6.5 behaviour reference: the pre-0.6.0 `0031-amiibo-nfc-live-tag.patch` crypto path referenced amiitool; the 0.6.0–0.6.3 0007 was already decrypted-only and 0.6.4 had no crypto or keys; since 0.6.5, the independent Rust user-key crypto uses keygen.c, drbg.c and amiibo.c only as an algorithm/format behaviour reference (no C code, test vectors, real keys or real ciphertext copied; section 2.7.1); MIT text retained in `THIRD_PARTY.md` |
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
  source comments and in section 2 of this file (2026-12-16); the 0.6.3 group 0012
  local-writeback update, the Azahar screen-layout alignment and the group 0013 presenter/filter
  work are recorded in the patch comments, the Swift layout header and section 2.5
  (2026-12-19/21); the 0.6.4 NFC/NFP rewrite and its Azahar GPLv2-or-later behaviour reference
  are recorded in section 2.6.1 (independent implementation, no source copied; the 0.6.4
  release had no crypto or keys), and the historical amiitool attribution is corrected
  there; the 0.6.5 user-key crypto (independent Rust AES-128-CTR/HMAC-SHA256/DRBG
  implementation; amiitool MIT and Azahar amiibo_crypto/hw-aes behaviour references; no new
  crates) and the overlay tilt change are recorded in section 2.7.1 (2026-12-22); the 0.6.6
  three-axis motion (new group 0014-motion-3axis.patch; independent Rust HID/motion
  input with Azahar GPLv3-or-later/GPLv2-or-later behaviour references) and cheat-engine
  alignment (new group 0015-cheats.patch; independent Rust engine/editor with Azahar/Citra
  GPLv2-or-later behaviour references) are recorded in section 2.8.1 (2026-12-23); the
  0.7.0 S2Arm Apache-2.0 port (`PcFreeSelfSign.cs`, adapted from `pack/selfsign`) carries
  the S2Arm copyright/NOTICE, a modification notice and the Apache-2.0 licence text
  (`licenses/Apache-2.0.txt`); the full upstream S2Arm NOTICE is included at
  `licenses/s2arm/NOTICE` and is recorded in section 2.9 and `NOTICE` (2026-12-29);
  this file records the modification classes.
- **No added restrictions (§7)**: no EULA, DRM, anti-circumvention or other restrictions are added.
- **Trademarks**: 3ds2apple is not affiliated with, endorsed by or sponsored by Nintendo; no
  Nintendo ROMs, keys, BIOS, system files, fonts or game assets are distributed.
- **Third-party licences preserved**: all existing third-party licence texts and source links
  remain in `THIRD_PARTY.md`, `licenses/` and the release packages.

## 7. Questions

Open an issue or discussion at https://github.com/HFYKratos/3ds2apple. This document is a
compliance record, not legal advice; the licence texts govern.
