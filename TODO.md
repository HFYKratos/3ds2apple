# TODO

> 当前已发布：**0.6.3**（2026-12-21，tag **v0.6.3** → main **5645663**；GitHub Release/三资产服务端 digest/Pages 已核；证据 `verification-0.6.3/release-0.6.3/RELEASE-VERIFIED.md`）。上一个发布：0.6.2（2026-12-19，v0.6.2 → 3f694de）；更早 0.6.1（v0.6.1）、0.6.0。**无进行中发布任务；0.6.3 发布清理与文档收口完成。**

## 0.6.3 已发布（2026-12-21 归档）

- [x] 用户授权与发布：用户 2026-12-21 09:27 确认手动批已在另一台手机验收完毕并指示「准备发布 0.6.3 正式版」→ Lead 完成全部准备/审计 → 10:35 用户回复「发布」→ push main `5645663` → annotated tag **v0.6.3**（对象 `c47f55ce…`）→ GitHub Release **v0.6.3**（Latest，非 prerelease，published 2026-12-21T02:37:50Z；正文 == `out/release/release-notes-0.6.3.md` 17,775 B/`33a159f9…`）→ 上传三资产 → 服务端 digest 核对 → Pages/CI/线上复核。
- [x] 三资产（`out/release/v0.6.3/`；总 **368,736,885 B**；服务端 digest 已核）：Win **155,669,188** `5a1f8073…`（155.7 MB）；macOS **6,693,291** `38311452…`（6.7 MB）；Linux **206,374,406** `03f66a1d…`（206.4 MB）。verify-release **40/0/0**；WinVM **47 PASS**（20261221-101632）；macOS 287/287+18 图；Linux self-test 41 PASS；Windows host clean self-test PASS；资产扫描当前版本内部标签 0；0.6.0/0.6.1/0.6.2/0.6.3-beta1 旧物 12 文件未动。
- [x] 构建/法律：产品树 `e863bea`；shell `04f621b3…`/8,465,508 B（0.6.3/build 1）；release pin `1ba6e15`；round `0013-063b1` build 2（未新建 round，沿用 0.6.2 先例）；0.6.3 法律文本更新（NOTICE 21,493 B/`9fceb338…`、THIRD_PARTY.md 408,513 B/`42957507…`、THIRD_PARTY_LICENSES.md 48,272 B/`3b9f1827…`；0012 C1/0013 GPU 滤镜+Hybrid global/Azahar 布局对齐记录；gpu 三轮 `LEGAL REVIEW: OK`；`892ad51→b3ecc4b→367ab41`）。
- [x] 构建门/证据：`verification-0.6.3/release-0.6.3/`（RELEASE-VERIFIED、README、verify-release.log、windows/macos/linux、SHA256SUMS、artifacts、asset-scan、untouched-check、qa-audit、qa-evidence）；`out/launchers` 已删；VM shutdown。
- [x] 公开物（commit `5645663`）：release notes 0.6.3（7 features + 5 fixes，中英；gpu 技术终审 + ios-ui 复核 OK）；README×4；docs EN/ZH；press；CREDITS；sitemap（2026-12-21）；hero/og/social 重建；**24 图**（12 新 iOS 0.6.3 + Windows 0.6.2×4 + macOS 0.6.2×2 + Linux 0.6.1×6）；**media-kit 3,737,252 B/`8ce37679…`/43 entries/24 图**；`ios/app/README.md` 0.6.3 状态更新；文档校验 189/189、site-checks 88/88、TBD=0、敏感扫描 0。
- [x] iOS 0.6.3 公开截图（qa-b，A 采集；`verification-0.6.3/screenshots-0.6.3/ios/{originals,800}` 16 张=12 主+4 P1 不公开）：clean 无绿条（根因=`accessibility list-items` AXAudit 视觉层，见 qa.md）；Layout 含新「大屏幕比例 2.25×」行+Hybrid 双提示；LP 昵称高斯模糊；controls 裁切仅 sheet；无游戏画面/第三方皮肤名；A 收尾 baseline `ee71b4cf…`/extdata `da9b84c1…`/4 皮肤/home/WDA 停。
- [x] 0.6.3 功能/修复（已发布）：① 整皮肤铺满整窗+旋转 auto-hide；② Built-in 预览同源几何；③ Edit layout 运行时一致+15 个 a11y 元素；④ Azahar 屏幕布局对齐（大屏幕比例 1–5/2.25、8 位置、换屏几何、Custom+Swap fit；A/B ≤1.8 pt）；⑤ Hybrid+全局 Swap 三槽 497.78×240（仅左大 320×240 可触）；⑥ GPU 皮肤滤镜 8 个颜色滤镜（GPU+readback；unsupported 告警）；⑦ Local Play C1 本地 guest 写回（去 host early 0x88B6；W1a/W1b 13/13 + S2 重连）；Fixes 5 项（整皮肤错位/预览/Edit 锚点/a11y/全局 Swap 比例）。0.6.3 无手柄功能变更。
- [x] A+B 真机验证（全部 PASS，无产品 FAIL）：A build1+build2（C1 G1、A2–A5、10 配置几何、a11y 15×3、Hybrid、filters、触摸）；A 回归补齐（整窗/Edit/预览/轮转/custom+skin/软键盘/privacy/长稳 5m27s）+ 有线+蓝牙手柄自动项；手动批 M1–M5 由用户另一台手机验收（09:27 确认）；B 短窗口（W1a/W1b 13/13、S2、01–03、Azahar 7/7、Hybrid 触摸、filters、Quick/Reset）。
- [x] QA 审计：预审 **PRE-AUDIT PASS**（独立静态 88/88、资产 52/52、隔离重跑 validator 189/189+scan 0+site-checks 88/88 与 docs 证据逐字节同、kit 独立重建一致、旧物未动）+ 线上复核 **PASS**（tag/Release/body/assets/Pages `/`、`/zh/`、`/press/` 逐字节、kit/24 图/hero、raw README×4、CI/Pages；`qa-audit.md` §8、`qa-evidence/qa-online-*`）。
- [x] 发布清理（2026-12-21）：`out/release/v0.6.3-beta1/` 删除；beta 证据 `release-0.6.3-beta1/build1` 三资产归档+shell 副本删除；`local-play` 4 个 diag IPA 二进制删除；过期 `.bak` 删除；`screenshots-0.6.3/_raw-ios-capture` 删除；`__pycache__`；worktree/branch `docs-release-063` 删除；`.internal/release-0.6.3-plan.md`、`early-0x88b6-c1-eval.md` 删除；`/mnt/data/tmp` 清空；文档更新（AGENTS/PROJECT_HANDOFF/PROJECT-FILES/TODO/agents）。
- [x] 既有规范/观察（非阻塞，已记录）：O-B-EDIT-VIS（B skin 编辑 visible=false；A true）；O-FLEX-WARN；O-ATOMIC-QUICK；O-BT-DISCONNECT；O-CUSTOM-SKIN；ios/app/README 内部文档 C1/0x88B6 代号（非公开文本）。

## 未完成 / backlog（可选；需用户定优先级）

- [ ] 实体手柄更广物理项（0.6.3 已测有线+BT 自动 + 用户手动批 M1–M5）；iPad（无设备）；PR #16（Duo/折叠 parked）；iBuilder 0.7+ 评估；Windows Deploy/完整 settings 公开截图（需真实 Windows 主机在环）；0.6.1 技术债。
- [ ] 0.6.3 未覆盖项（若补测需在 2026-12-26 WDA/签名到期前续签）：portrait filters、3DS 游戏内软键盘（M5 可选）、readback filters/Hybrid 3 槽+滤镜（unit-test/设计口径）、B 物理旋转 live。
- [ ] 既有 expected/cosmetic：Hybrid/Large 叠层；a11y gear 残留；Edit 无独立 Cancel；custom+skin 既有行为；A 大厅静态帧差；WDA↔dvt 互斥；旧无引用 L10n 键清理；ios/app/README 措辞泛化（内部文档）。
- 后续任何发布/公开物更新：必须用户明确授权；清理以 `.internal/PROJECT-FILES.md` 为准。

## 历史归档（摘要；详见 GitHub Releases/tags 与 verification-0.6.2/、verification-0.6.1/）

- **0.6.2**（2026-12-19，tag v0.6.2 → 3f694de）：默认按键对齐 Azahar+矢量按键、Hybrid 侧栏换位、小屏右上、整皮肤内容框、Quick 新位置、Reset、auto-hide 持久化、手柄 Auto/Nintendo/Xbox/Reset/Deadzone/Cycle Layout、Local Play 房内隐藏 Create；三资产 368,600,313 B（Win 155,608,457 `1afca226…`/macOS 6,683,875 `e2ec092c…`/Linux 206,307,981 `8324a0f1…`）；发布后公开物刷新 24 图/kit 3,721,407/`aaf2b8ae…`；证据 `verification-0.6.2/`。
- **0.6.1**（2026-12-17，tag v0.6.1 → 595c4e3）：GPL-3.0-or-later；Local Play 重设计（容量 8/满员/自动开始）；UDS/Azahar L4-1…L4-4；三资产 368,442,338 B（fb1beb2d…/be4f6b72…/74a30836…）；证据 `verification-0.6.1/`。
- **0.6.0 / 更早**：见 GitHub Releases（v0.1.0–v0.6.2）与 git tag；0.6.0 及以前 Apache-2.0。
