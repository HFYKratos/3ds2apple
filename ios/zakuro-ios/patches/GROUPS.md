# Zakuro patch groups

> 维护者：gpu；最后更新：2026-12-16。
> 原合并前 Zakuro base：`14e5786904727f8438600741e6b74b65be5e9f42`（40 个原始 patch）；clean base tree `5ed9e349619744f5a3e1495273089427dd0b0d9a`。
> **当前 18 个 group patch**：0001–0009 是原 40-patch 体系的功能合并组（**本次未改，sha256 逐一相同**）；**0010–0015 是 2026-12-16 二次合并**——旧 80-group 序列中的 0010–0080（71 个增量 patch）按连续区间 net diff 合并为 6 个功能大类，并按用户补充要求删除最终树中残留的 dead 实验代码（见“删除 vs 保留”）。**0016 = L4-2a（2026-12-16 新增，wire 对齐 + golden）**；**0017 = L4-2b（2026-12-16 新增，状态收敛/0x000F/去 0x0010 0x88B6/Destroy node_info/scan 回包）**；**0018 = L4-2c（2026-12-17 新增，W1a join-order fix：EAPoL 时 early 0x88B6 先于 c2）**。
> 旧 80-group 序列保留在 git 历史（main `c1fbe44`）及旧轮证据（`azahar-p1a/`、`azahar-p1b/`、`azahar-l4-1/`、`full-uds-*`）；本目录工作树只保留 18 个 `.patch`。**L4-2 新 group 从 0016 开始（round 0016）**。

## 规则
1. group patch 必须按编号顺序 apply；不得重排、拆分或跳过。
2. 修改 patch 前先查本文件：与现有 group 文件/函数重合或相关，直接改原 group patch；只有完全无关才新增 group。
3. 任何 group 内容变更都要重跑：clean 14e5786 strict apply、tree hash、iOS app/shell 构建、KBR 8min + MHXX O2/Oz + FE/Ocarina/MH3G 矩阵 smoke（构建/发布门由 Lead/用户批准；gpu 负责 patch/tree/单测验证）。
4. **二次合并等价性**：纯分区合并阶段（保留旧 80 行为）T1_15 == 旧 T1_80 `0b88047f…`；随后按用户要求删除 final 树残留 dead code 后 **新 T1_15 = `11921f37368d88614c86a2fea767b8f13c34c3b3`**（相对旧 T1_80 只含 2 文件 +6/−35 的 dead cleanup；见“删除 vs 保留”与证据 `cleanup-dead-code.patch`）。不得借合并/清理改变其它行为。
5. 已发布 tag/资产/shell 不改；本目录变更走新版本。

## Groups（apply 顺序）

| # | patch | 原始 patch / 旧 group | 文件/函数区域 | owner |
|---|---|---|---|---|
| 1 | 0001-vulkan-presenter.patch | 0001,0002,0008-0010 | MoltenVK instance、pipeline cache、presenter layout/viewport/rotation、gpu lib | gpu |
| 2 | 0002-gpu-diagnostics-vertex.patch | 0003-0007,0013-0020 | Rasterizer 的 profiling/sort/draw class/fragment build、vertex fetch/probe/attribute/stall、texture copy/readback | gpu |
| 3 | 0003-rom-streaming.patch | 0021-0022 | services/fs prefix read、zakuro-fs prefix stream/window cache | gpu |
| 4 | 0004-texture-pack.patch | 0023-0026,0029 | gpu pack 的 memory/hash、HD streaming、HD A4 skip、coverage、flip | gpu |
| 5 | 0005-linear-memory-dlc.patch | 0027-0028 | svc/loader linear heap region、DLC title probe/diagnostics | gpu |
| 6 | 0006-settings-compliance.patch | 0011,0030,0032 | enhancements LIST 移除（合规）、camera/cfg/console settings、system profile | gpu |
| 7 | 0007-amiibo-nfc.patch | 0031,0033,0037,0038 | amiibo/nfc live tag、decrypted dump、identity-only、decrypted-only | gpu |
| 8 | 0008-shared-font-home.patch | 0034-0036,0039 | shared font path/CJK/user block、home symbol glyph | gpu |
| 9 | 0009-runtime-kbr.patch | 0040-0041 | render scale reload；Kernel::end_wait AddressArbiter waiter 清理（KBR fix） | gpu |
| 10 | 0010-uds-protocol-foundation.patch | 旧 0010–0017（8 组） | **UDS 协议底座**：uds-trace v4、host lifecycle（early Join 排队/重放）、独立 AES-CCMP/LLC/SecureDataHeader/NodeMap、auth/beacon（shared page/identity/LinkPhase/encrypted beacon/Decrypt）、payload trace v6、pending-data/fresh-session、beacon D2c（MD5+AES-CTR） | gpu |
| 11 | 0011-uds-auth-identity-services.patch | 旧 0018–0024（7 组） | **UDS 鉴权/身份/服务**：host-ready signal、LLC/SecureData+trace7、EAPoL Start/Logoff association、friend-code seed（room MAC）、host-only friend seed、console id（cfg 0x00090000 按 room MAC 派生）、svc 0x29 GetHandleInfo + nwm::SOC GetMACAddress | gpu |
| 12 | 0012-azahar-l1-l3.patch | 旧 0025–0028（4 组） | **Azahar L1–L3 翻译**：L1 wire/identity/beacon/data/transport、L2a session/auth/assoc/EAPoL/NodeMap、L2b nwm::UDS 路由切 Air/session、L3 SecureData/CCMP/AAD/sequence + SendTo/Pull/Bind 数据面；**dead cleanup：删 `Session.received_beacons` 重复队列（beacon 已在 `UdsState.beacons`）/`MAX_BEACON_FRAMES`/Beacon 收集分支** | gpu |
| 13 | 0013-azahar-readiness-route.patch | 旧 0029–0068（40 组） | **Azahar 就绪/占位/路由迭代（net）**：host/guest ready、appdata barrier→visible appdata 0x88B6、early-auth replay、warmup/placeholder/real-auth identity、guest node2/peer、guest-network writeback、fast keepalive/112 实验（0043–0047，后 disabled）、Begin peers1/self-node、pre-Set beacon、first52/node2 隐藏/切换等；40 个实验多数互相撤销，net 只保留 S28→S68 最终状态；**dead cleanup：删 0054 的 `GUEST_FIELD_NORMALIZATION_ENABLED=false` 死分支** | gpu |
| 14 | 0014-azahar-clean-route-p1a.patch | 旧 0069–0078（10 组） | **Azahar 干净握手链 + P1a（net）**：0069 host 40/112 burst、0070 postset first176 count1、0071 internal1-ready-node2-on-first52、0072 flush-before-signal、0073 guest-network-ready-176、0074 guest-176-delivery-hold、0075 early-52-c1-hold-40-112、0076 synthetic-first-c2-52-counter、0077 real-c2-before-held-40-112、0078 host-lifecycle parity（Begin 单次 host-ready/4 槽/429B/EAPoL→c2/native guest） | gpu |
| 15 | 0015-frd-l4-1.patch | 旧 0079–0080（2 组） | **FRD + L4-1 + 收尾死代码清理**：0079 FRD 0x001C/静态 stub/未知成功；0080 L4-1 命令语义（0x0002/3/4/5/7/9/C/D/F/13/1A/表外/unknown、bind 事件）、FRD 全表（Login 500ms/FrdState/值/shape）、nwm::SOC 未知成功、删 defer/stale/placeholder/fast/旧 Wireless 变体/accept_join/uds_eapol.rs；**dead cleanup：删旧 custom-Join 遗留 `UdsState.passphrase` 字段/读写（host trace 用局部 `passphrase_len`，输出不变）与未构造的 `LinkPhase::{Associating,Eapol}` 变体** | gpu |
| 16 | 0016-azahar-l4-2a-wire.patch | 新（L4-2a，2026-12-16） | **L4-2a wire 对齐 + golden pcap**：Auth 6B（去 40B NodeInfo）；EAPoL NodeInfo id@0x20；Logoff client_mac=0 + 空槽；BeaconData bitmask=0 + CTR u32_le；首 beacon Begin+102.4ms；去 node2 归一化（0058/0062/0064 行为移除，seed 原样保留）；Auth 重传/满员顺序；spectator NodeIDSpec=0；0x0011 size=0/过小 input shape；Scan 参数 trace；golden fixtures + 4 个逐字节测试（含完整 429B beacon/握手）。**不改状态机结构/数据面/CCMP**；0017 续 | gpu |
| 17 | 0017-azahar-l4-2b-state-lifecycle.patch | 新（L4-2b，2026-12-16） | **L4-2b 状态收敛 + 生命周期/scan 回包**：删 `UdsState.node_map` 重复缓存（node_map() 从 peers 派生）；0x000F mapped-buffer 回包（normal=1/translate=2，w2=desc/w3=address，事件不 signal）；0x0010 去 0x88B6（只更新 appdata，下一 beacon 携带）；Destroy 保留 node_info/network_info（清 node_map/binds/status）；scan 回包形状；READY join-time 0x88B6/0073–0077 fallback 保留到 L4-3；不改数据面/CCMP | gpu |
| 18 | 0018-azahar-l4-2c-early-guest-sync.patch | 新（L4-2c，2026-12-17） | **L4-2c 0017 W1a join-order 修复**：host EAPoL guest-joined 时在 NodeMap/Logoff 后、`signal_status`（host game c2）前向新 guest 发 early 0x88B6（post-EAPoL network：total_nodes=2+appdata）；`host_guest_synced=true`；READY 仍发 beacon + 保留 `host ready sync` trace，但跳过重复 0x88B6（未 early 时 fallback）；SetAppData 仍不发 0x88B6；0x000F/Destroy/state/0016 wire 不变 | gpu |

## 二次合并（0010–0015）映射与边界 T1

- **方法**：clean base `14e5786`（tree `5ed9e349…`）按顺序 apply 旧 0001..0080，在各区间边界提交树；`git diff 起点树 终点树` 生成单一 net patch（保持 apply 顺序）；新区间 = `0001–0009`（旧文件原样）+ `0010–0015`。在区间终点树按“删除 vs 保留”删除 dead code 后重新生成受影响的 net patch（0012/0013/0015 及其后的边界树），因此 0010/0011 与纯合并结果相同。
- **区间映射与边界 T1**（新边界 = 旧边界 + 截至该点的 dead cleanup；旧边界 T1 仅作历史对照）：

| 新 group | 新 patch | 旧 groups | 旧边界→新边界 | 新边界 T1 | 旧边界 T1（历史） | 说明 |
|---|---|---|---|---|---|---|
| 10 | 0010-uds-protocol-foundation.patch | 0010–0017 | S9→S17 | `2f16dc1ba1e5e01ee46abbb22b01003072ad1b5f` | 旧 T1_17 = 同值 | 无 cleanup；旧 T1_10–16 为区间内部 |
| 11 | 0011-uds-auth-identity-services.patch | 0018–0024 | S17→S24 | `76f48352d018494dadc83cffc77be720bccb288e` | 旧 T1_24 = 同值 | 无 cleanup；旧 T1_18–23 为内部 |
| 12 | 0012-azahar-l1-l3.patch | 0025–0028 | S24→N28 | `e79f00638102369d58f03adb2677bc5ffff1e914` | 旧 T1_28 = `212d6316…` | +删 `Session.received_beacons` |
| 13 | 0013-azahar-readiness-route.patch | 0029–0068 | N28→N68 | `565dd70a31a1b33b526bc0b88f427892ad4dba30` | 旧 T1_68 = `ed875724…` | +删 0054 死分支 |
| 14 | 0014-azahar-clean-route-p1a.patch | 0069–0078 | N68→N78 | `c58265a3ac4201224e32b8bf66fa3066a58220f7` | 旧 T1_78 = `bc950f1e…` | 携带前述 cleanup；旧 T1_69–77 为内部 |
| 15 | 0015-frd-l4-1.patch | 0079–0080 | N78→N80 | **`11921f37368d88614c86a2fea767b8f13c34c3b3`** | 旧 T1_80 = `0b88047f…` | +删 `UdsState.passphrase`/未用 `LinkPhase` 变体；**旧 T1_80→新 T1_15** |

- **0001–0009 不变**：T1_9 = `d2f8df161ddbb30b774e3a0943857b0d81ae59d8`（新旧相同）；sha256 与旧 main `c1fbe44` 逐一一致。
- **历史 T1_77–80 说明**：
  * 旧 T1_77 `81cbd9d4…` / T1_69 `a0983e60…` = 新 0014 区间内部历史点；旧 0077/0073 壳、IPA 与证据归档在 `azahar-0073…azahar-0077`；
  * 旧 T1_78 `bc950f1e…` → 新边界 `c58265a3…`（新 0014；仅 dead cleanup 差异）；旧 0078 壳/IPA `368514ab…` 与 `azahar-p1a/g1-0078` 归档；
  * 旧 T1_79 `df90ce71…` = 新 0015 区间内部历史点（0079）；旧 0079 壳/IPA `a8f9299b…` 与 `azahar-p1b/`、`azahar-p1a/g1-0079`、`g2` 归档；
  * 旧 T1_80 `0b88047f…` → **新 T1_15 `11921f37…`**（仅 dead cleanup 差异）；**旧 0080 壳/IPA `70563ed6…`、`azahar-l4-1/`、`rounds/0080.json` 保留为 pre-cleanup 行为基线**；
  * 旧 80-group patch 与各旧轮 T1 完整留在 git 历史 `c1fbe44` 与旧证据，只读保留。
- **后续**：L4-2 从 **0016** 开始（round 0016）：0016 = L4-2a（wire/golden）；0017 = L4-2b（状态收敛/0x000F/0x0010/scan 回包/Destroy/清理）；0018 = L4-2c（W1a 0017 early 0x88B6 顺序修复）。docs/NOTICE 发布前同步 18 组编号与映射。

## L4-2a（0016，task-48，2026-12-16）

- **范围**：golden pcap 审计发现 7 项真实 wire 偏差并修复（Auth 6B / EAPoL NodeInfo id@0x20 / Logoff client_mac=0+空槽 / BeaconData bitmask=0+CTR u32_le / 首 beacon Begin+102.4ms / 去 node2 归一化 / Auth 重传+满员顺序），另加 spectator NodeIDSpec=0、0x0011 size=0 shape、Scan 参数 trace；状态机结构、0x000F mapped-buffer/event、0x0010 去 0x88B6、Destroy node_info、scan 回包形状留 0017。
- **与既有 group 的关系**：0015 基线保留可回退；本轮为**新的 L4-2 阶段**且需保留 0015 行为对照，故**新增 0016**，不改 0001–0015 内容（sha256 不变）。涉及旧实验的去留：**0058 self-node 注入、0062/0064 node2 归一化** 被 0016 移除（seed 原样保留，golden Logoff 证明 Azahar 不改写；W1b B=host/A=guest 若需 shim 在 0017 加最小 shim）；**0035 pending_air**（Auth 6B 排队/重放）、**0039–0042/0078 0x88B6/READY**、**0073–0077 fallback/hold/rewrite/flush** 仍保留（0017/L4-3 处理）。
- **patch**：`0016-azahar-l4-2a-wire.patch`，795 行，sha256 `14cdfed0cf919900d7973a201aecc7c720d7d74f24b85c6aa005bf2cabef9fd0`；14 文件 +392/−119（`uds.rs`、`uds_azahar/{session,data,beacon}.rs`、`uds_beacon_crypto.rs` + 9 个 `testdata/` fixtures）。
- **T1**：T1_15 `11921f37368d88614c86a2fea767b8f13c34c3b3` → **T1_16 `cf16c743ffad45fad83641335a3022e2287d2b98`**；clean base `5ed9e349…` + 0001..0016 strict **16/0/0**；reverse 0016..0001 → clean base、forward → T1_16（roundtrip PASS）。
- **测试**：UDS **57/57**（+7：golden×4、spectator、auth 重传/满员、GetAppData edge）；full **236 pass + 1 既有 loader fixture**（与 0015 基线 229+1 相同）；`cargo check` 0；golden 4/4 含完整 429B beacon 逐字节（`UDS_GOLDEN_DIR`）。
- **markers**：预期与 0015 完全一致（new 20/retained 36/gone 42/literals 1；core rlib 已验，launcher IPA 复验）；`host network ready appdata_len=` 改由 SetApplicationData 输出（语义=下一调度 beacon，非立即发）。
- **证据**：`verification-0.6.1/local-play/real-game/uds-trace/azahar-l4-2/`（README/golden_extract.py/golden-fixtures/logs/patch/T1/sha256）。

## L4-2b（0017，task-49，2026-12-16）

- **范围**：① 删除 `UdsState.node_map` 重复缓存，改为 `node_map()` 从 `peers` 派生（Auth/Assoc/EAPoL/NodeMap/node_info/network 权威仍是 `uds_azahar::Session`；`status/peers/network` 仍为 title-visible/legacy 投影与 0073–0077 兜底，彻底消除留 L4-3）；② 0x000F mapped-buffer/event 回包（`MakeBuilder(1,2)`；w2=请求 descriptor、w3=地址；事件不 signal；scan 数据直写）；③ 0x0010 去 0x88B6（SetApplicationData 只更新 appdata，下一 beacon 携带；guest ConnectNetwork2 buffer 不再被写）；④ Destroy 保留 node_info/network_info（新增 `destroy()`；清 node_map/binds/status/beacons，node_id 保留、status=NotConnected/reason=0；GetNodeInformation 仍答）；⑤ scan 回包形状（mapped reply + 既有 header/entry 布局）。
- **去留**：0035 pending_air 保留；0058/0062/0064 已由 0016 移除；0073 guest 0x88B6 写回 + **READY join-time 一次性 0x88B6/beacon 保留**（HLE-only 安全垫，W1 验证无 0x88B6 仍可联机后 L4-3 移除）；0074–0077 fallback/hold/rewrite/flush、0069a 40/112、0039–0042 保留到 L4-3；0x0014/0x0017/Bind channel_data/CCMP/Deauth 留 L4-3。
- **patch**：`0017-azahar-l4-2b-state-lifecycle.patch`，332 行，sha256 `80ae1797e299a1ebd559b1315a3c1c87209b9cf818340367f6823be86845ddfb`；仅 `crates/zakuro-core/src/services/uds.rs` +138/−33。
- **T1**：T1_16 `cf16c743…` → **T1_17 `8e20c4b329735b16893129c81252d9ac134d5795`**；clean base `5ed9e349…` + 0001..0017 strict **17/0/0**；reverse 0017..0001 → clean base、forward → T1_17。
- **测试**：UDS **58/58**（+1 SetAppData 无 0x88B6）；golden 4/4；full **237+1 既有 loader**（基线 229+1）；cargo check 0。**markers 预期不变**（new 20/retained 36/gone 42/literals 1；core rlib 已验）。
- **参考树**：`/mnt/data/tmp/uds-0016-ref`（T1_16）、`/mnt/data/tmp/uds-0017-ref`（T1_17）；工作目录 `/mnt/data/tmp/uds-0017-work` 勿作 ref。证据 `verification-0.6.1/local-play/real-game/uds-trace/azahar-l4-2b/`（含 W1 `room_fill.py`）。

## L4-2c（0018，W1a 0017 join-order fix，2026-12-17）

- **根因**：0017 W1a（A=host/B=guest）B 无 52/112/40/268、无法进厅。0079 G2 的 c2 前 0x88B6 是 **READY sync**（A `tx291+host ready sync` 07.831，c2 07.833，早 2ms），不是 SetAppData 即时（后者在入厅后 14.414）；0017 中 c2 03.478 早于 READY sync 03.495（17ms）→ B 先收 c2，ConnectNetwork2 buffer 仍 scan 的 total_nodes=1 → 拒收；READY 291/synced 晚 32ms。Azahar 无 READY/0x88B6；host EAPoL→NodeMap/Logoff/event→host game c2；我方 guest 需 buffer 先含 join 后 network。
- **修复**：host EAPoL guest-joined 分支在 `sync_azahar` 后、`signal_status` 前向新 guest 发 early 0x88B6（post-EAPoL network：total_nodes=2+appdata；`host_guest_synced=true`）；READY 仍发 beacon + `host ready sync post-Set network` trace，但跳过重复 0x88B6（未 early 时 fallback）；SetAppData 仍不发 0x88B6；0x000F/Destroy/state 收敛、0016 wire/golden、0035/0073–0077 均不动。
- **patch**：`0018-azahar-l4-2c-early-guest-sync.patch`，187 行，sha256 `abfa99e36a60dede31b09e951a9a83411110c270c3e0766a93d815de061e8bf6`；仅 `uds.rs` +99/−16。
- **T1**：T1_17 `8e20c4b3…` → **T1_18 `97a99c7d92cbe76f0c082df4c96c698953fd9ff6`**；clean base + 0001..0018 strict **18/0/0**；roundtrip PASS。
- **测试**：UDS **59/59**（+1 `eapol_early_guest_sync_updates_guest_buffer_before_c2`）；golden 4/4；full **238+1 既有 loader**；cargo check 0；**markers 预期不变**（20/36/42/literals 1；core rlib 已验）。
- **参考树**：`/mnt/data/tmp/uds-0018-ref`（T1_18；`uds-0017-ref`=T1_17、`uds-0016-ref`=T1_16）；工作目录 `uds-0018-work`；证据 `azahar-l4-2c/`。
- **W1 判据**：A NodeMap→Logoff→**early tx291**→c2；B early `room rx 291`/`guest appdata synced` 在 `first 176` 之前→c2→**tx52**；`guest appdata synced` 总数=1（READY 跳过重复）、A `tx291`=1、`host ready sync`=1（READY，beacon only）；SetAppData 无新增 291/272；容量 2/8、满员 8/8、9th refusedFull 同前。



## 删除 vs 保留（2026-12-16 审计，task-41）

### A. 合并自然消失（旧 patch/实验被后续覆盖，net diff 不包含；旧文件仅 git 历史）
- 旧 0010–0080 共 71 个 patch 文件（含 0043–0047 fast keepalive/112、0048–0067 warm-up/placeholder/pre-set/hidden-node2/first52/node2 隐藏/切换等实验链，0029–0068 共 40 组大量互相撤销）；旧 0080 已删的 defer/stale/placeholder/fast 字段/旧 Wireless 变体/`uds_eapol.rs` 等。
- 0080 当时已退役的 3 个 UDS 测试 + `uds_eapol.rs` 2 个旧测试不在本树中；本树测试基线仍为 UDS 30 / services 15 / Azahar 16 / p1a 2 / two_consoles 1 / full 229+1。

### B. 本轮额外删除的 dead code（导致 T1_80→T1_15；2 文件 +6/−35；`cleanup-dead-code.patch`）
1. `uds_azahar/session.rs`（并入新 0012）：删 `Session.received_beacons: VecDeque<WifiPacket>`、`MAX_BEACON_FRAMES`、`VecDeque` import、初始化/clear/`PacketType::Beacon` 收集分支（改为空 arm+注释）。该队列从未被读取/测试；beacon 实际由 `handle_air` 收集到 `UdsState.beacons` 供 scan 使用。
2. `uds.rs`（并入新 0013）：删 0054 的 `GUEST_FIELD_NORMALIZATION_ENABLED: bool = false` 常量与 `if` 块（52/112 字段清零分支从未启用；0054 后一直 false）。
3. `uds.rs`（并入新 0015）：删旧 custom-Join 遗留的 `UdsState.passphrase` 字段 + host/join 写入 + end clear（0080 删 `accept_join` 后已无功能读取；host begin trace 改用局部 `passphrase_len`，输出值/格式不变）+ 从未构造的 `LinkPhase::{Associating,Eapol}` 变体。
- **T1**：旧 T1_80 `0b88047f14ffec44d76b5c269987b3e9916b1f19` → 新 **T1_15 `11921f37368d88614c86a2fea767b8f13c34c3b3`**；`uds.rs` blob `0fb57280…`→`c2462963…`；`session.rs` blob `c4412e5b…`→`7fd439eb…`。
- **markers**：trace 字面量集合 85→85 **完全一致**（无 new/gone）；0080 的 new/retained/gone 列表继续适用。
- **测试**：计数不变（UDS 30/services 15/Azahar 16/p1a 2/two_consoles 1/full 229+1）；仅 T1/uds blob 变化。

### C. 保留（理由；待后续阶段）
- **0073–0077 fallback/hold/rewrite/synthetic/real-c2/flush、0069a host 40/112 burst、0070/0071/0078 pre-guest initial 176+`real_guest`、0035 early-auth `pending_air`、0039–0042/0078 0x88B6/READY/appdata**：仍是活跃/兜底路径且有单测依赖；可能影响 G1/G2，按用户/Lead 要求**保留**到 0017/L4-3（0042/0073 写回、0074–0077 fallback 与其测试届时一起处理）。
- **0058 self-node、0062/0064 node2 normalization**：**0016 已移除**（guest seed 原样保留；golden Logoff/GetNodeInfo 验证）；若 W1b（B=host/A=guest）因 guest 实际 node high-bits 被 host 游戏拒收，则在 0017 评估最小 shim（只在必要角色/数值下改 high bits）或回退 0015 基线。
- **0017 已处置**：`UdsState.node_map` 删除；0x000F mapped-buffer 回包；0x0010 去 0x88B6；Destroy 保留 node_info；scan 回包。 **0018 已处置**：EAPoL early 0x88B6 先于 c2（READY 重复跳过）；READY/0x88B6 兜底仍在（L4-3 可移除）。**仍保留**：0035 pending_air、READY join-time 0x88B6/beacon、0073 guest 写回、0074–0077 fallback/hold/rewrite/flush、0069a 40/112、0039–0042（L4-3 清理）；`UdsState.status/peers/network` 投影与剩余兜底路径（L4-3/后续收敛）。
- **legacy `beacon()`/`node_bytes()`/`beacon_nodes`**：`beacon_nodes` 仍被 `DecryptBeaconData` 使用；`beacon()`/`node_bytes` 仅布局/契约单测引用；L4-2 统一 beacon 路径时处理。
- **`link_phase`/`association_id`/`node_map_generation`/`status_events`**：旧内部 phase/NodeMap 状态与 trace/单测依赖；L4-2 单状态机收敛时处理。
- **`secure_sequence` 与 CCMP**：当前数据面仍启用；按 Lead 决策保留到 L4-3 验证明文数据帧。
- **`uds_azahar::transport` 未用 helper、`uds_azahar` 其它未被生产调用的 Azahar 函数**：L4-2 接入/清理，不是实验残留。
- **`UdsState` fallback 字段与 `session` 其字段**：0073–0077 等见上；`pending_air/pending_data/pending_host_40/network_ready/last_host_appdata/guest_network_pointer` 均被活跃或兜底路径读取。

## 验收记录（2026-12-16，task-41，最终）
- clean 14e5786（tree `5ed9e349…`）+ 0001..0015：**15 applied, 0 already applied, 0 failed**（strict）；边界树逐一匹配：S9 `d2f8df16…`、S17 `2f16dc1b…`、S24 `76f48352…`、N28 `e79f0063…`、N68 `565dd70a…`、N78 `c58265a3…`、N80 `11921f37…`；
- reverse 15→0 → clean base tree `5ed9e349…`；forward 0→15 → **T1_15 `11921f37…`**（roundtrip PASS）；
- 测试（新 15-patch 树）：cargo check 0；UDS 30/30、services 15/15、Azahar 16/16、p1a 2/2、two_consoles 1/1；full lib 229 pass + 1 既有 loader fixture；
- 证据：`verification-0.6.1/local-play/real-game/uds-trace/azahar-patch-consolidation/`（README/mapping/old-patches.sha256/new-patches.sha256/T1/cleanup-dead-code.patch/strict/roundtrip/logs/patches）。
