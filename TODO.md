# TODO

> 当前已发布：**0.6.2**（2026-12-19，tag **v0.6.2** → main **3f694de**；GitHub Release/三资产服务端 digest/Pages 已核；证据 verification-0.6.2/release-0.6.2/RELEASE-VERIFIED.md）。上一个发布：0.6.1（2026-12-17，v0.6.1）。**0.6.3-beta1 已启动规划（内部 beta；不 tag/Release/Pages），见下；发布仍需用户明确授权。**

## 0.6.2 已发布（2026-12-19 归档）

- [x] tag annotated **v0.6.2**（对象 35ca6411…）→ main **3f694de**（release: publish 0.6.2 docs, screenshots, media kit and release notes）；GitHub Release（Latest）https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.2 ；Pages /、/zh/、/press/ live 已核；CI + Pages deploy success。
- [x] 三资产（out/release/v0.6.2/；总 368,600,313 B；服务端 digest 已核）：Win 155,608,457 1afca226…；macOS 6,683,875 e2ec092c…；Linux 206,307,981 8324a0f1…；verify-release 40/0/0；WinVM 47 PASS 20261219-104226；macOS 287/287（旧 pin 拒绝）；Linux/Windows self-test OK；beta/round 扫描 0。
- [x] release notes 12,254 B / 50 行 / b10554ce…（# 0.6.2 + What's new + Fixes，中英双语；Release 正文一致）；README×4 / 网站 EN+ZH / press / CREDITS / fact sheet / FAQ / 描述 / legal / demo 更新；22 图（12 iOS 0.6.2 + 2 Windows 0.6.2 empty + 2 macOS 0.6.2 empty + 6 Linux 0.6.1 标注）；hero/og/social 重建；media-kit 3,660,058 B / 03bfb563…（41 entries、确定性）；docs validator 89/89、TBD=0、禁词/敏感扫描 0。
- [x] 功能/修复：默认按键对齐 Azahar + 矢量按键（L/R 药丸/统一 D-pad/摇杆帽）；Hybrid 侧栏上下屏换位；小屏默认右上+迁移+删「（默认）」；UIKit 触摸捕获/安全区/整皮肤内容框；Quick 新位置（竖 16/84、横左侧安全条）；Reset virtual controls 可达；皮肤 auto-hide 持久化/Built-in 恢复/齿轮可达；手柄 Auto/Nintendo/Xbox 面键/Reset/Deadzone/Cycle Layout/后台断连释放；LP 房内隐藏 Create + 本地无线对齐/回归；GPL/Azahar 归属；AOT-only 无 JIT。
- [x] 验证（无 FAIL）：S2、W1a 13/13、W1b 13/13、容量 14/14、隐私盖（手动 App Switcher）、B 长稳 5min、A/B 矩阵、A/B 软键盘、A Edit、A custom+skin、B Gamepad Reset、B sheet auto-hide、B NewAtomic 横屏、A 3DS Standard 横屏单点、A NewAtomic 横屏、A 全局 Swap+Hybrid 4/4、Hybrid normal 触摸、A 无线恢复根因；A/B 收尾（解锁、extdata 未变、prefs 恢复、WDA 停）。
- [x] 发布后清理（docs 范围）：删除内部 beta notes（out/release 与 verification-0.6.2/docs 副本）、beta3-prep-plan、.internal/beta2-input-research.md；更新 PROJECT_HANDOFF/PROJECT-FILES/AGENTS/TODO/agents 文档。QA task-132 已清旧 beta 证据/qa-mhxx 备份（verification-0.6.2 清理后约 1.9G：8.8G→5.6G→1.9G）；out/release beta 资产/notes 已清；launcher task-130（shots 变体/worktree/out-launchers 1.8G）与 Lead（tmp ~3.8G）清理中/待收口（以 PROJECT-FILES 为准）。
- [x] 0.6.1/0.6.0 归档保留（tag/Release/本地 out/release/v0.6.1、v0.6.0 与 notes 不可动）。
- [x] **发布后公开物刷新（2026-12-19；task-1/2/3/13）**：新增 2 张 Windows 0.6.2 Settings 安全裁剪（Launcher updates + Language；EN 568×550 / ZH 568×534）；站点 EN 23 / ZH 23、press 与 media-kit **24 图**（12 iOS + 4 Windows + 2 macOS + 6 Linux 0.6.1）；media-kit **3,721,407 B / `aaf2b8ae957288030de8a84b7aba08e40da7d137a5b1a03ef42dccf2030399e7`**（43 entries / 24 图、固定时间戳、两次重建一致）；CREDITS 更新（Deploy/fixture 原图不公开、公开文本无字面机路径）；validator 152/152、TBD=0、敏感扫描 0、site-checks 0；QA 预合并审计 PASS（含 F1 delta 复审）；三资产/tag/Release/notes/发布时 22 图快照（3,660,058 B / 03bfb563…）未动；证据 `verification-0.6.2/post-release-062/public-materials-062/`；线上 Pages/kit 复核见 QA task-3。

## 0.6.3-beta1（2026-12-19 规划启动；内部 beta，不 tag/Release/Pages）

> 2026-12-19 用户立项范围：① early 0x88B6 C1；② Hybrid global/swap-only 触摸与滤镜补测；③ WDA profile 12-23 续签、`ios/app/README.md` 与源码 beta 历史清理；④ 皮肤问题（仅横屏皮肤错位/全屏含刘海/Built-in 预览/Edit layout Quick 与 Done）；⑤ 参考 Azahar 屏幕布局比例与位置对齐预设。任务板进行中；版本 app/launcher 0.6.3、包标签 0.6.3-beta1；发布门另行请示。

- [ ] **early 0x88B6 C1**（.internal/early-0x88b6-c1-eval.md）：离线 C1 本地写回 36/36；需新 0012/T1_12/round/shell + 短 B W1a/W1b 判定；当前 0.6.2 保持 documented minimal sync，不改 0012/T1_13。若 C1 13/13 通过可删 early sync；失败保留并回退。
- [ ] **实体手柄真机**（deferred 0.6.3）：Auto/Nintendo/Xbox 实测、Reset、Deadzone 0–35%、Cycle Layout、后台/断连、系统手势、手柄名/状态、有线/无线；当前仅纯测 8/26 + Gamepad 页/Reset popover 真机 UI。
- [ ] **Hybrid 后续**：global（下屏在左大槽）/swap-only 触摸真机响应（槽位身份已证；normal PASS）→ 0.6.3-beta1 补测；Hybrid 滤镜真机（SkinScreenFilters 仅 readback fallback、GPU presenter 不应用、shipped 皮肤无 filters；当前代码+单测）。
- [ ] **Windows 截图（公开选用）**：0.6.2 已公开 empty EN/ZH + Settings 安全裁剪 EN/ZH（共 4 图）；Deploy 与完整 settings 仍未公开（缺真实 Windows 主机 + USB + 工具/英文环境）；Deploy/完整 settings 重拍留 0.6.3 或真实 Windows。
- [ ] **iPad**：无设备；布局/测试覆盖有，真机待测。
- [ ] **PR #16**（Duo/折叠布局）：parked；需产品决定是否支持 Duo/iOS 27.1+ 与升级 Xcode 工具链；若接受需 rebase/拆分/门控/非 Duo 回归/真机矩阵。
- [ ] **iBuilder**：暂不做（0.7+ E1/E2 评估；设备内 AOT 仅强需求时立项 E3 PoC）；见 .internal/ibuilder-evaluation.md。
- [ ] **已知 expected/cosmetic（不阻塞）**：Hybrid/Large 下 A/B/X/Y 与 R 药丸叠侧栏屏幕（Edit layout 或 Single/Side/Original；站点 FAQ/limits 已说明）；a11y 菜单 gear 残留 cosmetic（不做 build5）；Edit 无独立 Cancel 整编辑（确认弹窗有 Cancel）；custom+skin 旧行为；A 大厅静态帧差（相机固定）；A 双高亮截图受 WDA↔dvt 限制；W1b AppLog 2MiB 截断需 quick pull。
- [ ] **维护/环境**：WDA profile 12-23 续签（0.6.3-beta1 任务，需用户 2FA/B 窗口；tools/wda/README.md）；ios/app/README.md 与源码注释 beta 历史清理（0.6.3-beta1 任务）；Windows VM fresh-install autounattend 路径未验证；0.6.1 技术债（L4-B/CCMP 离线/未用代码等）见 verification-0.6.1/ 与历史记录；0.7 功能由用户决定。
- [ ] **发布后清理收尾**：QA/launcher/Lead 的 beta 资产/证据、tmp、out/launchers、shots/worktree 清理完成后，以 .internal/PROJECT-FILES.md 为准确认保留清单与体积。

## 历史归档（摘要；详见 GitHub Releases/tags 与 verification-0.6.1/）

- **0.6.1**（2026-12-17，tag v0.6.1 → 595c4e3）：GPL-3.0-or-later；Local Play 重设计（容量 8 含主机/满员/自动开始）；UDS/Azahar L4-1…L4-4（wire/golden/明文 seq=0/Deauth/重连/多设备）；Windows 155,533,968 fb1beb2d… / macOS 6,681,966 be4f6b72… / Linux 206,226,404 74a30836…；verify 40/0/0 + WinVM 47 + macOS 287/287；PR #17/#23、SkiaSharp 4 不再升级、main 分支保护；README×4 精简 + 网站/press/kit（21 图/3,108,561 B）刷新。
- **0.6.0 / 更早**：见 GitHub Releases（v0.1.0–v0.6.1）与 git tag；0.6.0 及以前 Apache-2.0。
