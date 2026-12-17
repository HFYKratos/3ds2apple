# Azahar L3 diag-shell automation (`launcher/tools/azahar/`)

> 2026-12-17 · launcher · diag 构建/签名/验证一条命令流水线。**`round = patch group 号`**：当前 **0012**（12-group 联机整合：0001–0009 + 0010-uds-protocol / 0011-uds-auth-identity-services / 0012-azahar-localplay，含 L4-3；新功能从 **0013+**）。历史 L4-2 0015–0018-ui 归档 `rounds/archive/l4-2/`，pre-consolidation 0073–0080 归档 `rounds/archive/pre-consolidation/`。**默认 MHXX-only**（只注入 MHXX `0004000000197100` 一个游戏），`--mode 5game` 保留给常规 5-game/正式门。

## 为什么

- MHXX-only 测试迭代只需 MHXX 一个游戏：打包/安装更快、证据更小（同基线实测 MHXX-only unsigned ≈186 MB / signed ≈190 MB，5-game ≈352 MB / 369 MB）。
- 2026-12-16：0010–0080 合并为 0010–0015 六类；2026-12-17：用户要求联机补丁不再拆小包 → 0001–0009 不动 + **0010/0011/0012 三个联机补丁**（GROUPS 12、T1_12、`uds-0012-ref`；旧 0013–0018 删除、不建 0019；0013+ 留未来新功能）。round 号 = group 号。
- 每轮不再手写 `verify_<NNNN>.py` 或长提示：一个 expect 描述（或 CLI 标记参数）+ 一条命令完成 clean reset VM → strict static lib → diag app/package → scp → plumesign 签名 → strings/verify → README/证据 → VM shutdown。
- 最终 0.6.1 发布门/正式 QA 仍可用 `--mode 5game` 或正常发布流程；本工具不改变产品代码/版本/发布门。

## 文件

| 文件 | 作用 |
|---|---|
| `azahar-round.sh` | host 端编排：preflight/T1 校验 → boot/reuse VM → bundle → VM stage → scp → 预检 → 签名 → 完整验证 → 证据 README → VM shutdown → summary。`build` / `plan` / `verify` 子命令。 |
| `vm-round-stage.sh` | 在 macOS VM 上执行（由编排器 scp）：clean reset Zakuro tree、R 切 base、`ZAKURO_STRICT_PATCHES=1` static lib、diag app、按 mode 注入资产/GPL、修 Info、package unsigned IPA；任何 strict/patch/blob/plist/package/manifest 不符立即失败。 |
| `verify_uds_ipa.py` | 通用验证器（不每轮重写）：unsigned 源资产/catalog/GPL、signed 嵌套重签结构、strings new/retained/gone/literals、profile、CodeResources、`VERIFY_OK`。支持 `--phase pre-sign` 预检与 `--no-write`。 |
| `render_evidence.py` | 生成 `game-pack-manifest.txt` 与 `README.md`。 |
| `selftest.sh` | 离线自测：语法、当前 round（默认 **0012**）plan/PLUMESIGN 解析、现有 0012 evidence 回归（若存在）、可选合成 MHXX 夹具 pre-sign/full + 负例（不启 VM/不签名）。 |
| `rounds/<NNNN>.json` | 每轮 expect（`<NNNN>` = patch group 号）：**`0012.json`** 为当前 12-group/L4-3 基线；历史 `0015–0018-ui` 在 `rounds/archive/l4-2/`；`0073–0080` 在 `rounds/archive/pre-consolidation/`。 |
| `rounds/README.md` | expect JSON 字段说明、编号/变体/T1 ref 约定、归档与新增轮次步骤（0013+）。 |

## 轮次编号（2026-12-17 联机补丁整合后）

- **`round` = 当前 patch group 号（4 位）**：`rounds/<NNNN>.json` ↔ `ios/zakuro-ios/patches/<NNNN>-*.patch` + `GROUPS.md` row NNNN + `T1_<NNNN>`。
- 共 **12** 个 group：`0001–0009` 原样 + **0010-uds-protocol**（旧 0010–0017）、**0011-uds-auth-identity-services**（旧 0018–0024）、**0012-azahar-localplay**（旧 0025–0080 + 0016/0017/0018 + L4-3）。**旧 0013–0018 已删除、无 0019**；`0013+` 留给未来新功能。
- **`0012`** = 当前整合基线（L4-3 数据面/Bind/0x0014/0x0017/Deauth/离场重连/多节点 + 删兜底；early 0x88B6 保留 documented deviation）；`patch=0012-azahar-localplay.patch`、`total_groups=12`、`T1_12=1f0e545d…`；markers **new 27 / retained 17 / gone 71 / literals 1**。
- 变体 round 标签保留：`0012-ui` 等（前 4 位为 group；完整 label 命名 task/证据/IPA）；历史 `0018-ui`/`0015-ui2` 在 `rounds/archive/l4-2/`。
- **T1 ref**：默认优先 `/mnt/data/tmp/uds-<group>-ref`（当前 `uds-0012-ref`），否则 `-work`；也可 `--t1-ref-dir DIR`。
- **归档**：`rounds/archive/l4-2/`（0015–0018-ui；旧 15/18-group 方案；旧 base `906d211…a353dad`；证据保留；显式 `--expect` 可复跑）；`rounds/archive/pre-consolidation/`（0073–0080；仅 `c1fbe44`）。

## 每条轮次只需 1–2 条命令

### 方式 A：expect JSON（推荐；可复现、可回归）

```bash
cd /home/kratos/project/3ds2apple
launcher/tools/azahar/azahar-round.sh build --expect launcher/tools/azahar/rounds/0012.json
# 之后随时复跑验证：
launcher/tools/azahar/azahar-round.sh verify --round 0012
```

### 方式 B：CLI 参数（不用先写 JSON）

```bash
launcher/tools/azahar/azahar-round.sh build --round 0013 \
  --new-markers 'marker A|marker B' \
  --gone-markers 'removed marker C' \
  --retain-from 0012 \
  --qa-focus-file /mnt/data/tmp/task0013/qa-focus.txt
```
- 默认 `--mode mhxx`（MHXX-only）；`--retain-from 0012` 自动继承 0012 的 retained+new 标记（被 `--new-markers`/`--gone-markers` 覆盖的除外）。
- 特殊计数用 `--literal 'name=spec'`（如 `--literal 'connect success node=>=1'`；`name=1` 为精确值）。
- `--qa-focus-file` 每行一条，写入证据 README §6 给 qa。

### 只做 preflight / T1 校验（不碰 VM）

```bash
launcher/tools/azahar/azahar-round.sh plan --expect launcher/tools/azahar/rounds/0012.json
```
输出 `PLAN_OK`；不启动 VM、不签名。

## 前置条件

- host：`git`、`python3`、`ssh/scp/socat`、`openssl`、`ss`、`tar`、`sha256sum`；`~/.ssh/3ds2apple_macos`；`plumesign-linux-x86_64`（查找顺序：`AZAHAR_PLUMESIGN` 环境变量 → 当前 repo → 主仓；worktree 运行会自动回退主仓的 gitignored vendor 二进制，主仓路径由 `git --git-common-dir` 推导，可用 `AZAHAR_MAIN_REPO` 覆盖）。
- VM（main 仓 `macOS/`，worktree 运行自动回退到主仓）：`macOS/scripts/boot-macos-tahoe.sh`、`~/task35/R`、`~/vm-build/zakuro-0029`、`~/task65-assets`（5-game GameCatalog/GamePacks/Covers）、`~/vm-build-assets/MoltenVK.framework`、xcodegen/rust/Xcode 26.6。
- base commit 必须含该轮 patch + GROUPS row + T1（`--base-commit` 默认当前 `HEAD`）；整合后 patch 总数 = **12**（0012 时 GROUPS row 12、T1_12、`total_groups=12`；新功能 0013+ 依次递增）。gpu 的 strict 参考树（`/mnt/data/tmp/uds-<group>-ref` 优先，否则 `-work`）存在时自动 materialize 校验 T1；不存在则告警但仍强制 strict log + `uds.rs` after-blob 校验。
- 0012 需校验 `patches/` 恰好 12 个、仅 1 个 `0012-*.patch`（`0012-azahar-localplay.patch`）、无旧 0013–0018。
- **不安装设备、不碰手机、不 tag/Release/上传**；默认结束/失败都会 shutdown VM 并写 `vm-shutdown.txt`（`--keep-vm` 可保留调试）。

## 流程（`build`）

1. **preflight**：校验 base 存在、patch 路径/sha/行数、GROUPS row、patch 总数、`T1_<row>`、after-blob prefix（`index ..b`）、T1 参考树（若存在）、工具、VM 状态；检查 evidence 目录是否已存在（`--force` 会先移到 `.bak-<UTC>`）。
2. **boot/reuse VM**：若 VM 已 SSH-ready 则复用；否则 `boot-macos-tahoe.sh` + SSH 轮询；OpenCore `Failed to start image - Already started` 或超时会自动 quit/pkill 重启，最多 3 次。
3. **bundle**：`git branch -f ldn<round>-sync <base>` + `git bundle create` → scp VM `~/ldn<round>.bundle`。
4. **filter-catalog**：从 VM `~/task65-assets/GameCatalog.json` 取 5-game catalog，按 mode 选取标题（mhxx → `0004000000197100`；5game → 全部 5 个），紧凑 JSON 生成 `GameCatalog.json`（mhxx 343 B）并写 `catalog_sha256` 到 expect。
5. **vm-build**：VM 上 `vm-round-stage.sh`：clean reset → R checkout base → patch sha/GROUPS/count 核对 → strict static lib（日志必须恰好 `<N> applied, 0 already applied, 0 failed`；0012 时 N=12；`applied:` 行数==N；`uds.rs` blob==after-prefix）→ 记录 lib size/sha → diag app → 注入所选 packs/covers（整包拷贝 `~/task65-assets` 的对应条目）+ catalog + 4 根 GPL 文本 + `licenses/` → `PlistBuddy Delete :NSBonjourServices:1` + Python 断言 Info/catalog → package（MoltenVK / `--require-moltenvk`，校验 log `CATALOG: games=N;`、manifest sha/bytes）→ 写 `source-hashes.txt`。
6. **transfer**：scp unsigned IPA / manifest / 3 个 log / source-hashes 到 evidence；`git archive <base>` 取 GPL 文本（保证与 build base 一致）；复制 expect/verify 脚本；`pack-source-hashes.txt`。
7. **precheck**：`verify_uds_ipa.py --phase pre-sign`（unsigned：Info/catalog/packs/strings/GPL/covers；不通过则**不签名**）。
8. **sign**：host plumesign，`--apple-id --custom-identifier com.kratos.3ds2apple`，`TMPDIR=/mnt/data/tmp/task<round>-stage`，`ulimit -c 0`；`sign.log` + `Saved signed package` 校验。
9. **verify**：`verify_uds_ipa.py` 全量（signed 嵌套重签/参考轮/strings/profile/GPL/`VERIFY_OK True`）；失败则停止交付（VM 仍会被 shutdown 并保留失败证据）。
10. **shutdown + evidence**：清理 VM `~/task<round>/app` → monitor `quit` → 校验 qemu=0、2222/5901 closed → `vm-shutdown.txt`；`render_evidence.py` 写 `README.md` + `game-pack-manifest.txt`；打印 summary 并保存 `<task-dir>/summary.txt`。

## 输出

- evidence 目录：`/mnt/data/3ds2apple/verification-0.6.1/local-play/real-game/uds-trace/`
  - MHXX-only（默认）：`build-mhxx-azahar-<round>/`，IPA `3ds2apple-qa-0.6.1-azahar-<round>-mhxx.ipa` / `...-mhxx-signed.ipa`（如 `build-mhxx-azahar-0012/`；旧 `0015–0018-ui`、`0073–0080` evidence 只读保留）
  - 5-game：`build-5game-azahar-<round>/`，IPA `...-<round>-5game.ipa` / `...-5game-signed.ipa`
- 文件：unsigned/signed IPA、`verify-uds.txt`、`verify-precheck.txt`、`verify_uds_ipa.py`、`render_evidence.py`、`expect.json`、`profile-summary.txt`、`sha256.txt`、`sha256-unsigned.txt`、`manifest.json`、`GameCatalog.json`、`game-pack-manifest.txt`、`pack-source-hashes.txt`、`<round>-{zakuro,diag,package}*.log`、`sign.log`、`vm-stage.log`、`vm-shutdown.txt`、`README.md`、GPL 11 文件（`LICENSE`/`NOTICE`/`THIRD_PARTY.md`/`THIRD_PARTY_LICENSES.md`/`licenses/`）。
- 临时：`/mnt/data/tmp/task<round>/`（bundle、expect、logs、summary）；`/mnt/data/tmp/task<round>-stage/`（签名临时，结束清理）。
- 最终 summary 行（同时 tee 到 `<task-dir>/summary.txt`）：`ROUND/MODE/BASE/PATCH/PATCH_SHA256/TOTAL_GROUPS/T1/STRICT_LINE/LIB_BYTES/LIB_SHA256/UNSIGNED_*/SIGNED_*/VERIFY/PROFILE_EXPIRATION_UTC/PROFILE_DEVICE_COUNT/EVIDENCE_DIR/README`。

## MHXX-only 口径

- 只注入 1 个游戏 `0004000000197100`：`Frameworks/GamePack-0004000000197100.dylib`（源 523,181,032 B / sha256 `12b9787f…`）、`Covers/0004000000197100.png`（7,028 B）、`GameCatalog.json`（仅该 game 条目；343 B，sha 由构建记录并核对）。
- Info 仍为 `0.6.1` build `1` / `ThreeDS2ApplePackageVersion 0.6.1` / `NSBonjourServices` 仅 `_3ds2apple-ldn._tcp`；GPL 11 文件 + MoltenVK 4,822,128 B（未签）；ROM-free；diag；plumesign 签名；A+B profile。
- 源 pack/cover 及已签嵌套大小常量见 `verify_uds_ipa.py` 的 `TITLE_ASSETS`（MHXX signed pack 527,277,040 B；MoltenVK signed 4,868,208 B）。

## 验证口径（`verify_uds_ipa.py`；`VERIFY_OK True` 才交付）

1. unsigned：所选 packs/covers 与 task-65 源资产逐字节一致；catalog 只含所选标题且条目与参考 5-game catalog 一致；GPL 11 文件 == build base commit。
2. signed：嵌套重签只增 `LC_CODE_SIGNATURE`；所有存储 Mach-O section 逐字节一致（跳过 zerofill）；signed pack/MoltenVK 大小等于常量且与参考 signed IPA（`ref_rounds`，默认自动找之前轮次）一致；MoltenVK unsigned pinned `6cd58884…`；`_CodeSignature/CodeResources`+`embedded.mobileprovision` 存在。
3. strings：`markers.new`（默认 `>=1`）、`markers.retained`（默认 1）、`markers.gone`（默认 0）、`markers.literals`（默认 0）在 signed 主二进制核对；unsigned/signed 计数一致。
4. profile：device_count=2、app id、`get-task-allow=true`、设备集与参考轮相同；只写 sha256 前 12 位指纹，不写 UDID。
5. pre-sign 阶段只验 unsigned（不要求 signed/profile）；用于在签名前拦截错误。

## 回归/自测（纯本地、未启动 VM）

复跑：`launcher/tools/azahar/selftest.sh [--round NNNN] [--skip-plan] [--skip-evidence] [--mhxx-fixture DIR --ref-ipa FILE]`（默认 round **0012**）。包含：当前 round expect 的 `plan`（T1/PLUMESIGN，不触 VM）、临时 git worktree 的 PLUMESIGN 解析检查（worktree 无 gitignored plumesign → 回退主仓；`AZAHAR_PLUMESIGN` 覆盖；非法覆盖被拒绝）、若 `build-*-azahar-0012/` 存在则 `verify --no-write` 回归、可选合成 MHXX 夹具 pre-sign/full + 负例。worktree 检查运行 HEAD 里的工具，改完工具先 commit 再跑。

- 归档回归（显式；零 VM）：
  * L4-2：`python3 launcher/tools/azahar/verify_uds_ipa.py --round 0018-ui --expect launcher/tools/azahar/rounds/archive/l4-2/0018-ui.json --no-write`；`azahar-round.sh plan --expect launcher/tools/azahar/rounds/archive/l4-2/0016.json`。
  * pre-consolidation：`python3 launcher/tools/azahar/verify_uds_ipa.py --round 0074 --expect launcher/tools/azahar/rounds/archive/pre-consolidation/0074.json --no-write`。
- 合成 MHXX-only 夹具（历史夹具由 pre-consolidation 0074 unsigned 去掉其余 4 游戏 + 过滤 catalog，再 host plumesign 真签；证据 `/mnt/data/tmp/azahar-selftest/build-mhxx-azahar-9999/`，私有自测，不交付）：pre-sign + full 均 **VERIFY_OK True**。
- 负例：expect 加入不存在的 marker → exit 1、`VERIFY_OK False`、FAIL 明确列出。
- `azahar-round.sh plan --expect rounds/0012.json`：T1_12 参考树（`uds-0012-ref`）校验通过、`PLAN_OK`，VM 未启动（plan 全程不触 VM）。

## 失败处理/回滚

- 任何阶段失败：`ERROR: ...` + 当前 stage；除非 `--keep-vm`，EXIT trap 会 shutdown VM；已产生的失败证据保留在 evidence 目录（不交付）。
- strict 失败/计数不符、patch sha/GROUPS/T1 不符、Info/plist/package/manifest 不符：VM stage 直接失败，不会产出 IPA，不会签名。
- `plumesign missing/not executable` / `AZAHAR_PLUMESIGN is not executable`：检查 `AZAHAR_PLUMESIGN` 是否指向可执行文件，或主仓 `launcher/linux/vendor/plumesign-linux-x86_64` 是否存在（worktree 运行会自动回退主仓，无需手工复制）。
- precheck 失败：不签名。签名后 verify 失败：不交付、`VERIFY_OK False`；用 `--keep-vm` 重跑时 VM 可复用。
- 重跑同一轮：`--force` 会把旧 evidence 移到 `build-*-azahar-<round>.bak-<UTC>/`（不删除，供参考轮比对）。
- 回退给 qa：L4-2 最后可用壳 **0018-ui**（`build-mhxx-azahar-0018-ui/`，`aea92092…`/190,379,406 B）；再早 `0018`/`0017`/`0016`/`0015`/`0015-ui2`/`0080` 均保留；A/B Documents 保留。

## 约束

- 不安装/不锁手机、不 tag/Release/上传、不改版本/out/shell/out/release、不碰 `docs-0.6.1`。
- 只允许一个重 VM；本工具用 `pgrep -f '^qemu-system-x86_64'` 判断并在结束时验证 shutdown。
- 公开文本/提交不含 UDID、Apple ID、密码、商业游戏全名；证据在 `/mnt/data` 私有目录。
