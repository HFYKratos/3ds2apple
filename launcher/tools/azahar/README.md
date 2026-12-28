# launcher/tools/azahar — Azahar round / diag shell 构建、签名、验证流水线（0.6.6 已发布）

> 最后更新：2026-12-28（task-48 housekeeping：0.6.6 已于 2026-12-23 发布；本地仅保留 0.6.6；修正旧 0.6.5 路径/“开发中/只读保留”措辞）。
> 工具：`azahar-round.sh`（plan/build/verify 一条命令）、`selftest.sh`（离线自测）、`verify_uds_ipa.py`（IPA/expect/证据校验）、`rounds/<round>.json`（expect）。
> 适用：macOS VM 上的 MHXX-only（默认）或 5-game diag shell 构建 + 离线单证书签名 + 验证；不发布、不 tag/Release（发布需用户明确同意 + Lead GO）。

## 1. 当前 round 与 group（15 groups；0.6.6 已发布）
- **当前/最新 round：`0015-066b1`（0.6.6 build 1；2026-12-23 已发布）** — `rounds/0015-066b1.json`：
  - `base_commit = 04c198a57c3c738a5aba2967fa5be2a8b86aff98`（PRODUCT_BASE/round base，含 motion-pad a11y 修复 `3da1ade`；见 `verification-0.6.6/release-0.6.6/frozen-inputs.txt`）；`version=0.6.6`；`build=1`；`total_groups=15`；`after_prefix=none`。
  - 注：`cdd9bc7…` 是 0.6.6 版本 bump 提交（旧 diag-oldapp 的 base），**不是** `0015-066b1` 的 `base_commit`；发布冻结值为 `ROUND_BASE f3e8217…` / `PIN_BASE 64b4c20…`。
  - **0014-motion-3axis.patch**：301 行 / 15,437 B / `2c43ec91bb7c84f9ed65d2829653fd5706b8fcac9e2d09af48c44456bf4de3b4`；T1_14 `78ab3008acd6bd4ab68bd70a8b11d28a89e82cc3`（3 轴 raw motion：Zakuro core `hid.rs`、`replay.rs`、`input.rs` + overlay `zk_set_motion`/S→B 映射）。
  - **0015-cheats.patch**：422 行 / 24,515 B / `e11aec4f48df5b967fda67bef03ad9acd269dcbfea18fc926fa0c1db6e66dca2`；**T1_15 `d7434d5806284cd35d730c7be8fab51b8e8dd3bb`**（金手指：50M tick 节拍、BOM/安全 header、canonical 写回、JSON `lines`=valid；`cheats.rs`/`lib.rs`/`state/mod.rs`）。
  - 0001–0013 不变 → T1_9 `9124469c…`、T1_10 `ff1a01d5…`、T1_11 `6c627e31…`、T1_12 `bab4434b…`、T1_13 `1913811c…`（0.6.5 值）。
  - **markers 预期仍 32 new / 16 retained / 73 gone / 1 literal**（0014/0015 无 UDS marker 变化；0.6.6 signed IPA 实核 `b6a091f7…`/190,813,922 B；`verify-uds.txt`：`same_devices_as_ref=True(ref_round=0013)`）。
  - **0.6.6 发布事实**：tag annotated `v0.6.6` 对象 `fb4cfd2a…` → `32b6a51`；GitHub Release id `494687146`（2026-12-23T14:10:12Z）；三资产在 `out/release/v0.6.6/`；证据 `verification-0.6.6/`（见 §4）。
- **参考 IPA（历史与现状；重要）**：
  - `0015-066b1.json` 的 `ref_rounds=["0013-065b1"]` 是 **0.6.6 构建/验证当时（2026-12-23）实际使用值**：0.6.5 signed diag `331b8b71…`/190,681,900 B，位于当时 `--ref-root /mnt/data/3ds2apple/verification-0.6.5/local-play/real-game/uds-trace`。
  - **0.6.5 本地归档/证据已于 2026-12-23 22:18–22:36 按“只保留最新版”清理**（历史仅 GitHub Release `v0.6.5` id `492325084` / tag `v0.6.5` `a1834847…`→`ac79946`）；该 `verification-0.6.5/...` 路径与 0.6.5 ref IPA **现已不存在**。`0015-066b1.json` 作为已发布 round expect **保留历史值不改**。
  - **当前保留可用的参考 IPA**：0.6.3 signed ref `da271df7…`/190,513,740 B：`/mnt/data/3ds2apple/verification-0.6.6/ref-0.6.3/build-mhxx-azahar-0013-063b1/3ds2apple-qa-0.6.3-azahar-0013-063b1-mhxx-signed.ipa`（同目录含 `plumesign-offline`/`profile-0.6.3-build2.mobileprovision`/`identity-674E.pem`（私有，勿入库）；2026-12-22 从 0.6.4 迁 0.6.5、2026-12-23 再迁 0.6.6，记录见 `verification-0.6.6/post-release-cleanup/`）。
  - **复验 0.6.6（已实测 `VERIFY_OK True`）**：
    `python3 launcher/tools/azahar/verify_uds_ipa.py --round 0015-066b1 --no-write --ref-round 0013-063b1 --ref-root /mnt/data/3ds2apple/verification-0.6.6/ref-0.6.3`
    或 `... --ref-round 0013-063b1 --ref-ipa <上面的 signed IPA>`。
    - 直接默认会报 `no reference signed IPA found ... --allow-no-ref`；只加 `--allow-no-ref` 会 `VERIFY_OK False`（仍 FAIL `GamePack/cover source assets` 与 `MoltenVK pinned source` 两项跨轮检查），**不要用 `--allow-no-ref` 当作 0.6.6 复验通过**。
  - **新 round（0.6.7+）**：expect 直接写 `"ref_rounds": ["0013-063b1"]` + `--ref-root /mnt/data/3ds2apple/verification-0.6.6/ref-0.6.3`（0.6.3 ref 同 A+B 2 devices；其 profile 到期 2026-12-26，新构建需新 profile/重签）。
- **0.6.5（历史；本地已清理，历史见 GitHub `v0.6.5` id 492325084 / tag `a1834847…`→`ac79946`）**：`0013-065b1`（base `94a19a0…`；13 groups；T1_13 `1913811c…`；当时 signed diag `331b8b71…`/190,681,900 B，随 0.6.5 清理已删）；`0013-065b1.json` 只读保留作 provenance，不再能按本地 0.6.5 证据复验；T1_13 的 durable T1 ref 仍保留（见 §2）。
- **0.6.4（历史；本地 2026-12-22 已清理，GitHub `v0.6.4` id `490945164` / tag 保留）**：`0013-064b1`（base `b3410935…`；T1_13 `3cee12af…`）；expect 只读保留。
- **0.6.3（历史/参考回退；本地证据已清理，保留 ref IPA）**：`0013-063b1`（base `e863beaec70033def817dddca9ff5556668d26f6`；T1_13 `1b8c8718…`）；signed ref IPA `da271df7…` 在 `verification-0.6.6/ref-0.6.3/`。
- 其它 `rounds/` 文件只读历史：`0013-062b3.json`、`0012*.json`、`archive/`；旧 0.6.0–0.6.2 本地归档/证据不保留，历史见 GitHub Releases/tags。

## 2. T1 refs（durable）与自动匹配
- durable 根：`/mnt/data/3ds2apple/toolchain/mac/t1-refs`（`AZAHAR_T1_REFS_ROOT` 覆盖；`/mnt/data/tmp` 会被清，不用）。
- clean base：`clean-base-14e5786`（tree `5ed9e349619744f5a3e1495273089427dd0b0d9a`；pinned tarball `toolchain/mac/zakuro-14e5786…tar.gz`）。
- `uds-0015-066-ref`：clean base + 15 patches → **T1_15 `d7434d5806284cd35d730c7be8fab51b8e8dd3bb`**（0.6.6 用；2026-12-23 独立复算 = gpu 一致；launcher 装）。
- 旧 durable T1 refs 保留只读：`uds-0013-065-ref`（T1_13 `1913811c…`）、`uds-0013-064-ref`、`uds-0013-063-ref`、`uds-0012-065-ref`、`uds-0013-063-c1-ref`、`uds-0012-ref`、`uds-0013-062b3-ref` 等（仅 T1 树保留；不代表旧版本证据/归档仍在）。
- 自动选择：先 `uds-<round>-ref`/`uds-<group>-ref`，再 `uds-<group>-*-ref` 中按期望 T1 匹配；`--t1-ref-dir` 显式指定时严格校验。0.6.6：`0015-066b1` → `uds-0015-066-ref`。
- 复算：`verification-0.6.6/build-prep/compute-t1-boundaries.sh <patches>`（T1_9..T1_15）；安装：`REPO_ROOT=/home/kratos/project/3ds2apple bash /mnt/data/3ds2apple/verification-maintenance/t1-ref/rebuild-t1-ref.sh 0015-066 <T1_15> <patches>`。

## 3. 常用命令（仓库根；VM 由 launcher 管理）
- **离线自测（不启 VM/不签名）**：`bash launcher/tools/azahar/selftest.sh --round 0015-066b1 --skip-evidence`（实测 `SELFTEST OK`；默认 round `0015-066b1`、evidence root `verification-0.6.6/...`、T1 自动匹配 `uds-0015-066-ref`）。
- **plan（零 VM 校验）**：
  `bash launcher/tools/azahar/azahar-round.sh plan --expect launcher/tools/azahar/rounds/0015-066b1.json --t1-ref-dir /mnt/data/3ds2apple/toolchain/mac/t1-refs/uds-0015-066-ref --evidence-root /mnt/data/3ds2apple/verification-0.6.6/local-play/real-game/uds-trace --task-dir /mnt/data/tmp/task0015-066b1`
  （实测 `PLAN_OK`；plan 不需要 `--ref-root`；已存在 evidence 只会告警 `dry-run continues`，不要为已发布 0.6.6 加 `--force`。）
- **verify（复验已构建产物，不写）**：见 §1 的 `--ref-round 0013-063b1 --ref-root .../verification-0.6.6/ref-0.6.3` 命令（或 `--ref-ipa`）。
- **build（仅历史重建/新 round；0.6.6 已发布，不要覆盖 `build-mhxx-azahar-0015-066b1` 已发布证据）**：
  - 0.6.6 当时构建命令（历史）：`--t1-ref-dir .../uds-0015-066-ref --evidence-root .../verification-0.6.6/local-play/real-game/uds-trace --ref-root .../verification-0.6.5/local-play/real-game/uds-trace`，`AZAHAR_PLUMESIGN=.../verification-0.6.5/ref-0.6.3/plumesign-offline`（**旧路径，已不存在**）。
  - 0.6.7+ 示例：新 expect（`base_commit`=合并后 main 完整 40 位 SHA、`"ref_rounds": ["0013-063b1"]`）+ `--ref-root /mnt/data/3ds2apple/verification-0.6.6/ref-0.6.3` + `AZAHAR_PLUMESIGN=/mnt/data/3ds2apple/verification-0.6.6/ref-0.6.3/plumesign-offline`；**profile/WDA 已于 2026-12-26 到期**，新构建/真机需 Apple ID+2FA 新 profile 或离线重签（§5）。
- **expect 校验字段**：`patch.file/sha256/lines/bytes/total_groups/t1`、`base_commit`（**完整 40 位 SHA**；短 SHA 在 `plan` 过但 VM stage 会 `HEAD != BASE`）、`ref_rounds`、`profile`、`markers`、`after_prefix`。

## 4. 证据与默认值（0.6.6 当前；本地仅 0.6.6）
- **evidence root（版本化）**：0.6.6 → `/mnt/data/3ds2apple/verification-0.6.6/local-play/real-game/uds-trace`；0.6.5/0.6.4/0.6.3 → 历史路径（`verification-0.6.5/...` 等，本地已清理；历史见 GitHub `v0.6.5` 及更早 Release/tag）。`azahar-round.sh`/`verify_uds_ipa.py` 注释里的 0.6.5/0.6.4/0.6.3 默认值仅作历史兼容，不再指向现存目录；0.6.6 默认值正确。`--evidence-root` > `AZAHAR_EVIDENCE_ROOT` > 版本默认。
- 0.6.6 diag 产物目录：`verification-0.6.6/local-play/real-game/uds-trace/build-mhxx-azahar-0015-066b1/`（`3ds2apple-qa-0.6.6-azahar-0015-066b1-mhxx{-signed,}.ipa`、`expect.json`、`verify-uds.txt`、`manifest.json`、`README.md` 等；signed `b6a091f7…`/190,813,922 B；base `04c198a`）。
- 0.6.6 其它证据：`verification-0.6.6/{release-0.6.6,qa,docs,shell-0.6.6,build-prep,motion,cheats,ios-ui,local-play,post-release-cleanup,ref-0.6.3,pc-free-survey,housekeeping-1228}/`；本地仅 0.6.6 证据（约 1.22G）。
- `out/release/v0.6.6/` = 0.6.6 正式三资产（Win 155,963,683 / macOS 6,742,721 / Linux 206,673,696；总 369,380,100 B）；`out/shell/` = 0.6.6 shell r2 `f62b72be…`/8,727,753 B；`out/release/release-notes-0.6.6.md` 6,312 B/`b3cb8aad…`。0.6.5 及更早本地归档/notes/证据已清理（历史见 GitHub Releases/tags）。
- 0.6.5 参考/离线链：**已随 0.6.5 清理删除**；`ref-0.6.3`（离线链 + 0.6.3 ref IPA）现位于 `verification-0.6.6/ref-0.6.3/`（§1）。
- 旧 `out/release/v0.6.4/`、`release-notes-0.6.4.md`、`verification-0.6.4/` 等已于 2026-12-22 清理；`out/release/` 现只余 `v0.6.6/` + `release-notes-0.6.6.md`。

## 5. 离线签名 / VM / 注意
- **离线单证书（历史；0.6.7+ 重建需重签）**：`/mnt/data/3ds2apple/verification-0.6.6/ref-0.6.3/plumesign-offline`（`identity-674E.pem` 单证书 `674E1187…` + `~/.config/PlumeImpactor/keys/Y9G6H5HXCS/key.pem`；`profile-0.6.3-build2.mobileprovision` 2 devices A+B；**profile 到期 2026-12-26 08:55:24Z；WDA 到期 2026-12-26 06:02:50Z，均已过期**）。0.6.6 已于 12-23 发布、无需重签；0.6.7+ 需 2FA 新 profile/重签（plumesign Apple ID 会话 2026-12-21 曾报 1100 过期）。`--custom-identifier com.kratos.3ds2apple`。
- VM：目录项目内 `macOS/`；`ssh -i ~/.ssh/3ds2apple_macos -p 2222 kratoshuakrat@127.0.0.1`；VM repo `~/3ds2apple`、`~/vm-build/zakuro-0029`；构建前 clean reset repo/Zakuro；一次只一个重 VM；用完 shutdown（`echo quit | socat - UNIX-CONNECT:macOS/state/monitor.sock`）。**当前 VM 已 shutdown；无 worktree；`/mnt/data/tmp` 空**。
- zip shim：`/mnt/data/3ds2apple/verification-0.6.6/build-prep/zip-shim.sh` 复制为临时 bin 的 `zip` 并 prepend PATH（Windows single-file 构建用；host 无 `zip`）。
- `build-zakuro-ios.sh` 用 `ZAKURO_STRICT_PATCHES=1 ZAKURO_DIR=~/vm-build/zakuro-0029`；`--diag-local-play` 仅开发预检。
- **0.6.6 验证事实**：QA 预审 37/37 + 线上 43/43（A-only）；WinVM 47/0/0；macOS selfcheck 342/342；Linux 41 PASS；verify-release 40/0/0；A 设备现装 0.6.6 diag #4（signed `b6a091f7…`/190,813,922 B；base `04c198a`；QA 后已收尾）。未测/OBS 见 `verification-0.6.6/qa/README.md` 与 `TODO.md`（0.6.7 backlog）。
- 不 push/tag/Release/上传/改公开站（需用户授权 + Lead GO）；已发布 tag/Release/资产/notes/法律文本不可变。
