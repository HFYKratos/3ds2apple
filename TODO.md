# TODO

> 当前已发布：**0.6.1**（2026-12-17，tag `v0.6.1` / GitHub Latest / Pages 已上线；发布后维护 main `8a86ef7`：README×4 精简、网站/截图/media-kit 刷新（21 图 / 3,108,561 B `83ba6825…`）、PR #17/#23 合入、分支保护启用、SkiaSharp 4 停止升级、iBuilder 评估）。0.6.0 及更早见 GitHub Releases 与 git tag。下一版本方向待用户定；以下为 0.6.1 后技术债/候选（非承诺）。

## 0.6.1 已发布（2026-12-17 归档）

- [x] tag `v0.6.1`（annotated → main `595c4e3`）+ GitHub Release + 三资产 + Pages（日期 2026-12-17、媒体资料、下载链接）
- [x] 三资产：Windows 155,533,968 `fb1beb2d…`；macOS 6,681,966 `be4f6b72…`；Linux 206,226,404 `74a30836…`；verify-release 40/0/0；Windows native 47 PASS；macOS 287/287；Linux self-test OK
- [x] GPL-3.0-or-later（0.6.0 及以前 Apache-2.0）；NOTICE/THIRD_PARTY/LICENSES/About 更新；release notes 9,718 B/10 组
- [x] Local Play 新 UI/容量 8 含主机/满员禁用与第 9 人拒绝/Nearby 自动刷新/auto-start ghost 修复；去手动 IP/端口/昵称编辑/Notes/诊断导出
- [x] UDS/Azahar L4-1…L4-4（wire 对齐+golden、状态收敛、0x000F/0x0010/Destroy/scan、明文 seq=0 数据面、Bind/Pull/0x0014/0x0017、Eject/Disconnect/Destroy→Deauth、重连复用节点槽位、多设备同时加入 Logoff 定向、满房半开 Auth 清理）；保留最小 early 0x88B6 + CCMP 离线扩展（documented）
- [x] 联机补丁整合：0001–0009 + `0010-uds-protocol` / `0011-uds-auth-identity-services` / `0012-azahar-localplay`（旧 0013–0018 仅 git 历史）
- [x] 真机门：A-only G1 62.522s + 5min 长稳 300.869s；短 B S1 directed Logoff + S2 disconnect/重连；W1a/W1b 与 W2 S1–S4（容量 14/14、auto-start 9/9）PASS
- [x] 发布后清理：旧 12-13 RC（未上传，备份已删，SHA 记录保留）、旧版本证据/发布物/中间构建、旧设计稿、旧本地分支、`/mnt/data/tmp` 清空；main 仅 main 分支；无 worktree；VM shutdown

## 发布后维护（2026-12-17 完成）
- [x] PR：Dependabot #15/#18–#22 合并；SkiaSharp 4 major #13/#14 关闭暂缓；**PR #17 free-run 60 Hz pacer 审查+合入**（`722d8a5` + follow-up `f869ca1`，FreeRunPacerTests 14/14，PR 树 xcodebuild ok）；**PR #16 iPhone Duo layout 审查后 Request changes**（待产品决定是否支持 Duo/iOS 27.1+ 与升级 Xcode 工具链；建议拆引擎+测试/源/UI+门控/非 Duo 回归）
- [x] main 分支保护：required checks Host self-checks + Rust crates；禁 force push/删除；enforce_admins=false；合并后自动删分支
- [x] README×4 大幅精简（96–141KB→11.1–14.1KB）；网站 EN/ZH 更新（13 sections/33 cards/32 FAQ/8 limits/19 新图、#localplay/#under-the-hood）；press/CREDITS/fact sheet/FAQ/media-kit 重建（2,760,916 B `20ec3a09…`）；旧 0.2.1/0.3.1 图退役；截图安全筛选（商业名/设备名/证书排除）
- [x] QA 持久工具恢复（`tools/qa-mhxx/` 9 脚本 + README）；PR17 VM 测试/xcodebuild；QA 截图（iPhone X 浅色 17/深色 19）与 launcher 安全 10 张；证据 `screenshots-0.6.1/`、`docs-0.6.1-prep/readme-site-0.6.1/`
- [x] 浅色 About/Other 加入网站/press/kit（21 截图 / 3,108,561 B / `83ba6825…`，task-92）；PR #23 tokio bump 合并
- [x] **iBuilderNX 评估完成**（`.internal/ibuilder-evaluation.md`）：非设备内编译器，Switch 已是 ARM64 改写 + 预编译 host + 自研 Mach-O/签名；3DS 需 3dsrecomp→C→LLVM 不适用；0.6.2 不做；0.7+ 可做 E1 内存 entitlement / player IPA 分发 UX，设备内 AOT 仅强需求时立项（E3 PoC 2–4 周）
- [x] Windows 0.6.1 截图尝试（WinVM 登录+SEED+--ui-smoke 挂起 >2.5min 无窗/无 PNG；证据 `launcher/windows/README.md`+attempt 日志；下次 ~20–30min 交互 cmd+日志定位）；macOS safe-18 仅计划（`launcher/macos-safe-18-plan.md`，~25–35min）

## 0.6.1 后技术债 / 候选（非阻塞）

- [ ] **L4-B（Azahar TODO 边界，可选）**：EjectSpectators stub、guest Deauth 处理、host Deauth 不广播 NodeMap、Destroy 3×Deauth、满房 Auth 拒绝包、passphrase/真实 CCMP 等（L4-A 已 documented deviation）
- [ ] **early 0x88B6 调查**：guest ConnectNetwork2 buffer 来源/时序 trace（当前仅保留最小 early sync；host-alone 不触发；改 0012/T1 需重出壳/回归）
- [ ] **代码清理**：8 项未用项 + `uds.rs:2813` 过时注释（`beacon.rs` MacAddress/NINTENDO_TAG_NETWORK_INFO；`transport.rs` BROADCAST_MAC；`uds.rs` FIRST_TAG_DATA/NodeMap::{clear,remove,count}/UdsState::connected/node_bytes/beacon）
- [x] **QA 持久工具恢复（2026-12-17）**：`w1_trace/w1_capacity/w2_autostart/qa_lp_ui/w2_deauth/w2_reconnect/w2_analyze/l4_sampler/l4_summarize` 已落盘 `tools/qa-mhxx/` + README 判据映射（离线+旧证据验证；下次真机窗口先 `--selftest`/对照 checklist）
- [ ] **Windows VM native selftest 自动化**：ONSTART 不自动触发 → 需手动/QEMU monitor 登录（环境改进，非产品）
- [x] **SkiaSharp 4 不再升级（用户决定 2026-12-17）**：保留 SkiaSharp 3.119.4；PR #13/#14 已关闭；`.github/dependabot.yml` 已忽略 SkiaSharp* major 更新；未来如 Avalonia 生态兼容再单独立项
- [ ] Windows 0.6.1 启动器安全截图重试（交互 cmd 直跑 `--ui-smoke` + `C:\shots\smoke.log` 定位卡点，或正常窗口截空库；~20–30min）
- [ ] macOS `SnapshotRenderer` 安全 fixture 实施（见 `screenshots-0.6.1/launcher/macos-safe-18-plan.md`；MockBackends 合成 Example Game/合成 UDID/Team，保 287 selfchecks，VM 重建 18 图；~25–35min）
- [ ] 可选：E1 `increased-memory-limit` entitlement 实验（1–2 天，见 iBuilder 评估）；E2 预编译 `.32a`/player-only IPA 分发 UX 评估；E3 设备内 3DS AOT 编译仅用户强需求时立项（先 2–4 周 PoC）
- [ ] PR #16 iPhone Duo layout：产品决定（是否支持 Duo/iOS 27.1+、是否升级 Xcode 27.1+ 发布 VM/CI）；若接受需 rebase/拆分/门控/非 Duo 回归/真机矩阵
- [ ] WDA profile 2026-12-23 到期前如需真机再重签（`tools/wda/README.md`、`verification-0.6.1/resign-20261217/`）
- [ ] 0.7 / 新版本功能：由用户决定（P2P/AWDL/Multipeer 等早期研究已归档，不再作为 0.6.1 承诺）
