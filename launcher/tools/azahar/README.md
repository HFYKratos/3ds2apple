# launcher/tools/azahar — Azahar round / diag shell 构建、签名、验证流水线（0.6.6）

> 最后更新：2026-12-23（0.6.6 开发周期：3 轴 motion + Azahar 金手指对齐）。
> 工具：`azahar-round.sh`（plan/build/verify 一条命令）、`selftest.sh`（离线自测）、`verify_uds_ipa.py`（IPA/expect/证据校验）、`rounds/<round>.json`（expect）。
> 适用：macOS VM 上的 MHXX-only（默认）或 5-game diag shell 构建 + 离线单证书签名 + 验证；不发布、不 tag/Release。

## 1. 当前 round 与 group（15 groups）
- **当前（0.6.6 build 1）：`0015-066b1`** —— `rounds/0015-066b1.json`（base = PRODUCT_BASE `cdd9bc7a8a45fab8389bd647398cdf6a8ab44b8d`；`version=0.6.6`；`build=1`；`total_groups=15`；`after_prefix=none`）。
  - **0014-motion-3axis.patch**：301 行 / 15,437 B / `2c43ec91bb7c84f9ed65d2829653fd5706b8fcac9e2d09af48c44456bf4de3b4`；T1_14 `78ab3008acd6bd4ab68bd70a8b11d28a89e82cc3`（3 轴 raw motion：Zakuro core `hid.rs`、`replay.rs`、`input.rs` + overlay `zk_set_motion`/S→B 映射）。
  - **0015-cheats.patch**：422 行 / 24,515 B / `e11aec4f48df5b967fda67bef03ad9acd269dcbfea18fc926fa0c1db6e66dca2`；**T1_15 `d7434d5806284cd35d730c7be8fab51b8e8dd3bb`**（金手指：50M tick 节拍、BOM/安全 header、canonical 写回、JSON `lines`=valid；`cheats.rs`/`lib.rs`/`state/mod.rs`）。
  - 0001–0013 不变 → T1_9 `9124469c…`、T1_10 `ff1a01d5…`、T1_11 `6c627e31…`、T1_12 `bab4434b…`、T1_13 `1913811c…`（0.6.5 值）。
  - **markers 预期仍 32 new / 16 retained / 73 gone / 1 literal**（0014/0015 无 UDS marker 变化；以 signed IPA 实核为准，差异先报 gpu+Lead，不擅自放宽）。
  - **参考 IPA（Lead 定）**：`ref_rounds=["0013-065b1"]` + `--ref-root /mnt/data/3ds2apple/verification-0.6.5/local-play/real-game/uds-trace`（0.6.5 signed diag `331b8b71…`/190,681,900 B，同 A+B 2 devices profile）；回退 `0013-063b1` + `--ref-root /mnt/data/3ds2apple/verification-0.6.5/ref-0.6.3`（`da271df7…`/190,513,740 B）。
- **0.6.5（已发布 2026-12-22；只读保留）：`0013-065b1`**（base `94a19a03901265a7ca3d8da9986a8229101449d2`；13 groups；T1_13 `1913811c355d78379c84c03132b834756f2fd17e`；Release 492325084；tag `v0.6.5` `a1834847…`→`ac79946`；证据 `verification-0.6.5/local-play/real-game/uds-trace/build-mhxx-azahar-0013-065b1/`，signed `331b8b71…`/190,681,900 B）。
- **0.6.4（历史；本地 2026-12-22 已清理，GitHub Release `490945164`/tag `v0.6.4` 保留）：`0013-064b1`**（base `b3410935…`；T1_13 `3cee12af…`；只读 expect 保留）。
- **0.6.3（参考回退；本地已清）：`0013-063b1`**（base `e863beaec70033def817dddca9ff5556668d26f6`；T1_13 `1b8c8718…`；ref IPA 在 `verification-0.6.5/ref-0.6.3/`）。
- 其它 rounds/现场文件只读历史：`0013-062b3.json`、`0012*.json`、`archive/`。

## 2. T1 refs（durable）与自动匹配
- durable 根：`/mnt/data/3ds2apple/toolchain/mac/t1-refs`（`AZAHAR_T1_REFS_ROOT` 覆盖；`/mnt/data/tmp` 会被清，不用）。
- clean base：`clean-base-14e5786`（tree `5ed9e349619744f5a3e1495273089427dd0b0d9a`；pinned tarball `toolchain/mac/zakuro-14e5786…tar.gz`）。
- `uds-0015-066-ref`：clean base + 15 patches → **T1_15 `d7434d5806284cd35d730c7be8fab51b8e8dd3bb`**（0.6.6 用；2026-12-23 独立复算 = gpu 一致）。
- `uds-0013-065-ref`（T1_13 `1913811c…`；0.6.5 保留）、`uds-0013-064-ref`、`uds-0013-063-ref`、`uds-0012-065-ref`、`uds-0013-063-c1-ref`、`uds-0012-ref`、`uds-0013-062b3-ref` 等旧回退保留只读。
- 自动选择：先 `uds-<round>-ref`/`uds-<group>-ref`，再 `uds-<group>-*-ref` 中按期望 T1 匹配；`--t1-ref-dir` 显式指定时严格校验。0.6.6：`0015-066b1` → `uds-0015-066-ref`。
- 复算：`verification-0.6.6/build-prep/compute-t1-boundaries.sh <patches>`（T1_9..T1_15）；安装：`REPO_ROOT=/home/kratos/project/3ds2apple bash /mnt/data/3ds2apple/verification-maintenance/t1-ref/rebuild-t1-ref.sh 0015-066 <T1_15> <patches>`。

## 3. 常用命令（仓库根；VM 由 launcher 管理）
- **离线自测（不启 VM/不签名）**：`bash launcher/tools/azahar/selftest.sh --round 0015-066b1 --skip-evidence`（默认 round `0015-066b1`、evidence root `verification-0.6.6/...`、T1 自动匹配 `uds-0015-066-ref`）。
- **plan（零 VM 校验）**：
  `bash launcher/tools/azahar/azahar-round.sh plan --expect launcher/tools/azahar/rounds/0015-066b1.json --t1-ref-dir /mnt/data/3ds2apple/toolchain/mac/t1-refs/uds-0015-066-ref --evidence-root /mnt/data/3ds2apple/verification-0.6.6/local-play/real-game/uds-trace --ref-root /mnt/data/3ds2apple/verification-0.6.5/local-play/real-game/uds-trace --task-dir /mnt/data/tmp/task0015-066b1`
- **build（diag；VM 上 lib+app+inject MHXX+package+离线签+verify）**：
  `AZAHAR_PLUMESIGN=/mnt/data/3ds2apple/verification-0.6.5/ref-0.6.3/plumesign-offline bash launcher/tools/azahar/azahar-round.sh build --expect launcher/tools/azahar/rounds/0015-066b1.json --t1-ref-dir /mnt/data/3ds2apple/toolchain/mac/t1-refs/uds-0015-066-ref --evidence-root /mnt/data/3ds2apple/verification-0.6.6/local-play/real-game/uds-trace --ref-root /mnt/data/3ds2apple/verification-0.6.5/local-play/real-game/uds-trace --task-dir /mnt/data/tmp/task0015-066b1 --keep-vm`（flag 以 `--help`/`azahar-round.sh build -h` 为准；失败保留证据/不交付；`--force` 移旧证据到 `.bak-<UTC>/`）。
- **verify（复验已构建 IPA/证据）**：`python3 launcher/tools/azahar/verify_uds_ipa.py --round 0015-066b1 --no-write`（默认 evidence root 按 version 版本化；`--evidence-dir`/`--evidence-root`/`--ref-root`/`--ref-ipa`/`--allow-no-ref` 可覆盖）。
- **expect 校验字段**：`patch.file/sha256/lines/bytes/total_groups/t1`、`base_commit`（**完整 40 位 SHA**；短 SHA 在 `plan` 过但 VM stage 会 `HEAD != BASE`）、`ref_rounds`、`profile`（2 devices、same as ref）、`markers`、`after_prefix`。

## 4. 证据与默认值（0.6.6）
- **evidence root（版本化）**：0.6.6 → `/mnt/data/3ds2apple/verification-0.6.6/local-play/real-game/uds-trace`；0.6.5 → `/mnt/data/3ds2apple/verification-0.6.5/local-play/real-game/uds-trace`（保留只读）；0.6.4 → `verification-0.6.4/...`（本地 2026-12-22 已清；历史可查 GitHub Release `490945164`/tag）；0.6.3 → `verification-0.6.3-beta1/...`（本地已清，历史）。`--evidence-root` > `AZAHAR_EVIDENCE_ROOT` > 版本默认。
- 0.6.6 diag 产物目录：`build-mhxx-azahar-0015-066b1/`（`3ds2apple-qa-0.6.6-azahar-0015-066b1-mhxx.ipa` / `-signed.ipa`、README/verify 日志/manifest）。
- 0.6.5 保留：`build-mhxx-azahar-0013-065b1/`（signed `331b8b71…`/190,681,900 B；参考 IPA 来源）；`verification-0.6.5/ref-0.6.3/`（离线链 + 0.6.3 ref IPA `da271df7…`）。
- 旧 `out/release/v0.6.4/`、`release-notes-0.6.4.md`、`verification-0.6.4/` 已于 2026-12-22 按用户「只保留最新版」清理；`out/release/` 现 `v0.6.5/` 保留只读，0.6.6 发布物待构建到 `out/release/v0.6.6/`。

## 5. 离线签名 / VM / 注意
- **离线单证书**：`/mnt/data/3ds2apple/verification-0.6.5/ref-0.6.3/plumesign-offline`（`identity-674E.pem` 单证书 `674E1187…` + `~/.config/PlumeImpactor/keys/Y9G6H5HXCS/key.pem`；`profile-0.6.3-build2.mobileprovision` 2 devices A+B；**profile 到期 2026-12-26 08:55:24Z**；WDA 到期 2026-12-26 06:02:50Z）；12-26 后需 2FA 新 profile；`--custom-identifier com.kratos.3ds2apple`。
- VM：目录项目内 `macOS/`；`ssh -i ~/.ssh/3ds2apple_macos -p 2222 kratoshuakrat@127.0.0.1`；VM repo `~/3ds2apple`、`~/vm-build/zakuro-0029`；构建前 clean reset repo/Zakuro；一次只一个重 VM；用完 shutdown（`echo quit | socat - UNIX-CONNECT:macOS/state/monitor.sock`）。
- zip shim：host 无 `zip`；`/mnt/data/3ds2apple/verification-0.6.6/build-prep/zip-shim.sh` 复制为 `/mnt/data/tmp/launcher-066-bin/zip` 并 prepend PATH（Windows `prepare-dist-singlefile.sh` 用）。
- `build-zakuro-ios.sh` 用 `ZAKURO_STRICT_PATCHES=1 ZAKURO_DIR=~/vm-build/zakuro-0029`；新 `~/vm-build-assets/MoltenVK.framework` 4,822,128 B；`--diag-local-play` 仅用于开发预检。
- **0.6.6 测试/验证相关**：launcher 金手指对齐（Win/macOS + selfcheck 342/342 + C-15 13/13）；app 纯测 Cheat 14/MotionTilt 17/Amiibo 16/Settings 114/LP 112；iOS lib T1_15 由 `build-zakuro-ios.sh` 构建（diag 一次 lib+app）。
- 不 push/tag/Release/上传/改公开站（需用户授权 + Lead GO）。
