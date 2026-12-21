# TODO

> 当前已发布：**0.6.4**（2026-12-21，tag **v0.6.4** 对象 `c1f146ea…` → commit `8ed7b53`；GitHub Release **id 490945164** Latest/非 prerelease/非 draft，published 2026-12-21T09:11:56Z；三资产服务端 digest 已核；CI `50766700701` + Deploy Pages `50766794721` success；QA 预审 + 线上 **43/0 PASS**；证据 `verification-0.6.4/{release-0.6.4,qa,docs/release-0.6.4}/`）。**本地只保留 0.6.4**：0.6.3 归档/notes/旧证据已于 2026-12-21 17:18 按用户 ② 清理（`verification-0.6.4/post-release-cleanup/`；GitHub Release/tag v0.6.3 保留未动）。**无进行中发布任务**；下一版本 0.6.5/0.6.6 计划见下。

## 0.6.4 已发布（2026-12-21）

- [x] **用户指示（14:10）与范围**：上一轮 5 项 backlog 在 0.6.4 实现（cosmetic 最小改动、`SkinScreenFilters.applied` CoreImage 纯测、其余 5 滤镜设备颜色点对照、L10n 25 待确认键、TL 旧证据指针→GitHub tag）；另：amiibo 参考 Azahar 改进、评估陀螺仪模拟、评估 iBuilder 能否完全免 PC。
- [x] **规则/团队**：全程只用固定 6 句柄（launcher/qa/docs/ios-ui/ios-controls/gpu；AGENTS 规则 22）；Lead 只审查合并/收口；新增规则 23（发布后公开物刷新 SOP）。
- [x] **cosmetic（ios-ui `48d60ea`；ios-controls 契约+复核）**：a11y 齿轮菜单打开时 `.accessibilityHidden(model.isPaused)`；Edit 独立 Cancel（`[Cancel][Reset][Done]`+`control-edit-cancel`+`cancelControlEditing()`，丢弃草稿/不写 profile/恢复游戏；复用 Cancel key；a11y **15→16**）；custom+skin 去重（`suppressesSkinQuickChip`）；O-ATOMIC-QUICK margin Quick 层序修复（stock 保持外层原坐标）；Hybrid/Large 叠层保持 documented（0.7+ opt-in）；A 大厅静态帧差归档非缺陷；docs/README/公开文案同步。
- [x] **CoreImage 纯测（ios-ui `a8c0307`+`a3dfa8e`+`265607f`+`ec38317`）**：`SkinScreenFilterApplyTests` 17 tests（`mappedValue` 全类型 + `applied` 小图/CIContext：nil/空链、8 滤镜、链顺序、unsupported readback、未知/非 CI、12 上限）；VM 实跑 **PASS 45**（SkinArtwork 28→45）；纯测口径，不写 readback 设备 PASS。
- [x] **其余 5 滤镜设备颜色点对照（qa task-24；`qa/formal-064/analysis/`）**：0.6.4 diag/A **FORMAL PASS (with observations)**：gamma **8/8**、hue/matrix/clamp/poly 各 **9/9** 严格门（均匀中亮区+±1 floor；d_pred ≤1.42）；effects 38–82.6；restored==baseline 逐字节；绿条 clean。归因：无 shader 公式 bug、**不改 0013**；观察项（边框 AA 行/暗部 R/近零 B/提示框采样）0.6.3 已有，记录 `qa/gpu-5filter-attribution.md` + gpu.md §12.3。
- [x] **L10n 25 待确认键（`042fe7c`）**：25/25 删表项（1162→1137；7 保护项保留）；README 对齐实际 Save Manager/诊断标签；配合 amiibo +21 键净 **1158**（en/zh 对称）；`validate-l10n`/validator 通过。
- [x] **TL 旧证据指针（docs `d8a716d`+`682599b`+`ddc7676`；gpu LEGAL REVIEW OK）**：NOTICE/THIRD_PARTY.md/THIRD_PARTY_LICENSES.md 旧本地证据指针→GitHub tag/Release 真实入口 + 本地归档说明（旧 token 0 命中）；0.6.4 法律：0007 NFC/NFP 记录（Azahar `9103e902…` 行为参考、GPLv2+、独立实现无 C++ 复制/无 crypto/无 key）、更正 0.6.3 遗留 amiitool 归属（0.6.0-era 0031 才有 crypto；0.6.1+ 起无；MIT 全文保留作历史）、A 复核纳入；0.6.3 包文本未动。
- [x] **amiibo 对照 Azahar 改进（gpu `9d80922`，task-19）**：`0007-amiibo-nfc.patch` 883→**3,144 行 / 143,218 B / `64123b75…`**；独立 Rust 重写 `amiibo.rs`+`services/nfc.rs`：TagInfo/TagInfo2 线格式修正、状态机/错误码、nfc:u+nfc:m 全套（Format/Admin/Register/AppArea/PartiallyMount/PartiallyMountAmiibo 等）、Flush 原子写回 540B 持久化+快照、wumiibo 写回、**无 key 零售加密 dump 只读回退**（不内置/不读/不派生 key）、错误/状态 FFI；`ios/ZakuroBridge.h`+overlay `settings.rs`+README；host 测试 core-nfc **11/11**、core-amiibo **9/9**、overlay **15/15**、full core 267/0/1（既有 loader 测试既有失败）；T1_7..T1_13 更新（T1_13 `3cee12af…`），旧值保留回退。
- [x] **amiibo app 侧（ios-ui `1cd1ce4`+`43d2477`+`1147847`；`AmiiboTests` 13）**：备份 `Documents/Amiibo/Backups`（已有不覆盖/重导入刷新/失败不加载）、Restore（确认；只读转储文件级可用）、Format（仅可写；确认）、Remove=**仅卸载**（保留 .bin/备份；`UI.amiiboSelectionCleared` 持久化，重启不自动加载）、只读零售提示、Name/UID/Writes 信息卡、写回失败原因、诊断 `amiibo_read_only/status`、+21 L10n；**用户自备 NFC keys 完整读写本轮不做**（→0.6.5）。QA A：列表/8 行/只读样本/Restore/Format 隐藏/Remove/重启不加载/错误等 **部分 PASS**；Load 切换、可写写回、游戏内 NFC（A 无适用标题）等如实标未测。
- [x] **评估（只读；不改 0.6.4 产品）**：① **陀螺仪/运动**（`.internal/gyro-motion-evaluation.md` + `verification-0.6.4/gyro/`）：可行但 0.6.4 不做；Zakuro 上游 HID 已有 motion/tilt（`zk_set_input` 恒 0）；最小=additive `zk_set_tilt`+Swift tilt 源；2 轴 tilt 无 yaw；完整 3 轴需改 Zakuro HID/T1/round/壳/法律；CoreMotion 需 `NSMotionUsageDescription`；P0 触控→P1 CoreMotion→P2 手柄→P3 真 3 轴；② **iBuilder 完全免 PC**（`.internal/ibuilder-pc-free-evaluation.md` + `verification-0.6.4/ibuilder-pc-free/`）：**zero-PC 对 A/B 不可行**（SideStore/AltStore 初始安装需一台电脑；TrollStore 不支持 iOS16.7.16/27.3）；其 on-device 编译仅 Metal 着色器 AIR（非 CPU）；3DS 需 3dsrecomp+clang AOT，不可照搬；0.6.4 不做；0.7+ E1/E4/E2/E3 路线与用户决策点。
- [x] **构建/发布（launcher + Lead）**：PRODUCT_BASE `b341093`；ROUND_BASE `04aecb2`；PIN_BASE `a71dbd1`；最终 main/tag commit `8ed7b53`。版本 0.6.4 build 1；T1 refs `uds-0013-064-ref`；round `0013-064b1`。**离线签名故障修复**：多证书 PEM 误选不匹配私钥的 `4BE9…` → 设备 `0xe8008001`；改单证书 `674E1187…`+key PEM 重签（ref 试装成功）→ diag signed `af1ba2db…`/190,567,120 B；shell `896bae09…`/8,502,759 B（0.6.4/31 entries/空 catalog/MoltenVK 4,822,128/legal=main）；macOS launcher zip `eb501a7d…`/6,697,989（287/287、18 帧、21 entries）；Linux `1c940490…`/206,425,751（41 PASS）；Win `cb1f4dab…`/155,730,197（clean self-test PASS）；**WinVM 47/0/0/OK**；**verify-release 40/0/0 OK**；三资产总 368,853,937 B。
- [x] **公开物/QA**：docs `176da42`+`5c916fb`+`18e0c8e`：README×4/docs EN+ZH/press/CREDITS/launcher macos README 0.6.4 值；kit **3,744,898 B/`c8f1c925…`**（43 entries/24 图 retained 0.6.3/固定时间戳/Deflate L9 两次一致）、press 两处回填；notes `7f1ee6b9…`/7,137 B；**validator 131/131、site-checks 110/110、scan 0、TBD=0**；0.6.3 资产/notes/24 图/hero/og/social/legal/旧快照未动；**QA 预审静态 PASS**（`qa/preaudit/`）；**QA 线上 43/0 PASS**；**0.6.4 正式发布**：push main → CI `50766700701` + Pages `50766794721` success → tag v0.6.4 → Release id `490945164` + 三资产；旧 v0.6.3 Release/tag 未变。
- [x] **发布后本地清理（用户 ②，17:18）**：删 `out/release/v0.6.3/`（352M）、`release-notes-0.6.3.md`、`verification-0.6.3/`（148M/790 文件）、`verification-0.6.3-beta1/`（1.6G/3,954 文件），共约 **2.1G**；删前全量 SHA 清单+清单+前后校验 `verification-0.6.4/post-release-cleanup/`；保留 `out/release/v0.6.4`+notes、`out/shell` 0.6.4、`verification-0.6.4/`（1.5G，含 `ref-0.6.3` 作为 0.6.4 构建参考）、`verification-maintenance`（290M 用户数据）、tools/VM/ROM；GitHub Releases/tags 历史保留。

## 0.6.5 / 0.6.6 计划（用户 2026-12-21 16:32 决定；未启动）

- [ ] **0.6.5 · amiibo 用户自备 NFC keys 完整读写**：加密零售 dump 的完整读写；用户自备 key 输入/存储（不入库/不内置/不下载 key）；AES/HMAC 派生（参考 Azahar `amiibo_crypto`/amiitool 语义，**独立实现**+许可/GPL 审查+NOTICE/TL 更新）；写回/备份/错误/诊断；app UX；A 真机 + 无适用标题如实记录；host 单测（含加密样本/往返）。
- [ ] **0.6.5 · 陀螺仪仅 2 轴 tilt（无 yaw）**：按 `.internal/gyro-motion-evaluation.md` 最小路径：additive `zk_set_tilt`（overlay，不改 Zakuro HID）+ `zk_set_input` tilt + Swift tilt 源（CoreMotion 真机倾角 + 触控 tilt pad 等，设置/开关/校准/方向映射/测试；`NSMotionUsageDescription`；Volume/回归）+ 诊断；**不做 yaw/体感瞄准**；A 真机可测标题/诊断；评估记录更新。
- [ ] **0.6.6 · 完整真 3 轴体感/gyro（含 yaw）**：改 Zakuro HID 契约（raw gyro/accel 或 quaternion + `motion()` 消费 + 校准/raw/事件/测试）→ upstream/fork patch + T1/round/壳/法律/回归；先设计评估；真机 3 轴标题验证。
- [ ] 0.6.5/0.6.6 任何发版仍需用户明确授权；沿用固定 6 句柄（AGENTS 规则 22）+ 规则 23 公开物 SOP。

## 未完成 / backlog（需条件 / 用户决定）

> **测试策略（2026-12-21 用户明确）**：默认只用 **A** 测试并视作回归；B 仅在本地联机（Local Play 双机）或明确需要测试其他版本 iPhone 时配合；TODO 不再保留 B 补测项。

- [ ] **受阻/需条件**：iPad（无设备）；PR #16（Duo/折叠 parked）；Windows Deploy/完整 settings 公开截图（需真实 Windows 主机在环）。
- [ ] **0.7+ 候选（需用户决定）**：iBuilder 免 PC 路线取舍（E1 内存/热续跑、E4 预编译 `.32a`/player IPA 侧载导入、E2 B 上参考验证、E3 设备内 AOT PoC；见 `.internal/ibuilder-pc-free-evaluation.md`）；Hybrid/Large slot-aware avoidance（opt-in 表）；`pauseButton(size:)` dead code；`control-edit-overlay` 容器 ID、skin Home 与齿轮同槽去重、cross-mode profile 分存；可选 `-previewGameView` readback 补测；AtomicPurple 启动态观察（同 prefs 两次 launch 呈现不同，建议 ios-ui 复核启动 show/autoHidden 迁移）；`launcher/macos/README.md` 历史 `task-8` 字样泛化；README.ja/ko 链接数差异（base 既有）。
- [ ] 0.6.4 遗留观察（非阻塞）：amiibo app 侧 Load 切换/可写写回/坏备份/诊断 UI 等未在 A 真机完成（见 `qa/README.md`；0.6.5 做 key 读写时一并补测）；L10n Save Manager 按钮页 WDA 未截到（字符串+代码核对）；0.6.3 的 Hybrid/Large 几何、LP、软键盘/privacy/长稳未在 0.6.4 重跑（0.6.4 无相关改动，0.6.3 PASS 证据仍有效）；`l10n2` 观察项见 README。
- 后续任何发布/公开物更新：必须用户明确授权；清理以 `.internal/PROJECT-FILES.md` 为准。

## 0.6.3 已发布并已从本地清理（历史归档，GitHub Release/tag 保留）

- [x] 2026-12-21 发布：tag v0.6.3（对象 `c47f55ce…`）→ `5645663`；Release id `490626540`（Latest 当时）；三资产 Win 155,669,188 `5a1f8073…` / macOS 6,693,291 `38311452…` / Linux 206,374,406 `03f66a1d…`；CI `50715397015` + Pages `50715397024`；notes 17,775 B/`33a159f9…`；shell `04f621b3…`/8,465,508 B；round `0013-063b1` build 2；A+B 验证 PASS、无产品 FAIL；QA 预审+线上 PASS。
- [x] 2026-12-21 下午 post-release 刷新：macOS 说明统一 Verified path/公开文档审计 ①②③ 修复/kit 3,738,544 B `bc2a2ee3…`/A 补测 portrait filters + 3DS 软键盘 PASS/azahar+qa-mhxx 默认值/L10n 200 键清理/backlog 归类；QA 预审+线上 42/0 PASS。
- [x] 2026-12-21 17:18 本地清理（用户 ②）：0.6.3 本地归档/notes/证据已删（约 2.1G）；历史只在 GitHub Release id 490626540 / tag v0.6.3（未动）。记录：`verification-0.6.4/post-release-cleanup/`。
- **0.6.2 及更早（历史，仅 GitHub Releases/tags）**：0.6.2（tag v0.6.2 → 3f694de）、0.6.1（tag v0.6.1 → 595c4e3）、0.6.0（tag → 6f4bec55）；本地归档/证据早已删除。
