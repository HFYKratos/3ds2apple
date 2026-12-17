# Zakuro patch groups

> 维护者：gpu；最后更新：2026-12-17。
> 原合并前 Zakuro base：`14e5786904727f8438600741e6b74b65be5e9f42`（40 个原始 patch）；clean base tree `5ed9e349619744f5a3e1495273089427dd0b0d9a`。
> **当前 12 个 group patch（联机整合为 3 个）**：**0001–0009 不动**（原 40-patch 体系功能合并组，sha256 保持不变）；**2026-12-17 二次整合（task-65）**：旧 18-group 的 0010–0018 → **0010-uds-protocol.patch（旧 80-group 0010–0017）**、**0011-uds-auth-identity-services.patch（旧 0018–0024）**、**0012-azahar-localplay.patch（旧 0025–0080 + L4-2a/b/c + L4-3；含临时 0019 的全部内容）**。**不再有 0013–0019 补丁文件**（0013+ 留给未来新功能）；旧 0013–0018 仅保留在 git 历史（`b04c6aa` 及更早）与旧证据/旧轮，只读。
> 旧 80-group 序列与区间边界保留在 git 历史 `c1fbe44` 与旧证据；本目录只保留 12 个 `.patch`。**最终累计树 T1_12 == temp T1_19 `1f0e545d3b458c846b2c2cdcac307ef6e93b3c94`**。

## 规则
1. group patch 必须按编号顺序 apply；不得重排、拆分或跳过。
2. 以后只维护指定功能补丁：联机相关改动在 0010/0011/0012 功能边界内直接改对应 group；只有全新功能才新增 0013+。
3. 任何 group 内容变更都要重跑：clean 14e5786 strict apply、tree hash、单测/golden、构建/KBR/矩阵 smoke（构建/发布门由 Lead/用户批准；gpu 负责 patch/tree/单测验证）。
4. 已发布 tag/资产/shell 不改；本目录变更走新版本。

## Groups（apply 顺序，12 组）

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
| 10 | 0010-uds-protocol.patch | 旧 0010–0017（8 组） | **UDS 协议底座**：uds-trace v4、host lifecycle（early Join 排队/重放）、独立 AES-CCMP/LLC/SecureDataHeader/NodeMap、auth/beacon（shared page/identity/LinkPhase/encrypted beacon/Decrypt）、payload trace v6、pending-data/fresh-session、beacon D2c（MD5+AES-CTR） | gpu |
| 11 | 0011-uds-auth-identity-services.patch | 旧 0018–0024（7 组） | **UDS 鉴权/身份/服务**：host-ready signal、LLC/SecureData+trace7、EAPoL Start/Logoff association、friend-code seed（room MAC）、host-only friend seed、console id（cfg 0x00090000 按 room MAC 派生）、svc 0x29 GetHandleInfo + nwm::SOC GetMACAddress | gpu |
| 12 | 0012-azahar-localplay.patch | 旧 0025–0080（56 组）+ L4-2a（0016）+ L4-2b（0017）+ L4-2c（0018）+ L4-3（temp 0019） | **Azahar 本机联机完整实现**：L1–L3 翻译（wire/identity/beacon/data/transport/session/auth/EAPoL/NodeMap/SecureData 数据面）；P1a 干净握手链（FRD/L4-1）；L4-2a wire 对齐 + golden fixtures；L4-2b 状态收敛/0x000F/0x0010/Destroy node_info/scan 回包；L4-2c early 0x88B6 join-order；**L4-3**：Azahar 明文 SecureData（LLC+SecureDataHeader+payload，seq=0）/每 channel 唯一 Bind+原始帧队列/PullPacket 解析/0x0014/0x0017/Deauth（Eject/Disconnect/Destroy/guest 扩展）/离场重连/多节点；**删除 READY/0x88B5/0072–0077/0035/0069a/pre-guest/Peers/Leave/pending_data/active-CCMP**；`secure.rs`/`uds_ccmp` 保留 documented extension；**保留最小 early 0x88B6（documented deviation）** | gpu |

## 整合映射与边界 T1（2026-12-17，task-65）

- **方法**：clean base `5ed9e349…` 按序 apply 旧 0001..0080，在旧边界 9/17/24 提交树；新 0010 = diff(T1_9→旧 T1_17)、新 0011 = diff(旧 T1_17→旧 T1_24)、新 0012 = diff(旧 T1_24→L4-3 最终累计树 T1_19)。旧 0010–0024 区间无 dead cleanup，边界树与旧 80-group 完全一致；旧 0025–0080 的 dead cleanup + L4-2a/b/c + L4-3 全部落在新 0012。
- **边界**：clean base `5ed9e349…`；**T1_9 `d2f8df161ddbb30b774e3a0943857b0d81ae59d8`**（0001–0009，不变）；**旧 T1_17 = 新 0010 树 `2f16dc1ba1e5e01ee46abbb22b01003072ad1b5f`**；**旧 T1_24 = 新 0011 树 `76f48352d018494dadc83cffc77be720bccb288e`**；**最终 T1_12 `1f0e545d3b458c846b2c2cdcac307ef6e93b3c94`（== temp T1_19 == 旧 80-group T1_80 经 cleanup+L4-2+L4-3 后的累计树）**。
- **旧边界对照**：旧 T1_80 `0b88047f…`（L4-1 前，历史）→ 旧 18-group T1_15 `11921f37…`（dead cleanup）→ T1_16 `cf16c743…` → T1_17 `8e20c4b3…` → T1_18 `97a99c7d…` → temp T1_19 `1f0e545d…` → **T1_12 `1f0e545d…`**。
- **旧 0013–0018**：从工作树删除（仅 git 历史 `b04c6aa`/`c1fbe44` 与旧证据 `azahar-l4-2/`、`azahar-l4-2b/`、`azahar-l4-2c/`、`azahar-l4-1/`、`azahar-p1a/`、`azahar-p1b/`、`rounds/0013–0018` 保留）；**不创建 0019**；temp `0019-azahar-l4-3-temp.patch` 仅留证据 `azahar-l4-3/`。

## L4-2 / L4-3 摘要（均已并入 0012）
- **L4-2a（0016）**：Auth 6B、EAPoL NodeInfo id@0x20、Logoff client_mac=0/空槽、BeaconData bitmask=0+CTR u32_le、首 beacon Begin+102.4ms、去 node2 归一化、Auth 重传/满员顺序、spectator NodeIDSpec=0、0x0011 shape、golden fixtures；
- **L4-2b（0017）**：删 `UdsState.node_map` 缓存、0x000F mapped-buffer 回包、0x0010 去 0x88B6、Destroy 保留 node_info、scan 回包；
- **L4-2c（0018）**：EAPoL guest-joined 后、c2 前 early 0x88B6（修 0017 W1a）；W1a trace 11/11、W1b 交叉证据 PASS（`azahar-l4-2c/`）；
- **L4-3（temp 0019）**：Azahar 明文 SecureData/seq0；Bind 每 channel 唯一+原始帧队列；PullPacket 解析/错误码；SendTo 去全部时序；Deauth/Eject/Disconnect/Destroy/guest 扩展+重连；删 READY/0x88B5/0072–0077/0035/0069a/pre-guest/Peers/Leave/pending_data/active-CCMP；保留最小 early 0x88B6（documented deviation，L4-B 调查 guest ConnectNetwork2 buffer/timing）；证据 `azahar-l4-3/`（`FINDING-early-0x88b6.md`、`README.md`、markers、temp patch）。

## 删除 vs 保留（2026-12-17 终态）
- **保留**：DLP 全套；`secure.rs`/`uds_ccmp` 作为 **documented extension**（离线测试保留，不参与活跃 wire）；最小 early 0x88B6（documented deviation；仅 host EAPoL guest-joined 后、c2 前；host-alone G1 不触发；SetAppData 不发）；`host auth guest=`/`host eapol guest-joined`/`host network ready appdata_len=`/`host appdata synced len=`/`host appdata applied pre-guest len=` trace。
- **删除**：READY/0x88B5/`host ready sync`/`guest ready sent`；0x0010 0x88B6；0072 flush；0073 首 52 抑制/写回兜底；0074–0077 hold/rewrite/fallback/flush；0035 pending_air/early Auth；0069a 40/112 burst；0043–0047 fast（L4-1 已删）；pre-guest 176/48 过滤；`Wireless::Peers/Leave`；pending_data 队列/replay；active CCMP/递增 seq；旧兜底测试 11 个。
- **旧 dead cleanup（合并时保留）**：`Session.received_beacons`、0054 死分支、`UdsState.passphrase`、未用 LinkPhase 变体等（新 0012 净差包含）。

## 验证 / 证据（2026-12-17）
- clean base + 0001–0009 + 0010/0011/0012：**strict 12 applied / 0 failed**，tree **T1_12 `1f0e545d…`**；roundtrip reverse 12→clean base、forward→T1_12；
- 测试（最终树同 temp T1_19）：UDS **56/56**、golden **5/5**、full **235 pass + 1 既有 loader**、cargo check 0；
- markers：**new 27 / retained 17 / gone 71 / literals 1**（`azahar-patch-consolidation-2/markers-0012.json` 与 `azahar-l4-3/markers-report.json`；29 旧 retained→gone、新增 7 数据面/Deauth 锚点；READY/0x88B5/guest ready/host ready sync/pre-guest/secure 等全删；early 291/guest synced 保留）；
- 参考树：`/mnt/data/tmp/uds-0012-ref`（T1_12；= `/mnt/data/tmp/uds-0019-ref`）；历史 `uds-0016-ref`/`uds-0017-ref`/`uds-0018-ref` 保留；
- 证据：`azahar-patch-consolidation-2/`（README/patch/T1/strict/roundtrip/markers/refs）、`azahar-l4-3/`、`azahar-l4-2/`、`azahar-l4-2b/`、`azahar-l4-2c/`。
