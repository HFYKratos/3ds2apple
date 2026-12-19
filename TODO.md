# TODO

> 当前已发布：**0.6.1**（2026-12-17，tag `v0.6.1` / GitHub Latest / Pages 已上线）。**0.6.2-beta3 内部测试包已构建并完成 A/B 回归（2026-12-19，build 4，未发布/无 tag）**：main `bb1f418`（产品树 `892ef30`）；三资产 `out/release/v0.6.2-beta3/`（Win `6f4bbbfc…`/macOS `3a854b34…`/Linux `c4fc9a5a…`；verify 40/0/0 + WinVM 47 PASS；纯测 90/13/112/8/26；macOS 287/287）；小屏默认右上/去（默认）/迁移；Hybrid 上下屏换位（gpu 0013/T1_13）；Azahar 风格 L/R 药丸/统一 D-pad/面键/摇杆帽；Quick 竖屏内收/横屏左侧条；Reset 入口；皮肤 auto-hide 持久化 + 齿轮可达；ModernFS Quick 锚点合并；A/B 实测无 FAIL；未发布。0.6.0 及更早见 GitHub Releases 与 git tag。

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


## 0.6.2-beta1 内部测试（2026-12-17，未发布）
- [x] iOS 触摸/点击修复：UIKit `TouchCapture` 替换全部 8 个游戏内零位移 `DragGesture` 命中层（按钮/摇杆/D-pad/skin 三处/下屏两处）；按下即触发/长按/滑出保持/多键/取消释放/上层不吞；SettingsModelTests 77、LocalPlayTests 107、product+diag build OK
- [x] 安全区内容框：画面/控件/skin/触摸/编辑器入安全区；黑底全屏；task-99 整皮肤（背景+item+hit+screens+holes）入内容框 → New Atomic 横屏双影消除；A 实测 stock 竖横/ModernFS 竖/New Atomic 横 after PASS；R hitFrame 769=+1pt（art 止 751）可接受
- [x] 0012 一次更新（7473 行 `9f9e7145…`；T1 `4fc4e012…`）：L4-B EjectSpectators 0x0006/0x0007、host Deauth 广播 NodeMap、Destroy 3×Deauth；early 0x88B6 trace + 保留最小 sync；8 项+注释+4 死测清理；CCMP/传输层不动；strict 12/0/0、UDS 36/36、Azahar 28/28、golden 5/5、room 2/2、full 248+1（既有 loader）；markers 32/17/71/1
- [x] 版本 0.6.2 + product shell `7b82023c…`/8,361,783 B（pin `cb0a857`）；beta1 三资产（Win 155,533,887 `955eaff4…`；macOS 6,681,977 `5f8a31ed…`；Linux 206,234,792 `85df4571…`；verify 40/0/0；macOS 287/287+旧 pin 拒绝；WinVM 自动 47 PASS）；**不 tag/Release/Pages**
- [x] Windows VM selftest 自动化：ONSTART SYSTEM 全自动 47 PASS（根因=自写 run-selftest.cmd 括号语法 bug；fallback 改 opt-in；fresh-install autounattend 路径未验证）
- [x] 内部说明草稿：`out/release/release-notes-0.6.2-beta1.md` + `verification-0.6.2/docs/`（docs 回填 build 2/QA 中）
- [x] **host-alone G1/长稳（12-18 补验）**：12-17 A-only 因 QA 工具阻塞未完成（历史保留）；**12-18 B-host 0012-062 G1 60.321s + 5min 长稳 270.104s PASS**（`azahar-062/g1-062-bhost`、`long-062-bhost`；tx176=[1]、429B only、无 48/Eject/Unbind/Shutdown/Destroy、新 trace host-alone=0、extdata 不变）→ 等效覆盖 0012-062 运行时；A/B 收尾 12-18 09:46 锁屏/WDA 停/extdata 未变
- [x] **B（iOS26.7.3 灵动岛）触摸/安全区**：stock 竖/横、ModernFS 竖、New Atomic 横全 PASS（content 顶 59/横侧 59；R +1pt 可接受）；触摸 T（单击/长按/D-pad/摇杆/下屏/多键/皮肤）PASS；extdata `611d810b…` 未变（`touch-safezone-062-b`）
- [x] **A-host B-guest S1（12-18）**：PASS（`azahar-062/b-s1-062`；host phase stable 32.814s；EAPoL→c2 +35.0ms；guest first176=c2/52 counter=2/40·112/40+268；hall 40s；B row2 QA 存档、用户 row1 未动）
- [ ] **S2（可选）**：B hall「通信切断」0.6.2 触摸坐标/手势未适配（`b-s2-probe-062`；无 Deauth 证据/无负面结论）；待 3DS 按钮/扫描定位后补 `w2_deauth`+`w2_reconnect`（预期 A `node_map_tx=1`、2 机 count=0）
- [ ] **iOS27 真机**待其他用户反馈（修复基于根因+UIKit 捕获）；**G2/G3**（键盘/后台/隐私盖/sheet/编辑器）、3DS_FLEX/3DS fixtures、iPad 未测
- [ ] **early 0x88B6 删除/本地写回**：需后续 B W1a/W1b 专项（本轮保留最小 sync+trace）
- [ ] 0.6.2 正式发布/公开 beta 决定（tag/Release/站点/截图/README 待用户明确批准）；Windows/macOS 截图仍待补；PR #16 待产品决定
- [ ] 体验备注：用过 skin 自动隐藏自带控件后切回内置需手动开「显示虚拟控制器」（非 0.6.2 回归，后续 FAQ/提示可改善）



## 0.6.2-beta3 内部测试（2026-12-19，build 4，未发布）

- [x] **发布前补测（2026-12-19 08:13–10:06，无 FAIL；`verification-0.6.2/pre-release-062/`）**：A 无线恢复根因（LP 房未 up 时启游戏→先 LP 自动房 up 再启游戏）；S2 PASS；W1a 13/13（旧 0010 判据由 gpu 修正）；W1b 13/13（紧凑重做+gpu 复核；首跑 4/13 为 B AppLog 2MiB 截断 capture-limited）；容量 14/14；隐私盖 PASS（用户手动 App Switcher：黑底+pause+已暂停）；B 长稳 5min；A/B 3DS 软键盘（A「あか」发送）；A Edit build4（取消/Reset→standard/Done→custom）；A custom+skin 旧行为；B Gamepad Reset popover 确认→自动布局；B sheet auto-hide；A/B 矩阵（A 菜单 D-pad/摇杆/下屏；B 对角双高亮 dvt 截图/摇杆/多键）；B NewAtomic 横屏；A 3DS Standard 横屏单点；A NewAtomic 横屏 build4 PASS；A 全局 Swap+Hybrid 4/4 真机 PASS；Hybrid normal 触摸 PASS（B 侧栏下槽→菜单 56.82）；滤镜仅 readback fallback/无声明 filters 皮肤（代码+单测）；Windows 0.6.2 截图 9/9 交付（empty 可直接公开；settings/deploy 需裁剪/真机重拍）；`release-notes-0.6.2-beta3.md` 发布前定稿（task-126）；early 0x88B6 C1 只读评估完成（→0.6.3 立项，当前保持 documented sync）
- [ ] **发布前最终 pending（非阻塞）**：Hybrid global/swap-only 触摸未真机（normal PASS；槽位身份已证）；Hybrid 滤镜真机（无声明 filters 皮肤）；实体手柄真机 deferred **0.6.3**；iPad 无设备；PR #16 parked；iBuilder 暂不做；清理发布后（tmp 845M/out/launchers 1.8G）；**公开发布决定待用户**（tag/Release/Pages/公开 README×4/网站/press/media-kit/公开 notes/Windows 截图选用）


- [x] iOS ① 小屏位置默认右上（旧右下默认一次性迁移 + marker；删除「（默认）」；Large 描述右上）；② Hybrid 侧栏「上下屏换位」开关（默认关；自然高度互换/触摸/滤镜随屏/左大屏不变；gpu 0013 ABI + readback）；③ Azahar 风格矢量组件（L/R 2.04:1 药丸、浅灰圆面键、统一 D-pad 32.3% 臂/方形命中/每轴 0.5 死区/相邻对角/双高亮/滑动、摇杆帽 65%/77%；无 PNG 复制；GPL 归属）；④ Quick（竖屏 16%/84% 内收；横屏左侧安全条 16%/84% 上/下；编辑回退/无刘海/iPad fallback/skin 抑制）
- [x] 修复：task-113 Reset 可达（in-game Virtual controls `menu-reset-controls` + Edit `control-edit-reset`/`control-edit-done`；`resetVirtualControls` 清 auto-hidden/恢复 show/standard）；`UI.controlsAutoHiddenForSkin`+`ControlsAutoHidePolicy`（内置恢复/手动关保持/跨重启）；task-115 ModernFS Quick 锚点合并（`mergingShippedQuickAnchors`/`resolvedForRuntime`；Default+skin 保留 Quick 锚点，custom 不变）+ onAppear auto-hide；task-117 skin auto-hide 时 Settings 齿轮可达（+10 行）
- [x] gpu 0013 新增补丁（Hybrid 侧栏换位；212 行 `6393364e…`；T1_13 `3249d99b…`；0012/T1_12 不变）；构建修复 `f80a705` ScreenGeometry、`ade4583` AppSettings init、test-only `c17d61a`/`b67883b`/`6929c13`/`8ef895b`；T1 clean-base ref 恢复（`toolchain/mac/t1-refs/`）
- [x] 构建门：三资产 Win 155,608,376 `6f4bbbfc…`/macOS 6,683,910 `3a854b34…`/Linux 206,308,269 `c4fc9a5a…`（总 368,600,555 B）；verify 40/0/0；WinVM 47 PASS；macOS 287/287（旧 build3 壳 286/287 拒绝）；Linux/Windows self-test OK；纯测 Settings 90/ControlLayout 13/LocalPlay 112/Mapping 8/Skin 26；shell 8,422,492 `dcd2c6bf…`（pin `bb1f418`）；diag 190,464,284 `40eda74c…`（base 892ef30；profile 2026-12-25 18:07Z）；build1–4 归档 `beta3-build{1,2,3,4}/`；beta1/beta2/v0.6.1/v0.6.0 未动；未 tag/Release/Pages
- [x] QA（A/B）：build4 齿轮修复 PASS（ModernFS auto-hide→齿轮可见→菜单→Reset→Quick 16%/84%+controls 可见；A 单击 20.01/B 14.12）；skin 手动关/内置 show=false 齿轮；B NewAtomic 横屏、A 3DS_FLEX 横屏；B 跨重启/手动关；Edit Reset/Cancel/Done；Hybrid 四组合（B）；B 长稳 4m18s；迁移构造 PASS；无 FAIL；a11y 菜单中 gear 残留=非阻塞 cosmetic；Hybrid/Large 重叠=expected（Azahar 布局固有）；未发布
- [ ] **beta3 pending（非阻塞）**：A D-pad 对角/四角/双高亮/摇杆/下屏/多键（A hub 被影片卡）；A NewAtomic 横屏；B 矩阵 build4；Hybrid 触摸/滤镜；软键盘/隐私盖；custom+skin；S2（A 无线阻塞）；**实体手柄真机 deferred 0.6.3**；Windows 截图（Avalonia WinVM 挂起）；early 0x88B6 删除；iPad；PR #16 parked；iBuilder 暂不做；清理发布后；**公开发布/转正式版待用户决定**
- [ ] 体验/已知：skin auto-hide 时齿轮已可达；skin 自带 Home 与 app 齿轮同槽覆盖（后续去重）；Edit 无独立 Cancel（确认弹窗有）；ModernFS auto-hide Reset 后 Quick 回 16%/84%；T1 clean-base ref 已恢复

## 0.6.2-beta2 内部测试（2026-12-18，未发布）
- [x] iOS ① LP UI：房内隐藏「创建房间」区块、离房恢复（A/B beta2 截图确认：in-room `local-play-create-room`/`auto-*` absent、current-* present；离房恢复）；LocalPlayTests 112
- [x] iOS ② 默认虚拟按键对齐 Azahar（A/B/X/Y、L/R、Start/Select、D-pad/CirclePad 可见；ZL/ZR/C-stick/Swap/FF 隐藏；PR#2468；方形 L/R/Start/Select；旧默认迁移；Settings=HOME）；Quick save/load 保留并锚定安全区边距（竖屏刘海两侧/横屏侧条；A/B 实测；ModernFS 皮肤 chips 抑制无重复；编辑回退内容框）；ControlLayoutTests 13
- [x] iOS ③ 手柄 P0/P1：Auto/Nintendo/Xbox 面键布局（仅 Auto-Map）、Reset、共享 Deadzone、Cycle Layout、后台/断连清输入、系统手势禁用、Gamepad 页状态；ControllerMappingTests 8；无实体手柄真机验证（用户后续测）
- [x] beta2 资产：`out/release/v0.6.2-beta2/` Win 155,573,232 `0f7776ad…` / macOS 6,682,874 `01d75cd3…` / Linux 206,276,242 `f794dc87…`（总 368,532,348 B）；shell `ecf1aef0…`/8,398,027 B（pin `f1c3eff`）；diag `0012-062b2` `db99e5dd…`/190,439,860 B（base 0482d82；T1 4fc4e012；`--no-t1-ref` 记录）；verify-release **40/0/0**；WinVM 47 PASS；5 套纯测 8/13/112/77/26；macOS 287/287（旧 pin 286/287）；Linux self-test OK；beta1 未动；未 tag/Release/Pages
- [x] WDA-iOS27 评估：**可用**（隔离/主 pmd3 11.78.1 + cryptex DDI + WDA17.2.1；tap/XML/截图/launch/pkill PASS；首次 DDI 重试；**iOS27 Enable UI Automation 密码确认机制**已记录；文本输入丢字 FB24932647 限制）；主 `/home/kratos/pmd3` 已升级 **11.78.1** 并冒烟；`tools/pmd3-ios27` 保留回退；`.internal/wda-ios27-assessment.md` + `verification-0.6.2/wda-ios27/`
- [x] QA beta2：A/B LP UI PASS；B iOS27 触摸（A 4.64/Start/D-pad/摇杆/下屏/B/多键）、横屏安全区+Quick 侧条、A 单击；A iOS16 Azahar 布局/Quick 顶带与侧带/旋转/ModernFS/可见性/Gamepad 页；无 FAIL；A/B 收尾锁屏、extdata 未变；证据 `beta2-regression-{a,b}/`
- [x] 内部说明 `out/release/release-notes-0.6.2-beta2.md`（37,321 B `19621640…`；docs 正回填 QA 最终）；beta2 证据 `verification-0.6.2/beta2/`
- [ ] **beta2 pending（非阻塞）**：S2（A 先切断通信后 3DS 无线关闭，待恢复后 A+B 短窗口；坐标已备）；B 的 ModernFS/New Atomic、软键盘/隐私盖；A 的 New Atomic 横屏/Edit anchor→Reset/3DS Standard 单点/软键盘/deadzone·Reset 定位；实体手柄真机；长稳/early 0x88B6 删除；Windows 截图（Avalonia WinVM 挂起，诊断已存）；macOS safe-18 已完成；PR #16 parked；**公开发布/转 0.6.2 正式版待用户决定**
- [ ] 体验备注：A `showTouchControls=false`（选 ModernFS 自动隐藏自带控件；恢复内置后窗口内未重开 → 进游戏齿轮→虚拟按键选项→显示虚拟控制器 1 步恢复；非 beta2 回归）
- [ ] 环境：A/B 已锁屏；`/mnt/data/tmp` 待清；`out/launchers` staging 可清；保留 v0.6.0/v0.6.1/v0.6.2-beta1/v0.6.2-beta2

## 0.6.1 后技术债 / 候选（非阻塞）

- [x] **L4-B 离线下子集（0.6.2-beta1）**：EjectSpectators 0x0006/0x0007、host Deauth NodeMap、Destroy 3×Deauth（离线测试）；剩余：passphrase/真实 CCMP 等仍 documented deviation（用户要求 CCMP 保持 Azahar 一致不动）
- [x] **early 0x88B6 调查（0.6.2-beta1）**：guest buffer/时序 trace + 离线对照 + FINDING；保留最小 sync；删除/本地写回需后续 B W1a/W1b
- [x] **代码清理（0.6.2-beta1）**：8 项未用项 + `uds.rs:2813` 注释 + 4 死函数旧测；cargo warnings 43→11（UDS scope 0）
- [x] **QA 持久工具恢复（2026-12-17）**：`w1_trace/w1_capacity/w2_autostart/qa_lp_ui/w2_deauth/w2_reconnect/w2_analyze/l4_sampler/l4_summarize` 已落盘 `tools/qa-mhxx/` + README 判据映射（离线+旧证据验证；下次真机窗口先 `--selftest`/对照 checklist）
- [x] **Windows VM native selftest 自动化**：ONSTART SYSTEM 自动 47 PASS（0.6.2）；根因 run-selftest.cmd 括号 bug；fallback opt-in；fresh-install autounattend 待重装验证
- [x] **SkiaSharp 4 不再升级（用户决定 2026-12-17）**：保留 SkiaSharp 3.119.4；PR #13/#14 已关闭；`.github/dependabot.yml` 已忽略 SkiaSharp* major 更新；未来如 Avalonia 生态兼容再单独立项
- [ ] Windows 0.6.1 启动器安全截图重试（交互 cmd 直跑 `--ui-smoke` + `C:\shots\smoke.log` 定位卡点，或正常窗口截空库；~20–30min）
- [ ] macOS `SnapshotRenderer` 安全 fixture 实施（见 `screenshots-0.6.1/launcher/macos-safe-18-plan.md`；MockBackends 合成 Example Game/合成 UDID/Team，保 287 selfchecks，VM 重建 18 图；~25–35min）
- [ ] 可选：E1 `increased-memory-limit` entitlement 实验（1–2 天，见 iBuilder 评估）；E2 预编译 `.32a`/player-only IPA 分发 UX 评估；E3 设备内 3DS AOT 编译仅用户强需求时立项（先 2–4 周 PoC）
- [ ] PR #16 iPhone Duo layout：产品决定（是否支持 Duo/iOS 27.1+、是否升级 Xcode 27.1+ 发布 VM/CI）；若接受需 rebase/拆分/门控/非 Duo 回归/真机矩阵
- [ ] WDA profile 2026-12-23 到期前如需真机再重签（`tools/wda/README.md`、`verification-0.6.1/resign-20261217/`）
- [ ] 0.7 / 新版本功能：由用户决定（P2P/AWDL/Multipeer 等早期研究已归档，不再作为 0.6.1 承诺）
