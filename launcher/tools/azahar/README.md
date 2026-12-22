# Azahar L3 diag-shell automation (`launcher/tools/azahar/`)

> 2026-12-22 · launcher · diag 构建/签名/验证一条命令流水线。**`round` = patch group 号（可带变体后缀）**：当前 **`0013-065b1`**（**0.6.5 build 1，开发中**；**13 groups** 不变：`0001–0009` + `0010-uds-protocol` / `0011-uds-auth-identity-services` / `0012-azahar-localplay` / `0013-hybrid-sidebar-swap`；0.6.5 = gpu 0007 更新（task-32：amiibo 用户自备 NFC keys 完整读写 + 2 轴 tilt overlay/FFI）+ iOS 侧 keys/2 轴 tilt（CoreMotion/触控 pad）/L10n/测试；T1_7..T1_13 因 0007 重算）。**0.6.4 已正式发布**（2026-12-21，tag `v0.6.4` → `8ed7b53`；https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.4 ），其定稿 round **`0013-064b1`**（0.6.4 build 1，base `b341093`）保留为只读历史/参考；0.6.3 定稿 `0013-063b1` build 2 亦只读保留（参考 IPA 来源）。**默认 MHXX-only**（只注入 `0004000000197100` 一个游戏），`--mode 5game` 保留给常规 5-game/正式门。历史 L4-2 `0015–0018-ui` 与 pre-consolidation `0073–0080` expect 归档 `rounds/archive/`；0.6.3 及更早本地证据已清（历史只在 GitHub Releases/tags 与 git 历史）。

## 为什么

- MHXX-only 测试迭代只需一个游戏：打包/安装更快、证据更小（0.6.4 `0013-064b1`：unsigned 181,312,891 B / signed 190,567,120 B；5-game 明显更大）。
- 每轮不再手写 `verify_<NNNN>.py` 或长提示：一个 expect 描述（或 CLI 标记参数）+ 一条命令完成 clean reset VM → strict static lib → diag app/package → scp → plumesign 签名 → strings/verify → README/证据 → VM shutdown。
- 最终发布门/正式 QA 仍可用 `--mode 5game` 或正常发布流程；本工具不改变产品代码/版本/发布门。

## 文件

| 文件 | 作用 |
|---|---|
| `azahar-round.sh` | host 端编排：preflight/T1 校验 → boot/reuse VM → bundle → VM stage → scp → 预检 → 签名 → 完整验证 → 证据 README → VM shutdown → summary。`build` / `plan` / `verify` 子命令。 |
| `vm-round-stage.sh` | 在 macOS VM 上执行（由编排器 scp）：clean reset Zakuro tree、R 切 base、`ZAKURO_STRICT_PATCHES=1` static lib、diag app、按 mode 注入资产/GPL、修 Info、package unsigned IPA；任何 strict/patch/blob/plist/package 失配硬失败。 |
| `verify_uds_ipa.py` | 通用验证器（不每轮重写）：unsigned 源资产/catalog/GPL、signed 嵌套重签结构、strings new/retained/gone/literals、profile、CodeResources、`VERIFY_OK`。支持 `--phase pre-sign` 预检与 `--no-write`。 |
| `render_evidence.py` | 生成 `game-pack-manifest.txt` 与 `README.md`。 |
| `selftest.sh` | 离线自测：语法、`--round` 的 plan/PLUMESIGN 解析（默认 round `0013-065b1`）、evidence 回归（若存在且含 IPA）、可选合成 MHXX 夹具 + 负例（不启 VM/不签名）。默认 evidence root 为当前 0.6.5 trace（`AZAHAR_EVIDENCE_ROOT` 可切 0.6.4/0.6.3 trace）、T1 自动匹配 durable ref；无参考 IPA 用 `--skip-evidence`。 |
| `rounds/<round>.json` | 每轮 expect：**当前 `0013-065b1.json`**（0.6.5，开发中；`0013-064b1.json` = 0.6.4 定稿历史；`0013-063b1.json` = 0.6.3 定稿历史）；其余只读历史/回退（见下）；归档 expect 在 `rounds/archive/{l4-2,pre-consolidation}/`。 |
| `rounds/README.md` | expect 字段说明、编号/变体/T1 ref 约定、归档与新增轮次步骤（0014+）。 |

## 轮次编号（当前 13 groups；0.6.5 开发中；0.6.4 已发布；0.6.3 本地已清）

- **`round` = 当前 patch group 号（4 位）+ 可选 `-<variant>`**：`rounds/<round>.json` ↔ `ios/zakuro-ios/patches/<NNNN>-*.patch` + `GROUPS.md` row NNNN + `T1_<NNNN>`。
- 共 **13** 个 group：`0001–0009` 原样 + **0010-uds-protocol** + **0011-uds-auth-identity-services** + **0012-azahar-localplay** + **0013-hybrid-sidebar-swap**。
- **当前 `0013-065b1.json`（0.6.5 build 1，开发中）**：base `a429125770c8f141570788f2ed0f7002c6e58ce7`；`0007-amiibo-nfc.patch` **`ba1f471980409afc7ebe9f770adfc1028b9f428bd123f851811f89e4f4db00fe` / 4,179 行 / 190,290 B**（task-32 更新：amiibo 用户自备 NFC keys 完整读写 + 2 轴 tilt overlay/FFI；见 GROUPS）；`0012` 仍 `20f8a3f2…`/7,627 行、`0013` 仍 `3d24e4c6…`/2,664 行/138,196 B；**T1_9..T1_13 因 0007 重算**：T1_9 `9124469ca6cf2bcfc75787ac9e459423abcf46ab`、T1_10 `ff1a01d5fb9dac0154ec78d3d8594b8bbcdb7db2`、T1_11 `6c627e317a2fb5008a2c4c7dfdfa14f4fe6c37f3`、T1_12 `bab4434b85555288f22826e1ce4cb7b4e1a91835`、T1_13 `1913811c355d78379c84c03132b834756f2fd17e`；`total_groups=13`；markers 预期 **32/16/73/1**（以 signed IPA 实核为准；差异先报 gpu/Lead）；`ref_rounds=["0013-063b1"]`；`profile={device_count:2, require_same_devices_as_ref:true}`；`titles=["0004000000197100"]`。
- **`0013-064b1.json`**（0.6.4 定稿/已发布，build 1，只读历史）：base `b3410935e45fad2958fc8f543aec20702d8422f1`；`0007` `64123b75…`/3,144 行/143,218 B；T1_13 `3cee12afac6ef4a7edbf6cec8afda1f5f3431dbe`；T1_9..T1_12 `d35863aa…`/`7ecbbc7b…`/`dcfebff9…`/`c57947d3…`；markers 32/16/73/1；signed `af1ba2db…`/190,567,120 B。
- **`0013-063b1.json`**（0.6.3 定稿，build 2，只读历史；参考 IPA 来源）：base `e863beaec70033def817dddca9ff5556668d26f6`；T1_13 `1b8c8718…`；T1_12 `2d659b8c…`；markers 32/16/73/1。
- **其它 rounds（只读/历史；不用于当前 build）**：`0012.json`、`0012-l4-4.json`、`0012-062*.json`、`0013-062b3.json`；`archive/`（`0015–0018-ui`、`0073–0080`）。
- **变体 round 标签**：同 group 的修复壳用 `-<variant>`（如 `0013-065b1-<variant>`）：工具用**前 4 位 group 号**定位 patch/GROUPS/T1，用**完整 label** 命名 task/evidence/IPA。
- **T1 参考树（durable）** 在 `/mnt/data/3ds2apple/toolchain/mac/t1-refs/`：

| ref 目录 | 对应 | T1 / 说明 |
|---|---|---|
| `clean-base-14e5786` | clean base（pinned tarball `zakuro-14e5786…tar.gz`；tree `5ed9e349…`） | 重建 T1 ref 的基底 |
| `uds-0013-065-ref` | clean-base + 13 patches（0007 新，task-32） | **T1_13 `1913811c355d78379c84c03132b834756f2fd17e`**（0.6.5 当前 build 用；T1_9..T1_12 见 GROUPS） |
| `uds-0013-064-ref` | clean-base + 13 patches（0007，task-19） | T1_13 `3cee12af…`（0.6.4；保留只读） |
| `uds-0013-063-ref` | clean-base + 13 patches；0013 2,664 行 | T1_13 `1b8c8718…`（0.6.3；保留只读） |
| `uds-0012-063-ref` | clean-base + 13 patches；0012 7,627 行 | T1_12 `2d659b8c…`（0.6.3） |
| `uds-0013-063-c1-ref`、`uds-0012-ref`、`uds-0013-062b3-ref` | 旧回退 refs | T1_13 `2d0de70c…`/`3249d99b…` 等；保留只读 |

  - **默认 T1 搜索（durable）**：`T1_REFS_ROOT` 默认 `/mnt/data/3ds2apple/toolchain/mac/t1-refs`（`AZAHAR_T1_REFS_ROOT` 覆盖）。自动选择：先 `uds-<round>-ref`、`uds-<group>-ref`，再在 `uds-<group>-*-ref` 中选树与期望 T1 一致的 ref（当前 0.6.5 `0013-065b1` → `uds-0013-065-ref`；同组 0.6.4/0.6.3 refs 因 T1 不同不会被误选；0.6.4/0.6.3 轮需显式 `--t1-ref-dir`）。`--t1-ref-dir DIR` 显式覆盖，显式路径树不匹配直接失败。无匹配时只 warn、**不能算 T1 已验证**。重建：`verification-maintenance/t1-ref/rebuild-t1-ref.sh LABEL EXPECTED_T1 [PATCH_DIR]` → `toolchain/mac/t1-refs/uds-<LABEL>-ref`。
- **归档**：`rounds/archive/l4-2/`（0015–0018-ui）与 `rounds/archive/pre-consolidation/`（0073–0080）只读；旧 0.6.1/0.6.2 证据已清。

## 方式 A：expect JSON（推荐；可复现、可回归）

```bash
# 在仓库根运行。当前 0.6.5 开发 round：只预检（零 VM；不覆盖现有证据；默认 = 当前 0.6.5 trace + durable T1 ref）
launcher/tools/azahar/azahar-round.sh plan --expect launcher/tools/azahar/rounds/0013-065b1.json
# 等价显式覆盖（--evidence-root / --t1-ref-dir / --ref-root 仍支持；覆盖优先级：CLI > env > 默认）
launcher/tools/azahar/azahar-round.sh plan --expect launcher/tools/azahar/rounds/0013-065b1.json \
  --t1-ref-dir /mnt/data/3ds2apple/toolchain/mac/t1-refs/uds-0013-065-ref \
  --evidence-root /mnt/data/3ds2apple/verification-0.6.5/local-play/real-game/uds-trace
# 0.6.4 定稿历史（只读）：--expect rounds/0013-064b1.json --t1-ref-dir .../uds-0013-064-ref --evidence-root .../verification-0.6.4/local-play/real-game/uds-trace
# 新 round / 变体构建（先建新 expect 与新 label；显式新 evidence-root + t1-ref-dir）
launcher/tools/azahar/azahar-round.sh build --expect launcher/tools/azahar/rounds/<new-expect>.json --t1-ref-dir /mnt/data/3ds2apple/toolchain/mac/t1-refs/uds-<group>-<variant>-ref --evidence-root <new-evidence-root>/local-play/real-game/uds-trace
```

- 当前轮 `0013-065b1`（0.6.5，开发中）；`0013-064b1`（0.6.4 定稿）与 `0013-063b1`（0.6.3 定稿）只读：**不要覆盖/重写**其 expect 或 evidence；复验/展示用 `plan`；重出同 group 用新 label 与新 expect/新证据目录（或 `--force` 把旧 evidence 移到 `.bak-<UTC>/` 保留）。
- `plan` 也会检查 host 工具/SSH key/VM boot 脚本并创建 `--task-dir`（默认 `/mnt/data/tmp/task<round>`）；不 boot VM、不签名、不改 evidence。
- **0.6.5 构建用离线签名 wrapper**：`plumesign-offline`（`verification-0.6.4/ref-0.6.3/`；单证书 `identity-674E.pem` = `674E1187…`+key；`--provision profile-0.6.3-build2.mobileprovision`；profile 至 **2026-12-26 08:55:24Z**）；`AZAHAR_PLUMESIGN=…/ref-0.6.3/plumesign-offline`。到期后需 `plumesign account login`（2FA）在线签/新 profile；详见 `verification-0.6.5/build-prep/signing-window-065.md`。

## 方式 B：CLI 参数（不用先写 JSON；新 group 示例）

```bash
launcher/tools/azahar/azahar-round.sh build --round 0014 --new-markers "marker A|marker B" --gone-markers "removed marker C" --retain-from 0013-065b1 --qa-focus-file /mnt/data/tmp/task0014/qa-focus.txt --t1-ref-dir /mnt/data/3ds2apple/toolchain/mac/t1-refs/uds-0014-<variant>-ref --evidence-root <new-evidence-root>/local-play/real-game/uds-trace
```
- 默认 `--mode mhxx`；`--retain-from 0013-065b1` 从该 expect 继承 retained+new 标记（被 `--new-markers`/`--gone-markers` 覆盖的除外；CLI 模式 `--new-markers` 必填）。
- 特殊计数用 `--literal "name=spec"`；`--qa-focus-file` 每行一条写入证据 README §6。
- 新功能/新 group 从 **0014+**；CLI 模式生成的 expect `ref_rounds=[]` → 需自备参考 signed IPA；新 round 建议以 `0013-065b1.json` 为模板写 expect（见 `rounds/README.md`）。

## 只做 preflight / T1 校验（不碰 VM）

```bash
# 当前 0013-065b1：默认自动使用 0.6.5 trace 与 durable T1 ref（uds-0013-065-ref）
launcher/tools/azahar/azahar-round.sh plan --expect launcher/tools/azahar/rounds/0013-065b1.json
# 也可显式指定 T1 ref / evidence root；或 --no-t1-ref 跳过 T1 参考树
launcher/tools/azahar/azahar-round.sh plan --expect launcher/tools/azahar/rounds/0013-065b1.json \
  --t1-ref-dir /mnt/data/3ds2apple/toolchain/mac/t1-refs/uds-0013-065-ref \
  --evidence-root /mnt/data/3ds2apple/verification-0.6.5/local-play/real-game/uds-trace
```
输出 `PLAN_OK` + `T1 reference verified from …`；不启动 VM、不签名。

## 流程（`build`）

1. 预检：`expect`/patch/GROUPS/T1/sha/总量/`after_prefix`/T1 ref 树校验（不匹配即失败）；host 工具/SSH/VM 检查；准备 `--task-dir`。
2. boot/reuse macOS VM（`macOS/scripts/boot-macos-tahoe.sh`，若已运行且 SSH ready 则复用）；`git bundle` 源树到 VM。
3. VM stage：clean reset `~/vm-build/zakuro-0029` + `~/task35/R` 切 base → `ZAKURO_STRICT_PATCHES=1 build-zakuro-ios.sh` → `build-ios-app.sh --diag-local-play` → 注入 MHXX/5-game 资产与 GPL → 修 Info → package unsigned IPA。
4. 回传 unsigned IPA/日志；pre-sign verify；签名（`AZAHAR_PLUMESIGN` 或默认 repo plumesign；0.6.5 用 offline wrapper）；full verify；证据 README/manifest；VM shutdown（`--keep-vm` 保留）。

### 关键约束/口径

- **VM 环境**：`~/3ds2apple`（repo）、`~/vm-build/zakuro-0029`（Zakuro base）、`~/vm-build-assets/MoltenVK.framework`、`~/task65-assets/GameCatalog.json`、`~/task35/R`；`build-zakuro-ios.sh` 前必须 clean reset Zakuro（否则 strict 0/6/7 失败）。
- base commit 必须含该轮 patch + GROUPS row + T1（`--base-commit` 默认当前 `HEAD`，expect 的 `base_commit` **必须写完整 40 位 SHA**）；整合后 patch 总数 = **13**（`0013-065b1`：GROUPS row 13、T1_13、`total_groups=13`）。
- `0013-065b1` 校验 `patches/` 总数恰为 13、当前 group `0013-*.patch` 唯一、GROUPS row 13 与 patch sha 一致。
- **不安装设备、不碰手机、不 tag/Release/上传**；默认结束/失败都会 shutdown VM 并写 `vm-shutdown.txt`（`--keep-vm` 可保留调试）。
- **当前版本/证据边界（0.6.5 开发周期；0.6.4 已发布保留只读；0.6.3 本地已清）**：本地保留 0.6.4 发布物/证据（只读：`out/release/v0.6.4/`、`release-notes-0.6.4.md`、`verification-0.6.4/`）+ 0.6.5 开发证据 `verification-0.6.5/`；0.6.3 及更早本地归档/证据已清（GitHub Releases/tags 保留）。
- **默认值（0.6.5 起）**：`EVIDENCE_ROOT` 按 `VERSION` 映射——0.6.5 → `/mnt/data/3ds2apple/verification-0.6.5/local-play/real-game/uds-trace`；0.6.4 → `/mnt/data/3ds2apple/verification-0.6.4/local-play/real-game/uds-trace`（保留映射）；0.6.3 → `/mnt/data/3ds2apple/verification-0.6.3-beta1/local-play/real-game/uds-trace`（保留映射）；其它 → `/mnt/data/3ds2apple/verification-<VERSION>/local-play/real-game/uds-trace`；CLI 模式 `VERSION` 默认 0.6.5。`T1_REFS_ROOT` = `/mnt/data/3ds2apple/toolchain/mac/t1-refs`；`REF_ROOT` 默认 = evidence root。覆盖优先级：`--evidence-root` > `AZAHAR_EVIDENCE_ROOT` > 版本化默认；`--t1-ref-dir` > `AZAHAR_T1_REFS_ROOT` > durable 自动匹配；`--ref-root` > evidence root。

## 证据与验证口径

- **evidence 根（默认版本化；可覆盖）**：0.6.5 → `/mnt/data/3ds2apple/verification-0.6.5/local-play/real-game/uds-trace/`；0.6.4 → `/mnt/data/3ds2apple/verification-0.6.4/local-play/real-game/uds-trace/`；0.6.3 → `/mnt/data/3ds2apple/verification-0.6.3-beta1/local-play/real-game/uds-trace/`；其它 → `verification-<VERSION>/...`。`VERSION` 来自 expect.version / `--version` / CLI 模式 `AZAHAR_VERSION`（默认 0.6.5）；`selftest.sh` 默认当前 0.6.5 trace。
  - 新 round 用当前证据根下新 label 目录或新版本证据根；0.6.5 trace 构建后含 `build-mhxx-azahar-0013-065b1/`；0.6.4 历史 trace 含 `build-mhxx-azahar-0013-064b1/`（只读）；0.6.3 历史证据已清。重建当前轮需新 label 或 `--force`。
  - MHXX-only（默认）：`build-mhxx-azahar-<round>/`；5-game：`build-5game-azahar-<round>/`。
  - 参考 IPA：`verification-0.6.4/ref-0.6.3/build-mhxx-azahar-0013-063b1/`（0.6.3 build2 unsigned 离线重签 `da271df7…`/190,513,740 B；profile 至 2026-12-26 08:55:24Z）；0.6.5 `ref_rounds=["0013-063b1"]`，build 传 `--ref-root /mnt/data/3ds2apple/verification-0.6.4/ref-0.6.3`。
- IPA 命名：`3ds2apple-qa-<version>-azahar-<round>-<mode>[-signed].ipa`（0.6.5：`3ds2apple-qa-0.6.5-azahar-0013-065b1-mhxx[-signed].ipa`；0.6.4 历史：`3ds2apple-qa-0.6.4-azahar-0013-064b1-mhxx[-signed].ipa`）。
- 文件：unsigned/signed IPA、`verify-uds.txt`、`verify-precheck.txt`、`verify_uds_ipa.py`、`render_evidence.py`、`expect.json`、`profile-summary.txt`、`sha256.txt`、`sha256-unsigned.txt`、`manifest.json`、`GameCatalog.json`、`game-pack-manifest.txt`、`pack-source-hashes.txt`、`<round>-{zakuro,diag,package}*.log`、`sign.log`、`vm-stage.log`、`vm-shutdown.txt`、`README.md`、许可 11 文件。
- Info：`0.6.5` build `1` / `ThreeDS2ApplePackageVersion 0.6.5` / `NSBonjourServices` 仅 `_3ds2apple-ldn._tcp`；许可 11 文件（0.6.5 legal 以合并后 main 为准）+ MoltenVK 4,822,128 B（`6cd58884…`，未签）；ROM-free；diag；A+B profile（device_count=2，profile 至 2026-12-26 08:55:24Z；到期后 2FA/新 profile）。
- strings：`markers.new`/`retained`/`gone`/`literals` 在 signed 主二进制核对；unsigned/signed 一致；0.6.5 预期 **32 new / 16 retained / 73 gone / 1 literal**（`[uds-trace] pull reply bind=` 精确 4；0007 新增 crypto 字符串是否与 markers 冲突以实核为准；差异先报 gpu/Lead，不擅自放宽）。
- profile：device_count=2、app id、`get-task-allow=true`、设备集与参考轮相同；只写 sha256 前 12 位指纹，不写 UDID。
- 手动复验用仓库内脚本（或 `--repo-root <repo>`）；`azahar-round.sh` 调仓库内 `$VERIFY_PY`。
- **回退**：0.6.5 回退 = 0.6.4 T1/0007（`64123b75…`/T1_13 `3cee12af…`/ref `uds-0013-064-ref`）+ `0013-064b1` expect；0.6.4 回退 = 0.6.3 链（`uds-0013-063-ref`）；更早 0.6.2 回退历史仅 GitHub Releases/tag `v0.6.2`。回退/新版本发布按 Lead 流程，不改已发布资产。

## 回归/自测（纯本地、未启动 VM）

- 当前可用：`./launcher/tools/azahar/selftest.sh --round 0013-065b1 --skip-evidence`（默认 round `0013-065b1`、默认 evidence root 为当前 0.6.5 trace、默认 T1 自动匹配 durable `uds-0013-065-ref`；`AZAHAR_EVIDENCE_ROOT`/`AZAHAR_T1_REFS_ROOT` 可覆盖；测 0.6.4 用 `--round 0013-064b1 --evidence-root .../verification-0.6.4/... --t1-ref-dir .../uds-0013-064-ref`）。
- 检查内容：bash/python 语法；`plan --expect rounds/<round>.json`（不触 VM；当前 `0013-065b1` 输出 `T1 reference verified from …/uds-0013-065-ref`）；临时 git worktree 的 PLUMESIGN 解析检查；可选合成夹具。worktree 检查运行 HEAD 里的工具，改完工具先 commit 再跑。
- 独立 T1 物化校验：`azahar-round.sh plan --expect launcher/tools/azahar/rounds/0013-065b1.json` → `PLAN_OK` + `T1 reference verified`。
- 归档 expect 只读保留；旧 0.6.1/0.6.2 evidence 已清 → 归档复跑仅当 evidence 存在/恢复时可用。

## 约束

- 不安装/不锁手机、不 tag/Release/上传、不碰公开 docs/公开物与已发布 0.6.4 资产/证据；0.6.5 未获发版授权。
- 只清 `/mnt/data/tmp` 与临时 staging；长期证据只放 `/mnt/data/3ds2apple/`；不删 VM 基础盘/ISO/seed/OVMF/toolchain/当前版本证据；清理以 `.internal/PROJECT-FILES.md` 为准。
- 当前本地保留 0.6.4 发布物（只读）：`out/release/v0.6.4/` + `release-notes-0.6.4.md`、`out/shell/`（0.6.4 shell `896bae09…`/8,502,759 B；0.6.5 新 shell 构建后覆盖，旧壳备份在 `verification-0.6.4/shell-0.6.4/`）、`verification-0.6.4/`、`verification-maintenance/`；0.6.5 开发证据 `verification-0.6.5/`；新资产将放 `out/release/v0.6.5/`（**0.6.5 未获发版授权**，不 tag/Release/上传）。0.6.3 及更早历史只在 GitHub Releases（https://github.com/HFYKratos/3ds2apple/releases ）与 git tag。
- 只允许一个重 VM；本工具用 `pgrep -f '^qemu-system-x86_64'` 判断并在结束时验证 shutdown。
- 公开文本/提交不含 UDID、Apple ID、密码、商业游戏全名；证据在 `/mnt/data` 私有目录；重建/清理后不要把旧版本本地路径写成可用路径。
