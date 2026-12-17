# Zakuro patch groups

> 维护者：gpu；最后更新：2026-12-17。
> 原合并前 Zakuro base：`14e5786904727f8438600741e6b74b65be5e9f42`（40 个原始 patch）；clean base tree `5ed9e349619744f5a3e1495273089427dd0b0d9a`。
> **当前 12 个 group patch（联机整合为 3 个）**：**0001–0009 不动**（原 40-patch 体系功能合并组，sha256 保持不变）；**2026-12-17 二次整合（task-65）**：旧 18-group 的 0010–0018 → **0010-uds-protocol.patch（旧 80-group 0010–0017）**、**0011-uds-auth-identity-services.patch（旧 0018–0024）**、**0012-azahar-localplay.patch（旧 0025–0080 + L4-2a/b/c + L4-3；含临时 0019 的全部内容）**。**不再有 0013–0019 补丁文件**（0013+ 留给未来新功能）；旧 0013–0018 仅保留在 git 历史（`b04c6aa` 及更早）与旧证据/旧轮，只读。
> 旧 80-group 序列与区间边界保留在 git 历史 `c1fbe44` 与旧证据；本目录只保留 12 个 `.patch`。**round 0012 壳基线树 T1_12 = `1f0e545d3b458c846b2c2cdcac307ef6e93b3c94`（== temp T1_19）；L4-4 后最终树 T1_12 = `964dfb1d97a8c15062a6e39036d4e7fd111512bb`**。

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
| 12 | 0012-azahar-localplay.patch | 旧 0025–0080（56 组）+ L4-2a（0016）+ L4-2b（0017）+ L4-2c（0018）+ L4-3（temp 0019）+ **L4-4（多节点/spectator/满房/fuzz/长稳）** | **Azahar 本机联机完整实现**：L1–L3 翻译（wire/identity/beacon/data/transport/session/auth/EAPoL/NodeMap/SecureData 数据面）；P1a 干净握手链（FRD/L4-1）；L4-2a wire 对齐 + golden fixtures；L4-2b 状态收敛/0x000F/0x0010/Destroy node_info/scan 回包；L4-2c early 0x88B6 join-order；**L4-3**：Azahar 明文 SecureData（LLC+SecureDataHeader+payload，seq=0）/每 channel 唯一 Bind+原始帧队列/PullPacket 解析/0x0014/0x0017/Deauth（Eject/Disconnect/Destroy/guest 扩展）/离场重连/多节点；**删除 READY/0x88B5/0072–0077/0035/0069a/pre-guest/Peers/Leave/pending_data/active-CCMP**；`secure.rs`/`uds_ccmp` 保留 documented extension；**保留最小 early 0x88B6（documented deviation）**；**L4-4**：N=3–16 多节点/同时加入/满房/spectator/Eject/Deauth/重连/room loss/fuzz/长稳；**产品修复 2 项**：simultaneous join Logoff 定向（新 guest+已连接成员，NodeMap 仍广播）、满房 EAPoL 无空槽清半开 Auth 残留；`room.rs` test-only N 端 mesh；8 个 UDS+1 session+1 room 测试 | gpu |

## 整合映射与边界 T1（2026-12-17，task-65）

- **方法**：clean base `5ed9e349…` 按序 apply 旧 0001..0080，在旧边界 9/17/24 提交树；新 0010 = diff(T1_9→旧 T1_17)、新 0011 = diff(旧 T1_17→旧 T1_24)、新 0012 = diff(旧 T1_24→L4-3 最终累计树 T1_19)。旧 0010–0024 区间无 dead cleanup，边界树与旧 80-group 完全一致；旧 0025–0080 的 dead cleanup + L4-2a/b/c + L4-3 全部落在新 0012。
- **边界**：clean base `5ed9e349…`；**T1_9 `d2f8df161ddbb30b774e3a0943857b0d81ae59d8`**（0001–0009，不变）；**旧 T1_17 = 新 0010 树 `2f16dc1ba1e5e01ee46abbb22b01003072ad1b5f`**；**旧 T1_24 = 新 0011 树 `76f48352d018494dadc83cffc77be720bccb288e`**；**round 0012 基线 T1_12 `1f0e545d3b458c846b2c2cdcac307ef6e93b3c94`**（== temp T1_19）；**L4-4 后最终 T1_12 `964dfb1d97a8c15062a6e39036d4e7fd111512bb`**。
- **旧边界对照**：旧 T1_80 `0b88047f…`（L4-1 前，历史）→ 旧 18-group T1_15 `11921f37…`（dead cleanup）→ T1_16 `cf16c743…` → T1_17 `8e20c4b3…` → T1_18 `97a99c7d…` → temp T1_19 `1f0e545d…` → round 0012 T1_12 `1f0e545d…` → **L4-4 T1_12 `964dfb1d…`**。
- **旧 0013–0018**：从工作树删除（仅 git 历史 `b04c6aa`/`c1fbe44` 与旧证据 `azahar-l4-2/`、`azahar-l4-2b/`、`azahar-l4-2c/`、`azahar-l4-1/`、`azahar-p1a/`、`azahar-p1b/`、`rounds/0013–0018` 保留）；**不创建 0019**；temp `0019-azahar-l4-3-temp.patch` 仅留证据 `azahar-l4-3/`。

## L4-2 / L4-3 / L4-4 摘要（均已并入 0012）
- **L4-2a（0016）**：Auth 6B、EAPoL NodeInfo id@0x20、Logoff client_mac=0/空槽、BeaconData bitmask=0+CTR u32_le、首 beacon Begin+102.4ms、去 node2 归一化、Auth 重传/满员顺序、spectator NodeIDSpec=0、0x0011 shape、golden fixtures；
- **L4-2b（0017）**：删 `UdsState.node_map` 缓存、0x000F mapped-buffer 回包、0x0010 去 0x88B6、Destroy 保留 node_info、scan 回包；
- **L4-2c（0018）**：EAPoL guest-joined 后、c2 前 early 0x88B6（修 0017 W1a）；W1a trace 11/11、W1b 交叉证据 PASS（`azahar-l4-2c/`）；
- **L4-3（temp 0019）**：Azahar 明文 SecureData/seq0；Bind 每 channel 唯一+原始帧队列；PullPacket 解析/错误码；SendTo 去全部时序；Deauth/Eject/Disconnect/Destroy/guest 扩展+重连；删 READY/0x88B5/0072–0077/0035/0069a/pre-guest/Peers/Leave/pending_data/active-CCMP；保留最小 early 0x88B6（documented deviation，L4-B 调查 guest ConnectNetwork2 buffer/timing）；证据 `azahar-l4-3/`（`FINDING-early-0x88b6.md`、`README.md`、markers、temp patch）。
- **L4-4（2026-12-17，0012 内迭代，不新增联机补丁）**：① 多节点：UDS mesh 4/8 机同时 join、Eject/重连、满房等待→timeout→复用最低空槽、Disconnect；session 16 槽（NodeMap guest-only、Logoff 672B/16 槽、beacon **795B**、满员/重复 MAC/Deauth 复用）；spectator（不占槽/NodeMap 不含/assigned0/广播可达/EjectSpectators stub/Eject(0xFFFF)）；5s timeout、room loss；真 room TCP 8 座/第 9 人/同名/释放；② **产品修复**：新 guest Logoff 由广播改为定向（新 guest + 已连接成员/spectator；NodeMap 仍广播）修同时加入竞态；满房 EAPoL 无空槽时删除半开 Auth map 条目，修 timeout 重试被忽略；③ fuzz/malformed/命令边界/队列上限（800 Air+1500 session 随机帧、26 个 malformed 命令、bind 16/queue 256、malformed SecureData）；④ 离线长稳 6000 beacon 间隔（6000×429B）+1000 hall 轮次；⑤ QA A-only 长跑 480.847s（round 0012 基线）通过、beacon median 9.76/s、RSS +0.6MB/min；证据 `azahar-l4-4/`。

## 删除 vs 保留（2026-12-17 终态）
- **保留**：DLP 全套；`secure.rs`/`uds_ccmp` 作为 **documented extension**（离线测试保留，不参与活跃 wire）；最小 early 0x88B6（documented deviation；仅 host EAPoL guest-joined 后、c2 前；host-alone G1 不触发；SetAppData 不发）；`host auth guest=`/`host eapol guest-joined`/`host network ready appdata_len=`/`host appdata synced len=`/`host appdata applied pre-guest len=` trace。
- **删除**：READY/0x88B5/`host ready sync`/`guest ready sent`；0x0010 0x88B6；0072 flush；0073 首 52 抑制/写回兜底；0074–0077 hold/rewrite/fallback/flush；0035 pending_air/early Auth；0069a 40/112 burst；0043–0047 fast（L4-1 已删）；pre-guest 176/48 过滤；`Wireless::Peers/Leave`；pending_data 队列/replay；active CCMP/递增 seq；旧兜底测试 11 个。
- **旧 dead cleanup（合并时保留）**：`Session.received_beacons`、0054 死分支、`UdsState.passphrase`、未用 LinkPhase 变体等（新 0012 净差包含）。

## 验证 / 证据（2026-12-17）
- clean base + 0001–0009 + 0010/0011/0012：**strict 12 applied / 0 failed**；round 0012 基线树 `1f0e545d…`（旧 0012 sha `fe2d6709…`/5783 行）；**L4-4 后 T1_12 = `964dfb1d97a8c15062a6e39036d4e7fd111512bb`**（新 0012 sha `fdbf3a527e77bd5510f65e2777f13e9e4e3d17525075bcf4286ee7d12d15f88c`/6596 行；相对 round 0012 树 3 文件 +799/−2：session.rs 产品修 2 处+16 节点测试、uds.rs 8 个 L4-4 测试、room.rs test-only mesh）；roundtrip reverse 12→clean base、forward→T1_12；
- 测试（L4-4 最终树）：UDS **66/66**、Azahar **26/26**、golden **5/5**、room **2/2**、full **246 pass + 1 既有 loader**、cargo check 0；
- markers：**new 27 / retained 17 / gone 71 / literals 1**（L4-4 后实核不变；`azahar-l4-4/markers-l4-4.json`、`azahar-patch-consolidation-2/markers-0012.json`；`pull reply bind=` 静态=4；29 旧 retained→gone、新增 7 数据面/Deauth 锚点；READY/0x88B5/guest ready/host ready sync/pre-guest/secure 等全删；early 291/guest synced 保留；L4-4 产品修只改 Logoff 目的地/满房 Auth 清理，无新/删字面量）；
- 参考树：`/mnt/data/tmp/uds-0012-l4-4-ref`（L4-4 T1_12 `964dfb1d…`）；`/mnt/data/tmp/uds-0012-ref`（round 0012 基线 `1f0e545d…`；= `uds-0019-ref`）；历史 `uds-0016-ref`/`uds-0017-ref`/`uds-0018-ref` 保留；
- 证据：`azahar-l4-4/`（L4-4 README/product diff/T1/patch/logs/markers/长跑）、`azahar-patch-consolidation-2/`、`azahar-l4-3/`、`azahar-l4-2/`、`azahar-l4-2b/`、`azahar-l4-2c/`。
