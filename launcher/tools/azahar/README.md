# Azahar L3 diag-shell automation (`launcher/tools/azahar/`)

> 2026-12-21 · launcher · diag 构建/签名/验证一条命令流水线。**`round` = patch group 号（可带变体后缀）**：当前 **`0013-064b1`**（**0.6.4 build 1，开发中**；**13 groups** 不变：`0001–0009` + `0010-uds-protocol` / `0011-uds-auth-identity-services` / `0012-azahar-localplay` / `0013-hybrid-sidebar-swap`；0.6.4 = gpu **0007-amiibo-nfc** 更新（task-19）+ iOS 侧 cosmetic/L10n 25/amiibo Stage1+2 + CoreImage 纯测 + 5 项 backlog；**T1_9..T1_13 因 0007 重算**）。**0.6.3 已正式发布**（2026-12-21，tag `v0.6.3` → `5645663`；https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.3 ），其定稿 round **`0013-063b1` build 2**（base `e863bea` + shell `04f621b3…`）保留为只读历史与参考 IPA 来源。**默认 MHXX-only**（只注入 `0004000000197100` 一个游戏），`--mode 5game` 保留给常规 5-game/正式门。历史 L4-2 `0015–0018-ui` 与 pre-consolidation `0073–0080` expect 归档 `rounds/archive/`；旧版本（0.6.0–0.6.2）本地已清，历史只在 GitHub Releases/tags 与 git 历史。

## 为什么

- MHXX-only 测试迭代只需一个游戏：打包/安装更快、证据更小（0.6.3 `0013-063b1` build 2：unsigned 181,261,949 B / signed 190,513,742 B；5-game 明显更大）。
- 轮次沿革：2026-12-16 0010–0080 合并为 0010–0015；2026-12-17 联机补丁不再拆小包 → `0001–0009` + `0010/0011/0012`（12 groups）；0.6.2 新增 `0013-hybrid-sidebar-swap`（212 行）；**0.6.3** 把 `0012` 更新为 **7,627 行**（C1：本地 guest 写回、去 host early 0x88B6）、把 `0013` 扩到 **2,664 行**（GPU 皮肤滤镜 + Azahar Hybrid/全局 Swap + 屏幕布局对齐）→ 当前 **13 groups**；round 号 = group 号，新功能从 **0014+**。
- 每轮不再手写 `verify_<NNNN>.py` 或长提示：一个 expect 描述（或 CLI 标记参数）+ 一条命令完成 clean reset VM → strict static lib → diag app/package → scp → plumesign 签名 → strings/verify → README/证据 → VM shutdown。
- 最终 0.6.3 发布门/正式 QA 仍可用 `--mode 5game` 或正常发布流程；本工具不改变产品代码/版本/发布门。

## 文件

| 文件 | 作用 |
|---|---|
| `azahar-round.sh` | host 端编排：preflight/T1 校验 → boot/reuse VM → bundle → VM stage → scp → 预检 → 签名 → 完整验证 → 证据 README → VM shutdown → summary。`build` / `plan` / `verify` 子命令。 |
| `vm-round-stage.sh` | 在 macOS VM 上执行（由编排器 scp）：clean reset Zakuro tree、R 切 base、`ZAKURO_STRICT_PATCHES=1` static lib、diag app、按 mode 注入资产/GPL、修 Info、package unsigned IPA；任何 strict/patch/blob/plist/package/manifest 不符立即失败。 |
| `verify_uds_ipa.py` | 通用验证器（不每轮重写）：unsigned 源资产/catalog/GPL、signed 嵌套重签结构、strings new/retained/gone/literals、profile、CodeResources、`VERIFY_OK`。支持 `--phase pre-sign` 预检与 `--no-write`。 |
| `render_evidence.py` | 生成 `game-pack-manifest.txt` 与 `README.md`。 |
| `selftest.sh` | 离线自测：语法、`--round` 的 plan/PLUMESIGN 解析（默认 round `0013-064b1`）、evidence 回归（若存在且含 IPA）、可选合成 MHXX 夹具 pre-sign/full + 负例（不启 VM/不签名）。默认 evidence root 为当前 0.6.4 trace（`AZAHAR_EVIDENCE_ROOT` 可切 0.6.3 trace）、T1 自动匹配 durable ref；无参考 IPA 用 `--skip-evidence`（见「回归/自测」）。 |
| `rounds/<round>.json` | 每轮 expect：**当前 `0013-064b1.json`**（0.6.4，开发中；`0013-063b1.json` 为 0.6.3 定稿历史）；其余只读历史/回退（见下）；归档 expect 在 `rounds/archive/{l4-2,pre-consolidation}/`。 |
| `rounds/README.md` | expect 字段说明、编号/变体/T1 ref 约定、归档与新增轮次步骤（0014+）。 |

## 轮次编号（当前 13 groups；0.6.4 开发中；0.6.3 已发布）

- **`round` = 当前 patch group 号（4 位）+ 可选 `-<variant>`**：`rounds/<round>.json` ↔ `ios/zakuro-ios/patches/<NNNN>-*.patch` + `GROUPS.md` row NNNN + `T1_<NNNN>`。
- 共 **13** 个 group：`0001–0009` 原样 + **0010-uds-protocol**（旧 0010–0017）+ **0011-uds-auth-identity-services**（旧 0018–0024）+ **0012-azahar-localplay**（旧 0025–0080 + 0016/0017/0018 + L4-3）+ **0013-hybrid-sidebar-swap**（0.6.2 创建、0.6.3 扩展）。
- **当前 `0013-064b1.json`（0.6.4 build 1，开发中）**：base `b3410935e45fad2958fc8f543aec20702d8422f1`；`0013` 仍 **`3d24e4c6…` / 2,664 行 / 138,196 B**（未变），T1_13 **`3cee12afac6ef4a7edbf6cec8afda1f5f3431dbe`**（新；T1_9..T1_13 全部因 0007 重算：T1_9 `d35863aa9e0563a0f9f638dcc62ea87ab61f0617`、T1_10 `7ecbbc7b436d98828cf30d631f2d21c91d4d5f47`、T1_11 `dcfebff936e27c0cbb43f018f88a03fca64d9c59`、T1_12 `c57947d3272a26c9794c5251c91d6bc0530d35d5`）；`0012` 仍 `20f8a3f2…`/7,627 行；`0007-amiibo-nfc.patch` **`64123b753f5756cb6001f3123b8e94d4e252582fb075d20a43342eb9daadaffc` / 3,144 行 / 143,218 B**（task-19 更新）；`total_groups=13`；markers 预期 **32/16/73/1**（0007/UI 未删改已列 marker；以 signed IPA 实核为准）；`ref_rounds=["0013-063b1"]`；`profile={device_count:2, require_same_devices_as_ref:true}`；`titles=["0004000000197100"]`。
- **`0013-063b1.json`**（0.6.3 定稿，build 2，只读历史；参考 IPA 来源）：base `e863beaec70033def817dddca9ff5556668d26f6`；`0013` **`3d24e4c62669ee4945ebadf90cc67f588e342e88195fc89e5017a1f875ce930c` / 2,664 行 / 138,196 B**（2 SPIR-V；GPU 皮肤滤镜 + Hybrid/全局 Swap + 布局对齐），T1_13 `1b8c8718965ede617534e6876d7e86a3252f9155`；`0012` **`20f8a3f25c71768fcaf201c99b1ed4516482ed7793a8c38f1d9753feef66bd49` / 7,627 行**（C1 本地 guest 写回、去 host early 0x88B6），T1_12 `2d659b8cdddcc3c7fadc979b9113bbb8d6c72b3d`；`total_groups=13`；markers **new 32 / retained 16 / gone 73 / literals 1**（`[uds-trace] pull reply bind=` 精确 4）；`ref_rounds=["0013-062b3","0012","0018-ui","0018","0017","0016","0015-ui2","0015","0080"]`；`profile={device_count:2, require_same_devices_as_ref:true}`；`titles=["0004000000197100"]`。
- **0.6.3-beta1 build 1 vs build 2**：build 1（base `46c0c0b`）有 task-21 swapped custom viewport bug，已被 build 2（base `e863bea`）取代；两者证据目录均保留（`build-mhxx-azahar-0013-063b1{,-build2}/`），IPA 二进制已于 2026-12-21 清理删除（保留日志/verify/profile/SHA/README）。
- **其它 rounds（只读/历史；不用于当前 build）**：`0012.json`（L4-3 基线 12-group；0012 5,783 行 `fe2d6709…`、T1_12 `1f0e545d…`）；`0012-l4-4.json`（L4-4 产品修变体；6,596 行 `fdbf3a52…`、T1_12 `964dfb1d…`）；`0012-062.json` / `0012-062b2.json`（0.6.2 beta 构建；7,473 行 `9f9e7145…`、T1_12 `4fc4e012…`；markers 32/17/71/1）；`0013-062b3.json`（0.6.2 build 4 回退：0013 212 行 `6393364e…`、T1_13 `3249d99b…`；markers 32/17/71/1）。
- **变体 round 标签**：同 group 的 UI-only/修复壳用 `-<variant>` 后缀（如 `0013-063b1`、`0013-063b1-<variant>`）：工具用**前 4 位 group 号**定位 patch/GROUPS/T1，用**完整 label** 命名 task/evidence/IPA；旧 `0018-ui` / `0015-ui2` 在 `archive/l4-2/`。
- **T1 参考树（durable，当前）** 在 `/mnt/data/3ds2apple/toolchain/mac/t1-refs/`：

| ref 目录 | 对应 | T1 / 说明 |
|---|---|---|
| `clean-base-14e5786` | clean base（pinned tarball `zakuro-14e5786904727f8438600741e6b74b65be5e9f42.tar.gz`；tree `5ed9e349…`） | 重建 T1 ref 的基底 |
| `uds-0013-064-ref` | clean-base + 13 patches（0007 新，task-19） | **T1_13 `3cee12afac6ef4a7edbf6cec8afda1f5f3431dbe`**（0.6.4 当前 build 用；T1_9..T1_12 见 GROUPS） |
| `uds-0013-063-ref` | clean-base + 13 patches；0013 2,664 行 `3d24e4c6…` | **T1_13 `1b8c8718…`**（0.6.3 定稿/参考 IPA 来源；保留只读） |
| `uds-0012-063-ref` | clean-base + 13 patches；0012 7,627 行 `20f8a3f2…` | **T1_12 `2d659b8c…`**（0.6.3） |
| `uds-0013-063-c1-ref` | C1-only 回退树（0013 旧 212 行 `6393364e…`） | 旧 T1_13 `2d0de70c…`（回退对照） |
| `uds-0012-ref`、`uds-0013-062b3-ref` | 0.6.2 时代旧 refs | 旧 T1_12 `4fc4e012…` / 旧 T1_13 `3249d99b…`；保留只读 |

  - **默认 T1 搜索（durable）**：`T1_REFS_ROOT` 默认 `/mnt/data/3ds2apple/toolchain/mac/t1-refs`（`AZAHAR_T1_REFS_ROOT` 覆盖），不再搜索已清空的 `/mnt/data/tmp/uds-*`。自动选择：先 `uds-<round>-ref`、`uds-<group>-ref`，再在 `uds-<group>-*-ref` 中选树与期望 T1 一致的 ref（当前 0.6.4 `0013-064b1` → `uds-0013-064-ref`；同组 `uds-0013-063-ref`/`uds-0013-063-c1-ref` 因 T1 不同不会被误选；0.6.3 轮需显式 `--t1-ref-dir .../uds-0013-063-ref`）。`--t1-ref-dir DIR` 显式覆盖，显式路径树不匹配直接失败（`T1 reference mismatch`）。无匹配时只 warn（`T1 reference work tree not found ...`）、不独立物化 T1，**不能算 T1 已验证**。重建：`verification-maintenance/t1-ref/rebuild-t1-ref.sh LABEL EXPECTED_T1 [PATCH_DIR]` → `toolchain/mac/t1-refs/uds-<LABEL>-ref`。
- **归档**：`rounds/archive/l4-2/`（0015–0018-ui；旧 15/18-group 方案；旧 base `906d211…a353dad`；`--expect` 仍可解析/复跑，前提是匹配 evidence/IPA 存在）；`rounds/archive/pre-consolidation/`（0073–0080；仅 `c1fbe44`）。旧 0.6.1/0.6.2 证据与旧 round 构建产物已随“只保留 0.6.3”清理删除，旧证据历史只在 GitHub Releases/tags 与 git 历史。

## 每条轮次只需 1–2 条命令

### 方式 A：expect JSON（推荐；可复现、可回归）

```bash
# 在仓库根运行。当前 0.6.4 开发 round：只预检（零 VM；不覆盖现有证据；默认 = 当前 0.6.4 trace + durable T1 ref）
launcher/tools/azahar/azahar-round.sh plan --expect launcher/tools/azahar/rounds/0013-064b1.json
# 等价显式覆盖（--evidence-root / --t1-ref-dir / --ref-root 仍支持；覆盖优先级：CLI > env > 默认）
launcher/tools/azahar/azahar-round.sh plan --expect launcher/tools/azahar/rounds/0013-064b1.json \
  --t1-ref-dir /mnt/data/3ds2apple/toolchain/mac/t1-refs/uds-0013-064-ref \
  --evidence-root /mnt/data/3ds2apple/verification-0.6.4/local-play/real-game/uds-trace
# 0.6.3 定稿历史（只读/参考 IPA 来源）：--expect rounds/0013-063b1.json --t1-ref-dir .../uds-0013-063-ref --evidence-root .../verification-0.6.3-beta1/local-play/real-game/uds-trace
# 新 round / 变体构建（先建新 expect 与新 label；显式新 evidence-root + t1-ref-dir）
launcher/tools/azahar/azahar-round.sh build --expect launcher/tools/azahar/rounds/<new-expect>.json --t1-ref-dir /mnt/data/3ds2apple/toolchain/mac/t1-refs/uds-<group>-<variant>-ref --evidence-root <new-evidence-root>/local-play/real-game/uds-trace
```

- 当前轮为 `0013-064b1`（0.6.4，开发中）；`0013-063b1` 的 build 2 已定稿（0.6.3）：**不要覆盖/重写**其 expect 或 evidence；复验/展示用 `plan`；需要重出同 group 时用新 label（如 `0013-064b1-<variant>`）与对应新 expect/新证据目录（或 `--force` 把旧 evidence 移到 `.bak-<UTC>/` 保留）。
- `plan` 也会检查 host 工具/SSH key/VM boot 脚本并创建 `--task-dir`（默认 `/mnt/data/tmp/task<round>`）；不 boot VM、不签名、不改 evidence。已有 evidence 目录时 dry-run 会 warn 后继续；`build` 则需 `--force` 或新目录。

### 方式 B：CLI 参数（不用先写 JSON；新 group 示例）

```bash
launcher/tools/azahar/azahar-round.sh build --round 0014 --new-markers "marker A|marker B" --gone-markers "removed marker C" --retain-from 0013-064b1 --qa-focus-file /mnt/data/tmp/task0014/qa-focus.txt --t1-ref-dir /mnt/data/3ds2apple/toolchain/mac/t1-refs/uds-0014-<variant>-ref --evidence-root <new-evidence-root>/local-play/real-game/uds-trace
```
- 默认 `--mode mhxx`（MHXX-only）；`--retain-from 0013-064b1` 从该 expect 继承 retained+new 标记（被 `--new-markers`/`--gone-markers` 覆盖的除外；CLI 模式 `--new-markers` 必填）。
- 特殊计数用 `--literal "name=spec"`（如 `--literal "connect success node=>=1"`；`name=1` 为精确值）。
- `--qa-focus-file` 每行一条，写入证据 README §6 给 qa。
- 新功能/新 group 从 **0014+**；同 group 变体用新 label（完整 label 命名 task/evidence/IPA）。CLI 模式生成的 expect `ref_rounds=[]`（验证器自动找 evidence 根/`--ref-root` 下最近参考轮）→ 需自备参考 signed IPA；新 round 建议以 `0013-064b1.json` 为模板写 expect（见 `rounds/README.md`）。

### 只做 preflight / T1 校验（不碰 VM）

```bash
# 当前 0013-064b1：默认自动使用 0.6.4 trace 与 durable T1 ref（uds-0013-064-ref）
launcher/tools/azahar/azahar-round.sh plan --expect launcher/tools/azahar/rounds/0013-064b1.json
# 也可显式指定 T1 ref / evidence root；或 --no-t1-ref 跳过 T1 参考树
launcher/tools/azahar/azahar-round.sh plan --expect launcher/tools/azahar/rounds/0013-064b1.json \
  --t1-ref-dir /mnt/data/3ds2apple/toolchain/mac/t1-refs/uds-0013-064-ref \
  --evidence-root /mnt/data/3ds2apple/verification-0.6.4/local-play/real-game/uds-trace
```
输出 `PLAN_OK` + `T1 reference verified from …`；不启动 VM、不签名。

## 前置条件

- host：`git`、`python3`、`ssh/scp/socat`、`openssl`、`ss`、`tar`、`sha256sum`；`~/.ssh/3ds2apple_macos`；`plumesign-linux-x86_64`（查找顺序：`AZAHAR_PLUMESIGN` 环境变量 → 当前 repo → 主仓；worktree 运行自动回退主仓 `launcher/linux/vendor/plumesign-linux-x86_64`，主仓路径由 `git --git-common-dir` 推导，可用 `AZAHAR_MAIN_REPO` 覆盖）。
- VM（项目内 `macOS/`，worktree 运行自动回退主仓）：`macOS/scripts/boot-macos-tahoe.sh`、`~/task35/R`、`~/vm-build/zakuro-0029`、`~/task65-assets`（5-game GameCatalog/GamePacks/Covers）、`~/vm-build-assets/MoltenVK.framework`、xcodegen/rust/Xcode 26.6。
- base commit 必须含该轮 patch + GROUPS row + T1（`--base-commit` 默认当前 `HEAD`，round expect 的 `base_commit` **必须写完整 40 位 SHA**）；整合后 patch 总数 = **13**（`0013-064b1`：GROUPS row 13、T1_13、`total_groups=13`；新 group 依次递增）。T1 参考树默认从 durable t1-refs 自动匹配期望 T1（`--t1-ref-dir` 显式覆盖并严格校验，不匹配即失败）；无匹配时只告警，但仍强制 strict log + `uds.rs` after-blob 校验。
- `0013-064b1` 校验 `patches/` 总数恰为 13（`0001–0009` + `0010/0011/0012/0013`）、当前 group `0013-*.patch` 唯一（`0012-*.patch` 唯一属仓库约定；重复会使总数/strict 失败）、GROUPS row 13 与 patch sha 一致。
- **不安装设备、不碰手机、不 tag/Release/上传**；默认结束/失败都会 shutdown VM 并写 `vm-shutdown.txt`（`--keep-vm` 可保留调试）。
- **当前版本/证据边界（0.6.4 开发周期；0.6.3 已发布保留只读）**：本地保留 0.6.3 发布物/证据（只读）+ 0.6.4 开发证据 `verification-0.6.4/`；0.6.0–0.6.2 发布物/证据已删。0.6.3 diag 历史证据在 `/mnt/data/3ds2apple/verification-0.6.3-beta1/local-play/real-game/uds-trace/`（IPA 二进制已清；0.6.4 参考 IPA 已由 VM 取回 unsigned 离线重签，见验证口径 §6）；正式 0.6.3 三资产证据在 `/mnt/data/3ds2apple/verification-0.6.3/release-0.6.3/`，**不可改**。
- **默认值（0.6.4 起；旧路径默认已移除）**：`EVIDENCE_ROOT` 按 `VERSION` 映射——0.6.4 → `/mnt/data/3ds2apple/verification-0.6.4/local-play/real-game/uds-trace`；0.6.3 → `/mnt/data/3ds2apple/verification-0.6.3-beta1/local-play/real-game/uds-trace`（保留映射）；其它版本 → `/mnt/data/3ds2apple/verification-<VERSION>/local-play/real-game/uds-trace`；CLI 模式 `VERSION` 默认 0.6.4。`T1_REFS_ROOT` = `/mnt/data/3ds2apple/toolchain/mac/t1-refs`；`REF_ROOT` 默认 = evidence root。覆盖优先级：`--evidence-root` > `AZAHAR_EVIDENCE_ROOT` > 版本化默认；`--t1-ref-dir` > `AZAHAR_T1_REFS_ROOT` > durable 自动匹配；`--ref-root` > evidence root。不会再默认指向已删 `verification-0.6.1/`、已清 `/mnt/data/tmp/uds-*` 或正式 `verification-0.6.3/` 证据目录。

## 流程（`build`）

1. **preflight**：校验 base 存在、patch 路径/sha/行数、GROUPS row、patch 总数、`T1_<row>`、after-blob prefix（`index ..b`）、T1 参考树（默认 durable 自动匹配；`--t1-ref-dir` 显式覆盖）、工具、VM 状态；检查 evidence 目录是否已存在（`--force` 会先移到 `.bak-<UTC>`）。
2. **boot/reuse VM**：若 VM 已 SSH-ready 则复用；否则 `boot-macos-tahoe.sh` + SSH 轮询；OpenCore `Failed to start image - Already started` 或超时会自动 quit/pkill 重启，最多 3 次。
3. **bundle**：`git branch -f ldn<round>-sync <base>` + `git bundle create` → scp VM `~/ldn<round>.bundle`。**注意：临时分支 `ldn<round>-sync` 构建后不自动删除** → 交付前 `git branch -D ldn<round>-sync`（只留 `main`；2026-12-21 清理的 `ldn0013-063b1-sync` 即来源）。
4. **filter-catalog**：从 VM `~/task65-assets/GameCatalog.json` 取 5-game catalog，按 mode 选取标题（mhxx → `0004000000197100`；5game → 全部 5 个），紧凑 JSON 生成 `GameCatalog.json`（mhxx **343 B**；sha256 写入 expect 的 `catalog_sha256`；0.6.3 `0013-063b1` = `fc3790c1…`）。
5. **vm-build**：VM 上 `vm-round-stage.sh`：clean reset → R checkout base → patch sha/GROUPS/count 核对 → strict static lib（日志必须恰好 `<N> applied, 0 already applied, 0 failed`；当前 N=13；`applied:` 行数==N；`uds.rs` blob==after-prefix）→ 记录 lib size/sha → diag app → 注入所选 packs/covers（整包拷贝 `~/task65-assets` 的对应条目）+ catalog + 4 根许可文本 + `licenses/`（共 11 文件）→ `PlistBuddy Delete :NSBonjourServices:1` + Python 断言 Info/catalog → package（MoltenVK / `--require-moltenvk`，校验 log `CATALOG: games=N;`、manifest sha/bytes）→ 写 `source-hashes.txt`。
6. **transfer**：scp unsigned IPA / manifest / 3 个 log / source-hashes 到 evidence；`git archive <base>` 取许可文本（保证与 build base 一致）；复制 expect/verify 脚本；`pack-source-hashes.txt`。
7. **precheck**：`verify_uds_ipa.py --phase pre-sign`（unsigned：Info/catalog/packs/strings/GPL/covers；不通过则**不签名**）。
8. **sign**：host plumesign，`--apple-id --custom-identifier com.kratos.3ds2apple`，`TMPDIR=/mnt/data/tmp/task<round>-stage`，`ulimit -c 0`；`sign.log` + `Saved signed package` 校验。首次签名可能因 omnisette remote anisette 瞬时 panic 失败（exit 134，非 2FA）→ 手动重试同一命令；`azahar-round` 不自动重试。
9. **verify**：`verify_uds_ipa.py` 全量（signed 嵌套重签/参考轮/strings/profile/GPL/`VERIFY_OK True`）；失败则停止交付（VM 仍会 shutdown 并保留失败证据）。
10. **shutdown + evidence**：清理 VM `~/task<round>/app` → monitor `quit` → 校验 qemu=0、2222/5901 closed → `vm-shutdown.txt`；`render_evidence.py` 写 `README.md` + `game-pack-manifest.txt`；打印 summary 并保存 `<task-dir>/summary.txt`。

## 输出

- **evidence 根（默认版本化；可覆盖）**：默认 0.6.4 → `/mnt/data/3ds2apple/verification-0.6.4/local-play/real-game/uds-trace/`；0.6.3 → `/mnt/data/3ds2apple/verification-0.6.3-beta1/local-play/real-game/uds-trace/`（保留映射，0.6.3 历史/参考）；其它版本 → `/mnt/data/3ds2apple/verification-<VERSION>/local-play/real-game/uds-trace/`。覆盖优先级：`--evidence-root DIR` > `AZAHAR_EVIDENCE_ROOT` > 默认；`VERSION` 来自 expect.version / `--version` / CLI 模式 `AZAHAR_VERSION`（默认 0.6.4）。`selftest.sh` 默认同样为当前 0.6.4 trace；`verify_uds_ipa.py` 默认按版本解析并支持 `AZAHAR_EVIDENCE_ROOT`/`--evidence-root`（`--ref-root` 默认 = evidence root）。
  - 新 round 用当前证据根下的新 label 目录或新的版本证据根；0.6.4 trace 构建后含 `build-mhxx-azahar-0013-064b1/`；0.6.3 历史 trace 含 `build-mhxx-azahar-0013-063b1{,-build2}/`（只读）。重建当前轮需新 label 或 `--force`（旧目录移 `.bak-<UTC>/`）。
  - MHXX-only（默认）：`build-mhxx-azahar-<round>/`；5-game：`build-5game-azahar-<round>/`。
  - 当前 0.6.4 证据根：`/mnt/data/3ds2apple/verification-0.6.4/local-play/real-game/uds-trace/`（`build-mhxx-azahar-0013-064b1/` 构建后生成）；参考 IPA 在 `verification-0.6.4/ref-0.6.3/`（见下）。0.6.3 历史证据仍在 `verification-0.6.3-beta1/local-play/.../build-mhxx-azahar-0013-063b1{,-build2}/`（IPA 已清；日志/verify/profile/SHA 保留）。
- IPA 命名：`3ds2apple-qa-<version>-azahar-<round>-<mode>[-signed].ipa`（0.6.4：`3ds2apple-qa-0.6.4-azahar-0013-064b1-mhxx[-signed].ipa`；0.6.3 历史：`3ds2apple-qa-0.6.3-azahar-0013-063b1-mhxx-signed.ipa`；`<version>` 来自 expect `version`）。
- 文件：unsigned/signed IPA、`verify-uds.txt`、`verify-precheck.txt`、`verify_uds_ipa.py`、`render_evidence.py`、`expect.json`、`profile-summary.txt`、`sha256.txt`、`sha256-unsigned.txt`、`manifest.json`、`GameCatalog.json`、`game-pack-manifest.txt`、`pack-source-hashes.txt`、`<round>-{zakuro,diag,package}*.log`、`sign.log`、`vm-stage.log`、`vm-shutdown.txt`、`README.md`、许可 11 文件（`LICENSE`/`NOTICE`/`THIRD_PARTY.md`/`THIRD_PARTY_LICENSES.md`/`licenses/`）。
- 临时：`/mnt/data/tmp/task<round>/`（bundle、expect、logs、summary）；`/mnt/data/tmp/task<round>-stage/`（签名临时，结束清理）。当前 `/mnt/data/tmp` 其他角色运行中可能有临时目录；本工具构建后清自己的 task 目录；`ldn*-sync` 分支构建后不自动删（交付前手动删）。
- 最终 summary 行（同时 tee 到 `<task-dir>/summary.txt`）：`ROUND/MODE/BASE/PATCH/PATCH_SHA256/TOTAL_GROUPS/T1/STRICT_LINE/LIB_BYTES/LIB_SHA256/UNSIGNED_*/SIGNED_*/VERIFY/PROFILE_EXPIRATION_UTC/PROFILE_DEVICE_COUNT/EVIDENCE_DIR/README`。

## MHXX-only 口径

- 只注入 1 个游戏 `0004000000197100`：`Frameworks/GamePack-0004000000197100.dylib`（源 523,181,032 B / sha256 `12b9787f…`）、`Covers/0004000000197100.png`（7,028 B / sha256 `23b9565b…`）、`GameCatalog.json`（仅该条目；343 B）。
- Info 为 `0.6.4` build `1` / `ThreeDS2ApplePackageVersion 0.6.4`（0.6.3 历史为 0.6.3 build 1）/ `NSBonjourServices` 仅 `_3ds2apple-ldn._tcp`；许可 11 文件（0.6.4 新 legal 文本以合并后 main 为准）+ MoltenVK 4,822,128 B（`6cd58884…`，未签）；ROM-free；diag；plumesign（0.6.4 窗口用 `plumesign-offline` wrapper，见 `verification-0.6.4/ref-0.6.3/`）；A+B profile（device_count=2，profile 至 2026-12-26 08:55:24Z）。
- 源 pack/cover 及已签嵌套大小常量见 `verify_uds_ipa.py` 的 `TITLE_ASSETS`（MHXX signed pack 527,277,040 B；MoltenVK signed 4,868,208 B；0.6.4 预期不变，以构建实核为准）。0.6.3 `0013-063b1` 实测：pack unsigned=523181032 / signed=527277040；MoltenVK unsigned=4822128 / signed=4868208；main binary unsigned=22070728 / signed=22251984。0.6.4 main binary 会因 0007/iOS 改动变化，构建时实核记录。

## 验证口径（`verify_uds_ipa.py`；`VERIFY_OK True` 才交付）

1. unsigned：所选 packs/covers 与 task-65 源资产逐字节一致；catalog 只含所选标题且条目与参考 5-game catalog 一致；许可 11 文件 == build base commit。
2. signed：嵌套重签只增 `LC_CODE_SIGNATURE`；所有存储 Mach-O section 逐字节一致（跳过 zerofill）；signed pack/MoltenVK 大小等于常量且与参考 signed IPA（`ref_rounds`）一致；MoltenVK unsigned pinned `6cd58884…`；`_CodeSignature/CodeResources`+`embedded.mobileprovision` 存在。
3. strings：`markers.new`（默认 `>=1`）、`markers.retained`（默认 1）、`markers.gone`（默认 0）、`markers.literals`（默认 0）在 signed 主二进制核对；unsigned/signed 计数一致（0.6.4 预期 32 new / 16 retained / 73 gone / 1 literal：0007 与 122 个 marker 字符串无交集，实核为准；0.6.3 实测同值；retained 中 `pull reply bind=` 精确 4）。
4. profile：device_count=2、app id、`get-task-allow=true`、设备集与参考轮相同；只写 sha256 前 12 位指纹，不写 UDID。
5. pre-sign 阶段只验 unsigned（不要求 signed/profile）；用于在签名前拦截错误。
6. **参考轮/IPA（0.6.4 已备好）**：full verify 要求参考 signed IPA（`ref_rounds` 在 ref root 下的 `build-*-azahar-<ref_round>/*-signed.ipa`；自动兜底只匹配 4 位 round 目录名，变体/完整 label 参考轮须显式列入 `ref_rounds`；`REF_ROOT` 默认 = evidence root，`--ref-root DIR` 指其它根；`verify_uds_ipa.py` 另有 `--ref-root DIR`、`--ref-ipa FILE`、`--ref-round R`、`--allow-no-ref`）。**0.6.4 参考 IPA**：`verification-0.6.4/ref-0.6.3/build-mhxx-azahar-0013-063b1/`（0.6.3 build2 signed 重签 `7607354c…`/190,513,731 B；来自 VM 取回的 unsigned `5e5b60c6…` + 离线重签；self-verify `VERIFY_OK True`；profile 至 2026-12-26 08:55:24Z）；0.6.4 expect `ref_rounds=["0013-063b1"]`，build 传 `--ref-root /mnt/data/3ds2apple/verification-0.6.4/ref-0.6.3`。旧 0.6.3 证据无 IPA、旧 0.6.1 参考根已删，无法直接重跑旧 full verify；仅离线跳过跨轮/设备集比较时可用 `--allow-no-ref`（不用于交付门）。
7. **手动复验用仓库内脚本**（或 `--repo-root <repo>`）：直接跑 evidence 目录里的 `verify_uds_ipa.py` 副本会按 evidence 路径推导 repo 根（曾致 licence `base_match=False`）；`azahar-round.sh` 调仓库内 `$VERIFY_PY`，无此问题。

## 回归/自测（纯本地、未启动 VM）

- 当前可用：`./launcher/tools/azahar/selftest.sh --round 0013-064b1 --skip-evidence`（默认 round 已是 `0013-064b1`、默认 evidence root 为当前 0.6.4 trace、默认 T1 自动匹配 durable `uds-0013-064-ref`；`AZAHAR_EVIDENCE_ROOT`/`AZAHAR_T1_REFS_ROOT` 可覆盖；测 0.6.3 用 `--round 0013-063b1 --evidence-root /mnt/data/3ds2apple/verification-0.6.3-beta1/local-play/real-game/uds-trace --t1-ref-dir .../uds-0013-063-ref`）。`--skip-evidence` 跳过证据回归（清理后无参考 IPA，若执行会失败）；只跑默认 round 时可省 `--round`。
- 检查内容：bash/python 语法；`plan --expect rounds/<round>.json`（不触 VM；默认从 durable t1-refs 自动匹配 T1，当前 `0013-064b1` 输出 `T1 reference verified from …/uds-0013-064-ref`；无匹配时仅 warn、`PLAN_OK` 仍过）；临时 git worktree 的 PLUMESIGN 解析检查（worktree 无 gitignored plumesign → 回退主仓；`AZAHAR_PLUMESIGN` 覆盖；非法覆盖被拒绝）；可选合成 MHXX 夹具（`--mhxx-fixture DIR --ref-ipa FILE`；需自备源 unsigned IPA；清理后旧夹具未保留）pre-sign/full + 负例。worktree 检查运行 HEAD 里的工具，改完工具先 commit 再跑。
- 独立 T1 物化校验用：`launcher/tools/azahar/azahar-round.sh plan --expect launcher/tools/azahar/rounds/0013-064b1.json`（默认自动匹配 `uds-0013-064-ref`）→ `PLAN_OK` + `T1 reference verified`；显式指定用 `--t1-ref-dir /mnt/data/3ds2apple/toolchain/mac/t1-refs/uds-0013-064-ref`（显式失配直接失败；只读预检；已有 evidence 目录时 dry-run warn 后继续）。0.6.3 轮用 `--expect rounds/0013-063b1.json --t1-ref-dir .../uds-0013-063-ref --evidence-root .../verification-0.6.3-beta1/...`。
- 归档 expect：`rounds/archive/l4-2/`（0015–0018-ui）与 `rounds/archive/pre-consolidation/`（0073–0080）只读保留；对应 0.6.1 旧证据已随旧版本清理删除 → 归档复跑命令仅当匹配 evidence 被恢复/存在时可用；历史在 GitHub Releases/tags 与 git 历史，不把旧命令当当前可跑项。

## 失败处理/回滚

- 任何阶段失败：`ERROR: ...` + 当前 stage；除非 `--keep-vm`，EXIT trap 会 shutdown VM；已产生的失败证据保留在 evidence 目录（不交付）。
- strict 失败/计数不符、patch sha/GROUPS/T1 不符、Info/plist/package/manifest 不符：VM stage 直接失败，不会产出 IPA，不会签名。
- `plumesign missing/not executable` / `AZAHAR_PLUMESIGN is not executable`：检查 `AZAHAR_PLUMESIGN` 是否指向可执行文件，或主仓 `launcher/linux/vendor/plumesign-linux-x86_64` 是否存在（worktree 运行会自动回退主仓，无需手工复制）。
- precheck 失败：不签名。签名后 verify 失败：不交付、`VERIFY_OK False`；用 `--keep-vm` 重跑时 VM 可复用。
- 重跑同一轮：`--force` 会把旧 evidence 移到 `build-*-azahar-<round>.bak-<UTC>/`（不删除，供参考轮比对）。
- **回退**：0.6.4 回退 = 旧 0007（883 行 `d4694f31…`，git `2116c96`）+ 旧 T1 链（T1_13 `1b8c8718…`，ref `uds-0013-063-ref`）；0.6.3 回退历史：0013 C1-only `6393364e…`/T1_13 `2d0de70c…`（`uds-0013-063-c1-ref`）、0.6.2 `0013-062b3`（T1_13 `3249d99b…`，资产仅在 GitHub Releases/tag `v0.6.2`，本地已清）；更早 L4-2 回退壳与旧证据已清。回退/新版本发布按 Lead 流程，不改已发布资产。A/B Documents 保留（qa）。

## 约束

- 不安装/不锁手机、不 tag/Release/上传、不改版本/`out/shell`/`out/release/v0.6.3`、不碰公开 docs/公开物与已发布证据。
- 只清 `/mnt/data/tmp` 与临时 staging；长期证据只放 `/mnt/data/3ds2apple/`；不删 VM 基础盘/ISO/seed/OVMF/toolchain/当前版本证据；清理以 `.internal/PROJECT-FILES.md` 为准。
- 当前本地保留 0.6.3 发布物（只读）：`out/release/v0.6.3/` + `release-notes-0.6.3.md`、`out/shell/`（0.6.3 shell；0.6.4 新 shell 构建后覆盖，旧壳备份在 `verification-0.6.3-beta1/release-0.6.3-beta1/build2/shell/`）、`verification-0.6.3/`、`verification-0.6.3-beta1/`、`verification-maintenance/`；0.6.4 开发证据在 `verification-0.6.4/`，新资产将放 `out/release/v0.6.4/`（**0.6.4 未获发版授权**，不 tag/Release/上传）。旧版本历史只在 GitHub Releases（https://github.com/HFYKratos/3ds2apple/releases ）与 git tag。
- 只允许一个重 VM；本工具用 `pgrep -f '^qemu-system-x86_64'` 判断并在结束时验证 shutdown。
- 公开文本/提交不含 UDID、Apple ID、密码、商业游戏全名；证据在 `/mnt/data` 私有目录；重建/清理后不要把旧版本本地路径写成可用路径。
