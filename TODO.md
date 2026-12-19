# TODO

> 当前已发布：**0.6.2**（2026-12-19，tag **v0.6.2** → main **3f694de**；GitHub Release/三资产服务端 digest/Pages 已核；证据 verification-0.6.2/release-0.6.2/RELEASE-VERIFIED.md）。上一个发布：0.6.1（2026-12-17，v0.6.1）。**0.6.3-beta1 内部构建 build2 已完成并全门通过（内部 beta；不 tag/Release/Pages/upload）；A 侧真机 PASS 并收尾；B 项 pending（B 被用户拔走）；是否发布 0.6.3 需用户明确授权。**

## 0.6.2 已发布（2026-12-19 归档）

- [x] tag annotated **v0.6.2**（对象 35ca6411…）→ main **3f694de**（release: publish 0.6.2 docs, screenshots, media kit and release notes）；GitHub Release（Latest）https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.2 ；Pages /、/zh/、/press/ live 已核；CI + Pages deploy success。
- [x] 三资产（out/release/v0.6.2/；总 368,600,313 B；服务端 digest 已核）：Win 155,608,457 1afca226…；macOS 6,683,875 e2ec092c…；Linux 206,307,981 8324a0f1…；verify-release 40/0/0；WinVM 47 PASS 20261219-104226；macOS 287/287（旧 pin 拒绝）；Linux/Windows self-test OK；beta/round 扫描 0。
- [x] release notes 12,254 B / 50 行 / b10554ce…（# 0.6.2 + What's new + Fixes，中英双语；Release 正文一致）；README×4 / 网站 EN+ZH / press / CREDITS / fact sheet / FAQ / 描述 / legal / demo 更新；22 图（12 iOS 0.6.2 + 2 Windows 0.6.2 empty + 2 macOS 0.6.2 empty + 6 Linux 0.6.1 标注）；hero/og/social 重建；media-kit 3,660,058 B / 03bfb563…（41 entries、确定性）；docs validator 89/89、TBD=0、禁词/敏感扫描 0。
- [x] 功能/修复：默认按键对齐 Azahar + 矢量按键（L/R 药丸/统一 D-pad/摇杆帽）；Hybrid 侧栏上下屏换位；小屏默认右上+迁移+删「（默认）」；UIKit 触摸捕获/安全区/整皮肤内容框；Quick 新位置（竖 16/84、横左侧安全条）；Reset virtual controls 可达；皮肤 auto-hide 持久化/Built-in 恢复/齿轮可达；手柄 Auto/Nintendo/Xbox 面键/Reset/Deadzone/Cycle Layout/后台断连释放；LP 房内隐藏 Create + 本地无线对齐/回归；GPL/Azahar 归属；AOT-only 无 JIT。
- [x] 验证（无 FAIL）：S2、W1a 13/13、W1b 13/13、容量 14/14、隐私盖（手动 App Switcher）、B 长稳 5min、A/B 矩阵、A/B 软键盘、A Edit、A custom+skin、B Gamepad Reset、B sheet auto-hide、B NewAtomic 横屏、A 3DS Standard 横屏单点、A NewAtomic 横屏、A 全局 Swap+Hybrid 4/4、Hybrid normal 触摸、A 无线恢复根因；A/B 收尾（解锁、extdata 未变、prefs 恢复、WDA 停）。
- [x] 发布后清理（docs 范围）：删除内部 beta notes（out/release 与 verification-0.6.2/docs 副本）、beta3-prep-plan、.internal/beta2-input-research.md；更新 PROJECT_HANDOFF/PROJECT-FILES/AGENTS/TODO/agents 文档。QA task-132 已清旧 beta 证据/qa-mhxx 备份（verification-0.6.2 清理后约 1.9G：8.8G→5.6G→1.9G）；out/release beta 资产/notes 已清；launcher task-130（shots 变体/worktree/out-launchers 1.8G）与 Lead（tmp ~3.8G）清理中/待收口（以 PROJECT-FILES 为准）。
- [x] 0.6.1/0.6.0 归档保留（tag/Release/本地 out/release/v0.6.1、v0.6.0 与 notes 不可动）。
- [x] **发布后公开物刷新（2026-12-19；task-1/2/3/13）**：新增 2 张 Windows 0.6.2 Settings 安全裁剪（Launcher updates + Language；EN 568×550 / ZH 568×534）；站点 EN 23 / ZH 23、press 与 media-kit **24 图**（12 iOS + 4 Windows + 2 macOS + 6 Linux 0.6.1）；media-kit **3,721,407 B / `aaf2b8ae957288030de8a84b7aba08e40da7d137a5b1a03ef42dccf2030399e7`**（43 entries / 24 图、固定时间戳、两次重建一致）；CREDITS 更新（Deploy/fixture 原图不公开、公开文本无字面机路径）；validator 152/152、TBD=0、敏感扫描 0、site-checks 0；QA 预合并审计 PASS（含 F1 delta 复审）；三资产/tag/Release/notes/发布时 22 图快照（3,660,058 B / 03bfb563…）未动；证据 `verification-0.6.2/post-release-062/public-materials-062/`；线上 Pages/kit 复核见 QA task-3。

## 0.6.3-beta1（2026-12-19；内部 beta；不 tag/Release/Pages/upload）

> 用户 2026-12-19 决定：内部 beta 迭代；Azahar 预设对齐（大屏幕、单屏幕等细致对比）；GPU 滤镜 0.6.3 实装；B 一会接回；Dependabot #25/#26 合并。版本 app/launcher 0.6.3、包标签 0.6.3-beta1。

- [x] **early 0x88B6 C1**：0012 7627 行 20f8a3f2…；T1_12 2d659b8c…；T1_13 随 0013 更新 1b8c8718…；UDS 40/40、Azahar 28/28、golden 5/5、room 2/2、full 252+1；strict 13/0/0；markers 32/16/73/1。A-only G1 PASS（61.567s；无 early sync/0x88B6；extdata 未变）。**B W1a/W1b/W2 pending**（B 短窗口；失败回退 4fc4e012 documented sync）。
- [x] **皮肤/全屏/预览/Edit 修复**：task-5（旋转 auto-hide、整皮肤全窗、Built-in 预览、Edit Quick 锚点/Done 一致）+ **task-21**（Azahar swapped custom viewport 二次 fit 修复：screenSwapped 按显示屏幕 native；readback/preview/integer/触摸同源；Edit a11y 暴露 15 个 control-edit-*）。A 侧 A2 核心 PASS；build2 三场景 a11y PASS。
- [x] **Azahar 预设布局对齐**：Large 比例 1–5/默认 2.25、8 位置/居中、Single/Side/Original/Portrait 换屏几何、Built-in 预览/编辑器；A build1 非 swap 全 PASS（≤1.2pt）；**build2 swapped 全 PASS**（Large 0.7/Side 0.5/Original 1.0/Portrait Default 0.6/Portrait Original 0.3/Single 0.7/Custom+swap 1.2/Custom 1.5/非 swap Large 0.8/Hybrid global 1.2）。
- [x] **GPU skin filters + Hybrid+global**：0013 2664 行 3d24e4c6…；8 个颜色 CI 滤镜 GPU Vulkan pipeline + JSON FFI + unsupported 精确告警 + readback CoreImage 全链；Hybrid+global 497.78×240 三槽/仅左大 320×240 可触/sidebar 正交；gpu backend 37/37、overlay 23/23、全 gpu lib 243+4 ignored；A 真机 filters PASS（basic/unsupported/恢复）+ Hybrid 几何/触摸 PASS；限制：skin swap override 关闭、Hybrid 3 槽+滤镜/readback/portrait 滤镜未覆盖。
- [x] **WDA 续签（task-8）**：A WDA16 / B WDA17；新 profile 到期 **2026-12-26 06:02:50Z**（未触发 2FA）；旧 IPA 备份。
- [x] **Hybrid global/swap-only 补测（task-9）**：A+B 0.6.2 4/4 配置 PASS；滤镜 baseline 确认 readback-only。
- [x] **README / 注释清理**：ios/app/README.md 清理+更新（92cddb6→72697e3→task-18；当前 2,040 行）；源码注释清理 96 文件 +849/−858（comments-only，8256822）。
- [x] **Dependabot #25/#26**：Avalonia 12.2.2 三项已合（f5a0dca + fafa2fb；CI success）。
- [x] **构建 build1 + build2**：build1（base 46c0c0b；三资产 af5e5abf…/9a153b33…/1c362c9a…；shell bb03655d…；diag e2a20205…）归档；**build2（base e863bea；三资产 Win bd8df86b…/155,649,180、macOS a59c0dff…/6,683,883、Linux b3f9e428…/206,364,135；shell 04f621b3…/8,465,508 B；diag 3491d1c5…/190,513,742 B；profile 2026-12-26 08:55:24Z）**：verify-release **40/0/0**、WinVM **47 PASS**（20261219-205435）、macOS 287/287+18 图、Linux self-test OK、Windows host clean self-test PASS、纯测 282+102、product/diag PASS。
- [x] **A 侧真机与收尾（task-12 A 部分）**：build1+ A2/A3/A4/A5 + build2 swapped/a11y/触摸全 PASS；A 收尾：prefs 逐字节 baseline ee71b4cf…、extdata da9b84c1… 未变、4 皮肤（ModernFS filters 空）、Home 解锁、WDA/forward 停、power assertion 停。证据 qa-063b1/、qa-063b1-build2/。
- [ ] **B 短窗口（pending）**：C1 W1a/W1b（w1_trace --mode 0012-063 13/13）+ W2 S1/S2 + B 原始 01–03（430×932/932×430）+ B Azahar/Hybrid/filters/回归 + B 收尾；需用户插回 B（WDA 12-26 前）。
- [ ] **是否发布 0.6.3（需用户明确授权）**：tag/Release/三资产/Pages/公开 README/notes/kit 未动；先完成 B 窗口再请示。
- [ ] **其余 backlog（未纳入本轮）**：实体手柄真机（deferred）、iPad、PR #16 parked、iBuilder 0.7+、Windows Deploy/完整 settings 截图、0.6.1 技术债；已知 expected/cosmetic 同前（Hybrid/Large 叠层、a11y gear 残留、Edit 无独立 Cancel、custom+skin 旧行为、A 大厅静态帧差、WDA↔dvt、W1b AppLog 2MiB 截断）。
- [ ] **收尾/清理**：0.6.3-beta1 证据（~2GB）保留；out/launchers 已删、/mnt/data/tmp 已清空、无 worktree；发布/清理前以 .internal/PROJECT-FILES.md 为准。

## 历史归档（摘要；详见 GitHub Releases/tags 与 verification-0.6.1/）

- **0.6.1**（2026-12-17，tag v0.6.1 → 595c4e3）：GPL-3.0-or-later；Local Play 重设计（容量 8 含主机/满员/自动开始）；UDS/Azahar L4-1…L4-4（wire/golden/明文 seq=0/Deauth/重连/多设备）；Windows 155,533,968 fb1beb2d… / macOS 6,681,966 be4f6b72… / Linux 206,226,404 74a30836…；verify 40/0/0 + WinVM 47 + macOS 287/287；PR #17/#23、SkiaSharp 4 不再升级、main 分支保护；README×4 精简 + 网站/press/kit（21 图/3,108,561 B）刷新。
- **0.6.0 / 更早**：见 GitHub Releases（v0.1.0–v0.6.1）与 git tag；0.6.0 及以前 Apache-2.0。
