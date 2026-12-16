# Zakuro patch groups

> 维护者：gpu；最后更新：2026-12-16。
> 合并前 Zakuro base：14e5786904727f8438600741e6b74b65be5e9f42（40 个原 patch）。
> 合并后：80 个 group patch（历史 9 个原始 group + 0010 UDS trace + 0011 UDS host lifecycle + 0012 UDS secure/node + 0013 UDS auth/beacon + 0014 payload trace + 0015 pending data + 0016 fresh session + 0017 beacon D2c + 0018 host-ready signal + 0019 LLC/SecureData+trace7 + 0020 EAPOL/NodeMap + 0021 friend-code seed + 0022 host-only friend seed + 0023 console id + 0024 svc0x29/nwm::SOC + 0025 Azahar L1 + 0026 Azahar L2a + 0027 Azahar L2b + 0028 Azahar L3 + 0029 stale-appdata/host-ready + 0030 host-ready-all + 0031 guest-ready + 0032 fresh-only + 0033 host-appdata-barrier + 0034 visible-appdata-sync + 0035 early-auth-replay + 0036 warmup-placeholder + 0037 suppress-second-status + 0038 suppress-all-status + 0039 real-auth-identity + 0040 guest-peer-node2 + 0041 warmup-at-ready + 0042 guest-network-writeback + 0043 fast-keepalive + 0044 fast-keepalive-once + 0045 fast-112 + 0046 fast-112-second-176 + 0047 disable-fast-injections + 0048 warmup-at-begin + 0049 peers1-begin-auth-status + 0050 hybrid-placeholder-pre-guest-filter + 0051 guest-joined-at-ready + 0052 placeholder-real-identity + 0053 ready-start-no-placeholder + 0054 disable-guest-normalization + 0055 begin-placeholder-hidden + 0056 begin-peers1-hidden-node2 + 0057 identity-same-node-map-join + 0058 preset-hall-self-node + 0059 pre-set-beacon-and-filter + 0060 pre-set-beacon-keep-slot + 0061 begin-appdata-pre-set-beacon + 0062 guest-node2-identity-normalize + 0063 preset-one-node-and-node2b + 0064 tick-preset-and-node2-404 + 0065 first52-node2-switch + 0066 hide-node2-until-first52 + 0067 keep-total2-hide-node2 + 0068 0054-route-no-placeholder + 0069 host-40-112-burst + 0070 postset-hall-first176-count1 + 0071 internal1-ready-node2-on-first52 + 0072 0068-route-flush-before-signal + 0073 guest-network-ready-176 + 0074 guest-176-delivery-hold + 0075 early-52-c1-hold-40-112 + 0076 synthetic-first-c2-52-counter + 0077 real-c2-before-held-40-112 + 0078 host-lifecycle-parity + 0079 frd-unscramble-stub + 0080 azahar-l4-1-command-frd-cleanup）；原始 40 patch 全部覆盖；T0/T1 见 verification-0.5.5/patch-consolidation/tree-hash.txt 与下方验收记录。

## 规则

1. group patch 必须按编号顺序 apply；不得重排、拆分或跳过。
2. 新建/修改 patch 前先查本文件：与现有 group 文件/函数重合或相关，直接改原 group patch；只有完全无关才新增 group。
3. 任何 group 内容变更都要重跑：clean 14e5786 strict apply、tree hash、iOS app/shell 构建、KBR 8min + MHXX O2/Oz + FE/Ocarina/MH3G 矩阵 smoke。
4. 原始 patch 合并（consolidation）前后 tree hash 必须一致；新增功能 group 会有意改变 tree hash，必须记录 T0/T1 并解释新增 patch 是唯一差异，不得借新增 group 掩盖 group 内的非等价改动。
5. 已发布 tag/资产/shell 不改；本目录变更走新版本。

## Groups（apply 顺序）

| # | patch | 原始 patch | 文件/函数区域 | owner |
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
| 10 | 0010-uds-trace.patch | 新增（无原始 patch） | nwm::UDS trace v4（仅 ZK_UDS_TRACE=1 时写 stderr，不改返回/时序）：命令 id/参数摘要/result/state/peers/beacon/binds/network/耗时、host/beacon/GetConnectionStatus/signal_status；v4 加 Data 收发 len/network/channel/from/to、bind 匹配/队列、Pull 返回 size/from/队列、SendTo/Bind、Leave/Eject/Destroy/Shutdown、Connect success/timeout | gpu |
| 11 | 0011-uds-host-lifecycle.patch | 新增（无原始 patch） | nwm::UDS host 生命周期：room 层收到 Wireless::Join 时即使 UDS 未初始化/Shutdown 也按 MAC 暂存（跨 Initialize/Shutdown，5s 过期），BeginHostingNetwork 后 drain 并 accept（Welcome/Peers/status）；含 join_before_hosting_is_replayed、join_before_initialize_is_replayed_after_initialize、wrong_passphrase_pending_join_is_refused 单测 | gpu |
| 12 | 0012-uds-secure-node.patch | 新增（无原始 patch） | nwm::UDS 会话数据面：独立 AES-128-CCMP（L=2/M=8/AAD）内部 HLE-to-HLE SecureDataHeader/LLC/sequence 封装（game payload 不变）、SendTo/Pull 集成、NodeMap node→MAC/bitmask、secure trace；含 FIPS AES、CCMP round-trip/tamper、NodeMap 单测 | gpu |
| 13 | 0013-uds-auth-beacon.patch | 新增（无原始 patch） | task-89 D0/D2b1/D2b2：layout contract；shared page MAC 同步 room MAC；host NetworkInfo identity；内部 LinkPhase 认证/关联/EAPOL/Connected/Hosting、status_events、NodeMap、auth/status trace；D2c 再补 encrypted beacon/DecryptBeaconData | gpu |
| 14 | 0014-uds-payload-trace.patch | 新增（无原始 patch） | task-89 trace v6（仅诊断）：game payload len/FNV hash/前16B prefix（内部），用于对比 host tx 与 guest rx、定位应用层停滞；不改行为 | gpu |
| 15 | 0015-uds-pending-data.patch | 新增（无原始 patch） | task-89 guest pending-data 缓冲（0015b）：room/tick 层即使 UDS 未 Initialize/Shutdown/未 connected 也按 from/channel 暂存 host Data（64条/15s），跨 Initialize/Shutdown 保留，Bind/CLIENT 后重放；含 early_host_data_is_replayed_after_connect 单测 | gpu |
| 16 | 0016-uds-fresh-session.patch | 新增（无原始 patch） | task-89 fresh-session 清理：新 Join 丢弃上一会话/预 Join 的 stale host Data（避免 host#1 旧 176 泄漏进 host#2 会话），仅重放当前 Join 后 5s 内 host Data；含 stale_pre_join_data_is_discarded_fresh_replayed 单测 | gpu |
| 17 | 0017-uds-beacon-d2c.patch | 新增（无原始 patch） | task-89 D2c：独立 MD5 + AES-128-CTR（all-zero NWM beacon key，BeaconDataCryptoCTR=host_mac/wlan_comm_id/id/network_id）；beacon node tags 24/25 加密；DecryptBeaconData/GetNodeInformationList(0x000E/0x001F) 解密并还原 NodeInfo；MD5/CTR/节点列表单测 | gpu |
| 18 | 0018-uds-host-ready-signal.patch | 新增（无原始 patch） | task-89 0018a：BeginHosting 回复后补发 host-ready status 事件（even peers=1），trace host ready event/state/peers/events/node_map；host_begin_signals_host_ready_even_alone 单测；验证 host-alone 0.22s 自毁假设 | gpu |
| 19 | 0019-uds-eapol-llc-trace7.patch | 新增（无原始 patch） | task-89 0018b 第一段：Azahar 对齐 LLC 8B（SNAP+0x876D）/SecureDataHeader 14B（protocol/securedata size BE、management、channel、seq/node id BE）+CCMP；trace v7 NodeInfo friend/name/id、appdata、decrypt node list；secure_llc_and_header_layout_contract 单测 | gpu |
| 20 | 0020-uds-eapol-association.patch | 新增（无原始 patch） | task-89 0018b 第二段：独立 EAPoL Start(0x201)/Logoff(0x202) 帧（0x30/0x298，EAPoLNodeInfo BE）；Wireless EapolStart/EapolLogoff/NodeMap；join 发 Start、host Welcome 后发 Logoff+NodeMap，guest 记录 association_id/node_map_generation；EAPOL 帧/握手单测 | gpu |
| 21 | 0021-uds-friend-code-seed.patch | 新增（无原始 patch） | task-89 0021：Initialize 时把 NodeInfo friend_code_seed 按 room MAC 派生（Azahar spoof 语义；A/B 克隆 profile 不再同 seed）；trace friend seed old/new + initialize node；friend_code_seed_is_unique_per_room_mac 单测；验证重复 friend seed 假设 | gpu |
| 22 | 0022-uds-host-only-friend-seed.patch | 新增（无原始 patch） | task-89 0022：仅 host 在 BeginHosting 时按 room MAC 派生 friend_code_seed；guest 保留 title seed，使 guest 自身 NodeInfo 与本地一致、同时 A/B seed 仍不同；trace host friend seed；测试更新 | gpu |
| 23 | 0023-uds-console-id.patch | 新增（无原始 patch） | task-89 0023：cfg 0x00090000 在 console_id=默认占位值 0x5A4B… 时按 room MAC（否则配置 MAC）派生唯一 console id（本地 wireless/friend code seed 来源）；撤销 0021/0022 HLE friend seed spoof，使游戏本地 NodeInfo 与 UDS 广告一致；cfg 单测 + UDS tests | gpu |
| 24 | 0024-uds-svc-soc.patch | 新增（无原始 patch） | task-89 0024：实现 svc 0x29 GetHandleInfo（KPROCESS_ELAPSED_TICKS/REFERENCE_COUNT/stub，当前进程伪句柄，误用返回 INVALID_ENUM/HANDLE）；注册 nwm::SOC GetMACAddress（room MAC/配置 MAC，静态缓冲返回）；kernel::svc 与 soc 单测 | gpu |
| 25 | 0025-azahar-l1-wire-beacon-identity.patch | 新增（无原始 patch） | task-102 L1（GPLv3 Azahar 移植）：新 services/uds_azahar/{wire,identity,beacon,data,transport}.rs；WifiPacket/room Link 传输、NetworkInfo/NodeInfo/ConnectionStatus/NodeMap、Azahar beacon tags/加密/解密、LLC/SecureDataHeader/EAPoL Start/Logoff 帧；10 个 L1 单测；尚未切换 nwm::UDS 主路径 | gpu |
| 26 | 0026-azahar-l2-session-auth-eapol.patch | 新增（无原始 patch） | task-102 L2a：connection.rs（Authentication/AssociationResponse 帧）；session.rs（Azahar host/guest auth→assoc→EAPoL Start/Logoff→NodeMap、Deauth、事件/状态）；EAPoL 帧加 LLC 头；14 个 L1+L2 单测；尚未切换 nwm::UDS 主路径（L2b 路由/命令切换） | gpu |
| 27 | 0027-azahar-l2b-route-session.patch | 新增（无原始 patch） | task-102 L2b：nwm::UDS host/join/leave/take/tick 切到 uds_azahar::session；Wireless::Air 承载 WifiPacket（与 DLP/旧 Data 共存）；early Auth SEQ1 pending/replay；beacon scan 同步；Set/GetAppData/GetStatus 同步；测试迁移（UDS 37/37、Azahar 14/14）；旧 Join/Welcome/Peers 不再由 host/join 发出 | gpu |
| 28 | 0028-azahar-l3-data-secure.patch | 新增（无原始 patch） | task-102 L3：secure.rs（Azahar LLC+SecureDataHeader+CCMP/AAD/sequence）；SendTo/Pull/Bind 数据面改走 Wireless::Air(WifiPacket Data)；Air SecureData 解码/交付/广播单播/pending data；替换发送路径 Wireless::Data，保留 trace；UDS 39/39、Azahar 16/16 | gpu |
| 29 | 0029-azahar-stale-appdata-host-ready.patch | 新增（无原始 patch） | task-102 0029：strict overlap host 重开时若 pending early guest，复用上一 host appdata 并忽略 host#2 SetApplicationData（旧hall guest 匹配）；host-ready 延迟到 guest EAPoL/connected 后再发（host 首个 GetStatus 即 peers2，避免0.2s alone 关闭）；新增 strict 回归测试；UDS 40/40、Azahar 16/16；host-alone 单独保留 | gpu |
| 30 | 0030-azahar-host-ready-all.patch | 新增（无原始 patch） | task-102 0030：host() 不再发首个 status/host-ready 事件；所有 host 一律延迟到 guest EAPoL（或30s grace）后连发两次，让 host 游戏首个 GetStatus 即 peers=2；host-alone 保持 deferred；新增 ZK_UDS_DUMP 私有全 payload hex dump 供48B分析；UDS 40/40、Azahar 16/16 | gpu |
| 31 | 0031-azahar-guest-ready.patch | 新增（无原始 patch） | task-102 0031：guest 完成 HLE CLIENT/NodeMap 后发 HLE-only READY(0x88B5) 控制帧；host-ready 改为等 READY 而非 EAPoL Start，保证 host 游戏启动时 A 已完成 connect success（避免 host 0.2s 超时发48 close）；UDS 40/40、Azahar 16/16 | gpu |
| 32 | 0032-azahar-fresh-only.patch | 新增（无原始 patch） | task-102 0032：取消 host appdata 复用；BeginHosting 前到达的 early Auth 视为旧 hall 丢弃不再重放；fresh guest（Begin 后 Auth）走 READY→host 启动；新增 fresh/early-drop 测试；UDS 39/39 | gpu |
| 33 | 0033-azahar-host-appdata-barrier.patch | 新增（无原始 patch） | task-102 0033：host SetApplicationData 前不发 beacon、不接受 Auth（network_ready barrier；early Auth 丢弃 reason=host-appdata-not-ready）；Set 后置 ready 并发首个 beacon；fresh A 只会在 host 最终 appdata 就绪后看到/加入 hall；Bind 已有 pending data flush；UDS 39/39 | gpu |
| 34 | 0034-azahar-visible-appdata-sync.patch | 新增（无原始 patch） | task-102 0034：回退 0033 barrier（恢复首 beacon/可见 hall、HOST 接受 Auth）；SetApplicationData(HOST) 后发 HLE-only Data 0x88B6 把最终 network appdata 同步给已连接 guest；保留 fresh-only/READY/Bind pending flush；UDS 39/39、strict 34/34 | gpu |
| 35 | 0035-azahar-early-auth-replay.patch | 新增（无原始 patch） | task-102 0035：恢复 early Auth SEQ1 排队/BeginHosting 重放（A 在 B 创建间隙点击不丢、不超时），保留 0034 首 beacon/0x88B6 appdata sync、0031 READY 门控、0030 host-ready 延迟；测试更新为 replay；UDS 39/39、strict 35/35 | gpu |
| 36 | 0036-azahar-warmup-placeholder.patch | 新增（无原始 patch） | task-102 0036：BeginHosting 注入 warm-up 占位 peer(node2)，首 status 让 host 游戏在无真实 guest 时运行 SetApplicationData 并等 guest(peers2)；Set 后发首 beacon/0x88B6；真实 Auth 移除占位并分配 node2；READY 第二 status；避免 0033 死锁与 pre-Set appdata/0.2s alone；UDS 39/39、strict 36/36 | gpu |
| 37 | 0037-azahar-suppress-second-status.patch | 新增（无原始 patch） | task-102 0037：warm-up 首 status 已启动 host 游戏；READY 不再发第二个 connection-status（0036 真机 second status 后 1–4ms 即 48+Destroy）；清 defer 并 trace suppressed；让 A 在 warm-up 窗口内完成 app 握手；UDS 39/39、strict 37/37 | gpu |
| 38 | 0038-azahar-suppress-all-status.patch | 新增（无原始 patch） | task-102 0038：0037 真机 EAPoL events.status 仍发 connection-status 触发 host Leave/Destroy；warm-up 后 defer 期间所有后续 status（EAPoL 等）均抑制（trace status suppressed reason=warmup-running），仅 sync；READY 只清 defer；UDS 39/39、strict 38/38 | gpu |
| 39 | 0039-azahar-real-auth-identity.patch | 新增（无原始 patch） | task-102 0039：guest Auth SEQ1 追加真实 NodeInfo（6B+40B 兼容扩展）；host 不在 Begin 启 warm-up，等真实 Auth 后以 A 真实 NodeInfo/MAC 填 node2 并首 status 启动 host 游戏；Auth 后 Set→首/后续 beacon+0x88B6 发给真实 A；EAPOL reserved node2 不再重复分配；READY 只清 defer；UDS 39/39、strict 39/39 | gpu |
| 40 | 0040-azahar-guest-peer-node2.patch | 新增（无原始 patch） | task-102 0040：Auth 扩展 NodeInfo network_node_id=0 被 sync_azahar 过滤→host peers 缺真实 guest、0x88B6 未发给 A；Auth 写 node2 时置 network_node_id=2；fresh 断言 peers=2；UDS 39/39、strict 40/40 | gpu |
| 41 | 0041-azahar-warmup-at-ready.patch | 新增（无原始 patch） | task-102 0041：warm-up/first status 从 Auth 推迟到 guest READY；Auth 只捕获真实 node2，EAPoL/READY 期间抑制 status；READY 时启动 host 游戏(Set/0x88B6/176)，让 A 能在游戏短响应窗口内回 52；UDS 39/39、strict 41/41 | gpu |
| 42 | 0042-azahar-guest-network-writeback.patch | 新增（无原始 patch） | task-102 0042：connect 保存 guest ConnectNetwork2 network buffer 指针；0x88B6 同步时把 post-Set 0x108 network 写回 A 游戏内存 buffer，使 A app 握手看到 post-Set appdata；trace game_pointer；UDS 39/39、strict 42/42 | gpu |
| 43 | 0043-azahar-fast-keepalive.patch | 新增（无原始 patch） | task-102 0043：guest HLE 收到 host 176 时不等游戏 pull，立即用最近一次 A 52 模板（seq+4、新 secure seq）发快速 keepalive 52；游戏真实 52 照常；保存 last_guest_52；trace guest fast keepalive；单测 seq+4；UDS 40/40、strict 43/43 | gpu |
| 44 | 0044-azahar-fast-keepalive-once.patch | 新增（无原始 patch） | task-102 0044：fast keepalive 仅对本轮首个 host 176 发送一次（fast_keepalive_sent，initialize 重置），后续 176 只由游戏真实 52 回应，避免第二轮的 fast+real 双 52 干扰 host；UDS 40/40、strict 44/44 | gpu |
| 45 | 0045-azahar-fast-112.patch | 新增（无原始 patch） | task-102 0045：A 收到 host 40/112 时立即用缓存 A 112（seq+4、新 secure seq）重放一次 fast 112，不等游戏 pull；游戏真实后续包照常；与 0044 首次 fast 52 配合；UDS 40/40、strict 45/45 | gpu |
| 46 | 0046-azahar-fast-112-on-second-176.patch | 新增（无原始 patch） | task-102 0046：fast 112 改在 host 176（首轮 fast keepalive 之后的第二轮/后续）触发一次，而非收到 40/112 时过早重放；A 36B 视为正常握手帧；UDS 40/40、strict 46/46 | gpu |
| 47 | 0047-azahar-disable-fast-injections.patch | 新增（无原始 patch） | task-102 0047：FAST_INJECTIONS_ENABLED=false 关闭 HLE fast keepalive/fast112（trace 标明 disabled），恢复纯真实 36/52/112 包；helper 保留可重开；单测断言 disabled；UDS 41/41、strict 47/47 | gpu |
| 48 | 0048-azahar-warmup-at-begin.patch | 新增（无原始 patch） | task-102 0048：BeginHosting 即注入占位 node2 并发首个/唯一 warm-up status，host 独自保持并发 pre-guest 首 176；A Auth 用真实 NodeInfo 替换占位；EAPoL/READY 不再发第二 status；保留可见 beacon/Set/0x88B6；UDS 41/41、strict 48/48 | gpu |
| 49 | 0049-azahar-peers1-begin-auth-status.patch | 新增（无原始 patch） | task-102 0049：host Begin 以 peers=1 启动（无 placeholder）对齐 Azahar host-alone；A Auth 加入真实 node2 并 signal 一次 guest-joined，READY/EAPoL 不再发第二 status；guest 52/112 按 P3/P4 将 offset20 起 node 字段归一化为 0；UDS 41/41、strict 49/49 | gpu |
| 50 | 0050-azahar-hybrid.patch | 新增（无原始 patch） | task-102 0050：0050 hybrid：0048 placeholder peers=2 保持 host-alone；send_to 对 guest 加入前仅放行首包 176、丢弃循环 176 与 48 广播；A Auth 替换占位+单次 guest-joined status；保留 guest 52/112 字段归一化与 fast disabled；UDS 41/41、strict 50/50 | gpu |
| 51 | 0051-azahar-guest-joined-at-ready.patch | 新增（无原始 patch） | task-102 0051：Auth 只替换占位/real_guest=true，不发 status；唯一 guest-joined status 推迟到 A READY（connect success 后）；EAPoL/其它 status 抑制；保留 0050 hybrid pre-guest 过滤/归一化/fast disabled；UDS 41/41、strict 51/51 | gpu |
| 52 | 0052-azahar-placeholder-real-identity.patch | 新增（无原始 patch） | task-102 0052：placeholder node2 friend 改为 (2<<40)|(host seed low32)（QA host 0x00000100004B5A03 → guest 0x00000200004B5A03）与真实 guest-joined 身份一致，避免 host 游戏 begin 缓存假身份导致 EjectClient；新增单测 placeholder_friend_matches_real_guest_pattern；UDS 42/42、strict 52/52 | gpu |
| 53 | 0053-azahar-ready-start-no-placeholder.patch | 新增（无原始 patch） | task-102 0053：Begin 无 placeholder/无 Begin status（host 等待，可见 beacon）；A Auth 写真实 node2 不发 signal；READY 发唯一 guest-joined status（真实 A）→ host 启动 Set/0x88B6/176/40/112；保留归一化/fast disabled/pre-guest 过滤；host-alone 预计~4s；UDS 42/42、strict 53/53 | gpu |
| 54 | 0054-azahar-disable-guest-normalization.patch | 新增（无原始 patch） | task-102 0054：关闭 guest 52[20..24]/112[20..28] 归一化（0053 证明清零会话字段使 host 拒绝40/112并重发176→48）；恢复 0047 原始载荷；保留 0053；UDS 42/42、strict 54/54 | gpu |
| 55 | 0055-azahar-begin-placeholder-hidden.patch | 新增（无原始 patch） | task-102 0055A：Begin placeholder 触发 Set/首 post-Set beacon 供 A 扫描 post-Set appdata；host 游戏 Begin GetNodeInformation id=2 隐藏 placeholder（返回空节点，trace placeholder hidden），A Auth 替换并 READY guest-joined 后返回真实 A；保留 0052 身份/0054 原始载荷/fast disabled；UDS 42/42、strict 55/55 | gpu |
| 56 | 0056-azahar-begin-peers1-hidden-node2.patch | 新增（无原始 patch） | task-102 0056：Begin warm-up peers=1/total=1（无 guest-present），GetNodeInformation id=2 在 host-alone 返回空 keep-alive 节点；A Auth 加真实 node2；READY guest-joined peers=2（真实1→2 join）避免 Eject；保留 0054 原始载荷/fast disabled/pre-guest 过滤；UDS 42/42、strict 56/56 | gpu |
| 57 | 0057-azahar-identity-same-node-map-join.patch | 新增（无原始 patch） | task-102 0057：Begin peers=2 placeholder 用真实 A 身份（0052）保活/Set/post-Set beacon；node_map Begin=0x0001（node2 未连接），GetNodeInfo id=2 返回该真实身份；A Auth 替换占位（身份不变，node_map 仍 host-only）；READY 置 node2 connected/node_map 0x0003/changed=0x2，让 host 看到新连接而非身份刷新；保留 0054 原始载荷/fast disabled；UDS 42/42、strict 57/57 | gpu |
| 58 | 0058-azahar-preset-hall-self-node.patch | 新增（无原始 patch） | task-102 0058：Begin Set 后推迟 post-Set beacon/0x88B6 到 READY（A 扫到 pre-Set 外观 hall，首52 counter=1）；A 未连接时丢弃 pre-guest 176（只投 post-guest 176）；guest finish_azahar_join 写 self node2 真实 NodeInfo（GetNodeInfo id=2 不再0）；保留 0057 无Eject/身份/node_map、0054 载荷/fast disabled；UDS 42/42、strict 58/58 | gpu |
| 59 | 0059-azahar-pre-set-beacon-and-filter.patch | 新增（无原始 patch） | task-102 0059：!network_ready 时 beacon_packet_pre_set 去掉 appdata（begin 真 339 pre-Set；READY flush 429）；defer_host_ready 期间丢弃所有 pre-guest 176 与 48 广播（A 只收 post-READY 176）；保留 0058 无Eject/身份/node_map/A self id2/0054 载荷/fast disabled；UDS 42/42、strict 59/59 | gpu |
| 60 | 0060-azahar-pre-set-beacon-keep-slot.patch | 新增（无原始 patch） | task-102 0060：pre-Set beacon 保留 200B appdata 槽与 appdata_size=200（不 zero raw[0x3F]），仅清零 0x40..+size 内容（0054 形态，A 能列出/join）；保留 0059 pre-READY 176/48 全丢、0058 无Eject/身份/node_map/A self id2、0054 载荷/fast disabled；UDS 42/42、strict 60/60 | gpu |
| 61 | 0061-azahar-begin-appdata-pre-set-beacon.patch | 新增（无原始 patch） | task-102 0061：pre-Set beacon 用 BeginHostingNetwork 自带 appdata（non-empty，含 placeholder ~369）；warm-up Set 仅保存 last_host_appdata 不覆盖 azahar.network；READY flush 再应用 Set appdata（429）发 0x88B6；保留 0059 pre-READY 176/48 丢、0058 无Eject/身份/node_map/A self id2、0054 载荷/fast disabled；UDS 42/42、strict 61/61 | gpu |
| 62 | 0062-azahar-guest-node2-identity-normalize.patch | 新增（无原始 patch） | task-102 0062：host Auth 将 guest NodeInfo friend 高位 node id 归一化为 2（保留 low32），与 Begin placeholder node2 一致，避免 A 身份漂移为 node3 时 READY Eject；A 真实 room node3 保留在空中/room；保留 0061 pre-Set Begin appdata/无 pre-READY 176/48、0058 无Eject/身份/node_map/A self id2、0054 载荷/fast disabled；UDS 42/42、strict 62/62 | gpu |
| 63 | 0063-azahar-preset-one-node-and-node2b.patch | 新增（无原始 patch） | task-102 0063：pre-Set beacon 仅广播 host 1 节点（保留 Begin appdata 非空 → A 列出、首52 counter=1；占位/node2 内部保留保活；READY flush 恢复真实节点）；node_bytes 对 node2 friend 高位统一归一化为 2（0062b，保证 GetNodeInformation id=2 返回 0x000002...）；保留 0061 Begin appdata/pre-READY 176/48 丢弃、0058 无Eject/node_map/A self id2、0054 载荷/fast disabled；UDS 42/42、strict 63/63 | gpu |
| 64 | 0064-azahar-tick-preset-and-node2-404.patch | 新增（无原始 patch） | task-102 0064：恢复 tick pre-Set 分支（!network_ready 用 beacon_packet_pre_set：Begin appdata+host 1-node；READY flush 后 normal 429）；node_bytes 对 node2 friend 高位归一化为 2（0062b 真正落盘；A node4 时 GetNodeInfo id=2 仍 0x000002...）；加单测 node_bytes_normalizes_node2_friend_high_bits；UDS 43/43、strict 64/64 | gpu |
| 65 | 0065-azahar-first52-node2-switch.patch | 新增（无原始 patch） | task-102 0065：READY 时保持 node_map 0x0001（首 176 count=1），首个 guest 52 到达时才切 node2 connected/node_map 0x0003/changed=0x2 + 应用 Set appdata/post-set flush 429/0x88B6；保留 0064 1-node pre-Set beacon/Begin appdata/pre-READY 176/48 丢/node_bytes 归一化；UDS 43/43、strict 65/65 | gpu |
| 66 | 0066-azahar-hide-node2-until-first52.patch | 新增（无原始 patch） | task-102 0066：guest_52_seen 显式标志；首52前 host 仅见 1 节点（node_map0x1/total1/bitmask无node2/GetNodeInfo id=2 NOT_FOUND）；首52到达切 node2/node_map0x3/changed=0x2+sync+signal+Set appdata+post-set flush 429/0x88B6 后 deliver；4 个既有测试更新为隐藏态断言；UDS 43/43、strict 66/66 | gpu |
| 67 | 0067-azahar-keep-total2-hide-node2.patch | 新增（无原始 patch） | task-102 0067：恢复 begin/warm-up total=2/bitmask含node2/保活20s；隐藏 node2 仅 GetNodeInfo id=2 NOT_FOUND + READY node_map 0x1；首52后 guest_52_seen 切 node_map0x3/total2/signal/Set/flush 429；测试更新；UDS 43/43、strict 67/67 | gpu |
| 68 | 0068-azahar-0054-route-no-placeholder.patch | 新增（无原始 patch） | task-102 0068：从 0064 基线干净回退 0065–0067 hidden/guest_52_seen/首52切换（0054 路线）：Begin 无 placeholder/无 Begin status（host 等待 ~4s）、1-node pre-Set Begin appdata 339、pre-READY 176/48 全丢、Auth 真实 node2（归一化）、READY 首状态启动 host join + Set appdata/flush 429；保留 0064 node_bytes 归一化/A self id2/0054 原始载荷/fast disabled；UDS 43/43、strict 68/68 | gpu |
| 69 | 0069-azahar-host-40-112-burst.patch | 新增（无原始 patch） | task-102 0069a：host len40 暂存，收到 len112 时同 tick 先发 40 再发 112（缩短 14–24ms 半状态窗口，不改 payload/hidden）；保留 0068 0054 路线；UDS 43/43、strict 69/69 | gpu |
| 70 | 0070-azahar-postset-hall-first176-count1.patch | 新增（无原始 patch） | task-102 0070：0057 基线（Begin placeholder 真实A身份+Set/post-Set beacon；A 扫 post-Set hall；READY node_map 0x1→0x3；无 Eject）+ 最小 HLE 改写：首52前 host 176 的 peer count 字段（offset 0x29 u32 BE）2→1；2nd176/首52后原值；保留 0062b 归一化/A self id2/pre-READY 176/48 丢/0054 载荷/fast disabled；UDS 43/43、strict 70/70 | gpu |
| 71 | 0071-azahar-internal1-ready-node2-on-first52.patch | 新增（无原始 patch） | task-102 0071：READY 时 host 内部仅 1 节点（保留 total2/bitmask3 保活标签；node2 不插入；A 扫 post-Set hall）；首 176 自然 count1；首 52 时插入真实 node2 归一化 + node_map0x3 + signal + flush；保留 0070 40/112 burst/0062b/A self/pre-READY/fast；UDS 43/43、strict 71/71 | gpu |
| 72 | 0072-azahar-0068-route-flush-before-signal.patch | 新增（无原始 patch） | task-102 0072：回退 0070/0071 到 0069a（0068 0054路线 + 0069a burst；无 placeholder/Begin warmup/176 rewrite/guest_52_seen）；READY 将 post-Set Set appdata/0x88B6 flush 移到 signal/首 176 之前（A 在发 112 前拿到 post-Set appdata）；UDS 43/43、strict 72/72 | gpu |
| 73 | 0073-azahar-guest-network-ready-176.patch | 新增（无原始 patch） | task-102 0073：A 侧 Azahar parity——guest ConnectNetwork2 success 延迟到 host network-ready 176（01000000/0800、peer-count>=2；500ms fallback），释放时丢弃 deferred 期间排队的 pre-Set 176；只转发首次 guest 52（后续 52 记录并丢弃，避免 host 48 close）；修 0042 guest_network_pointer=word4（ConnectNetwork2 network buffer，不再写 passphrase 区）；host 40/112/READY/host-alone 不变；UDS 24/24、Azahar 16/16、strict 73/73 | gpu |
| 74 | 0074-azahar-guest-176-delivery-hold.patch | 新增（无原始 patch） | task-102 0074（修 0073 r1）：r1 失败非 275ms 处理延迟而是 A/B 钟差 ~250–280ms；0073 把首个 c2 176 与 ConnectNetwork2 success 同批交付，A 游戏消费后未发 52、等下一 176 才发，A52 到 B 时 host 已连发 4 个 176 并回 48。取消 ConnectNetwork2 阻塞（恢复 0072 即时 success/event/READY，A 先 GetStatus/GetNodeInfo 正常跑 room RX）；在 guest 交付层 hold pre-Set c<2 host 176（trace `guest pre-Set 176 held`），首个 c>=2 176 立即入 bind 交付并丢弃缓存（`guest withheld pre-Set 176 count=N`）及后续重复 176（`guest duplicate 176 suppressed`）；500ms fallback 交付缓存旧 176；保留 0042 word4 写回、单次 52 抑制、A 首 52=2、host 不变；UDS 24/24、Azahar 16/16、strict 74/74 | gpu |
| 75 | 0075-azahar-early-52-c1-hold-40-112.patch | 新增（无原始 patch） | task-102 0075（修 0074 r2）：r2 证明 A 0074 全生效但 host 仍 48；多轮证据显示 host 首个 join 响应窗口 ~100ms（接受：0072 +16ms c1、0029 +91ms c2、0054/0068 +16–27ms；拒绝/忽略：0031s1 首 52 c1 +120ms、0074 r2 首 52 c2 +216ms、0073 r1 +334ms；0029/Azahar 证明 c2 首 52 早到可接受），48 非 counter=2 语义。0075：首 host 176（c1）立即交付 → A 早回 52(c1)/112（0072 首窗）；其后 c1 重发 176 hold；host 40/112 暂存（保序）；首个 c2 176 到达时先交付 c2（post-Set，第二 52 由单次 52 抑制拦截）随后 flush 40/112；500ms fallback 交付缓存；保留 0042 word4 写回/重复 176/52 抑制；host 40/112/READY/首176/alone/hidden 不变；UDS 24/24、Azahar 16/16、strict 75/75 | gpu |
| 76 | 0076-azahar-synthetic-first-c2-52-counter.patch | 新增（无原始 patch） | task-102 0076（方案 A，修 0075 r5）：r5 证明 A 首 52=c1 后 c2+40/112 仍回 36；全部真实 40+268 案例均为 c2 先于首 52。0076：guest 交付层把 host 首 176（c1）仅 guest 侧改写为 synthetic c2（r5 8 处 diff：hdr 01000000/f12 0800008D/b04=hostid（node1 条目）/count=2/尾 u32=1/f8 高 u16 +0xC8/b24=0（token 未知）；host 线上仍 c1），置 network-ready；guest 首 52 自然 c2，HLE 仅把首个 52 +28 counter 2→1 再转发（host 首窗接受，0072/0075 已证）；真实 c2/重发 176 与第二 52 抑制；40/112 不再 hold 直接交付（A post-Set，期望 40+268）；保留 0042 word4 写回/500ms fallback/held 代码；host 40/112/READY/首176/alone/hidden/20s 不变；UDS 24/24、Azahar 16/16、strict 76/76 | gpu |
| 77 | 0077-azahar-real-c2-before-held-40-112.patch | 新增（无原始 patch） | task-102 0077（最后 A 侧一轮，修 0076 r6）：r6 证明 synthetic c2 字段/首 52 2→1/40-112 直交全生效，但 A 在真实 c2 到达前（synthetic token=0 vs host112 f48eac52）即回 36。0077：保留 0076 synthetic 首 c2 + 首 52 counter 2→1；host 40/112 重新保序 hold，等 host 首个**真实 c2**（真实 token/f8）到达→先交付真实 c2 给 game（不当 duplicate），随后 ~20ms/下一 tick（或 A 发第二 52 时立即）按序 flush 40/112；第二 52 仍抑制不转发；真实 c2 之后重发 176 抑制；无真实 c2 则 500ms fallback 交 held 40/112（回 0076 路径）；保留 0042/单次 52/fallback；host 40/112/READY/首176/alone/hidden/20s 不变；UDS 25/25、Azahar 16/16、strict 77/77 | gpu |
| 78 | 0078-azahar-host-lifecycle-parity.patch | 新增（无原始 patch） | task-102 P1a（Phase 1a，Azahar host lifecycle parity）：BeginHostingNetwork 后单次 host-ready（Host/Established/node1/total1/bitmask1/changed1、node_info max 槽、429B full-slot beacon），取消 defer_host_ready/pre-guest 176 过滤/READY 启动；pre-guest 允许 host GetStatus/GetNodeInfo/SetAppData/SendTo 初始 176 c1；SetAppData 即时应用（429B+新 appdata）；Auth 仅 node_map，EAPoL Start 加真实 node2/NodeMap/changed+单次 status 事件→host c2 176；READY 仅 0x88B6/beacon post-Set 同步不发 status；guest native 首 176=c2 不改写/首 52 保持 c2（0076/0077 仅 c1 首包兜底）；未连接 guest 丢 pre-Set c1、CONNECTING c2 入 pending 后连接成功重放；GetNodeInfo(0) 零成功/空槽；保留 0042/fallback；UDS 26/26、Azahar 16/16、strict 78/78 | gpu |
| 79 | 0079-azahar-frd-unscramble-stub.patch | 新增（无原始 patch） | task-29 P1b（P1a G1 差分，frd:u/frd:a Azahar parity）：实现 0x001C UnscrambleLocalFriendCode（成功+8*count 零静态缓冲 0）；0x0008 GetMyPresence（0x12C 零）、0x0011 GetFriendKeyList（0 好友+count*16 零）、0x0015 GetFriendProfile（count*8 零）、0x0017 GetFriendAttributeFlags（count 零）、0x0023 GetLastResponseResult（成功）；其余/未实现 FRD 命令按 Azahar ServiceFramework ReportUnimplementedFunction 返回成功 stub，不再 fall through offline NOT_CONNECTED（G1 0078 在 0x001C 后 144ms host DestroyNetwork）；`uds.rs::trace_enabled` pub(crate) + `[uds-trace] frd ...` 诊断；offline 测试改用 nim:aoc，新增 FRD 0x001C/静态缓冲/未知命令单测；services 12/12、UDS 26/26、Azahar 16/16、strict 79/79 | gpu |
| 80 | 0080-azahar-l4-1-command-frd-cleanup.patch | 新增（无原始 patch） | task-36 **L4-1**（L4-A Azahar 2127.1.1 parity；不改活跃握手/数据 wire、不动 0072–0078 时序补偿）：命令语义对齐——0x0002 Scrap 纯成功；0x0003 Shutdown=Azahar ShutdownHLE（initialized=false、signal+清 binds、清 node_map，保留 connection_status/network_info/node_info，不再自定义 Leave）；0x0004/0x0009 废弃 Begin/Connect（0x3C NetworkInfo 入参；0x0009 回包 command id 0x0009）；0x0005 EjectClient 错误码（node1 优先 WrongArgument、非 host InvalidState、未知 node 成功；wire 仍自定义 Leave，Deauth 留 L4-3）；0x0007 UpdateNetworkAttribute 改纯 stub；0x000C/0x0023/表外命令 1 word 成功；0x000D GetNodeInformation initialized 检查（NotInitialized）+ 用 azahar.node_info 槽表（含空槽/当前节点）；0x000F 扫描参数解析/trace（mapped-buffer 回包留 L4-2）；0x0013 Unbind=5 normal words+signal+id0 错误；0x001A GetChannel 在 CONNECTING 也返回 channel；Unbind/Destroy/Disconnect/Shutdown 补齐 bind 事件；FRD 全表——0x0003 Login（解析 caller Event+500ms tick signal，FrdState+audio tick）、HasLoggedIn/IsOnline result+bool、GetMyScreenName=CFG 用户名、GetMyProfile/Preference/Playing/Favorite/Comment/Mii 按 Azahar 固定值/标准 Mii、0x000B/E/1B/22/27 回包 shape、未实现命令 success stub；nwm::SOC 未实现命令 success stub（不再 offline）；死代码清理——删 defer_host_ready/host_defer_until/HOST_READY_GRACE_NANOS、stale_host_appdata/reuse_appdata、placeholder_node/remove_placeholder/PLACEHOLDER_MAC、fast keepalive/112 注入及字段、旧 Wireless Beacon/Join/Welcome/Refused/Data/EapolStart/EapolLogoff/NodeMap 与 accept_join/pending_joins、uds_eapol.rs、session.beacon_packet_pre_set、SetAppData stale 分支；单测：UDS 30/30、Azahar 16/16、services 15/15（新增 FRD 全表/Login 500ms、SOC、Scrap/Shutdown、Unbind、deprecated Begin/Connect、Eject 错误码、GetChannel/CONNECTING/node slots、UpdateAttr/unknown、Destroy/Disconnect bind）；full lib 229 pass + 1 既有 loader fixture；strict 80/80；T1_80=0b88047f14ffec44d76b5c269987b3e9916b1f19；证据 `azahar-l4-1/` | gpu |

## 原始 40 patch 到 group 的完整映射

0001,0002,0008-0010 -> 0001
0003-0007,0013-0020 -> 0002
0021-0022 -> 0003
0023-0026,0029 -> 0004
0027-0028 -> 0005
0011,0030,0032 -> 0006
0031,0033,0037,0038 -> 0007
0034-0036,0039 -> 0008
0040-0041 -> 0009

0010 是 task-78/81/83/87 新增的 UDS trace group，不对应原始 40 patch；它只加日志、不改行为（task-81 v2，task-83 v3，task-87 v4）。

0011 是 host 生命周期候选修复（task-83 后续 UDS host lifecycle 候选）：0011b 将 Join 捕获提前到 room 层，跨 Initialize/Shutdown 保留（5s 过期），对应 strict overlap 中 A Join 在 B Shutdown/未 Initialize 时到达的现象；它改变 UDS 行为，必须走严格重叠双机回归。

0012 是 task-89 D1/D2a 数据面：内部 SecureDataHeader/LLC/sequence + 独立 AES-128-CCMP（HLE-to-HLE 私有格式，game payload 不变），NodeMap node→MAC/bitmask；AES 为独立实现（非 Azahar 代码），单测 FIPS-197/CCMP round-trip/tamper。D2b/D2c 再补 shared page/MAC/NetworkInfo/NodeInfo/auth/EAPOL/encrypted beacon。

0013 是 D0/D2b1/D2b2 身份/会话组：shared page MAC 同步 room MAC、NetworkInfo/NodeInfo/beacon layout contract；内部 LinkPhase 认证/关联/EAPOL/Connected/Hosting、status_events、NodeMap、auth/status trace；D2c 再补 encrypted beacon/DecryptBeaconData。

0014 是 trace v6 诊断组：只记 game payload len/hash/前16B prefix（内部证据，不公开），用于判断 host 176/48 与 guest rx 是否字节一致、guest 为何不回应。

0015 是 guest pending-data 候选修复（0015b）：room/tick 层在 UDS 未 Initialize/Shutdown/未 connected 时也 buffer host Data（64条/15s），跨 Initialize/Shutdown 保留，Bind/CLIENT 后 flush；对应 host#1 早期 176/48 在 guest 未就绪前被丢的实测现象。

0016 是 fresh-session 清理：0015b 实测已把 host#1 旧 176 延迟 12.7s 重放进 host#2 会话，但 guest 仍无 game tx；0016 在新 Join 时丢弃 stale pre-Join data，只重放当前 Join 后 5s 内数据，避免跨 host 会话泄漏（不是首包后停滞的修复）。

0017 是 D2c：beacon node tags 24/25 改为 MD5+AES-CTR 加密，DecryptBeaconData/GetNodeInformationList 解密还原 NodeInfo；network info tag/beacon header 仍明文；独立 MD5/AES-CTR 实现，未复制 GPL 代码。

0018 是 0018a host-ready 信号假设：host#1 无 guest 仅一次 Begin 时 signal_status，host#2 有 pending Join 时 accept_join 再 signal；0018a 在 BeginHosting 回复后追加 host-ready status 事件，验证 host-alone 0.22s 自毁是否因缺少 hosting-ready 事件。

0019 是 0018b 第一段：SecureData/LLC 对齐 Azahar（8B LLC + 14B SecureDataHeader + CCMP），并加 trace v7（NodeInfo、GetApplicationData、Decrypt/GetNodeInformationList 节点列表）；EAPOL/NodeMap 真实帧状态留 0020。

0020 是 0018b 第二段：独立 EAPoL Start/Logoff 帧模块（magic0x201/0x202、EAPoL NodeInfo BE、0x30/0x298）；Join 后发 EAPOL Start，host Welcome 后发 EAPOL Logoff + NodeMap，guest 记录 association_id/node_map_generation；不改游戏可见 status/payload。

0021 是 friend-code 种子候选修复：0019 trace 显示 A/B 的 NodeInfo 均为 friend=0x5A4B000000000001/name=Zakuro（克隆 profile）；0021 在 Initialize 时按 room MAC 派生 friend_code_seed（Azahar spoof 语义），使 A/B 种子唯一；同时验证 host-alone 是否与此相关。

0022 是 0021 真机后的修正：0021 使 guest 发出 52/112/52 并在收到 host 初包后自行 Leave，怀疑 guest 自身 NodeInfo 被 spoof 后与游戏本地副本不一致；0022 只在 host Begin 派生 seed，guest 保留本地 seed，既保持 A/B seed 不同，又让 guest 自身 NodeInfo 与本地一致。

0023 是根因修复：0022 仍 Leave，说明问题在 console ID/friend code seed 源头——iOS settings 默认固定 0x5A4B000000000001，CFG 0x00090000 给两台设备同一 console id，游戏本地 NodeInfo 与 48 应用包都是旧 seed。0023 在 cfg 0x00090000 按 room MAC 派生唯一 console id，并撤销 HLE spoof，使游戏本地、UDS NodeInfo、host 48 应用包一致。

0024 是缺失服务/接口修复：MHXX 高频调用 svc 0x29（GetHandleInfo，当前进程句柄/type0），0024 前为 unimplemented；nwm::SOC（GetMACAddress）未注册。0024 实现 GetHandleInfo 与 nwm::SOC，MAC 与 UDS room MAC 一致；用于验证 guest 自离/host-alone 是否由缺失接口引起。

0025 是 task-102 L1（GPLv3 Azahar 移植）：从零移植 Azahar NWM_UDS 基础层（独立模块 uds_azahar，尚未切换主路径）；源码保留 Azahar 版权/GPLv3 头与修改说明；后续 L2 切换 EAPOL/NodeMap/host-guest lifecycle 与主命令路由。

0026 是 L2a：新增 Azahar connection/auth/assoc 帧与 Session 状态机（host-alone 保持、guest auth→assoc→EAPoL Start→host EAPoL Logoff+NodeMap→guest CLIENT、Deauth、事件标志）；L2b 将切换 nwm::UDS 主路径/命令与 WifiPacket 传输。

0027 是 L2b：nwm::UDS 的 host/join/leave/take/tick 使用 uds_azahar::session；握手/NodeMap/beacon 走 Wireless::Air(WifiPacket)，数据面暂仍走旧 Wireless::Data（L3 切换）；strict overlap 的 early Auth SEQ1 在 host 未上电时排队、BeginHosting 时重放；旧 Join/Welcome/Peers 不再由 host/join 发出；UDS 37/37 + Azahar 14/14。

0028 是 L3：新增 uds_azahar/secure.rs（LLC+SecureDataHeader+CCMP/AAD/sequence）；SendTo 用 Air(WifiPacket Data) 发送，Air SecureData 解码后交付 Bind/Pull；广播/单播按 MAC；pending data 保留；旧发送路径 Wireless::Data 不再使用（旧 receive 分支保留兼容测试）；UDS 39/39 + Azahar 16/16。

0029 是 strict overlap 修正：host 重开且存在 pending early Auth 时复用上一 host appdata（并忽略 host#2 SetApplicationData），同时把 host-ready 事件延迟到 guest EAPoL/connected 后（首个 GetStatus 已 peers2），避免 host 在 guest 握手前按 0.2s 自关闭；新增 strict 回归测试。host-alone（无 pending guest）仍0.2s，属单独根因。

0030：0029 真机发现 host() 内首个 status 事件仍先发，host 游戏已在 deferred 期间启动并 GetStatus peers1（0.2s alone 路径）；0030 改为 host() 不发任何 status，一律等 guest EAPoL/connected 后连发两次（30s grace 兜底）；fresh host 也可等 guest，避免 host 在 A 点击前自关；新增 ZK_UDS_DUMP 私有全 payload dump 用于分析 48B/52 等。

0031：0030 真机 B 在 guest EAPoL 后 36.648 启动 host 游戏，而 A 37.184 才 connect success（晚0.5s），B 游戏 36.914 发48 close；0031 让 guest 在 HLE CLIENT 后回 READY 控制帧，host 收到 READY 后才发 host-ready/启动游戏，使 host 启动时 A 已完成连接。

0032：0031 真机 READY 生效但 host 仍发48；B bind09.152 早于 A data09.443，B game rx 已收到 A 52/112/52，排除“host 未 bind 丢数据”；判断为 stale-hall appdata 导致 host 拒绝 guest 握手。0032 取消 appdata 复用、丢弃 BeginHosting 前到达的 early Auth（旧 hall），只接受 fresh Auth；host-alone ~4s 内 A 需对当前 hall 点 Join。

0033：0032 真机 A Auth 均在 Begin 后（fresh），但 B 的 SetApplicationData 在 A 已开始/完成连接后才发生（host appdata 08.399 更新，A 扫描/连接用的是 Set 前 hall appdata）；host 用新 appdata、guest 用旧 hall appdata，仍拒绝。0033 在 host 首次 SetApplicationData 前不发 beacon、不接受 Auth；Set 后网络才可被发现/加入，保证 fresh guest 的 hall appdata=host 最终 appdata。

0034：0033 真机回归确认 barrier 死锁（host 游戏未连接 guest 时不调用 SetApplicationData，Set=0、beacon=0、双方搜不到 hall）。0034 回退 barrier（恢复首 beacon/可见 hall、HOST 接受 Auth）；改为在 SetApplicationData 时若已有 guest，则通过 HLE-only Data（EtherType 0x88B6）把最终 network appdata 同步给 guest，使 guest 在 app 握手前拿到 Set 后 appdata；保留 0032 fresh-only/READY 与 Bind pending flush。0033 commit 仍在历史，功能由 0034 覆盖。

0035：0034 真机 A 在 B 两次 host 之间发 Auth，被 stale 丢弃后不再重试；B 无 EAPOL→无 Set/0x88B6/host ready。0035 恢复 early Auth 排队与 BeginHosting 重放，A 连上→READY→host 游戏启动→SetApplicationData→0x88B6 同步，使 0032/0033/0034 修复同时生效。

0036：0035 fresh/strict 确认 early replay/Set/0x88B6/READY 全生效，但 A 仍收 48(0113) 2ms 自离；A 的 52/112 在 host Set 前已按旧 hall 生成，host 0.2s 窗口也紧。0036 用占位 peer 让 host 游戏提前启动并调用 SetApplicationData（0019 pending-Join 保持10s 的路径），Set 后才发首 beacon/A 的 hall appdata=post-Set；真实 Auth 替换占位为 node2，READY 后第二 status。

0037：0036 真机 second status 后 host 游戏 1–4ms 内发 48 并 game-command Destroy；A 尚差~90ms connect success，未收到 48/未自离，被 B Leave 打断。0037 在 warm-up 首 status 已启动 host 游戏的架构下，READY 不再发第二个 connection-status，只清 defer，让 A 在 warm-up 窗口内完成 app 握手。

## 验收记录

- clean 14e5786 + 原 40 patch：T0=d2f8df161ddbb30b774e3a0943857b0d81ae59d8。
- clean 14e5786 + 9 个历史 group patch（严格顺序）：T1_9=d2f8df161ddbb30b774e3a0943857b0d81ae59d8（历史基线）。
- clean 14e5786 + 10 个 group patch（严格顺序，含 0010-uds-trace v4）：T1_10=78a3359b8880713b7eeabff0d40f103e4b5275d4。
- clean 14e5786 + 11 个 group patch（严格顺序，含 0011-uds-host-lifecycle 0011b）：T1_11=cb89db236d725aa9a7879ad297263e36b02c6170。
- clean 14e5786 + 12 个 group patch（严格顺序，含 0012-uds-secure-node / D2a AES-CCMP）：T1_12=9a6d1605545d5ca883bbc5d4a21663aa754d633b。
- clean 14e5786 + 13 个 group patch（严格顺序，含 0013-uds-auth-beacon D2b2）：T1_13=04ae04a7bc172693d0132b02c9ee1e91d947a3b0。
- clean 14e5786 + 14 个 group patch（严格顺序，含 0014 payload trace v6）：T1_14=8fdbbc567aa6fea1beb2c81bd7b5bed984b9b452。
- clean 14e5786 + 15 个 group patch（严格顺序，含 0015 pending data 0015b）：T1_15=ea749901e1c1edf360bae5de617129e26db21fb9。
- clean 14e5786 + 16 个 group patch（严格顺序，含 0016 fresh session）：T1_16=d6b8ecbe912d2ddbe9f8c168358c4fdeb1e5d992。
- clean 14e5786 + 17 个 group patch（严格顺序，含 0017 beacon D2c）：T1_17=2f16dc1ba1e5e01ee46abbb22b01003072ad1b5f。
- clean 14e5786 + 18 个 group patch（严格顺序，含 0018 host-ready signal）：T1_18=9aacbd66347fc8a4696bd6b946ea714d3668d2b2。
- clean 14e5786 + 19 个 group patch（严格顺序，含 0019 LLC/SecureData+trace7）：T1_19=241316cbc62789d87647327f28c95ea90d420783。
- clean 14e5786 + 20 个 group patch（严格顺序，含 0020 EAPOL/NodeMap）：T1_20=e4932495972ec180b0f469da2a77b93ddc326112。
- clean 14e5786 + 21 个 group patch（严格顺序，含 0021 friend-code seed）：T1_21=d81293c95bf415c2dd9459f0bf2215371ffb852f。
- clean 14e5786 + 22 个 group patch（严格顺序，含 0022 host-only friend seed）：T1_22=4ec863da2ac780523cc3648f976beda2faf526a7。
- clean 14e5786 + 23 个 group patch（严格顺序，含 0023 console id）：T1_23=7c0d1e4f67c0016c04f3ea57c2053437c0f98808。
- clean 14e5786 + 24 个 group patch（严格顺序，含 0024 svc0x29/nwm::SOC）：T1_24=76f48352d018494dadc83cffc77be720bccb288e。
- clean 14e5786 + 25 个 group patch（严格顺序，含 0025 Azahar L1）：T1_25=254aa253832e4b437c4b48a16440395f6cc22fea。
- clean 14e5786 + 26 个 group patch（严格顺序，含 0026 Azahar L2a）：T1_26=df8c51cd9887a30b2386af307f8d97230e95d353。
- clean 14e5786 + 27 个 group patch（严格顺序，含 0027 Azahar L2b）：T1_27=2555a0dcf688074c3cc3003ea1e44feddc92b808。
- clean 14e5786 + 28 个 group patch（严格顺序，含 0028 Azahar L3）：T1_28=212d6316915f00e6d51fa724a87f193e20f69074。
- clean 14e5786 + 29 个 group patch（严格顺序，含 0029 stale-appdata/host-ready）：T1_29=5329ae86859e38d65334cbdca6363adc5d1ffe4d。
- clean 14e5786 + 30 个 group patch（严格顺序，含 0030 host-ready-all）：T1_30=05cacb7cd4a7a92b9efdeadb5dffe46b104449ac。
- clean 14e5786 + 31 个 group patch（严格顺序，含 0031 guest-ready）：T1_31=d77f0b4d5bdefa79d3fb54f18000c564498cae2f。
- clean 14e5786 + 32 个 group patch（严格顺序，含 0032 fresh-only）：T1_32=726e937eb21d66be21f9989a7d5044a461bb7dfe。
- clean 14e5786 + 33 个 group patch（严格顺序，含 0033 host-appdata-barrier）：T1_33=7b0a5ee5f14669b0bb023228b06e945ce12564a5。
- clean 14e5786 + 34 个 group patch（严格顺序，含 0034 visible-appdata-sync）：T1_34=e2bcd7679b11cce62c329b541c92ea195ca5d364。
- clean 14e5786 + 35 个 group patch（严格顺序，含 0035 early-auth-replay）：T1_35=415a980f4c61cf782249a2a210a379f95f0116a7。
- clean 14e5786 + 36 个 group patch（严格顺序，含 0036 warmup-placeholder）：T1_36=e68cd694bce4cf247c6a1992549754c7210b6908。
- clean 14e5786 + 37 个 group patch（严格顺序，含 0037 suppress-second-status）：T1_37=58c03eaeda7bf273a014b35e456505ff6676f0f2。
- clean 14e5786 + 38 个 group patch（严格顺序，含 0038 suppress-all-status）：T1_38=ff23bfa6b4cad31a7b4663d0d9af2444330dffaa。
- clean 14e5786 + 39 个 group patch（严格顺序，含 0039 real-auth-identity）：T1_39=7e9b2be6d3f173725acb0145bdd243e49b5e9b08。
- clean 14e5786 + 40 个 group patch（严格顺序，含 0040 guest-peer-node2）：T1_40=3425e82552548a5e7617c9cb2d08a099de67b69d。
- clean 14e5786 + 41 个 group patch（严格顺序，含 0041 warmup-at-ready）：T1_41=45cba532eb055c5fcf61841e7d4474d3f62ceaea。
- clean 14e5786 + 42 个 group patch（严格顺序，含 0042 guest-network-writeback）：T1_42=ce75e4d5720324cbf6c099dc7d9d326dd7fc5e1d。
- clean 14e5786 + 43 个 group patch（严格顺序，含 0043 fast-keepalive）：T1_43=0fde4a4cf9a054a244cea47ec0789a8d2d7037bd。
- clean 14e5786 + 44 个 group patch（严格顺序，含 0044 fast-keepalive-once）：T1_44=f4ebe3c4db32835e44bffbe6f1a2a55ec1ebcfa8。
- clean 14e5786 + 45 个 group patch（严格顺序，含 0045 fast-112）：T1_45=849512211b841946b954f3542632f6cc9fa4039d。
- clean 14e5786 + 46 个 group patch（严格顺序，含 0046 fast-112-second-176）：T1_46=9d94bf19ba928901a073af58ca10e8820320bf00。
- clean 14e5786 + 47 个 group patch（严格顺序，含 0047 disable-fast-injections）：T1_47=c81f0fe61998f3ccfdf4007a576da7aaf274cb47。
- clean 14e5786 + 48 个 group patch（严格顺序，含 0048 warmup-at-begin）：T1_48=6ede27d739db55806c56a9c26431f1155b17800a。
- clean 14e5786 + 49 个 group patch（严格顺序，含 0049 peers1-begin-auth-status）：T1_49=2a1bd25e3be208a79513133f1cfa9ef3bc023a8f。
- clean 14e5786 + 50 个 group patch（严格顺序，含 0050 hybrid）：T1_50=5768d81fb74b1ad5c00862844908d76ca5ff00fa。
- clean 14e5786 + 51 个 group patch（严格顺序，含 0051 guest-joined-at-ready）：T1_51=ea61cd68ba85cdfdfd9b07d9e615609fa61b90e8。
- clean 14e5786 + 52 个 group patch（严格顺序，含 0052 placeholder-real-identity）：T1_52=16f016dd7e791fe913035a3a650aecae44df55b8。
- clean 14e5786 + 53 个 group patch（严格顺序，含 0053 ready-start-no-placeholder）：T1_53=73af9b8d71df1c62b1f3a0e451e1341c94e16144。
- clean 14e5786 + 54 个 group patch（严格顺序，含 0054 disable-guest-normalization）：T1_54=1fbf6d9ba3ed1b3bf4b29eb560fa9b75fa2381ab。
- clean 14e5786 + 55 个 group patch（严格顺序，含 0055 begin-placeholder-hidden）：T1_55=6380261d8b4a67e9aa5c229657fbcfa001d04023。
- clean 14e5786 + 56 个 group patch（严格顺序，含 0056 begin-peers1-hidden-node2）：T1_56=96e31942fe4880593aec735b600cf0592685f560。
- clean 14e5786 + 57 个 group patch（严格顺序，含 0057 identity-same-node-map-join）：T1_57=32cecdeef34b48311ff7d7cd595550aad4491a9b。
- clean 14e5786 + 58 个 group patch（严格顺序，含 0058 preset-hall-self-node）：T1_58=665ddf4de5096e56235028f0f5db92bba34b0503。
- clean 14e5786 + 59 个 group patch（严格顺序，含 0059 pre-set-beacon-and-filter）：T1_59=dc3cb22785f9f5ad6eacd34e41902de1bddbd85f。
- clean 14e5786 + 60 个 group patch（严格顺序，含 0060 pre-set-beacon-keep-slot）：T1_60=d911ca5699871b505bf997dae393cfb437db27a4。
- clean 14e5786 + 61 个 group patch（严格顺序，含 0061 begin-appdata-pre-set-beacon）：T1_61=9fde1b305f1e4f7eb0c3b30aef6cc72ebef05b4b。
- clean 14e5786 + 62 个 group patch（严格顺序，含 0062 guest-node2-identity-normalize）：T1_62=658ef1420d5b455b9f9399593027dcf2e3bd9d2b。
- clean 14e5786 + 63 个 group patch（严格顺序，含 0063 preset-one-node-and-node2b）：T1_63=02974cbb500f80e5c5458c36f281b9697a860943。
- clean 14e5786 + 64 个 group patch（严格顺序，含 0064 tick-preset-and-node2-404）：T1_64=a99b71abd5dfdfaae214a85a14d8addc77ba4690。
- clean 14e5786 + 65 个 group patch（严格顺序，含 0065 first52-node2-switch）：T1_65=e8043f9a14600aca58726f5d732aed98c4bc9d73。
- clean 14e5786 + 66 个 group patch（严格顺序，含 0066 hide-node2-until-first52）：T1_66=5739e126344f19eac79f152ef12a60f360a4dbe6。
- clean 14e5786 + 67 个 group patch（严格顺序，含 0067 keep-total2-hide-node2）：T1_67=50fa90a63536347d7d3c9a61b3430639ce3745aa。
- clean 14e5786 + 68 个 group patch（严格顺序，含 0068 0054-route-no-placeholder（0067→0068 diff，彻底移除 0065–0067 hidden/guest_52_seen））：T1_68=ed875724d1226c0d9ab1676b7b232ecaeeb2f58b。
- clean 14e5786 + 69 个 group patch（严格顺序，含 0069 host-40-112-burst）：T1_69=a0983e6067a1c21963fcfbca1db94080e3164279。
- clean 14e5786 + 70 个 group patch（严格顺序，含 0070 postset-hall-first176-count1）：T1_70=1ec45f0ce7734a1cef6beafde0724b8760da625c。
- clean 14e5786 + 71 个 group patch（严格顺序，含 0071 internal1-ready-node2-on-first52）：T1_71=a6d2c44ddfd12a46b6e3a8701e7af09e7b0766cb。
- clean 14e5786 + 72 个 group patch（严格顺序，含 0072 0068-route-flush-before-signal）：T1_72=b27047149ba2bda6bdfabf2c8785bf50c54d50d4。
- clean 14e5786 + 73 个 group patch（严格顺序，含 0073 guest-network-ready-176）：T1_73=f70e288120fe4d66b7d5c6619578e420505a0660。
- clean 14e5786 + 74 个 group patch（严格顺序，含 0074 guest-176-delivery-hold）：T1_74=5337b737efe9ecab5b4a95ff1b034d1bfa93f50f。
- clean 14e5786 + 75 个 group patch（严格顺序，含 0075 early-52-c1-hold-40-112）：T1_75=e6c9bac4bf35174165a969684839c2652128e111。
- clean 14e5786 + 76 个 group patch（严格顺序，含 0076 synthetic-first-c2-52-counter）：T1_76=3710d410c0859e2b6622a793265b3370a319f23d。
- clean 14e5786 + 77 个 group patch（严格顺序，含 0077 real-c2-before-held-40-112）：T1_77=81cbd9d4fc4069707b70899d3c5635fa6adc8acc。
- clean 14e5786 + 78 个 group patch（严格顺序，含 0078 host-lifecycle-parity）：T1_78=bc950f1ecd34cb6c8d305e6a9a4823cb674ee319。
- clean 14e5786 + 79 个 group patch（严格顺序，含 0079 frd-unscramble-stub）：T1_79=df90ce71693b7cb369354aae94e91695e70ae801。
- clean 14e5786 + 80 个 group patch（严格顺序，含 0080 azahar-l4-1-command-frd-cleanup）：T1_80=0b88047f14ffec44d76b5c269987b3e9916b1f19。
- 40/40 原始覆盖；10/10 strict apply 通过；11/11 strict apply 通过（0011 需在 0010 v4 之后）；T1_10 与 T1_9 的差异仅为 0010-uds-trace v4（不改行为）；T1_11 与 T1_10 的差异仅为 0011-uds-host-lifecycle；T1_12 与 T1_11 的差异仅为 0012-uds-secure-node（D2a AES-CCMP）；T1_13 与 T1_12 的差异仅为 0013（D2b1 identity + D2b2 auth/phase/events/NodeMap）；T1_14 与 T1_13 的差异仅为 0014 payload trace v6（仅诊断）；T1_15 与 T1_14 的差异仅为 0015 pending data（0015b room-level）；T1_16 与 T1_15 的差异仅为 0016 fresh session；T1_17 与 T1_16 的差异仅为 0017 beacon D2c；T1_18 与 T1_17 的差异仅为 0018 host-ready signal；T1_19 与 T1_18 的差异仅为 0019 LLC/SecureData+trace7；T1_20 与 T1_19 的差异仅为 0020 EAPOL/NodeMap；T1_21 与 T1_20 的差异仅为 0021 friend-code seed；T1_22 与 T1_21 的差异仅为 0022 host-only friend seed；T1_23 与 T1_22 的差异仅为 0023 console id；T1_24 与 T1_23 的差异仅为 0024 svc0x29/nwm::SOC；T1_25 与 T1_24 的差异仅为 0025 Azahar L1；T1_26 与 T1_25 的差异仅为 0026 Azahar L2a；T1_27 与 T1_26 的差异仅为 0027 Azahar L2b；T1_28 与 T1_27 的差异仅为 0028 Azahar L3；T1_29 与 T1_28 的差异仅为 0029 stale-appdata/host-ready；T1_30 与 T1_29 的差异仅为 0030 host-ready-all；T1_31 与 T1_30 的差异仅为 0031 guest-ready；T1_32 与 T1_31 的差异仅为 0032 fresh-only；T1_33 与 T1_32 的差异仅为 0033 host-appdata-barrier；T1_34 与 T1_33 的差异仅为 0034 visible-appdata-sync（回退 barrier + appdata 同步；UDS 39/39）；T1_35 与 T1_34 的差异仅为 0035 early-auth-replay（恢复排队/重放；UDS 39/39）；T1_36 与 T1_35 的差异仅为 0036 warmup-placeholder（warm-up 占位 + post-Set beacon；UDS 39/39）；T1_37 与 T1_36 的差异仅为 0037 suppress-second-status（READY 不发第二 status；UDS 39/39）；UDS tests 39/39 + Azahar 16/16 + soc 1/1 + svc 4/4 + cfg 3/3 PASS；详见 verification-0.6.1/local-play/real-game/uds-trace/ 与 full-uds 证据。
